
-- ============================================================
-- PAYCHASE MIGRATION 005
-- Payments, allocations, refunds, reversals and receipts
-- Part 1: Table structure
-- ============================================================
-- ------------------------------------------------------------
-- 1. BUSINESS PAYMENT METHODS
-- ------------------------------------------------------------
BEGIN;

CREATE TABLE public.business_payment_methods (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL
        REFERENCES public.businesses(id) ON DELETE CASCADE,

    name TEXT NOT NULL,
    code TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT business_payment_methods_name_check
        CHECK (length(trim(name)) > 0),

    CONSTRAINT business_payment_methods_code_check
        CHECK (code IN ('eft', 'cash', 'card', 'other')),

    CONSTRAINT business_payment_methods_business_code_uidx
        UNIQUE (business_id, code),

    CONSTRAINT business_payment_methods_business_id_id_uidx
        UNIQUE (business_id, id)
);

-- ------------------------------------------------------------
-- 2. PAYMENTS
-- ------------------------------------------------------------

CREATE TABLE public.payments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL
        REFERENCES public.businesses(id),

    customer_id UUID NOT NULL,
    created_by UUID NOT NULL,

    payment_number TEXT NOT NULL,

    payment_method_id UUID NOT NULL,
    payment_method_name_snapshot TEXT NOT NULL,

    amount_cents BIGINT NOT NULL,
    currency_code CHAR(3) NOT NULL DEFAULT 'ZAR',

    received_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    reference TEXT,
    notes TEXT,

    status TEXT NOT NULL DEFAULT 'recorded',
    voided_at TIMESTAMPTZ,
    voided_by UUID,
    void_reason TEXT,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT payments_customer_fk
        FOREIGN KEY (business_id, customer_id)
        REFERENCES public.customers (business_id, id),

    CONSTRAINT payments_method_fk
        FOREIGN KEY (business_id, payment_method_id)
        REFERENCES public.business_payment_methods (business_id, id),

    CONSTRAINT payments_amount_check
        CHECK (amount_cents > 0),

    CONSTRAINT payments_currency_check
        CHECK (currency_code ~ '^[A-Z]{3}$'),

    CONSTRAINT payments_status_check
        CHECK (status IN ('recorded', 'voided')),

    CONSTRAINT payments_void_details_check
        CHECK (
            (
                status = 'recorded'
                AND voided_at IS NULL
                AND voided_by IS NULL
                AND void_reason IS NULL
            )
            OR
            (
                status = 'voided'
                AND voided_at IS NOT NULL
                AND voided_by IS NOT NULL
                AND length(trim(void_reason)) > 0
            )
        ),

    CONSTRAINT payments_business_payment_number_uidx
        UNIQUE (business_id, payment_number),

    CONSTRAINT payments_business_id_id_uidx
        UNIQUE (business_id, id)
);

-- ------------------------------------------------------------
-- 3. PAYMENT ALLOCATIONS
-- Connects a payment to an invoice.
-- Unallocated payment amounts remain customer credit.
-- ------------------------------------------------------------

CREATE TABLE public.payment_allocations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,
    payment_id UUID NOT NULL,
    invoice_id UUID NOT NULL,

    amount_cents BIGINT NOT NULL,
    allocated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by UUID NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT payment_allocations_payment_fk
        FOREIGN KEY (business_id, payment_id)
        REFERENCES public.payments (business_id, id),

    CONSTRAINT payment_allocations_invoice_fk
        FOREIGN KEY (business_id, invoice_id)
        REFERENCES public.invoices (business_id, id),

    CONSTRAINT payment_allocations_amount_check
        CHECK (amount_cents > 0),

    CONSTRAINT payment_allocations_business_id_id_uidx
        UNIQUE (business_id, id)
);

-- ------------------------------------------------------------
-- 4. PAYMENT ADJUSTMENTS
-- Refunds and reversals are separate from ordinary payments.
-- Adjustment records are intended to be immutable.
-- ------------------------------------------------------------

CREATE TABLE public.payment_adjustments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,
    payment_id UUID NOT NULL,

    adjustment_type TEXT NOT NULL,
    amount_cents BIGINT NOT NULL,

    reason TEXT NOT NULL,
    reference TEXT,
    processed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    created_by UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT payment_adjustments_payment_fk
        FOREIGN KEY (business_id, payment_id)
        REFERENCES public.payments (business_id, id),

    CONSTRAINT payment_adjustments_type_check
        CHECK (adjustment_type IN ('refund', 'reversal')),

    CONSTRAINT payment_adjustments_amount_check
        CHECK (amount_cents > 0),

    CONSTRAINT payment_adjustments_reason_check
        CHECK (length(trim(reason)) > 0),

    CONSTRAINT payment_adjustments_business_id_id_uidx
        UNIQUE (business_id, id)
);

-- ------------------------------------------------------------
-- 5. PAYMENT ADJUSTMENT ALLOCATIONS
-- Links the refunded/reversed amount to the original invoice
-- allocation. Any remaining adjustment amount comes from
-- unallocated customer credit.
-- ------------------------------------------------------------

CREATE TABLE public.payment_adjustment_allocations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,
    adjustment_id UUID NOT NULL,
    payment_allocation_id UUID NOT NULL,

    amount_cents BIGINT NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT payment_adjustment_allocations_adjustment_fk
        FOREIGN KEY (business_id, adjustment_id)
        REFERENCES public.payment_adjustments (business_id, id),

    CONSTRAINT payment_adjustment_allocations_payment_allocation_fk
        FOREIGN KEY (business_id, payment_allocation_id)
        REFERENCES public.payment_allocations (business_id, id),

    CONSTRAINT payment_adjustment_allocations_amount_check
        CHECK (amount_cents > 0),

    CONSTRAINT payment_adjustment_allocations_business_id_id_uidx
        UNIQUE (business_id, id)
);

-- ------------------------------------------------------------
-- 6. PAYMENT EVENTS
-- Audit history for payment-related activity.
-- ------------------------------------------------------------

CREATE TABLE public.payment_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,
    payment_id UUID NOT NULL,

    event_type TEXT NOT NULL,
    actor_user_id UUID,
    description TEXT,
    metadata JSONB NOT NULL DEFAULT '{}'::JSONB,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT payment_events_payment_fk
        FOREIGN KEY (business_id, payment_id)
        REFERENCES public.payments (business_id, id),

    CONSTRAINT payment_events_type_check
        CHECK (
            event_type IN (
                'payment_recorded',
                'payment_voided',
                'payment_allocated',
                'payment_adjustment_recorded',
                'payment_adjustment_allocated'
            )
        )
);

