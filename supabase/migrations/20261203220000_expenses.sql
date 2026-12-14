
BEGIN;

-- =========================================================
-- PAYCHASE MIGRATION 006
-- EXPENSES
-- =========================================================


-- =========================================================
-- PART 1: EXPENSE CATEGORIES AND EXPENSE RECORDS
-- =========================================================

CREATE TABLE public.expense_categories (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL
        REFERENCES public.businesses(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    code TEXT NOT NULL,
    description TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    is_system BOOLEAN NOT NULL DEFAULT FALSE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT expense_categories_name_check
        CHECK (length(trim(name)) > 0),

    CONSTRAINT expense_categories_code_check
        CHECK (length(trim(code)) > 0),

    CONSTRAINT expense_categories_business_code_uidx
        UNIQUE (business_id, code),

    CONSTRAINT expense_categories_business_id_id_uidx
        UNIQUE (business_id, id)
);


CREATE TABLE public.expenses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL
        REFERENCES public.businesses(id) ON DELETE CASCADE,
    job_id UUID,
    category_id UUID NOT NULL,
    created_by UUID NOT NULL REFERENCES auth.users(id),

    expense_number TEXT NOT NULL,
    description TEXT NOT NULL,

    expense_date DATE NOT NULL DEFAULT CURRENT_DATE,

    supplier_name TEXT,
    supplier_email TEXT,
    supplier_phone TEXT,
    supplier_reference TEXT,

    currency_code CHAR(3) NOT NULL DEFAULT 'ZAR',

    subtotal_cents BIGINT NOT NULL DEFAULT 0,
    discount_cents BIGINT NOT NULL DEFAULT 0,
    vat_rate_name_snapshot TEXT,
    vat_rate_percent_snapshot NUMERIC(5,2) NOT NULL DEFAULT 0,
    vat_amount_cents BIGINT NOT NULL DEFAULT 0,
    total_cents BIGINT NOT NULL DEFAULT 0,

    prices_include_vat BOOLEAN NOT NULL DEFAULT FALSE,

    notes TEXT,

    incurred_status TEXT NOT NULL DEFAULT 'incurred',

    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    archived_at TIMESTAMPTZ,

    CONSTRAINT expenses_business_id_id_uidx
        UNIQUE (business_id, id),

    CONSTRAINT expenses_business_number_uidx
        UNIQUE (business_id, expense_number),

    CONSTRAINT expenses_job_business_fk
        FOREIGN KEY (business_id, job_id)
        REFERENCES public.jobs(business_id, id)
        ON DELETE RESTRICT,

    CONSTRAINT expenses_category_business_fk
        FOREIGN KEY (business_id, category_id)
        REFERENCES public.expense_categories(business_id, id)
        ON DELETE RESTRICT,

    CONSTRAINT expenses_description_check
        CHECK (length(trim(description)) > 0),

    CONSTRAINT expenses_supplier_name_check
        CHECK (
            supplier_name IS NULL
            OR length(trim(supplier_name)) > 0
        ),

    CONSTRAINT expenses_currency_check
        CHECK (currency_code ~ '^[A-Z]{3}$'),

    CONSTRAINT expenses_amounts_check
        CHECK (
            subtotal_cents > 0
            AND discount_cents >= 0
            AND discount_cents <= subtotal_cents
            AND vat_amount_cents >= 0
            AND total_cents > 0
            AND total_cents =
                subtotal_cents - discount_cents + vat_amount_cents
        ),

    CONSTRAINT expenses_vat_rate_check
        CHECK (
            vat_rate_percent_snapshot >= 0
            AND vat_rate_percent_snapshot <= 100
        ),

    CONSTRAINT expenses_incurred_status_check
        CHECK (incurred_status IN ('incurred', 'cancelled'))
);


CREATE INDEX expenses_business_date_idx
    ON public.expenses (business_id, expense_date DESC);

CREATE INDEX expenses_business_job_idx
    ON public.expenses (business_id, job_id);

CREATE INDEX expenses_business_category_idx
    ON public.expenses (business_id, category_id);

CREATE INDEX expenses_business_created_by_idx
    ON public.expenses (business_id, created_by);

CREATE INDEX expenses_business_status_idx
    ON public.expenses (business_id, incurred_status);

CREATE INDEX expense_categories_business_active_idx
    ON public.expense_categories (business_id, is_active, sort_order);


ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;


-- =========================================================
-- PART 2: EXPENSE PAYMENTS AND PAYMENT ADJUSTMENTS
-- =========================================================

