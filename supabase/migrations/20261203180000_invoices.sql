BEGIN;

-- ============================================================
-- PAYCHASE MIGRATION 004
-- INVOICES AND QUOTATION-TO-INVOICE CONVERSION
--
-- Initial invoice status: draft
-- Default payment terms: 7 days
-- Currency amounts: integer cents
-- ============================================================


-- ============================================================
-- 1. INVOICES
-- ============================================================

CREATE TABLE public.invoices (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    job_id UUID NOT NULL,
    quote_id UUID,
    source_quote_root_id UUID,
    customer_id UUID NOT NULL,
    created_by UUID NOT NULL,
    invoice_number TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'draft',
    issue_date DATE,
    due_date DATE,
    currency_code VARCHAR(3) NOT NULL DEFAULT 'ZAR',

    seller_name_snapshot TEXT NOT NULL,
    seller_legal_name_snapshot TEXT,
    seller_registration_number_snapshot TEXT,
    seller_email_snapshot TEXT,
    seller_phone_snapshot TEXT,

    customer_name_snapshot TEXT NOT NULL,
    customer_company_snapshot TEXT,
    customer_email_snapshot TEXT,
    customer_phone_snapshot TEXT,
    customer_address_snapshot TEXT,

    subtotal_cents BIGINT NOT NULL DEFAULT 0,
    discount_cents BIGINT NOT NULL DEFAULT 0,
    vat_total_cents BIGINT NOT NULL DEFAULT 0,
    total_cents BIGINT NOT NULL DEFAULT 0,

    prices_include_vat BOOLEAN NOT NULL DEFAULT FALSE,
    payment_terms_days INTEGER NOT NULL DEFAULT 7,

    notes TEXT,
    terms_and_conditions TEXT,

    issued_at TIMESTAMPTZ,
    partially_paid_at TIMESTAMPTZ,
    paid_at TIMESTAMPTZ,
    cancelled_at TIMESTAMPTZ,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT invoices_business_fk
        FOREIGN KEY (business_id)
        REFERENCES public.businesses(id)
        ON DELETE CASCADE,

    -- Required for composite foreign keys in child tables.
    CONSTRAINT invoices_business_id_id_uidx
        UNIQUE (business_id, id),

    CONSTRAINT invoices_job_fk
        FOREIGN KEY (business_id, job_id)
        REFERENCES public.jobs(business_id, id),

    CONSTRAINT invoices_quote_fk
        FOREIGN KEY (business_id, quote_id)
        REFERENCES public.quotes(business_id, id),

    CONSTRAINT invoices_quote_root_fk
        FOREIGN KEY (business_id, source_quote_root_id)
        REFERENCES public.quotes(business_id, id),

    CONSTRAINT invoices_customer_fk
        FOREIGN KEY (business_id, customer_id)
        REFERENCES public.customers(business_id, id),

    CONSTRAINT invoices_business_number_uidx
        UNIQUE (business_id, invoice_number),

    CONSTRAINT invoices_status_check
        CHECK (
            status IN (
                'draft',
                'issued',
                'partially_paid',
                'paid',
                'cancelled'
            )
        ),

    CONSTRAINT invoices_currency_check
        CHECK (currency_code ~ '^[A-Z]{3}$'),

    CONSTRAINT invoices_amounts_check
        CHECK (
            subtotal_cents >= 0
            AND discount_cents >= 0
            AND discount_cents <= subtotal_cents
            AND vat_total_cents >= 0
            AND total_cents >= 0
            AND total_cents =
                subtotal_cents - discount_cents + vat_total_cents
        ),

    CONSTRAINT invoices_payment_terms_check
        CHECK (payment_terms_days >= 0),

    CONSTRAINT invoices_dates_check
        CHECK (
            due_date IS NULL
            OR issue_date IS NULL
            OR due_date >= issue_date
        ),

    CONSTRAINT invoices_status_timestamps_check
        CHECK (
            (
                status = 'draft'
                AND issued_at IS NULL
                AND partially_paid_at IS NULL
                AND paid_at IS NULL
                AND cancelled_at IS NULL
            )
            OR
            (
                status = 'issued'
                AND issued_at IS NOT NULL
                AND partially_paid_at IS NULL
                AND paid_at IS NULL
                AND cancelled_at IS NULL
                AND issue_date IS NOT NULL
                AND due_date IS NOT NULL
            )
            OR
            (
                status = 'partially_paid'
                AND issued_at IS NOT NULL
                AND partially_paid_at IS NOT NULL
                AND paid_at IS NULL
                AND cancelled_at IS NULL
                AND issue_date IS NOT NULL
                AND due_date IS NOT NULL
            )
            OR
            (
                status = 'paid'
                AND issued_at IS NOT NULL
                AND paid_at IS NOT NULL
                AND cancelled_at IS NULL
                AND issue_date IS NOT NULL
                AND due_date IS NOT NULL
            )
            OR
            (
                status = 'cancelled'
                AND cancelled_at IS NOT NULL
            )
        )
);