-- ------------------------------------------------------------
-- 7. PAYMENT ATTACHMENTS
-- Stores receipt and proof-of-payment metadata.
-- Actual files will be stored in a private Supabase bucket.
-- ------------------------------------------------------------

CREATE TABLE public.payment_attachments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,
    payment_id UUID NOT NULL,

    uploaded_by UUID NOT NULL,

    file_name TEXT NOT NULL,
    file_path TEXT NOT NULL,
    mime_type TEXT NOT NULL,
    file_size_bytes BIGINT NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT payment_attachments_payment_fk
        FOREIGN KEY (business_id, payment_id)
        REFERENCES public.payments (business_id, id),

    CONSTRAINT payment_attachments_file_name_check
        CHECK (length(trim(file_name)) > 0),

    CONSTRAINT payment_attachments_file_path_check
        CHECK (length(trim(file_path)) > 0),

    CONSTRAINT payment_attachments_file_size_check
        CHECK (file_size_bytes > 0 AND file_size_bytes <= 20971520),

    CONSTRAINT payment_attachments_mime_type_check
        CHECK (
            mime_type IN (
                'image/jpeg',
                'image/png',
                'image/webp',
                'application/pdf'
            )
        )
);

-- ------------------------------------------------------------
-- 8. INDEXES
-- ------------------------------------------------------------

CREATE INDEX payments_business_customer_idx
    ON public.payments (business_id, customer_id, received_at DESC);

CREATE INDEX payments_business_status_idx
    ON public.payments (business_id, status);

CREATE INDEX payment_allocations_payment_idx
    ON public.payment_allocations (business_id, payment_id);

CREATE INDEX payment_allocations_invoice_idx
    ON public.payment_allocations (business_id, invoice_id);

CREATE INDEX payment_adjustments_payment_idx
    ON public.payment_adjustments (business_id, payment_id);

CREATE INDEX payment_adjustment_allocations_adjustment_idx
    ON public.payment_adjustment_allocations (business_id, adjustment_id);

CREATE INDEX payment_adjustment_allocations_allocation_idx
    ON public.payment_adjustment_allocations (business_id, payment_allocation_id);

CREATE INDEX payment_events_payment_idx
    ON public.payment_events (business_id, payment_id, created_at DESC);

CREATE INDEX payment_attachments_payment_idx
    ON public.payment_attachments (business_id, payment_id);


-- ============================================================
-- PAYCHASE MIGRATION 005
-- Part 2: Payment methods, payment safeguards and allocation
-- ============================================================

-- ------------------------------------------------------------
-- 9. SEED DEFAULT PAYMENT METHODS
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_seed_business_payment_methods()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    INSERT INTO public.business_payment_methods
        (business_id, name, code, sort_order)
    VALUES
        (NEW.id, 'EFT', 'eft', 1),
        (NEW.id, 'Cash', 'cash', 2),
        (NEW.id, 'Card', 'card', 3),
        (NEW.id, 'Other', 'other', 4)
    ON CONFLICT (business_id, code) DO NOTHING;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER businesses_seed_payment_methods
AFTER INSERT ON public.businesses
FOR EACH ROW
EXECUTE FUNCTION public.paychase_seed_business_payment_methods();

-- Seed existing businesses.
INSERT INTO public.business_payment_methods
    (business_id, name, code, sort_order)
SELECT
    b.id,
    methods.name,
    methods.code,
    methods.sort_order
FROM public.businesses b
CROSS JOIN (
    VALUES
        ('EFT', 'eft', 1),
        ('Cash', 'cash', 2),
        ('Card', 'card', 3),
        ('Other', 'other', 4)
) AS methods(name, code, sort_order)
ON CONFLICT (business_id, code) DO NOTHING;

-- ------------------------------------------------------------
-- 10. UPDATED_AT TRIGGERS
-- ------------------------------------------------------------

CREATE TRIGGER business_payment_methods_updated_at
BEFORE UPDATE ON public.business_payment_methods
FOR EACH ROW
EXECUTE FUNCTION public.paychase_set_updated_at();

CREATE TRIGGER payments_updated_at
BEFORE UPDATE ON public.payments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_set_updated_at();

-- ------------------------------------------------------------
-- 11. PREPARE A NEW PAYMENT
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_prepare_payment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_method_name TEXT;
    v_currency_code TEXT;
BEGIN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
            NEW.business_id,
            ARRAY['owner', 'admin', 'staff']::TEXT[]
       ) THEN
        RAISE EXCEPTION 'You do not have permission to record payments for this business.';
    END IF;

    SELECT bpm.name
    INTO v_method_name
    FROM public.business_payment_methods bpm
    WHERE bpm.business_id = NEW.business_id
      AND bpm.id = NEW.payment_method_id
      AND bpm.is_active = TRUE;

    IF v_method_name IS NULL THEN
        RAISE EXCEPTION 'Select an active payment method.';
    END IF;

    SELECT b.currency_code
    INTO v_currency_code
    FROM public.businesses b
    WHERE b.id = NEW.business_id;

    IF v_currency_code IS NULL THEN
        RAISE EXCEPTION 'Business currency could not be found.';
    END IF;

    NEW.created_by := auth.uid();
    NEW.payment_number := public.generate_document_number(
        NEW.business_id,
        'payment'
    );
    NEW.payment_method_name_snapshot := v_method_name;
    NEW.currency_code := v_currency_code;
    NEW.status := 'recorded';
    NEW.voided_at := NULL;
    NEW.voided_by := NULL;
    NEW.void_reason := NULL;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER payments_prepare_before_insert
BEFORE INSERT ON public.payments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_prepare_payment();