CREATE TABLE public.expense_payments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    expense_id UUID NOT NULL,
    payment_method_id UUID NOT NULL,
    created_by UUID NOT NULL REFERENCES auth.users(id),

    amount_cents BIGINT NOT NULL,
    currency_code CHAR(3) NOT NULL DEFAULT 'ZAR',
    paid_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    payment_method_name_snapshot TEXT NOT NULL,
    reference TEXT,
    notes TEXT,

    status TEXT NOT NULL DEFAULT 'recorded',

    voided_at TIMESTAMPTZ,
    voided_by UUID REFERENCES auth.users(id),
    void_reason TEXT,

    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT expense_payments_business_id_id_uidx
        UNIQUE (business_id, id),

    CONSTRAINT expense_payments_expense_fk
        FOREIGN KEY (business_id, expense_id)
        REFERENCES public.expenses(business_id, id)
        ON DELETE RESTRICT,

    CONSTRAINT expense_payments_method_fk
        FOREIGN KEY (business_id, payment_method_id)
        REFERENCES public.business_payment_methods(business_id, id)
        ON DELETE RESTRICT,

    CONSTRAINT expense_payments_amount_check
        CHECK (amount_cents > 0),

    CONSTRAINT expense_payments_currency_check
        CHECK (currency_code ~ '^[A-Z]{3}$'),

    CONSTRAINT expense_payments_method_name_check
        CHECK (length(trim(payment_method_name_snapshot)) > 0),

    CONSTRAINT expense_payments_status_check
        CHECK (status IN ('recorded', 'voided')),

    CONSTRAINT expense_payments_void_details_check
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
                AND void_reason IS NOT NULL
                AND length(trim(void_reason)) > 0
            )
        )
);


CREATE TABLE public.expense_payment_adjustments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    expense_payment_id UUID NOT NULL,
    created_by UUID NOT NULL REFERENCES auth.users(id),

    adjustment_type TEXT NOT NULL,
    amount_cents BIGINT NOT NULL,
    reason TEXT NOT NULL,
    adjusted_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT expense_payment_adjustments_payment_fk
        FOREIGN KEY (business_id, expense_payment_id)
        REFERENCES public.expense_payments(business_id, id)
        ON DELETE RESTRICT,

    CONSTRAINT expense_payment_adjustments_type_check
        CHECK (adjustment_type IN ('refund', 'reversal')),

    CONSTRAINT expense_payment_adjustments_amount_check
        CHECK (amount_cents > 0),

    CONSTRAINT expense_payment_adjustments_reason_check
        CHECK (length(trim(reason)) > 0)
);


CREATE INDEX expense_payments_expense_idx
    ON public.expense_payments
    (business_id, expense_id, paid_at DESC);

CREATE INDEX expense_payments_method_idx
    ON public.expense_payments (business_id, payment_method_id);

CREATE INDEX expense_payments_status_idx
    ON public.expense_payments (business_id, status);

CREATE INDEX expense_payment_adjustments_payment_idx
    ON public.expense_payment_adjustments
    (business_id, expense_payment_id, adjusted_at DESC);


ALTER TABLE public.expense_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_payment_adjustments ENABLE ROW LEVEL SECURITY;


-- =========================================================
-- PART 3: EXPENSE ATTACHMENTS AND AUDIT EVENTS
-- =========================================================

CREATE TABLE public.expense_attachments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    expense_id UUID NOT NULL,
    uploaded_by UUID NOT NULL REFERENCES auth.users(id),

    file_name TEXT NOT NULL,
    file_path TEXT NOT NULL,
    mime_type TEXT NOT NULL,
    file_size_bytes BIGINT NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT expense_attachments_expense_fk
        FOREIGN KEY (business_id, expense_id)
        REFERENCES public.expenses(business_id, id)
        ON DELETE RESTRICT,

    CONSTRAINT expense_attachments_file_name_check
        CHECK (length(trim(file_name)) > 0),

    CONSTRAINT expense_attachments_file_path_check
        CHECK (length(trim(file_path)) > 0),

    CONSTRAINT expense_attachments_mime_check
        CHECK (
            mime_type IN (
                'image/jpeg',
                'image/png',
                'image/webp',
                'application/pdf'
            )
        ),

    CONSTRAINT expense_attachments_size_check
        CHECK (
            file_size_bytes > 0
            AND file_size_bytes <= 20971520
        )
);


CREATE UNIQUE INDEX expense_attachments_file_path_uidx
    ON public.expense_attachments (business_id, file_path);


CREATE OR REPLACE FUNCTION public.paychase_validate_expense_attachment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_expected_prefix TEXT;
BEGIN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
           NEW.business_id,
           ARRAY['owner', 'admin', 'staff']::text[]
       ) THEN
        RAISE EXCEPTION
            'You do not have permission to upload this expense attachment.';
    END IF;

    IF NEW.uploaded_by IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION
            'The uploader must be the authenticated user.';
    END IF;

    v_expected_prefix :=
        NEW.business_id::text || '/' || NEW.expense_id::text || '/';

    IF left(NEW.file_path, length(v_expected_prefix))
       IS DISTINCT FROM v_expected_prefix THEN
        RAISE EXCEPTION
            'The attachment path must match its business and expense.';
    END IF;

    RETURN NEW;
END;
$function$;


CREATE TRIGGER expense_attachments_validate_before_insert
BEFORE INSERT ON public.expense_attachments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_validate_expense_attachment();