CREATE UNIQUE INDEX invoices_one_per_job_uidx
    ON public.invoices (business_id, job_id);

CREATE UNIQUE INDEX invoices_one_per_quote_root_uidx
    ON public.invoices (business_id, source_quote_root_id)
    WHERE source_quote_root_id IS NOT NULL;

CREATE INDEX invoices_business_idx
    ON public.invoices (business_id);

CREATE INDEX invoices_customer_idx
    ON public.invoices (business_id, customer_id);

CREATE INDEX invoices_status_idx
    ON public.invoices (business_id, status);

CREATE INDEX invoices_issue_date_idx
    ON public.invoices (business_id, issue_date);

CREATE INDEX invoices_due_date_idx
    ON public.invoices (business_id, due_date);


-- ============================================================
-- 2. INVOICE ITEMS
-- ============================================================

CREATE TABLE public.invoice_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    invoice_id UUID NOT NULL,

    sort_order INTEGER NOT NULL DEFAULT 0,
    description TEXT NOT NULL,
    quantity NUMERIC NOT NULL DEFAULT 1,
    unit TEXT NOT NULL DEFAULT 'unit',

    unit_price_cents BIGINT NOT NULL DEFAULT 0,
    discount_cents BIGINT NOT NULL DEFAULT 0,

    vat_rate_id UUID,
    vat_rate_name_snapshot TEXT NOT NULL DEFAULT 'Standard VAT',
    vat_rate_percent_snapshot NUMERIC(5,2) NOT NULL DEFAULT 15.00,

    vat_amount_cents BIGINT NOT NULL DEFAULT 0,
    line_subtotal_cents BIGINT NOT NULL DEFAULT 0,
    line_total_cents BIGINT NOT NULL DEFAULT 0,

    prices_include_vat BOOLEAN NOT NULL DEFAULT FALSE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT invoice_items_invoice_fk
        FOREIGN KEY (business_id, invoice_id)
        REFERENCES public.invoices(business_id, id)
        ON DELETE CASCADE,

    CONSTRAINT invoice_items_vat_rate_fk
        FOREIGN KEY (business_id, vat_rate_id)
        REFERENCES public.business_vat_rates(business_id, id),

    CONSTRAINT invoice_items_quantity_check
        CHECK (quantity > 0),

    CONSTRAINT invoice_items_amounts_check
        CHECK (
            unit_price_cents >= 0
            AND discount_cents >= 0
            AND line_subtotal_cents >= 0
            AND discount_cents <= line_subtotal_cents
            AND vat_amount_cents >= 0
            AND line_total_cents >= 0
            AND line_total_cents =
                line_subtotal_cents - discount_cents + vat_amount_cents
        ),

    CONSTRAINT invoice_items_vat_rate_check
        CHECK (vat_rate_percent_snapshot >= 0)
);

CREATE INDEX invoice_items_invoice_idx
    ON public.invoice_items (business_id, invoice_id, sort_order);


-- ============================================================
-- 3. INVOICE PUBLIC LINKS
-- ============================================================

CREATE TABLE public.invoice_public_links (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    invoice_id UUID NOT NULL,
    token_hash TEXT NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT invoice_public_links_invoice_fk
        FOREIGN KEY (business_id, invoice_id)
        REFERENCES public.invoices(business_id, id)
        ON DELETE CASCADE,

    CONSTRAINT invoice_public_links_token_uidx
        UNIQUE (token_hash)
);