-- ------------------------------------------------------------
-- 12. PROTECT PAYMENT RECORDS
-- A payment can only be voided if it has no allocations or
-- adjustments. Financial corrections must use adjustments.
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_protect_payment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.business_id IS DISTINCT FROM OLD.business_id
       OR NEW.customer_id IS DISTINCT FROM OLD.customer_id
       OR NEW.created_by IS DISTINCT FROM OLD.created_by
       OR NEW.payment_number IS DISTINCT FROM OLD.payment_number
       OR NEW.payment_method_id IS DISTINCT FROM OLD.payment_method_id
       OR NEW.payment_method_name_snapshot IS DISTINCT FROM OLD.payment_method_name_snapshot
       OR NEW.amount_cents IS DISTINCT FROM OLD.amount_cents
       OR NEW.currency_code IS DISTINCT FROM OLD.currency_code
       OR NEW.received_at IS DISTINCT FROM OLD.received_at
       OR NEW.reference IS DISTINCT FROM OLD.reference
       OR NEW.notes IS DISTINCT FROM OLD.notes
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Payment details cannot be changed after recording.';
    END IF;

    IF OLD.status <> 'recorded' OR NEW.status <> 'voided' THEN
        RAISE EXCEPTION 'The only permitted payment status change is recorded to voided.';
    END IF;

    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
            OLD.business_id,
            ARRAY['owner', 'admin']::TEXT[]
       ) THEN
        RAISE EXCEPTION 'Only a business owner or admin can void a payment.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.payment_allocations pa
        WHERE pa.business_id = OLD.business_id
          AND pa.payment_id = OLD.id
    ) OR EXISTS (
        SELECT 1
        FROM public.payment_adjustments pja
        WHERE pja.business_id = OLD.business_id
          AND pja.payment_id = OLD.id
    ) THEN
        RAISE EXCEPTION 'A payment with allocations or adjustments cannot be voided. Use the refund or reversal process.';
    END IF;

    IF NEW.void_reason IS NULL OR length(trim(NEW.void_reason)) = 0 THEN
        RAISE EXCEPTION 'A reason is required to void a payment.';
    END IF;

    NEW.voided_at := NOW();
    NEW.voided_by := auth.uid();

    RETURN NEW;
END;
$function$;

CREATE TRIGGER payments_protect_before_update
BEFORE UPDATE ON public.payments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_protect_payment();

-- ------------------------------------------------------------
-- 13. PAYMENT EVENT LOGGING
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_log_payment_event()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_event_type TEXT;
    v_description TEXT;
BEGIN
    IF TG_TABLE_NAME = 'payments' THEN
        IF TG_OP = 'INSERT' THEN
            v_event_type := 'payment_recorded';
            v_description := 'Payment recorded';
        ELSIF TG_OP = 'UPDATE'
              AND OLD.status IS DISTINCT FROM NEW.status
              AND NEW.status = 'voided' THEN
            v_event_type := 'payment_voided';
            v_description := 'Payment voided: ' || NEW.void_reason;
        ELSE
            RETURN NEW;
        END IF;

        INSERT INTO public.payment_events (
            business_id,
            payment_id,
            event_type,
            actor_user_id,
            description,
            metadata
        )
        VALUES (
            NEW.business_id,
            NEW.id,
            v_event_type,
            auth.uid(),
            v_description,
            jsonb_build_object(
                'payment_number', NEW.payment_number,
                'status', NEW.status
            )
        );

    ELSIF TG_TABLE_NAME = 'payment_allocations' THEN
        INSERT INTO public.payment_events (
            business_id,
            payment_id,
            event_type,
            actor_user_id,
            description,
            metadata
        )
        VALUES (
            NEW.business_id,
            NEW.payment_id,
            'payment_allocated',
            auth.uid(),
            'Payment allocated to an invoice',
            jsonb_build_object(
                'allocation_id', NEW.id,
                'invoice_id', NEW.invoice_id,
                'amount_cents', NEW.amount_cents
            )
        );
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER payments_log_after_insert
AFTER INSERT ON public.payments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_payment_event();

CREATE TRIGGER payments_log_after_update
AFTER UPDATE ON public.payments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_payment_event();

CREATE TRIGGER payment_allocations_log_after_insert
AFTER INSERT ON public.payment_allocations
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_payment_event();

-- ------------------------------------------------------------
-- 14. VALIDATE PAYMENT ALLOCATIONS
-- Locks both records so concurrent allocations cannot exceed
-- the payment's available amount or invoice's outstanding
-- balance.
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_validate_payment_allocation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_payment public.payments%ROWTYPE;
    v_invoice public.invoices%ROWTYPE;
    v_allocated BIGINT;
    v_adjustments BIGINT;
    v_adjustment_allocations BIGINT;
    v_invoice_paid BIGINT;
BEGIN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
            NEW.business_id,
            ARRAY['owner', 'admin', 'staff']::TEXT[]
       ) THEN
        RAISE EXCEPTION 'You do not have permission to allocate payments.';
    END IF;

    SELECT *
    INTO v_payment
    FROM public.payments
    WHERE business_id = NEW.business_id
      AND id = NEW.payment_id
    FOR UPDATE;

    IF NOT FOUND OR v_payment.status <> 'recorded' THEN
        RAISE EXCEPTION 'Only recorded payments can be allocated.';
    END IF;

    SELECT *
    INTO v_invoice
    FROM public.invoices
    WHERE business_id = NEW.business_id
      AND id = NEW.invoice_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice not found for this business.';
    END IF;

    IF v_invoice.customer_id <> v_payment.customer_id THEN
        RAISE EXCEPTION 'The payment and invoice must belong to the same customer.';
    END IF;

    IF v_invoice.currency_code::TEXT <> v_payment.currency_code::TEXT THEN
        RAISE EXCEPTION 'The payment and invoice currencies must match.';
    END IF;

    IF v_invoice.status NOT IN ('issued', 'partially_paid', 'paid') THEN
        RAISE EXCEPTION 'Payments can only be allocated to issued invoices.';
    END IF;

    SELECT COALESCE(SUM(pa.amount_cents), 0)
    INTO v_allocated
    FROM public.payment_allocations pa
    WHERE pa.business_id = NEW.business_id
      AND pa.payment_id = NEW.payment_id;

    SELECT COALESCE(SUM(pja.amount_cents), 0)
    INTO v_adjustments
    FROM public.payment_adjustments pja
    WHERE pja.business_id = NEW.business_id
      AND pja.payment_id = NEW.payment_id;

    SELECT COALESCE(SUM(pjaa.amount_cents), 0)
    INTO v_adjustment_allocations
    FROM public.payment_adjustment_allocations pjaa
    JOIN public.payment_adjustments pja
      ON pja.business_id = pjaa.business_id
     AND pja.id = pjaa.adjustment_id
    WHERE pja.business_id = NEW.business_id
      AND pja.payment_id = NEW.payment_id;

    IF NEW.amount_cents >
       v_payment.amount_cents
       - v_allocated
       - (v_adjustments - v_adjustment_allocations) THEN
        RAISE EXCEPTION 'This allocation exceeds the payment amount available.';
    END IF;

    SELECT
        GREATEST(
            COALESCE(SUM(pa.amount_cents), 0)
            - COALESCE((
                SELECT SUM(pjaa.amount_cents)
                FROM public.payment_adjustment_allocations pjaa
                JOIN public.payment_allocations pa2
                  ON pa2.business_id = pjaa.business_id
                 AND pa2.id = pjaa.payment_allocation_id
                WHERE pa2.business_id = NEW.business_id
                  AND pa2.invoice_id = NEW.invoice_id
            ), 0),
            0
        )
    INTO v_invoice_paid
    FROM public.payment_allocations pa
    JOIN public.payments p
      ON p.business_id = pa.business_id
     AND p.id = pa.payment_id
    WHERE pa.business_id = NEW.business_id
      AND pa.invoice_id = NEW.invoice_id
      AND p.status = 'recorded';

    IF NEW.amount_cents > v_invoice.total_cents - v_invoice_paid THEN
        RAISE EXCEPTION 'This allocation exceeds the invoice outstanding balance. Any excess remains customer credit.';
    END IF;

    NEW.created_by := auth.uid();

    RETURN NEW;