CREATE TABLE public.expense_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    expense_id UUID NOT NULL,

    event_type TEXT NOT NULL,
    actor_user_id UUID REFERENCES auth.users(id),
    actor_type TEXT NOT NULL DEFAULT 'user',

    description TEXT,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,

    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT expense_events_expense_fk
        FOREIGN KEY (business_id, expense_id)
        REFERENCES public.expenses(business_id, id)
        ON DELETE RESTRICT,

    CONSTRAINT expense_events_actor_type_check
        CHECK (actor_type IN ('user', 'system')),

    CONSTRAINT expense_events_type_check
        CHECK (
            event_type IN (
                'expense_created',
                'expense_updated',
                'expense_cancelled',
                'expense_payment_recorded',
                'expense_payment_voided',
                'expense_payment_adjustment_recorded',
                'expense_attachment_uploaded',
                'expense_attachment_deleted'
            )
        )
);


CREATE INDEX expense_attachments_expense_idx
    ON public.expense_attachments
    (business_id, expense_id, created_at DESC);

CREATE INDEX expense_events_expense_idx
    ON public.expense_events
    (business_id, expense_id, created_at DESC);

CREATE INDEX expense_events_type_idx
    ON public.expense_events
    (business_id, event_type, created_at DESC);


ALTER TABLE public.expense_attachments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_events ENABLE ROW LEVEL SECURITY;


-- =========================================================
-- PART 4: EXPENSE CATEGORY PROTECTION
-- =========================================================

CREATE OR REPLACE FUNCTION public.paychase_protect_expense_category()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.is_system THEN
            RAISE EXCEPTION
                'Default system expense categories cannot be deleted.';
        END IF;

        RETURN OLD;
    END IF;

    -- A category cannot be moved to another business.
    IF NEW.business_id IS DISTINCT FROM OLD.business_id THEN
        RAISE EXCEPTION
            'An expense category cannot be moved to another business.';
    END IF;

    -- A category code is permanent.
    IF NEW.code IS DISTINCT FROM OLD.code THEN
        RAISE EXCEPTION
            'An expense category code cannot be changed.';
    END IF;

    -- The system flag cannot be changed.
    IF NEW.is_system IS DISTINCT FROM OLD.is_system THEN
        RAISE EXCEPTION
            'The system category setting cannot be changed.';
    END IF;

    -- Default category names are protected.
    IF OLD.is_system
       AND NEW.name IS DISTINCT FROM OLD.name THEN
        RAISE EXCEPTION
            'Default system expense category names cannot be changed.';
    END IF;

    RETURN NEW;
END;
$function$;


CREATE TRIGGER expense_categories_protect_before_write
BEFORE UPDATE OR DELETE
ON public.expense_categories
FOR EACH ROW
EXECUTE FUNCTION public.paychase_protect_expense_category();


-- =========================================================
-- PART 5: ROW LEVEL SECURITY POLICIES
-- =========================================================

-- EXPENSE CATEGORIES

CREATE POLICY expense_categories_select
ON public.expense_categories
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY expense_categories_insert
ON public.expense_categories
FOR INSERT
TO authenticated
WITH CHECK (
    is_system = FALSE
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::text[]
    )
);

CREATE POLICY expense_categories_update
ON public.expense_categories
FOR UPDATE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::text[]
    )
)
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::text[]
    )
);

CREATE POLICY expense_categories_delete
ON public.expense_categories
FOR DELETE
TO authenticated
USING (
    is_system = FALSE
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::text[]
    )
);


-- EXPENSES

CREATE POLICY expenses_select
ON public.expenses
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY expenses_insert
ON public.expenses
FOR INSERT
TO authenticated
WITH CHECK (
    created_by = (SELECT auth.uid())
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::text[]
    )
);

CREATE POLICY expenses_update
ON public.expenses
FOR UPDATE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::text[]
    )
)
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::text[]
    )
);


-- EXPENSE PAYMENTS

CREATE POLICY expense_payments_select
ON public.expense_payments
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY expense_payments_insert
ON public.expense_payments
FOR INSERT
TO authenticated
WITH CHECK (
    created_by = (SELECT auth.uid())
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::text[]
    )
    AND status = 'recorded'
);

CREATE POLICY expense_payments_update
ON public.expense_payments
FOR UPDATE
TO authenticated
USING (
    status = 'recorded'
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::text[]
    )
)
WITH CHECK (
    status = 'voided'
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']::text[]
    )
);


-- EXPENSE PAYMENT ADJUSTMENTS

CREATE POLICY expense_payment_adjustments_select
ON public.expense_payment_adjustments
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);


-- EXPENSE ATTACHMENTS

CREATE POLICY expense_attachments_select
ON public.expense_attachments
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY expense_attachments_insert
ON public.expense_attachments
FOR INSERT
TO authenticated
WITH CHECK (
    uploaded_by = (SELECT auth.uid())
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::text[]
    )
);

CREATE POLICY expense_attachments_delete
ON public.expense_attachments
FOR DELETE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::text[]
    )
);


-- EXPENSE EVENTS