CREATE INDEX invoice_public_links_invoice_idx
    ON public.invoice_public_links (business_id, invoice_id);

CREATE INDEX invoice_public_links_expiry_idx
    ON public.invoice_public_links (expires_at);


-- ============================================================
-- 4. INVOICE EVENTS
-- ============================================================

CREATE TABLE public.invoice_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    invoice_id UUID NOT NULL,
    event_type TEXT NOT NULL,
    actor_type TEXT NOT NULL DEFAULT 'system',
    actor_user_id UUID,
    metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT invoice_events_invoice_fk
        FOREIGN KEY (business_id, invoice_id)
        REFERENCES public.invoices(business_id, id)
        ON DELETE CASCADE,

    CONSTRAINT invoice_events_actor_type_check
        CHECK (actor_type IN ('user', 'system'))
);

CREATE INDEX invoice_events_invoice_idx
    ON public.invoice_events (
        business_id,
        invoice_id,
        created_at DESC
    );


-- ============================================================
-- 5. INVOICE PREPARATION
-- ============================================================

CREATE OR REPLACE FUNCTION public.paychase_prepare_invoice()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_job_customer_id UUID;
    v_job_quote_id UUID;
    v_job_root_id UUID;
BEGIN
    -- Every newly created invoice must start as a draft.
    IF NEW.status <> 'draft' THEN
        RAISE EXCEPTION
            'New invoices must start with draft status.';
    END IF;

    NEW.created_by := COALESCE(NEW.created_by, auth.uid());

    NEW.invoice_number := public.generate_document_number(
        NEW.business_id,
        'invoice'
    );

    SELECT
        j.customer_id,
        j.quote_id,
        j.source_quote_root_id
    INTO
        v_job_customer_id,
        v_job_quote_id,
        v_job_root_id
    FROM public.jobs j
    WHERE j.id = NEW.job_id
      AND j.business_id = NEW.business_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'The selected job does not belong to this business.';
    END IF;

    IF NEW.customer_id <> v_job_customer_id THEN
        RAISE EXCEPTION
            'The invoice customer must match the job customer.';
    END IF;

    IF NEW.quote_id IS DISTINCT FROM v_job_quote_id THEN
        RAISE EXCEPTION
            'The invoice quotation must match the job quotation.';
    END IF;

    NEW.source_quote_root_id := v_job_root_id;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER invoices_prepare_before_insert
BEFORE INSERT ON public.invoices
FOR EACH ROW
EXECUTE FUNCTION public.paychase_prepare_invoice();


-- ============================================================
-- 6. INVOICE UPDATE PROTECTION
-- ============================================================

CREATE OR REPLACE FUNCTION public.paychase_protect_invoice_identity()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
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
           AND NEW.status NOT IN ('paid', 'cancelled') THEN
            RAISE EXCEPTION
                'Invalid status transition for a partially paid invoice.';

        ELSIF OLD.status IN ('paid', 'cancelled') THEN
            RAISE EXCEPTION
                'Paid and cancelled invoices cannot change status.';
        END IF;
    END IF;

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
    END IF;

    IF NEW.status = 'partially_paid'
       AND NEW.partially_paid_at IS NULL THEN
        NEW.partially_paid_at := NOW();
    END IF;

    IF NEW.status = 'paid'
       AND NEW.paid_at IS NULL THEN
        NEW.paid_at := NOW();
    END IF;

    IF NEW.status = 'cancelled'
       AND NEW.cancelled_at IS NULL THEN
        NEW.cancelled_at := NOW();
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER invoices_protect_identity
BEFORE UPDATE ON public.invoices
FOR EACH ROW
EXECUTE FUNCTION public.paychase_protect_invoice_identity();


-- ============================================================
-- 7. INVOICE ITEM DRAFT PROTECTION
-- ============================================================

CREATE OR REPLACE FUNCTION public.paychase_require_draft_invoice_item()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_business_id UUID;
    v_invoice_id UUID;
    v_invoice_status TEXT;