END;
$function$;

CREATE TRIGGER payment_allocations_validate_before_insert
BEFORE INSERT ON public.payment_allocations
FOR EACH ROW
EXECUTE FUNCTION public.paychase_validate_payment_allocation();

-- ------------------------------------------------------------
-- 15. RECONCILE INVOICE PAYMENT STATUS
-- Aggregate allocations and adjustment allocations separately
-- to avoid multiplying amounts through joins.
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_reconcile_invoice_payment_status(
    p_business_id UUID,
    p_invoice_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_invoice_total BIGINT;
    v_gross_allocated BIGINT;
    v_adjusted_allocated BIGINT;
    v_net_paid BIGINT;
    v_new_status TEXT;
BEGIN
    SELECT total_cents
    INTO v_invoice_total
    FROM public.invoices
    WHERE business_id = p_business_id
      AND id = p_invoice_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN;
    END IF;

    SELECT COALESCE(SUM(pa.amount_cents), 0)
    INTO v_gross_allocated
    FROM public.payment_allocations pa
    JOIN public.payments p
      ON p.business_id = pa.business_id
     AND p.id = pa.payment_id
    WHERE pa.business_id = p_business_id
      AND pa.invoice_id = p_invoice_id
      AND p.status = 'recorded';

    SELECT COALESCE(SUM(pjaa.amount_cents), 0)
    INTO v_adjusted_allocated
    FROM public.payment_adjustment_allocations pjaa
    JOIN public.payment_allocations pa
      ON pa.business_id = pjaa.business_id
     AND pa.id = pjaa.payment_allocation_id
    JOIN public.payments p
      ON p.business_id = pa.business_id
     AND p.id = pa.payment_id
    WHERE pa.business_id = p_business_id
      AND pa.invoice_id = p_invoice_id
      AND p.status = 'recorded';

    v_net_paid := GREATEST(
        v_gross_allocated - v_adjusted_allocated,
        0
    );

    IF v_net_paid >= v_invoice_total THEN
        v_new_status := 'paid';
    ELSIF v_net_paid > 0 THEN
        v_new_status := 'partially_paid';
    ELSE
        v_new_status := 'issued';
    END IF;

    UPDATE public.invoices
    SET status = v_new_status
    WHERE business_id = p_business_id
      AND id = p_invoice_id
      AND status IN ('issued', 'partially_paid', 'paid')
      AND status IS DISTINCT FROM v_new_status;
END;
$function$;

REVOKE ALL ON FUNCTION
    public.paychase_reconcile_invoice_payment_status(UUID, UUID)
FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.paychase_reconcile_after_allocation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    PERFORM public.paychase_reconcile_invoice_payment_status(
        NEW.business_id,
        NEW.invoice_id
    );

    RETURN NEW;
END;
$function$;

CREATE TRIGGER payment_allocations_reconcile_after_insert
AFTER INSERT ON public.payment_allocations
FOR EACH ROW
EXECUTE FUNCTION public.paychase_reconcile_after_allocation();


-- ============================================================
-- PAYCHASE MIGRATION 005
-- Part 3: Refunds, reversals and immutable adjustment records
-- ============================================================

-- ------------------------------------------------------------
-- 16. VALIDATE ADJUSTMENT ALLOCATIONS
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_validate_adjustment_allocation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_adjustment public.payment_adjustments%ROWTYPE;
    v_original_allocation public.payment_allocations%ROWTYPE;
    v_existing_for_allocation BIGINT;
    v_existing_for_adjustment BIGINT;
BEGIN
    SELECT *
    INTO v_adjustment
    FROM public.payment_adjustments
    WHERE business_id = NEW.business_id
      AND id = NEW.adjustment_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Payment adjustment not found.';
    END IF;

    SELECT *
    INTO v_original_allocation
    FROM public.payment_allocations
    WHERE business_id = NEW.business_id
      AND id = NEW.payment_allocation_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Original payment allocation not found.';
    END IF;

    IF v_original_allocation.payment_id <> v_adjustment.payment_id THEN
        RAISE EXCEPTION 'The adjustment and allocation must belong to the same payment.';
    END IF;

    SELECT COALESCE(SUM(pjaa.amount_cents), 0)
    INTO v_existing_for_allocation
    FROM public.payment_adjustment_allocations pjaa
    WHERE pjaa.business_id = NEW.business_id
      AND pjaa.payment_allocation_id = NEW.payment_allocation_id;

    IF NEW.amount_cents >
       v_original_allocation.amount_cents - v_existing_for_allocation THEN
        RAISE EXCEPTION 'The adjustment exceeds the remaining amount of this invoice allocation.';
    END IF;

    SELECT COALESCE(SUM(pjaa.amount_cents), 0)
    INTO v_existing_for_adjustment
    FROM public.payment_adjustment_allocations pjaa
    WHERE pjaa.business_id = NEW.business_id
      AND pjaa.adjustment_id = NEW.adjustment_id;

    IF NEW.amount_cents >
       v_adjustment.amount_cents - v_existing_for_adjustment THEN
        RAISE EXCEPTION 'Adjustment allocations cannot exceed the adjustment amount.';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER payment_adjustment_allocations_validate_before_insert
BEFORE INSERT ON public.payment_adjustment_allocations
FOR EACH ROW
EXECUTE FUNCTION public.paychase_validate_adjustment_allocation();

-- ------------------------------------------------------------
-- 17. MAKE ADJUSTMENT RECORDS IMMUTABLE
-- Corrections must be recorded as new financial entries.
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_prevent_payment_adjustment_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $function$
BEGIN
    RAISE EXCEPTION 'Payment adjustment records cannot be changed or deleted. Record a separate correcting adjustment with a reason.';
END;
$function$;

CREATE TRIGGER payment_adjustments_immutable
BEFORE UPDATE OR DELETE ON public.payment_adjustments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_prevent_payment_adjustment_changes();

CREATE TRIGGER payment_adjustment_allocations_immutable
BEFORE UPDATE OR DELETE ON public.payment_adjustment_allocations
FOR EACH ROW
EXECUTE FUNCTION public.paychase_prevent_payment_adjustment_changes();

-- ------------------------------------------------------------
-- 18. RECORD A REFUND OR REVERSAL
--
-- p_allocations must be a JSON array:
-- [
--   {
--     "payment_allocation_id": "UUID",
--     "amount_cents": 10000
--   }
-- ]
--
-- The amount not assigned to invoice allocations is treated
-- as a refund from unallocated customer credit.
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_record_payment_adjustment(
    p_business_id UUID,
    p_payment_id UUID,
    p_adjustment_type TEXT,
    p_amount_cents BIGINT,
    p_reason TEXT,
    p_reference TEXT DEFAULT NULL,
    p_processed_at TIMESTAMPTZ DEFAULT NOW(),
    p_allocations JSONB DEFAULT '[]'::JSONB
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_payment public.payments%ROWTYPE;
    v_adjustment_id UUID;
    v_item JSONB;
    v_allocation_id UUID;
    v_allocation_amount BIGINT;
    v_allocations_total BIGINT := 0;
    v_existing_adjustments BIGINT;
    v_existing_adjustment_allocations BIGINT;
    v_gross_allocations BIGINT;
    v_unallocated_credit BIGINT;
BEGIN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
            p_business_id,
            ARRAY['owner', 'admin']::TEXT[]
       ) THEN
        RAISE EXCEPTION 'Only a business owner or admin can record a refund or reversal.';
    END IF;

    IF p_adjustment_type NOT IN ('refund', 'reversal') THEN
        RAISE EXCEPTION 'Adjustment type must be refund or reversal.';
    END IF;

    IF p_amount_cents IS NULL OR p_amount_cents <= 0 THEN
        RAISE EXCEPTION 'Adjustment amount must be greater than zero.';
    END IF;

    IF p_reason IS NULL OR length(trim(p_reason)) = 0 THEN
        RAISE EXCEPTION 'A reason is required for every refund or reversal.';
    END IF;

    IF p_allocations IS NULL
       OR jsonb_typeof(p_allocations) <> 'array' THEN
        RAISE EXCEPTION 'Adjustment allocations must be supplied as a JSON array.';
    END IF;

    SELECT *
    INTO v_payment
    FROM public.payments
    WHERE business_id = p_business_id
      AND id = p_payment_id
    FOR UPDATE;

    IF NOT FOUND OR v_payment.status <> 'recorded' THEN
        RAISE EXCEPTION 'Only recorded payments can be adjusted.';
    END IF;

    SELECT COALESCE(SUM(pa.amount_cents), 0)
    INTO v_gross_allocations
    FROM public.payment_allocations pa
    WHERE pa.business_id = p_business_id
      AND pa.payment_id = p_payment_id;

    SELECT COALESCE(SUM(pja.amount_cents), 0)
    INTO v_existing_adjustments
    FROM public.payment_adjustments pja
    WHERE pja.business_id = p_business_id
      AND pja.payment_id = p_payment_id;

    SELECT COALESCE(SUM(pjaa.amount_cents), 0)
    INTO v_existing_adjustment_allocations
    FROM public.payment_adjustment_allocations pjaa
    JOIN public.payment_adjustments pja
      ON pja.business_id = pjaa.business_id
     AND pja.id = pjaa.adjustment_id
    WHERE pja.business_id = p_business_id
      AND pja.payment_id = p_payment_id;

    v_unallocated_credit :=
        v_payment.amount_cents
        - v_gross_allocations
        - (v_existing_adjustments - v_existing_adjustment_allocations);

    IF v_unallocated_credit < 0 THEN
        RAISE EXCEPTION 'The payment has an invalid unallocated balance. Contact support.';
    END IF;

    -- Validate and total the invoice-linked portions.
    FOR v_item IN
        SELECT value
        FROM jsonb_array_elements(p_allocations)
    LOOP
        v_allocation_id :=
            (v_item ->> 'payment_allocation_id')::UUID;

        v_allocation_amount :=
            (v_item ->> 'amount_cents')::BIGINT;

        IF v_allocation_id IS NULL
           OR v_allocation_amount IS NULL
           OR v_allocation_amount <= 0 THEN
            RAISE EXCEPTION 'Each adjustment allocation requires a valid allocation ID and positive amount.';
        END IF;

        v_allocations_total :=
            v_allocations_total + v_allocation_amount;
    END LOOP;

    IF v_allocations_total > p_amount_cents THEN
        RAISE EXCEPTION 'Invoice-linked adjustment allocations cannot exceed the adjustment amount.';
    END IF;

    IF p_amount_cents - v_allocations_total > v_unallocated_credit THEN
        RAISE EXCEPTION 'The refund exceeds the available unallocated customer credit and invoice-linked amounts.';
    END IF;

    IF v_existing_adjustments + p_amount_cents > v_payment.amount_cents THEN
        RAISE EXCEPTION 'Total refunds and reversals cannot exceed the original payment.';
    END IF;

    INSERT INTO public.payment_adjustments (
        business_id,
        payment_id,
        adjustment_type,
        amount_cents,
        reason,
        reference,
        processed_at,
        created_by
    )
    VALUES (
        p_business_id,
        p_payment_id,
        p_adjustment_type,
        p_amount_cents,
        trim(p_reason),
        p_reference,
        COALESCE(p_processed_at, NOW()),
        auth.uid()
    )
    RETURNING id INTO v_adjustment_id;

    -- The validation trigger checks each allocation against
    -- the original allocation and the adjustment total.
    FOR v_item IN
        SELECT value
        FROM jsonb_array_elements(p_allocations)
    LOOP
        INSERT INTO public.payment_adjustment_allocations (
            business_id,
            adjustment_id,
            payment_allocation_id,
            amount_cents
        )
        VALUES (
            p_business_id,
            v_adjustment_id,
            (v_item ->> 'payment_allocation_id')::UUID,
            (v_item ->> 'amount_cents')::BIGINT
        );
    END LOOP;

    RETURN v_adjustment_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.paychase_record_payment_adjustment(
    UUID, UUID, TEXT, BIGINT, TEXT, TEXT, TIMESTAMPTZ, JSONB
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.paychase_record_payment_adjustment(
    UUID, UUID, TEXT, BIGINT, TEXT, TEXT, TIMESTAMPTZ, JSONB
) TO authenticated;

-- ------------------------------------------------------------
-- 19. LOG ADJUSTMENTS IN THE PAYMENT EVENT HISTORY
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_log_payment_adjustment_event()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    INSERT INTO public.payment_events (
        business_id,
        payment_id,
        event_type,
        actor_user_id,
        description,
        metadata
    )
    VALUES (
        NEW.business_id,
        NEW.payment_id,
        'payment_adjustment_recorded',
        NEW.created_by,
        'Payment ' || NEW.adjustment_type || ' recorded',
        jsonb_build_object(
            'adjustment_id', NEW.id,
            'adjustment_type', NEW.adjustment_type,
            'amount_cents', NEW.amount_cents,
            'reason', NEW.reason,
            'reference', NEW.reference
        )
    );

    RETURN NEW;
END;
$function$;

CREATE TRIGGER payment_adjustments_log_after_insert
AFTER INSERT ON public.payment_adjustments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_payment_adjustment_event();

CREATE OR REPLACE FUNCTION public.paychase_log_adjustment_allocation_event()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_payment_id UUID;
BEGIN
    SELECT pja.payment_id
    INTO v_payment_id
    FROM public.payment_adjustments pja
    WHERE pja.business_id = NEW.business_id
      AND pja.id = NEW.adjustment_id;

    INSERT INTO public.payment_events (
        business_id,
        payment_id,
        event_type,
        actor_user_id,
        description,
        metadata
    )
    VALUES (
        NEW.business_id,
        v_payment_id,
        'payment_adjustment_allocated',
        auth.uid(),
        'Payment adjustment allocated to an invoice payment allocation',
        jsonb_build_object(
            'adjustment_id', NEW.adjustment_id,
            'payment_allocation_id', NEW.payment_allocation_id,
            'amount_cents', NEW.amount_cents
        )
    );

    RETURN NEW;
END;
$function$;

CREATE TRIGGER payment_adjustment_allocations_log_after_insert
AFTER INSERT ON public.payment_adjustment_allocations
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_adjustment_allocation_event();


-- ============================================================
-- PAYCHASE MIGRATION 005
-- Part 4: Invoice payment reconciliation and status timestamps
-- ============================================================

-- ------------------------------------------------------------
-- 20. UPDATE INVOICE IDENTITY AND STATUS PROTECTION
--
-- Preserves Migration 004 protections while allowing payment
-- reconciliation to reopen invoices after refunds or reversals.
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_protect_invoice_identity()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    -- Invoice identity must never change.
    IF ROW(
        NEW.business_id,
        NEW.job_id,
        NEW.quote_id,
        NEW.source_quote_root_id,
        NEW.customer_id,
        NEW.created_by,
        NEW.invoice_number
    ) IS DISTINCT FROM ROW(
        OLD.business_id,
        OLD.job_id,
        OLD.quote_id,
        OLD.source_quote_root_id,
        OLD.customer_id,
        OLD.created_by,
        OLD.invoice_number
    ) THEN
        RAISE EXCEPTION
            'Invoice identity fields cannot be changed.';
    END IF;

    -- Financial details and snapshots are protected once
    -- the invoice leaves draft status.
    IF OLD.status <> 'draft' THEN
        IF ROW(
            NEW.issue_date,
            NEW.due_date,
            NEW.currency_code,
            NEW.seller_name_snapshot,
            NEW.seller_legal_name_snapshot,
            NEW.seller_registration_number_snapshot,
            NEW.seller_email_snapshot,
            NEW.seller_phone_snapshot,
            NEW.customer_name_snapshot,
            NEW.customer_company_snapshot,
            NEW.customer_email_snapshot,
            NEW.customer_phone_snapshot,
            NEW.customer_address_snapshot,
            NEW.subtotal_cents,
            NEW.discount_cents,
            NEW.vat_total_cents,
            NEW.total_cents,
            NEW.prices_include_vat,
            NEW.payment_terms_days,
            NEW.notes,
            NEW.terms_and_conditions
        ) IS DISTINCT FROM ROW(
            OLD.issue_date,
            OLD.due_date,
            OLD.currency_code,
            OLD.seller_name_snapshot,
            OLD.seller_legal_name_snapshot,
            OLD.seller_registration_number_snapshot,
            OLD.seller_email_snapshot,
            OLD.seller_phone_snapshot,
            OLD.customer_name_snapshot,
            OLD.customer_company_snapshot,
            OLD.customer_email_snapshot,
            OLD.customer_phone_snapshot,
            OLD.customer_address_snapshot,
            OLD.subtotal_cents,
            OLD.discount_cents,
            OLD.vat_total_cents,
            OLD.total_cents,
            OLD.prices_include_vat,
            OLD.payment_terms_days,
            OLD.notes,
            OLD.terms_and_conditions
        ) THEN
            RAISE EXCEPTION
                'An issued invoice cannot have its financial details or snapshots changed.';
        END IF;
    END IF;

    -- Allowed status transitions.
    IF NEW.status IS DISTINCT FROM OLD.status THEN
        IF OLD.status = 'draft'
           AND NEW.status NOT IN ('issued', 'cancelled') THEN
            RAISE EXCEPTION
                'A draft invoice can only be issued or cancelled.';

        ELSIF OLD.status = 'issued'
           AND NEW.status NOT IN (
               'partially_paid',
               'paid',
               'cancelled'
           ) THEN
            RAISE EXCEPTION
                'Invalid status transition for an issued invoice.';

        ELSIF OLD.status = 'partially_paid'
           AND NEW.status NOT IN ('issued', 'paid', 'cancelled') THEN
            RAISE EXCEPTION
                'Invalid status transition for a partially paid invoice.';

        ELSIF OLD.status = 'paid'
           AND NEW.status NOT IN ('partially_paid', 'issued') THEN
            RAISE EXCEPTION
                'A paid invoice can only be reopened through payment reconciliation.';

        ELSIF OLD.status = 'cancelled' THEN
            RAISE EXCEPTION
                'Cancelled invoices cannot change status.';
        END IF;
    END IF;

    -- Issuing an invoice.
    IF OLD.status = 'draft' AND NEW.status = 'issued' THEN
        IF NEW.issue_date IS NULL OR NEW.due_date IS NULL THEN
            RAISE EXCEPTION
                'Issue date and due date are required when issuing an invoice.';
        END IF;

        IF NEW.due_date < NEW.issue_date THEN
            RAISE EXCEPTION
                'Invoice due date cannot be earlier than its issue date.';
        END IF;

        NEW.issued_at := COALESCE(NEW.issued_at, NOW());
        NEW.partially_paid_at := NULL;
        NEW.paid_at := NULL;
        NEW.cancelled_at := NULL;
    END IF;

    -- Reopening a partially paid or paid invoice as outstanding.
    IF NEW.status = 'issued'
       AND OLD.status IN ('partially_paid', 'paid') THEN
        NEW.partially_paid_at := NULL;
        NEW.paid_at := NULL;
    END IF;

    -- First or subsequent partial payment.
    IF NEW.status = 'partially_paid' THEN
        NEW.partially_paid_at :=
            COALESCE(OLD.partially_paid_at, NOW());

        NEW.paid_at := NULL;
    END IF;

    -- Fully paid invoice.
    IF NEW.status = 'paid' THEN
        NEW.paid_at := COALESCE(OLD.paid_at, NOW());
    END IF;

    -- Cancelled invoice.
    IF NEW.status = 'cancelled' THEN
        NEW.cancelled_at := COALESCE(OLD.cancelled_at, NOW());
    END IF;

    RETURN NEW;
END;
$function$;

-- ------------------------------------------------------------
-- 21. RECONCILE AN INVOICE AFTER AN ADJUSTMENT ALLOCATION
--
-- An adjustment allocation reduces the amount that counts as
-- paid against the original invoice.
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_reconcile_after_adjustment_allocation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_invoice_id UUID;
BEGIN
    SELECT pa.invoice_id
    INTO v_invoice_id
    FROM public.payment_allocations pa
    WHERE pa.business_id = NEW.business_id
      AND pa.id = NEW.payment_allocation_id;

    IF v_invoice_id IS NULL THEN
        RAISE EXCEPTION
            'The original invoice allocation could not be found.';
    END IF;

    PERFORM public.paychase_reconcile_invoice_payment_status(
        NEW.business_id,
        v_invoice_id
    );

    RETURN NEW;
END;
$function$;

CREATE TRIGGER payment_adjustment_allocations_reconcile_after_insert
AFTER INSERT ON public.payment_adjustment_allocations
FOR EACH ROW
EXECUTE FUNCTION public.paychase_reconcile_after_adjustment_allocation();


-- ============================================================
-- PAYCHASE MIGRATION 005
-- Part 5: RLS, permissions, customer credit and file storage
-- ============================================================

-- ------------------------------------------------------------
-- 22. ENABLE ROW LEVEL SECURITY
-- ------------------------------------------------------------

ALTER TABLE public.business_payment_methods ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_allocations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_adjustments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_adjustment_allocations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_attachments ENABLE ROW LEVEL SECURITY;

-- ------------------------------------------------------------
-- 23. BUSINESS PAYMENT METHOD POLICIES
-- ------------------------------------------------------------

CREATE POLICY business_payment_methods_select
ON public.business_payment_methods
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY business_payment_methods_insert
ON public.business_payment_methods
FOR INSERT
TO authenticated
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::TEXT[]
    )
);

