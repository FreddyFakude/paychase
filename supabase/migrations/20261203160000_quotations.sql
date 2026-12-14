
BEGIN;

-- ============================================================
-- PAYCHASE MIGRATION 002
-- QUOTATIONS
-- ============================================================

-- 1. REQUIRED COMPOSITE UNIQUE INDEXES
-- These allow foreign keys to verify business ownership.

CREATE UNIQUE INDEX IF NOT EXISTS customers_business_id_id_uidx
    ON public.customers (business_id, id);

CREATE UNIQUE INDEX IF NOT EXISTS business_vat_rates_business_id_id_uidx
    ON public.business_vat_rates (business_id, id);


-- 2. QUOTES

CREATE TABLE public.quotes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL
        REFERENCES public.businesses(id) ON DELETE CASCADE,

    customer_id UUID NOT NULL,

    created_by UUID NOT NULL
        REFERENCES auth.users(id),

    quote_number TEXT NOT NULL,

    revision_number INTEGER NOT NULL DEFAULT 1,

    revision_of_quote_id UUID,

    status TEXT NOT NULL DEFAULT 'draft',

    issue_date DATE NOT NULL DEFAULT CURRENT_DATE,
    valid_until DATE,

    currency_code CHAR(3) NOT NULL DEFAULT 'ZAR',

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

    notes TEXT,
    terms_and_conditions TEXT,

    sent_at TIMESTAMPTZ,
    viewed_at TIMESTAMPTZ,
    approved_at TIMESTAMPTZ,
    declined_at TIMESTAMPTZ,
    cancelled_at TIMESTAMPTZ,
    converted_at TIMESTAMPTZ,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT quotes_status_check CHECK (
        status IN (
            'draft',
            'sent',
            'viewed',
            'change_requested',
            'approved',
            'declined',
            'expired',
            'cancelled',
            'converted'
        )
    ),

    CONSTRAINT quotes_revision_number_check
        CHECK (revision_number >= 1),

    CONSTRAINT quotes_valid_dates_check
        CHECK (valid_until IS NULL OR valid_until >= issue_date),

    CONSTRAINT quotes_amounts_check CHECK (
        subtotal_cents >= 0
        AND discount_cents >= 0
        AND discount_cents <= subtotal_cents
        AND vat_total_cents >= 0
        AND total_cents >= 0
    ),

    CONSTRAINT quotes_total_check CHECK (
        total_cents =
            subtotal_cents - discount_cents + vat_total_cents
    ),

    CONSTRAINT quotes_currency_check CHECK (
        currency_code ~ '^[A-Z]{3}$'
    ),

    CONSTRAINT quotes_business_id_id_unique
        UNIQUE (business_id, id),

    CONSTRAINT quotes_revision_unique
        UNIQUE (business_id, quote_number, revision_number),

    CONSTRAINT quotes_customer_business_fk
        FOREIGN KEY (business_id, customer_id)
        REFERENCES public.customers (business_id, id),

    CONSTRAINT quotes_revision_business_fk
        FOREIGN KEY (business_id, revision_of_quote_id)
        REFERENCES public.quotes (business_id, id)
);

CREATE INDEX quotes_business_idx
    ON public.quotes (business_id);

CREATE INDEX quotes_customer_idx
    ON public.quotes (business_id, customer_id);

CREATE INDEX quotes_status_idx
    ON public.quotes (business_id, status);

CREATE INDEX quotes_issue_date_idx
    ON public.quotes (business_id, issue_date DESC);


-- 3. QUOTATION ITEMS