BEGIN
    -- Allow the database's own cascading delete operation.
    IF TG_OP = 'DELETE' AND pg_trigger_depth() > 1 THEN
        RETURN OLD;
    END IF;

    IF TG_OP = 'DELETE' THEN
        v_business_id := OLD.business_id;
        v_invoice_id := OLD.invoice_id;
    ELSE
        v_business_id := NEW.business_id;
        v_invoice_id := NEW.invoice_id;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        IF ROW(NEW.business_id, NEW.invoice_id)
           IS DISTINCT FROM
           ROW(OLD.business_id, OLD.invoice_id) THEN
            RAISE EXCEPTION
                'An invoice item cannot be moved to another invoice.';
        END IF;
    END IF;

    SELECT i.status
    INTO v_invoice_status
    FROM public.invoices i
    WHERE i.business_id = v_business_id
      AND i.id = v_invoice_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'The associated invoice could not be found.';
    END IF;

    IF v_invoice_status <> 'draft' THEN
        RAISE EXCEPTION
            'Invoice items can only be changed while the invoice is a draft.';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER invoice_items_require_draft
BEFORE INSERT OR UPDATE OR DELETE
ON public.invoice_items
FOR EACH ROW
EXECUTE FUNCTION public.paychase_require_draft_invoice_item();


-- ============================================================
-- 8. UPDATED_AT TRIGGERS
-- ============================================================

CREATE TRIGGER invoice_items_updated_at
BEFORE UPDATE ON public.invoice_items
FOR EACH ROW
EXECUTE FUNCTION public.paychase_set_updated_at();

CREATE TRIGGER invoices_updated_at
BEFORE UPDATE ON public.invoices
FOR EACH ROW
EXECUTE FUNCTION public.paychase_set_updated_at();


-- ============================================================
-- 9. AUTOMATIC INVOICE EVENT LOGGING
-- ============================================================

CREATE OR REPLACE FUNCTION public.paychase_log_invoice_event()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_event_type TEXT;
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO public.invoice_events (
            business_id,
            invoice_id,
            event_type,
            actor_type,
            actor_user_id,
            metadata
        )
        VALUES (
            NEW.business_id,
            NEW.id,
            'invoice_created',
            CASE
                WHEN auth.uid() IS NULL THEN 'system'
                ELSE 'user'
            END,
            auth.uid(),
            jsonb_build_object(
                'invoice_number', NEW.invoice_number,
                'status', NEW.status
            )
        );

        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE'
       AND OLD.status IS DISTINCT FROM NEW.status THEN

        v_event_type := CASE
            WHEN OLD.status = 'draft'
                 AND NEW.status = 'issued'
                THEN 'invoice_issued'
            WHEN NEW.status = 'cancelled'
                THEN 'invoice_cancelled'
            ELSE 'invoice_status_changed'
        END;

        INSERT INTO public.invoice_events (
            business_id,
            invoice_id,
            event_type,
            actor_type,
            actor_user_id,
            metadata
        )
        VALUES (
            NEW.business_id,
            NEW.id,
            v_event_type,
            CASE
                WHEN auth.uid() IS NULL THEN 'system'
                ELSE 'user'
            END,
            auth.uid(),
            jsonb_build_object(
                'old_status', OLD.status,
                'new_status', NEW.status
            )
        );
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER invoices_log_after_insert
AFTER INSERT ON public.invoices
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_invoice_event();

CREATE TRIGGER invoices_log_status_change
AFTER UPDATE ON public.invoices
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_invoice_event();


-- ============================================================
-- 10. ROW LEVEL SECURITY
-- ============================================================

ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoice_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoice_public_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoice_events ENABLE ROW LEVEL SECURITY;


-- INVOICE POLICIES

CREATE POLICY "Business members can view invoices"
ON public.invoices
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY "Business staff can create invoices"
ON public.invoices
FOR INSERT
TO authenticated
WITH CHECK (
    status = 'draft'
    AND created_by = auth.uid()
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
);

CREATE POLICY "Business staff can update draft invoices"
ON public.invoices
FOR UPDATE
TO authenticated
USING (
    status = 'draft'
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
)
WITH CHECK (
    status IN ('draft', 'issued', 'cancelled')
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
);