CREATE POLICY business_payment_methods_update
ON public.business_payment_methods
FOR UPDATE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::TEXT[]
    )
)
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::TEXT[]
    )
);

CREATE POLICY business_payment_methods_delete
ON public.business_payment_methods
FOR DELETE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::TEXT[]
    )
);

-- ------------------------------------------------------------
-- 24. PAYMENT POLICIES
-- ------------------------------------------------------------

CREATE POLICY payments_select
ON public.payments
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY payments_insert
ON public.payments
FOR INSERT
TO authenticated
WITH CHECK (
    created_by = auth.uid()
    AND status = 'recorded'
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
);

CREATE POLICY payments_void_update
ON public.payments
FOR UPDATE
TO authenticated
USING (
    status = 'recorded'
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::TEXT[]
    )
)
WITH CHECK (
    status = 'voided'
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::TEXT[]
    )
);

-- ------------------------------------------------------------
-- 25. PAYMENT ALLOCATION POLICIES
-- ------------------------------------------------------------

CREATE POLICY payment_allocations_select
ON public.payment_allocations
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY payment_allocations_insert
ON public.payment_allocations
FOR INSERT
TO authenticated
WITH CHECK (
    created_by = auth.uid()
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
);

-- No update or delete policies.
-- Allocation records remain part of the financial audit trail.