CREATE TABLE public.quote_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,
    quote_id UUID NOT NULL,

    sort_order INTEGER NOT NULL DEFAULT 0,

    description TEXT NOT NULL,
    quantity NUMERIC(12,3) NOT NULL DEFAULT 1,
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

    CONSTRAINT quote_items_quote_business_fk
        FOREIGN KEY (business_id, quote_id)
        REFERENCES public.quotes (business_id, id)
        ON DELETE CASCADE,

    -- A VAT rate must belong to the same business.
    -- Keep the rate record while historical quotations reference it.
    CONSTRAINT quote_items_vat_business_fk
        FOREIGN KEY (business_id, vat_rate_id)
        REFERENCES public.business_vat_rates (business_id, id),

    CONSTRAINT quote_items_quantity_check
        CHECK (quantity > 0),

    CONSTRAINT quote_items_price_check CHECK (
        unit_price_cents >= 0
        AND discount_cents >= 0
        AND vat_amount_cents >= 0
        AND line_subtotal_cents >= 0
        AND line_total_cents >= 0
    ),

    CONSTRAINT quote_items_discount_check
        CHECK (discount_cents <= line_subtotal_cents),

    CONSTRAINT quote_items_vat_rate_check CHECK (
        vat_rate_percent_snapshot >= 0
        AND vat_rate_percent_snapshot <= 100
    ),

    CONSTRAINT quote_items_total_check CHECK (
        line_total_cents =
            line_subtotal_cents - discount_cents + vat_amount_cents
    ),

    CONSTRAINT quote_items_sort_order_check
        CHECK (sort_order >= 0)
);

CREATE INDEX quote_items_quote_idx
    ON public.quote_items (business_id, quote_id, sort_order);


-- 4. PUBLIC QUOTATION LINKS
-- Store SHA-256 token hashes, never raw access tokens.

CREATE TABLE public.quote_public_links (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,
    quote_id UUID NOT NULL,

    token_hash TEXT NOT NULL UNIQUE,

    created_by UUID NOT NULL
        REFERENCES auth.users(id),

    expires_at TIMESTAMPTZ NOT NULL,

    revoked_at TIMESTAMPTZ,
    last_viewed_at TIMESTAMPTZ,
    response_at TIMESTAMPTZ,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT quote_public_links_quote_business_fk
        FOREIGN KEY (business_id, quote_id)
        REFERENCES public.quotes (business_id, id)
        ON DELETE CASCADE,

    CONSTRAINT quote_public_links_token_check
        CHECK (token_hash ~ '^[a-f0-9]{64}$')
);

CREATE INDEX quote_public_links_quote_idx
    ON public.quote_public_links (business_id, quote_id);

CREATE INDEX quote_public_links_expiry_idx
    ON public.quote_public_links (expires_at)
    WHERE revoked_at IS NULL;


-- 5. QUOTATION EVENTS

CREATE TABLE public.quote_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,
    quote_id UUID NOT NULL,

    actor_user_id UUID
        REFERENCES auth.users(id)
        ON DELETE SET NULL,

    actor_type TEXT NOT NULL DEFAULT 'user',

    event_type TEXT NOT NULL,

    description TEXT,

    metadata JSONB NOT NULL DEFAULT '{}'::JSONB,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT quote_events_quote_business_fk
        FOREIGN KEY (business_id, quote_id)
        REFERENCES public.quotes (business_id, id)
        ON DELETE CASCADE,

    CONSTRAINT quote_events_actor_type_check
        CHECK (actor_type IN ('user', 'customer', 'system')),

    CONSTRAINT quote_events_event_type_check CHECK (
        event_type IN (
            'created',
            'updated',
            'sent',
            'viewed',
            'approved',
            'declined',
            'change_requested',
            'revision_created',
            'expired',
            'cancelled',
            'converted',
            'link_created',
            'link_revoked'
        )
    )
);

CREATE INDEX quote_events_quote_idx
    ON public.quote_events (business_id, quote_id, created_at DESC);


-- 6. UPDATED_AT FUNCTION

CREATE OR REPLACE FUNCTION public.paychase_set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;


-- 7. QUOTATION NUMBER AND REVISION GENERATION
-- Initial quotations get a database-generated QT number.
-- Revisions share the original quotation number.
-- Locking the original quotation prevents duplicate revision numbers.