-- INVOICE ITEM POLICIES

CREATE POLICY "Business members can view invoice items"
ON public.invoice_items
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY "Business staff can add draft invoice items"
ON public.invoice_items
FOR INSERT
TO authenticated
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
    AND EXISTS (
        SELECT 1
        FROM public.invoices i
        WHERE i.id = invoice_items.invoice_id
          AND i.business_id = invoice_items.business_id
          AND i.status = 'draft'
    )
);

CREATE POLICY "Business staff can update draft invoice items"
ON public.invoice_items
FOR UPDATE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
    AND EXISTS (
        SELECT 1
        FROM public.invoices i
        WHERE i.id = invoice_items.invoice_id
          AND i.business_id = invoice_items.business_id
          AND i.status = 'draft'
    )
)
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
    AND EXISTS (
        SELECT 1
        FROM public.invoices i
        WHERE i.id = invoice_items.invoice_id
          AND i.business_id = invoice_items.business_id
          AND i.status = 'draft'
    )
);

CREATE POLICY "Business staff can delete draft invoice items"
ON public.invoice_items
FOR DELETE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']::TEXT[]
    )
    AND EXISTS (
        SELECT 1
        FROM public.invoices i
        WHERE i.id = invoice_items.invoice_id
          AND i.business_id = invoice_items.business_id
          AND i.status = 'draft'
    )
);


-- EVENT POLICIES

CREATE POLICY "Business members can view invoice events"
ON public.invoice_events
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);


-- invoice_public_links deliberately has no direct client
-- policies. Public access will be handled by trusted server code.


-- ============================================================
-- 11. QUOTATION-TO-INVOICE CONVERSION
-- ============================================================