-- ------------------------------------------------------------
-- 26. PAYMENT ADJUSTMENT POLICIES
-- ------------------------------------------------------------

CREATE POLICY payment_adjustments_select
ON public.payment_adjustments
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY payment_adjustment_allocations_select
ON public.payment_adjustment_allocations
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

-- No direct INSERT, UPDATE or DELETE policies.
-- The authorised SECURITY DEFINER function records adjustments.

-- ------------------------------------------------------------
-- 27. PAYMENT EVENT POLICIES
-- ------------------------------------------------------------

CREATE POLICY payment_events_select
ON public.payment_events
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

-- Event records are created by database triggers only.

-- ------------------------------------------------------------
-- 28. PAYMENT ATTACHMENT POLICIES
-- ------------------------------------------------------------

CREATE POLICY payment_attachments_select
ON public.payment_attachments
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY payment_attachments_insert
ON public.payment_attachments
FOR INSERT
TO authenticated
WITH CHECK (
    uploaded_by = auth.uid()
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
    AND EXISTS (
        SELECT 1
        FROM public.payments p
        WHERE p.business_id = payment_attachments.business_id
          AND p.id = payment_attachments.payment_id
          AND p.status = 'recorded'
    )
);

-- No update policy. File metadata cannot be edited in place.