CREATE POLICY expense_events_select
ON public.expense_events
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);


-- =========================================================
-- PART 6: DEFAULT CATEGORIES AND EXPENSE NUMBERING
-- =========================================================

CREATE OR REPLACE FUNCTION public.paychase_seed_expense_categories()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    INSERT INTO public.expense_categories (
        business_id,
        name,
        code,
        description,
        is_system,
        sort_order
    )
    VALUES
        (NEW.id, 'Materials', 'materials', 'Materials and supplies', TRUE, 1),
        (NEW.id, 'Labour', 'labour', 'Labour and subcontractor costs', TRUE, 2),
        (NEW.id, 'Fuel', 'fuel', 'Fuel and vehicle running costs', TRUE, 3),
        (NEW.id, 'Transport', 'transport', 'Transport and delivery costs', TRUE, 4),
        (NEW.id, 'Equipment', 'equipment', 'Tools and equipment', TRUE, 5),
        (NEW.id, 'Maintenance', 'maintenance', 'Repairs and maintenance', TRUE, 6),
        (NEW.id, 'Office', 'office', 'Office and administration costs', TRUE, 7),
        (NEW.id, 'Other', 'other', 'Other business expenses', TRUE, 8)
    ON CONFLICT (business_id, code) DO NOTHING;

    RETURN NEW;
END;
$function$;


CREATE TRIGGER businesses_seed_expense_categories
AFTER INSERT ON public.businesses
FOR EACH ROW
EXECUTE FUNCTION public.paychase_seed_expense_categories();


-- Seed categories for businesses that already exist.

INSERT INTO public.expense_categories (
    business_id,
    name,
    code,
    description,
    is_system,
    sort_order
)
SELECT
    b.id,
    category.name,
    category.code,
    category.description,
    TRUE,
    category.sort_order
FROM public.businesses b
CROSS JOIN (
    VALUES
        ('Materials', 'materials', 'Materials and supplies', 1),
        ('Labour', 'labour', 'Labour and subcontractor costs', 2),
        ('Fuel', 'fuel', 'Fuel and vehicle running costs', 3),
        ('Transport', 'transport', 'Transport and delivery costs', 4),
        ('Equipment', 'equipment', 'Tools and equipment', 5),
        ('Maintenance', 'maintenance', 'Repairs and maintenance', 6),
        ('Office', 'office', 'Office and administration costs', 7),
        ('Other', 'other', 'Other business expenses', 8)
) AS category(name, code, description, sort_order)
ON CONFLICT (business_id, code) DO NOTHING;


CREATE OR REPLACE FUNCTION public.paychase_prepare_expense()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_currency_code TEXT;
BEGIN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
           NEW.business_id,
           ARRAY['owner', 'admin', 'staff']::text[]
       ) THEN
        RAISE EXCEPTION
            'You do not have permission to create this expense.';
    END IF;

    SELECT currency_code
    INTO v_currency_code
    FROM public.businesses
    WHERE id = NEW.business_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Business not found.';
    END IF;

    NEW.created_by := auth.uid();
    NEW.expense_number := public.generate_document_number(
        NEW.business_id,
        'expense'
    );
    NEW.currency_code := v_currency_code;
    NEW.incurred_status := 'incurred';

    RETURN NEW;
END;
$function$;


CREATE TRIGGER expenses_prepare_before_insert
BEFORE INSERT ON public.expenses
FOR EACH ROW
EXECUTE FUNCTION public.paychase_prepare_expense();


-- =========================================================
-- PART 7: EXPENSE PAYMENT VALIDATION AND PROTECTION
-- =========================================================

CREATE OR REPLACE FUNCTION public.paychase_validate_expense_payment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_expense RECORD;
    v_method RECORD;
    v_net_paid BIGINT;
BEGIN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
           NEW.business_id,
           ARRAY['owner', 'admin', 'staff']::text[]
       ) THEN
        RAISE EXCEPTION
            'You do not have permission to record this expense payment.';
    END IF;

    SELECT id, total_cents, currency_code, incurred_status
    INTO v_expense
    FROM public.expenses
    WHERE business_id = NEW.business_id
      AND id = NEW.expense_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Expense not found.';
    END IF;

    IF v_expense.incurred_status <> 'incurred' THEN
        RAISE EXCEPTION
            'Payments cannot be recorded against a cancelled expense.';
    END IF;

    SELECT id, name, is_active
    INTO v_method
    FROM public.business_payment_methods
    WHERE business_id = NEW.business_id
      AND id = NEW.payment_method_id;

    IF NOT FOUND OR NOT v_method.is_active THEN
        RAISE EXCEPTION
            'The selected payment method is unavailable.';
    END IF;

    IF NEW.amount_cents IS NULL OR NEW.amount_cents <= 0 THEN
        RAISE EXCEPTION 'Payment amount must be greater than zero.';
    END IF;

    NEW.created_by := auth.uid();
    NEW.payment_method_name_snapshot := v_method.name;
    NEW.currency_code := v_expense.currency_code;
    NEW.status := 'recorded';
    NEW.voided_at := NULL;
    NEW.voided_by := NULL;
    NEW.void_reason := NULL;

    SELECT
        COALESCE(
            SUM(p.amount_cents) FILTER (
                WHERE p.status = 'recorded'
            ),
            0
        )
        -
        COALESCE(
            (
                SELECT SUM(a.amount_cents)
                FROM public.expense_payment_adjustments a
                JOIN public.expense_payments p2
                  ON p2.business_id = a.business_id
                 AND p2.id = a.expense_payment_id
                WHERE p2.business_id = NEW.business_id
                  AND p2.expense_id = NEW.expense_id
                  AND p2.status = 'recorded'
            ),
            0
        )
    INTO v_net_paid
    FROM public.expense_payments p
    WHERE p.business_id = NEW.business_id
      AND p.expense_id = NEW.expense_id;

    IF v_net_paid + NEW.amount_cents > v_expense.total_cents THEN
        RAISE EXCEPTION
            'This payment exceeds the outstanding expense balance.';
    END IF;

    RETURN NEW;