CREATE OR REPLACE FUNCTION public.paychase_convert_quote_to_invoice(
    p_business_id UUID,
    p_quote_id UUID
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_quote RECORD;
    v_business RECORD;
    v_job_id UUID;
    v_invoice_id UUID;
    v_quote_root_id UUID;
BEGIN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
           p_business_id,
           ARRAY['owner', 'admin', 'staff']::TEXT[]
       ) THEN
        RAISE EXCEPTION
            'You do not have permission to convert quotations for this business.';
    END IF;

    SELECT *
    INTO v_quote
    FROM public.quotes q
    WHERE q.id = p_quote_id
      AND q.business_id = p_business_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'The quotation could not be found for this business.';
    END IF;

    IF v_quote.status <> 'approved' THEN
        RAISE EXCEPTION
            'Only approved quotations can be converted into invoices.';
    END IF;

    -- Resolve the original quotation through every revision.
    WITH RECURSIVE quote_chain AS (
        SELECT
            q.id,
            q.revision_of_quote_id,
            ARRAY[q.id] AS visited_ids
        FROM public.quotes q
        WHERE q.id = p_quote_id
          AND q.business_id = p_business_id

        UNION ALL

        SELECT
            parent.id,
            parent.revision_of_quote_id,
            chain.visited_ids || parent.id
        FROM public.quotes parent
        INNER JOIN quote_chain chain
            ON parent.id = chain.revision_of_quote_id
        WHERE parent.business_id = p_business_id
          AND NOT parent.id = ANY(chain.visited_ids)
    )
    SELECT chain.id
    INTO v_quote_root_id
    FROM quote_chain chain
    WHERE chain.revision_of_quote_id IS NULL
    ORDER BY cardinality(chain.visited_ids) DESC
    LIMIT 1;

    IF v_quote_root_id IS NULL THEN
        RAISE EXCEPTION
            'The original quotation could not be identified.';
    END IF;

    -- Friendly duplicate checks. Unique indexes provide the
    -- final protection against concurrent conversion attempts.
    IF EXISTS (
        SELECT 1
        FROM public.invoices i
        WHERE i.business_id = p_business_id
          AND i.source_quote_root_id = v_quote_root_id
    ) THEN
        RAISE EXCEPTION
            'An invoice already exists for this quotation.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.jobs j
        WHERE j.business_id = p_business_id
          AND j.source_quote_root_id = v_quote_root_id
    ) THEN
        RAISE EXCEPTION
            'A job already exists for this quotation. Duplicate conversion is not allowed.';
    END IF;

    SELECT
        b.name,
        b.legal_name,
        b.registration_number,
        b.email,
        b.phone,
        b.currency_code
    INTO v_business
    FROM public.businesses b
    WHERE b.id = p_business_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'The business could not be found.';
    END IF;

    -- Create the job while the quotation is still approved.
    INSERT INTO public.jobs (
        business_id,
        customer_id,
        created_by,
        quote_id,
        title,
        description,
        status,
        priority
    )
    VALUES (
        p_business_id,
        v_quote.customer_id,
        auth.uid(),
        p_quote_id,
        'Work from quotation ' || v_quote.quote_number,
        v_quote.notes,
        'scheduled',
        'normal'
    )
    RETURNING id INTO v_job_id;

    -- Create the draft invoice.
    INSERT INTO public.invoices (
        business_id,
        job_id,
        quote_id,
        customer_id,
        created_by,
        status,
        currency_code,

        seller_name_snapshot,
        seller_legal_name_snapshot,
        seller_registration_number_snapshot,
        seller_email_snapshot,
        seller_phone_snapshot,

        customer_name_snapshot,
        customer_company_snapshot,
        customer_email_snapshot,
        customer_phone_snapshot,
        customer_address_snapshot,

        subtotal_cents,
        discount_cents,
        vat_total_cents,
        total_cents,
        prices_include_vat,
        payment_terms_days,
        notes,
        terms_and_conditions
    )
    VALUES (
        p_business_id,
        v_job_id,
        p_quote_id,
        v_quote.customer_id,
        auth.uid(),
        'draft',
        v_business.currency_code,

        v_business.name,
        v_business.legal_name,
        v_business.registration_number,
        v_business.email,
        v_business.phone,

        v_quote.customer_name_snapshot,
        v_quote.customer_company_snapshot,
        v_quote.customer_email_snapshot,
        v_quote.customer_phone_snapshot,
        v_quote.customer_address_snapshot,

        v_quote.subtotal_cents,
        v_quote.discount_cents,
        v_quote.vat_total_cents,
        v_quote.total_cents,
        v_quote.prices_include_vat,
        7,
        v_quote.notes,
        v_quote.terms_and_conditions
    )
    RETURNING id INTO v_invoice_id;

    -- Copy quotation items and their historical VAT snapshots.
    INSERT INTO public.invoice_items (
        business_id,
        invoice_id,
        sort_order,
        description,
        quantity,
        unit,
        unit_price_cents,
        discount_cents,
        vat_rate_id,
        vat_rate_name_snapshot,
        vat_rate_percent_snapshot,
        vat_amount_cents,
        line_subtotal_cents,
        line_total_cents,
        prices_include_vat
    )
    SELECT
        qi.business_id,
        v_invoice_id,
        qi.sort_order,
        qi.description,
        qi.quantity,
        qi.unit,
        qi.unit_price_cents,
        qi.discount_cents,
        qi.vat_rate_id,
        qi.vat_rate_name_snapshot,
        qi.vat_rate_percent_snapshot,
        qi.vat_amount_cents,
        qi.line_subtotal_cents,
        qi.line_total_cents,
        qi.prices_include_vat
    FROM public.quote_items qi
    WHERE qi.business_id = p_business_id
      AND qi.quote_id = p_quote_id
    ORDER BY qi.sort_order;

    -- Mark the quotation converted after all records exist.
    UPDATE public.quotes
    SET
        status = 'converted',
        converted_at = NOW()
    WHERE id = p_quote_id
      AND business_id = p_business_id;

    RETURN v_invoice_id;
END;
$function$;


REVOKE ALL
ON FUNCTION public.paychase_convert_quote_to_invoice(UUID, UUID)
FROM PUBLIC;

GRANT EXECUTE
ON FUNCTION public.paychase_convert_quote_to_invoice(UUID, UUID)
TO authenticated;


-- ============================================================
-- 12. COMPLETE MIGRATION
-- ============================================================

COMMIT;