CREATE POLICY payment_attachments_delete
ON public.payment_attachments
FOR DELETE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
);

-- ------------------------------------------------------------
-- 29. TABLE PERMISSIONS
-- Explicitly grant only the operations required by the app.
-- ------------------------------------------------------------

REVOKE ALL ON TABLE
    public.business_payment_methods,
    public.payments,
    public.payment_allocations,
    public.payment_adjustments,
    public.payment_adjustment_allocations,
    public.payment_events,
    public.payment_attachments
FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE
    public.business_payment_methods,
    public.payments,
    public.payment_allocations,
    public.payment_adjustments,
    public.payment_adjustment_allocations,
    public.payment_events,
    public.payment_attachments
TO authenticated;

GRANT INSERT, UPDATE, DELETE
ON TABLE public.business_payment_methods
TO authenticated;

GRANT INSERT, UPDATE
ON TABLE public.payments
TO authenticated;

GRANT INSERT
ON TABLE public.payment_allocations
TO authenticated;

GRANT INSERT, DELETE
ON TABLE public.payment_attachments
TO authenticated;

-- Adjustment tables and event tables have no direct write grants.

-- ------------------------------------------------------------
-- 30. CUSTOMER PAYMENT CREDIT VIEW
--
-- Credit is the part of recorded payments that:
-- - has not been allocated to an invoice; and
-- - has not already been refunded from unallocated funds.
--
-- Refunds against invoice allocations reduce invoice payments,
-- not customer credit.
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW public.customer_payment_credit_balances
WITH (security_invoker = true)
AS
WITH payment_totals AS (
    SELECT
        p.business_id,
        p.customer_id,
        p.currency_code,
        SUM(p.amount_cents)::BIGINT AS total_payments_cents
    FROM public.payments p
    WHERE p.status = 'recorded'
    GROUP BY
        p.business_id,
        p.customer_id,
        p.currency_code
),
allocation_totals AS (
    SELECT
        p.business_id,
        p.customer_id,
        p.currency_code,
        SUM(pa.amount_cents)::BIGINT AS total_allocated_cents
    FROM public.payment_allocations pa
    JOIN public.payments p
      ON p.business_id = pa.business_id
     AND p.id = pa.payment_id
    WHERE p.status = 'recorded'
    GROUP BY
        p.business_id,
        p.customer_id,
        p.currency_code
),
adjustment_totals AS (
    SELECT
        p.business_id,
        p.customer_id,
        p.currency_code,
        SUM(pja.amount_cents)::BIGINT AS total_adjustments_cents
    FROM public.payment_adjustments pja
    JOIN public.payments p
      ON p.business_id = pja.business_id
     AND p.id = pja.payment_id
    WHERE p.status = 'recorded'
    GROUP BY
        p.business_id,
        p.customer_id,
        p.currency_code
),
adjustment_allocation_totals AS (
    SELECT
        p.business_id,
        p.customer_id,
        p.currency_code,
        SUM(pjaa.amount_cents)::BIGINT AS total_adjustment_allocations_cents
    FROM public.payment_adjustment_allocations pjaa
    JOIN public.payment_adjustments pja
      ON pja.business_id = pjaa.business_id
     AND pja.id = pjaa.adjustment_id
    JOIN public.payments p
      ON p.business_id = pja.business_id
     AND p.id = pja.payment_id
    WHERE p.status = 'recorded'
    GROUP BY
        p.business_id,
        p.customer_id,
        p.currency_code
)
SELECT
    pt.business_id,
    pt.customer_id,
    pt.currency_code,
    pt.total_payments_cents,
    COALESCE(at.total_allocated_cents, 0)
        AS total_allocated_cents,
    COALESCE(adt.total_adjustments_cents, 0)
        AS total_adjustments_cents,
    COALESCE(aat.total_adjustment_allocations_cents, 0)
        AS total_adjustment_allocations_cents,
    (
        pt.total_payments_cents
        - COALESCE(at.total_allocated_cents, 0)
        - (
            COALESCE(adt.total_adjustments_cents, 0)
            - COALESCE(aat.total_adjustment_allocations_cents, 0)
        )
    )::BIGINT AS available_credit_cents