END;
$function$;


CREATE TRIGGER expense_payments_validate_before_insert
BEFORE INSERT ON public.expense_payments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_validate_expense_payment();


CREATE OR REPLACE FUNCTION public.paychase_protect_expense_payment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF ROW(
        NEW.business_id,
        NEW.expense_id,
        NEW.payment_method_id,
        NEW.created_by,
        NEW.amount_cents,
        NEW.currency_code,
        NEW.paid_at,
        NEW.payment_method_name_snapshot,
        NEW.reference,
        NEW.notes,
        NEW.created_at
    ) IS DISTINCT FROM ROW(
        OLD.business_id,
        OLD.expense_id,
        OLD.payment_method_id,
        OLD.created_by,
        OLD.amount_cents,
        OLD.currency_code,
        OLD.paid_at,
        OLD.payment_method_name_snapshot,
        OLD.reference,
        OLD.notes,
        OLD.created_at
    ) THEN
        RAISE EXCEPTION
            'Recorded expense payment details cannot be changed.';
    END IF;

    IF OLD.status <> 'recorded'
       OR NEW.status <> 'voided'
       OR auth.uid() IS NULL
       OR NOT public.has_business_role(
           OLD.business_id,
           ARRAY['owner', 'admin']::text[]
       ) THEN
        RAISE EXCEPTION
            'Only owners and admins can void a recorded expense payment.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.expense_payment_adjustments a
        WHERE a.business_id = OLD.business_id
          AND a.expense_payment_id = OLD.id
    ) THEN
        RAISE EXCEPTION
            'A payment with refunds or reversals cannot be voided.';
    END IF;

    IF NEW.void_reason IS NULL
       OR length(trim(NEW.void_reason)) = 0 THEN
        RAISE EXCEPTION
            'A reason is required to void a payment.';
    END IF;

    NEW.voided_at := now();
    NEW.voided_by := auth.uid();

    RETURN NEW;
END;
$function$;


CREATE TRIGGER expense_payments_protect_before_update
BEFORE UPDATE ON public.expense_payments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_protect_expense_payment();


CREATE OR REPLACE FUNCTION public.paychase_validate_expense_payment_adjustment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_payment RECORD;
    v_adjusted BIGINT;
BEGIN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
           NEW.business_id,
           ARRAY['owner', 'admin']::text[]
       ) THEN
        RAISE EXCEPTION
            'Only owners and admins can record expense payment adjustments.';
    END IF;

    SELECT id, expense_id, status, amount_cents
    INTO v_payment
    FROM public.expense_payments
    WHERE business_id = NEW.business_id
      AND id = NEW.expense_payment_id
    FOR UPDATE;

    IF NOT FOUND OR v_payment.status <> 'recorded' THEN
        RAISE EXCEPTION
            'The original expense payment is unavailable.';
    END IF;

    IF NEW.amount_cents IS NULL
       OR NEW.amount_cents <= 0
       OR NEW.reason IS NULL
       OR length(trim(NEW.reason)) = 0 THEN
        RAISE EXCEPTION
            'A positive adjustment amount and reason are required.';
    END IF;

    SELECT COALESCE(SUM(amount_cents), 0)
    INTO v_adjusted
    FROM public.expense_payment_adjustments
    WHERE business_id = NEW.business_id
      AND expense_payment_id = NEW.expense_payment_id;

    IF v_adjusted + NEW.amount_cents > v_payment.amount_cents THEN
        RAISE EXCEPTION
            'Total refunds and reversals cannot exceed the original payment.';
    END IF;

    NEW.created_by := auth.uid();

    RETURN NEW;
END;
$function$;


CREATE TRIGGER expense_payment_adjustments_validate_before_insert
BEFORE INSERT ON public.expense_payment_adjustments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_validate_expense_payment_adjustment();


-- =========================================================
-- PART 8: SECURE PAYMENT ADJUSTMENTS AND BALANCE VIEW
-- =========================================================