CREATE OR REPLACE FUNCTION public.paychase_prepare_quote()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
    parent_number TEXT;
    root_quote_id UUID;
    next_revision INTEGER;
BEGIN
    IF NEW.revision_of_quote_id IS NOT NULL THEN

        SELECT quote_number
        INTO parent_number
        FROM public.quotes
        WHERE id = NEW.revision_of_quote_id
          AND business_id = NEW.business_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION
                'Original quotation not found for this business';
        END IF;

        NEW.quote_number := parent_number;

        -- Find and lock revision 1, the root quotation.
        SELECT id
        INTO root_quote_id
        FROM public.quotes
        WHERE business_id = NEW.business_id
          AND quote_number = parent_number
          AND revision_number = 1
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Original quotation record not found';
        END IF;

        SELECT COALESCE(MAX(revision_number), 0) + 1
        INTO next_revision
        FROM public.quotes
        WHERE business_id = NEW.business_id
          AND quote_number = parent_number;

        NEW.revision_number := next_revision;

    ELSE

        -- Do not accept a client-generated quotation number.
        NEW.quote_number :=
            public.generate_document_number(
                NEW.business_id,
                'quote',
                EXTRACT(YEAR FROM CURRENT_DATE)::INTEGER
            );

        NEW.revision_number := 1;

    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER quotes_prepare_before_insert
BEFORE INSERT ON public.quotes
FOR EACH ROW
EXECUTE FUNCTION public.paychase_prepare_quote();


-- 8. UPDATED_AT TRIGGERS

CREATE TRIGGER quotes_updated_at
BEFORE UPDATE ON public.quotes
FOR EACH ROW
EXECUTE FUNCTION public.paychase_set_updated_at();

CREATE TRIGGER quote_items_updated_at
BEFORE UPDATE ON public.quote_items
FOR EACH ROW
EXECUTE FUNCTION public.paychase_set_updated_at();


-- 9. ROW LEVEL SECURITY

ALTER TABLE public.quotes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_public_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_events ENABLE ROW LEVEL SECURITY;


-- QUOTES

CREATE POLICY "Business members can view quotations"
ON public.quotes
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY "Business staff can create quotations"
ON public.quotes
FOR INSERT
TO authenticated
WITH CHECK (
    created_by = (SELECT auth.uid())
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);

CREATE POLICY "Business staff can update quotations"
ON public.quotes
FOR UPDATE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
)
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);


-- QUOTATION ITEMS

CREATE POLICY "Business members can view quotation items"
ON public.quote_items
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY "Business staff can add quotation items"
ON public.quote_items
FOR INSERT
TO authenticated
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);

CREATE POLICY "Business staff can update quotation items"
ON public.quote_items
FOR UPDATE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
)
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);

CREATE POLICY "Business staff can delete quotation items"
ON public.quote_items
FOR DELETE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);


-- PUBLIC LINKS
-- No browser access. Trusted server-side operations only.


-- QUOTATION EVENTS

CREATE POLICY "Business members can view quotation events"
ON public.quote_events
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

CREATE POLICY "Users can record their quotation events"
ON public.quote_events
FOR INSERT
TO authenticated
WITH CHECK (
    actor_type = 'user'
    AND actor_user_id = (SELECT auth.uid())
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);


-- 10. TABLE PERMISSIONS

GRANT SELECT, INSERT, UPDATE
ON public.quotes
TO authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE
ON public.quote_items
TO authenticated;

GRANT SELECT, INSERT
ON public.quote_events
TO authenticated;

REVOKE ALL
ON public.quote_public_links
FROM PUBLIC, anon, authenticated;

GRANT ALL
ON public.quote_public_links
TO service_role;


-- 11. FUNCTION PERMISSIONS

REVOKE ALL
ON FUNCTION public.paychase_prepare_quote()
FROM PUBLIC;

REVOKE ALL
ON FUNCTION public.paychase_set_updated_at()
FROM PUBLIC;


COMMIT;