FROM payment_totals pt
LEFT JOIN allocation_totals at
  ON at.business_id = pt.business_id
 AND at.customer_id = pt.customer_id
 AND at.currency_code = pt.currency_code
LEFT JOIN adjustment_totals adt
  ON adt.business_id = pt.business_id
 AND adt.customer_id = pt.customer_id
 AND adt.currency_code = pt.currency_code
LEFT JOIN adjustment_allocation_totals aat
  ON aat.business_id = pt.business_id
 AND aat.customer_id = pt.customer_id
 AND aat.currency_code = pt.currency_code
WHERE (
    pt.total_payments_cents
    - COALESCE(at.total_allocated_cents, 0)
    - (
        COALESCE(adt.total_adjustments_cents, 0)
        - COALESCE(aat.total_adjustment_allocations_cents, 0)
    )
) > 0;

GRANT SELECT ON public.customer_payment_credit_balances
TO authenticated;

-- ------------------------------------------------------------
-- 31. PRIVATE PAYMENT RECEIPTS BUCKET
-- ------------------------------------------------------------

INSERT INTO storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
VALUES (
    'paychase-payment-attachments',
    'paychase-payment-attachments',
    FALSE,
    20971520,
    ARRAY[
        'image/jpeg',
        'image/png',
        'image/webp',
        'application/pdf'
    ]
)
ON CONFLICT (id) DO NOTHING;

-- ------------------------------------------------------------
-- 32. STORAGE POLICIES
--
-- Expected file path:
-- business_id/payment_id/filename
-- ------------------------------------------------------------

CREATE POLICY payment_attachments_storage_select
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'paychase-payment-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.payments p
        WHERE p.business_id::TEXT = split_part(name, '/', 1)
          AND p.id::TEXT = split_part(name, '/', 2)
          AND public.is_business_member(p.business_id)
    )
);

CREATE POLICY payment_attachments_storage_insert
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id = 'paychase-payment-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.payments p
        WHERE p.business_id::TEXT = split_part(name, '/', 1)
          AND p.id::TEXT = split_part(name, '/', 2)
          AND p.status = 'recorded'
          AND public.has_business_role(
              p.business_id,
              ARRAY['owner', 'admin', 'staff']::TEXT[]
          )
    )
);

CREATE POLICY payment_attachments_storage_delete
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id = 'paychase-payment-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.payments p
        WHERE p.business_id::TEXT = split_part(name, '/', 1)
          AND p.id::TEXT = split_part(name, '/', 2)
          AND public.has_business_role(
              p.business_id,
              ARRAY['owner', 'admin', 'staff']::TEXT[]
          )
    )
);

COMMIT;