CREATE OR REPLACE FUNCTION public.paychase_record_expense_payment_adjustment(
    p_business_id UUID,
    p_expense_payment_id UUID,
    p_adjustment_type TEXT,
    p_amount_cents BIGINT,
    p_reason TEXT,
    p_adjusted_at TIMESTAMPTZ DEFAULT now()
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_adjustment_id UUID;
BEGIN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
           p_business_id,
           ARRAY['owner', 'admin']::text[]
       ) THEN
        RAISE EXCEPTION
            'Only owners and admins can record expense payment adjustments.';
    END IF;

    IF p_adjustment_type IS NULL
       OR p_adjustment_type NOT IN ('refund', 'reversal') THEN
        RAISE EXCEPTION 'Unsupported adjustment type.';
    END IF;

    IF p_amount_cents IS NULL OR p_amount_cents <= 0 THEN
        RAISE EXCEPTION
            'Adjustment amount must be greater than zero.';
    END IF;

    IF p_reason IS NULL OR length(trim(p_reason)) = 0 THEN
        RAISE EXCEPTION 'An adjustment reason is required.';
    END IF;

    INSERT INTO public.expense_payment_adjustments (
        business_id,
        expense_payment_id,
        created_by,
        adjustment_type,
        amount_cents,
        reason,
        adjusted_at
    )
    VALUES (
        p_business_id,
        p_expense_payment_id,
        auth.uid(),
        p_adjustment_type,
        p_amount_cents,
        p_reason,
        COALESCE(p_adjusted_at, now())
    )
    RETURNING id INTO v_adjustment_id;

    RETURN v_adjustment_id;
END;
$function$;


REVOKE ALL ON FUNCTION public.paychase_record_expense_payment_adjustment(
    UUID, UUID, TEXT, BIGINT, TEXT, TIMESTAMPTZ
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.paychase_record_expense_payment_adjustment(
    UUID, UUID, TEXT, BIGINT, TEXT, TIMESTAMPTZ
) TO authenticated;


CREATE OR REPLACE FUNCTION public.paychase_prevent_expense_adjustment_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    RAISE EXCEPTION
        'Expense payment adjustments are permanent audit records.';
END;
$function$;


CREATE TRIGGER expense_payment_adjustments_immutable
BEFORE UPDATE OR DELETE
ON public.expense_payment_adjustments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_prevent_expense_adjustment_changes();


CREATE OR REPLACE VIEW public.expense_payment_balances
WITH (security_invoker = true)
AS
WITH payment_totals AS (
    SELECT
        p.business_id,
        p.expense_id,
        COALESCE(
            SUM(p.amount_cents) FILTER (
                WHERE p.status = 'recorded'
            ),
            0
        ) AS gross_paid_cents
    FROM public.expense_payments p
    GROUP BY p.business_id, p.expense_id
),
adjustment_totals AS (
    SELECT
        p.business_id,
        p.expense_id,
        COALESCE(SUM(a.amount_cents), 0) AS adjusted_cents
    FROM public.expense_payments p
    JOIN public.expense_payment_adjustments a
      ON a.business_id = p.business_id
     AND a.expense_payment_id = p.id
    WHERE p.status = 'recorded'
    GROUP BY p.business_id, p.expense_id
),
balances AS (
    SELECT
        e.business_id,
        e.id AS expense_id,
        e.expense_number,
        e.total_cents AS incurred_cents,
        GREATEST(
            COALESCE(pt.gross_paid_cents, 0)
            - COALESCE(at.adjusted_cents, 0),
            0
        ) AS paid_cents,
        e.incurred_status
    FROM public.expenses e
    LEFT JOIN payment_totals pt
      ON pt.business_id = e.business_id
     AND pt.expense_id = e.id
    LEFT JOIN adjustment_totals at
      ON at.business_id = e.business_id
     AND at.expense_id = e.id
)
SELECT
    business_id,
    expense_id,
    expense_number,
    incurred_cents,
    paid_cents,
    incurred_cents - paid_cents AS outstanding_cents,
    incurred_status,
    CASE
        WHEN incurred_status = 'cancelled' THEN 'cancelled'
        WHEN paid_cents = 0 THEN 'unpaid'
        WHEN paid_cents < incurred_cents THEN 'partially_paid'
        ELSE 'paid'
    END AS payment_status
FROM balances;


-- =========================================================
-- PART 9: TIMESTAMPS AND AUTOMATIC AUDIT EVENTS
-- =========================================================

CREATE OR REPLACE FUNCTION public.paychase_expense_set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$function$;


CREATE TRIGGER expense_categories_updated_at
BEFORE UPDATE ON public.expense_categories
FOR EACH ROW
EXECUTE FUNCTION public.paychase_expense_set_updated_at();

CREATE TRIGGER expenses_updated_at
BEFORE UPDATE ON public.expenses
FOR EACH ROW
EXECUTE FUNCTION public.paychase_expense_set_updated_at();

CREATE TRIGGER expense_payments_updated_at
BEFORE UPDATE ON public.expense_payments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_expense_set_updated_at();


CREATE OR REPLACE FUNCTION public.paychase_log_expense_event()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_business_id UUID;
    v_expense_id UUID;
    v_event_type TEXT;
    v_metadata JSONB := '{}'::jsonb;
BEGIN
    IF TG_TABLE_NAME = 'expenses' THEN
        v_business_id := NEW.business_id;
        v_expense_id := NEW.id;

        IF TG_OP = 'INSERT' THEN
            v_event_type := 'expense_created';
        ELSIF NEW.incurred_status = 'cancelled'
              AND OLD.incurred_status <> 'cancelled' THEN
            v_event_type := 'expense_cancelled';
        ELSE
            v_event_type := 'expense_updated';
        END IF;

        v_metadata := jsonb_build_object(
            'expense_number', NEW.expense_number,
            'total_cents', NEW.total_cents,
            'status', NEW.incurred_status
        );

    ELSIF TG_TABLE_NAME = 'expense_payments' THEN
        v_business_id := NEW.business_id;
        v_expense_id := NEW.expense_id;

        IF TG_OP = 'INSERT' THEN
            v_event_type := 'expense_payment_recorded';
        ELSE
            v_event_type := 'expense_payment_voided';
        END IF;

        v_metadata := jsonb_build_object(
            'payment_id', NEW.id,
            'amount_cents', NEW.amount_cents,
            'status', NEW.status
        );

    ELSIF TG_TABLE_NAME = 'expense_payment_adjustments' THEN
        v_business_id := NEW.business_id;

        SELECT expense_id
        INTO v_expense_id
        FROM public.expense_payments
        WHERE business_id = NEW.business_id
          AND id = NEW.expense_payment_id;

        v_event_type := 'expense_payment_adjustment_recorded';

        v_metadata := jsonb_build_object(
            'adjustment_id', NEW.id,
            'payment_id', NEW.expense_payment_id,
            'adjustment_type', NEW.adjustment_type,
            'amount_cents', NEW.amount_cents,
            'reason', NEW.reason
        );

    ELSIF TG_TABLE_NAME = 'expense_attachments' THEN
        IF TG_OP = 'INSERT' THEN
            v_business_id := NEW.business_id;
            v_expense_id := NEW.expense_id;
            v_event_type := 'expense_attachment_uploaded';

            v_metadata := jsonb_build_object(
                'attachment_id', NEW.id,
                'file_name', NEW.file_name
            );
        ELSE
            v_business_id := OLD.business_id;
            v_expense_id := OLD.expense_id;
            v_event_type := 'expense_attachment_deleted';

            v_metadata := jsonb_build_object(
                'attachment_id', OLD.id,
                'file_name', OLD.file_name
            );
        END IF;
    END IF;

    INSERT INTO public.expense_events (
        business_id,
        expense_id,
        event_type,
        actor_user_id,
        actor_type,
        metadata
    )
    VALUES (
        v_business_id,
        v_expense_id,
        v_event_type,
        auth.uid(),
        CASE
            WHEN auth.uid() IS NULL THEN 'system'
            ELSE 'user'
        END,
        v_metadata
    );

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$;


CREATE TRIGGER expenses_log_after_insert
AFTER INSERT ON public.expenses
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_expense_event();

CREATE TRIGGER expenses_log_after_update
AFTER UPDATE ON public.expenses
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_expense_event();

CREATE TRIGGER expense_payments_log_after_insert
AFTER INSERT ON public.expense_payments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_expense_event();

CREATE TRIGGER expense_payments_log_after_update
AFTER UPDATE ON public.expense_payments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_expense_event();

CREATE TRIGGER expense_payment_adjustments_log_after_insert
AFTER INSERT ON public.expense_payment_adjustments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_expense_event();

CREATE TRIGGER expense_attachments_log_after_insert
AFTER INSERT ON public.expense_attachments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_expense_event();

CREATE TRIGGER expense_attachments_log_after_delete
AFTER DELETE ON public.expense_attachments
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_expense_event();


-- =========================================================
-- PART 10: EXPENSE IDENTITY AND FINANCIAL PROTECTION
-- =========================================================

CREATE OR REPLACE FUNCTION public.paychase_protect_expense()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF ROW(
        NEW.business_id,
        NEW.created_by,
        NEW.expense_number
    ) IS DISTINCT FROM ROW(
        OLD.business_id,
        OLD.created_by,
        OLD.expense_number
    ) THEN
        RAISE EXCEPTION
            'Expense identity fields cannot be changed.';
    END IF;

    IF OLD.incurred_status = 'cancelled' THEN
        RAISE EXCEPTION
            'Cancelled expenses cannot be modified.';
    END IF;

    IF NEW.incurred_status = 'cancelled' THEN
        IF EXISTS (
            SELECT 1
            FROM public.expense_payments p
            WHERE p.business_id = OLD.business_id
              AND p.expense_id = OLD.id
        ) THEN
            RAISE EXCEPTION
                'An expense with payment history cannot be cancelled.';
        END IF;
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.expense_payments p
        WHERE p.business_id = OLD.business_id
          AND p.expense_id = OLD.id
    ) THEN
        IF ROW(
            NEW.job_id,
            NEW.category_id,
            NEW.expense_date,
            NEW.currency_code,
            NEW.subtotal_cents,
            NEW.discount_cents,
            NEW.vat_rate_name_snapshot,
            NEW.vat_rate_percent_snapshot,
            NEW.vat_amount_cents,
            NEW.total_cents,
            NEW.prices_include_vat
        ) IS DISTINCT FROM ROW(
            OLD.job_id,
            OLD.category_id,
            OLD.expense_date,
            OLD.currency_code,
            OLD.subtotal_cents,
            OLD.discount_cents,
            OLD.vat_rate_name_snapshot,
            OLD.vat_rate_percent_snapshot,
            OLD.vat_amount_cents,
            OLD.total_cents,
            OLD.prices_include_vat
        ) THEN
            RAISE EXCEPTION
                'Financial details and category cannot be changed after payments have been recorded.';
        END IF;
    END IF;

    RETURN NEW;
END;
$function$;


CREATE TRIGGER expenses_protect_before_update
BEFORE UPDATE ON public.expenses
FOR EACH ROW
EXECUTE FUNCTION public.paychase_protect_expense();


-- =========================================================
-- PART 11: PRIVATE EXPENSE ATTACHMENT STORAGE
-- =========================================================

INSERT INTO storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
VALUES (
    'paychase-expense-attachments',
    'paychase-expense-attachments',
    FALSE,
    20971520,
    ARRAY[
        'image/jpeg',
        'image/png',
        'image/webp',
        'application/pdf'
    ]
)
ON CONFLICT (id)
DO UPDATE SET
    public = FALSE,
    file_size_limit = 20971520,
    allowed_mime_types = EXCLUDED.allowed_mime_types;


CREATE POLICY expense_attachments_storage_select
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'paychase-expense-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.expenses e
        WHERE e.business_id::text = split_part(name, '/', 1)
          AND e.id::text = split_part(name, '/', 2)
          AND public.is_business_member(e.business_id)
    )
);


CREATE POLICY expense_attachments_storage_insert
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id = 'paychase-expense-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.expenses e
        WHERE e.business_id::text = split_part(name, '/', 1)
          AND e.id::text = split_part(name, '/', 2)
          AND public.has_business_role(
              e.business_id,
              ARRAY['owner', 'admin', 'staff']::text[]
          )
    )
);


CREATE POLICY expense_attachments_storage_delete
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id = 'paychase-expense-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.expenses e
        WHERE e.business_id::text = split_part(name, '/', 1)
          AND e.id::text = split_part(name, '/', 2)
          AND public.has_business_role(
              e.business_id,
              ARRAY['owner', 'admin', 'staff']::text[]
          )
    )
);


-- =========================================================
-- PART 12: EXPLICIT TABLE AND VIEW PERMISSIONS
-- =========================================================

-- Remove access from anonymous users and PUBLIC.
REVOKE ALL ON TABLE
    public.expense_categories,
    public.expenses,
    public.expense_payments,
    public.expense_payment_adjustments,
    public.expense_attachments,
    public.expense_events
FROM PUBLIC, anon;


-- Categories: owners/admins manage through RLS policies.
GRANT SELECT, INSERT, UPDATE, DELETE
ON public.expense_categories
TO authenticated;


-- Expenses: no direct DELETE permission.
GRANT SELECT, INSERT, UPDATE
ON public.expenses
TO authenticated;


-- Expense payments: no direct DELETE permission.
GRANT SELECT, INSERT, UPDATE
ON public.expense_payments
TO authenticated;


-- Adjustments: read only; writes go through the protected RPC.
GRANT SELECT
ON public.expense_payment_adjustments
TO authenticated;


-- Attachments: no direct UPDATE permission.
GRANT SELECT, INSERT, DELETE
ON public.expense_attachments
TO authenticated;


-- Events: read only; triggers create audit records.
GRANT SELECT
ON public.expense_events
TO authenticated;


-- Balance view is read-only for authenticated users.
REVOKE ALL ON public.expense_payment_balances FROM PUBLIC, anon;
GRANT SELECT ON public.expense_payment_balances TO authenticated;


-- Trigger functions are not intended as client-callable RPCs.
REVOKE ALL ON FUNCTION public.paychase_validate_expense_attachment()
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.paychase_protect_expense_category()
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.paychase_seed_expense_categories()
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.paychase_prepare_expense()
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.paychase_validate_expense_payment()
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.paychase_protect_expense_payment()
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.paychase_validate_expense_payment_adjustment()
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.paychase_prevent_expense_adjustment_changes()
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.paychase_expense_set_updated_at()
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.paychase_log_expense_event()
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.paychase_protect_expense()
FROM PUBLIC, anon, authenticated;


-- =========================================================
-- END OF MIGRATION 006
-- =========================================================

COMMIT;
