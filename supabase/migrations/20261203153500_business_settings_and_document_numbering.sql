
-- ============================================================
-- PayChase Migration 001
-- Business settings, VAT configuration and document numbering
-- ============================================================

BEGIN;

-- ------------------------------------------------------------
-- 1. BUSINESS SETTINGS
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.business_settings (
    business_id UUID PRIMARY KEY
        REFERENCES public.businesses(id) ON DELETE CASCADE,

    is_vat_registered BOOLEAN NOT NULL DEFAULT FALSE,

    vat_registration_number TEXT,

    default_vat_rate NUMERIC(5,2) NOT NULL DEFAULT 15.00,

    prices_include_vat BOOLEAN NOT NULL DEFAULT FALSE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT business_settings_vat_rate_check
        CHECK (default_vat_rate >= 0 AND default_vat_rate <= 100),

    CONSTRAINT business_settings_vat_number_length_check
        CHECK (
            vat_registration_number IS NULL
            OR LENGTH(TRIM(vat_registration_number)) <= 50
        )
);

-- ------------------------------------------------------------
-- 2. CONFIGURABLE BUSINESS VAT RATES
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.business_vat_rates (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL
        REFERENCES public.businesses(id) ON DELETE CASCADE,

    name TEXT NOT NULL,

    rate NUMERIC(5,2) NOT NULL,

    is_default BOOLEAN NOT NULL DEFAULT FALSE,

    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    effective_from DATE,

    effective_until DATE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT business_vat_rates_rate_check
        CHECK (rate >= 0 AND rate <= 100),

    CONSTRAINT business_vat_rates_name_check
        CHECK (LENGTH(TRIM(name)) > 0),

    CONSTRAINT business_vat_rates_dates_check
        CHECK (
            effective_until IS NULL
            OR effective_from IS NULL
            OR effective_until >= effective_from
        )
);

CREATE INDEX IF NOT EXISTS idx_business_vat_rates_business
    ON public.business_vat_rates(business_id);

CREATE UNIQUE INDEX IF NOT EXISTS idx_business_vat_rates_one_default
    ON public.business_vat_rates(business_id)
    WHERE is_default = TRUE;

-- ------------------------------------------------------------
-- 3. DOCUMENT NUMBER SEQUENCES
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.document_sequences (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL
        REFERENCES public.businesses(id) ON DELETE CASCADE,

    document_type TEXT NOT NULL,

    document_year INTEGER NOT NULL,

    last_number BIGINT NOT NULL DEFAULT 0,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT document_sequences_type_check
        CHECK (
            document_type IN (
                'quote',
                'job',
                'invoice',
                'payment',
                'expense'
            )
        ),

    CONSTRAINT document_sequences_year_check
        CHECK (document_year BETWEEN 2000 AND 9999),

    CONSTRAINT document_sequences_number_check
        CHECK (last_number >= 0),

    CONSTRAINT document_sequences_business_type_year_unique
        UNIQUE (business_id, document_type, document_year)
);

-- ------------------------------------------------------------
-- 4. UPDATED_AT TRIGGER FUNCTION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS set_business_settings_updated_at
    ON public.business_settings;

CREATE TRIGGER set_business_settings_updated_at
BEFORE UPDATE ON public.business_settings
FOR EACH ROW
EXECUTE FUNCTION public.paychase_set_updated_at();

DROP TRIGGER IF EXISTS set_business_vat_rates_updated_at
    ON public.business_vat_rates;

CREATE TRIGGER set_business_vat_rates_updated_at
BEFORE UPDATE ON public.business_vat_rates
FOR EACH ROW
EXECUTE FUNCTION public.paychase_set_updated_at();

DROP TRIGGER IF EXISTS set_document_sequences_updated_at
    ON public.document_sequences;

CREATE TRIGGER set_document_sequences_updated_at
BEFORE UPDATE ON public.document_sequences
FOR EACH ROW
EXECUTE FUNCTION public.paychase_set_updated_at();

-- ------------------------------------------------------------
-- 5. DEFAULT SETTINGS FOR EXISTING BUSINESSES
-- ------------------------------------------------------------

INSERT INTO public.business_settings (business_id)
SELECT id
FROM public.businesses
ON CONFLICT (business_id) DO NOTHING;

INSERT INTO public.business_vat_rates (
    business_id,
    name,
    rate,
    is_default,
    is_active
)
SELECT
    id,
    'Standard VAT',
    15.00,
    TRUE,
    TRUE
FROM public.businesses
ON CONFLICT DO NOTHING;

-- ------------------------------------------------------------
-- 6. AUTOMATIC SETTINGS FOR NEW BUSINESSES
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.paychase_create_business_defaults()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    INSERT INTO public.business_settings (business_id)
    VALUES (NEW.id)
    ON CONFLICT (business_id) DO NOTHING;

    INSERT INTO public.business_vat_rates (
        business_id,
        name,
        rate,
        is_default,
        is_active
    )
    VALUES (
        NEW.id,
        'Standard VAT',
        15.00,
        TRUE,
        TRUE
    )
    ON CONFLICT DO NOTHING;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS create_business_paychase_defaults
    ON public.businesses;

CREATE TRIGGER create_business_paychase_defaults
AFTER INSERT ON public.businesses
FOR EACH ROW
EXECUTE FUNCTION public.paychase_create_business_defaults();

-- ------------------------------------------------------------
-- 7. ROW LEVEL SECURITY
-- ------------------------------------------------------------

ALTER TABLE public.business_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_vat_rates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.document_sequences ENABLE ROW LEVEL SECURITY;

-- Business settings: members can read their business settings.

DROP POLICY IF EXISTS "Members can view business settings"
    ON public.business_settings;

CREATE POLICY "Members can view business settings"
ON public.business_settings
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

-- Only owners and admins can create or change business settings.

DROP POLICY IF EXISTS "Owners and admins can insert business settings"
    ON public.business_settings;

CREATE POLICY "Owners and admins can insert business settings"
ON public.business_settings
FOR INSERT
TO authenticated
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']
    )
);

DROP POLICY IF EXISTS "Owners and admins can update business settings"
    ON public.business_settings;

CREATE POLICY "Owners and admins can update business settings"
ON public.business_settings
FOR UPDATE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']
    )
)
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']
    )
);

-- VAT rates: members can view configured rates.

DROP POLICY IF EXISTS "Members can view business VAT rates"
    ON public.business_vat_rates;

CREATE POLICY "Members can view business VAT rates"
ON public.business_vat_rates
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);

-- Only owners and admins can manage VAT rates.

DROP POLICY IF EXISTS "Owners and admins can insert VAT rates"
    ON public.business_vat_rates;

CREATE POLICY "Owners and admins can insert VAT rates"
ON public.business_vat_rates
FOR INSERT
TO authenticated
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']
    )
);

DROP POLICY IF EXISTS "Owners and admins can update VAT rates"
    ON public.business_vat_rates;

CREATE POLICY "Owners and admins can update VAT rates"
ON public.business_vat_rates
FOR UPDATE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']
    )
)
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']
    )
);

DROP POLICY IF EXISTS "Owners and admins can delete VAT rates"
    ON public.business_vat_rates;

CREATE POLICY "Owners and admins can delete VAT rates"
ON public.business_vat_rates
FOR DELETE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin']
    )
);

-- Document sequences have no direct client access.
-- Number generation is handled by the protected function below.

-- ------------------------------------------------------------
-- 8. SAFE DOCUMENT NUMBER GENERATION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.generate_document_number(
    p_business_id UUID,
    p_document_type TEXT,
    p_year INTEGER DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_prefix TEXT;
    v_year INTEGER;
    v_number BIGINT;
BEGIN
    -- Confirm the signed-in user belongs to this business.

    IF auth.uid() IS NULL
       OR NOT public.is_business_member(p_business_id) THEN
        RAISE EXCEPTION 'You do not have permission to generate this document number.';
    END IF;

    -- Resolve the document prefix.

    CASE p_document_type
        WHEN 'quote' THEN
            v_prefix := 'QT';
        WHEN 'job' THEN
            v_prefix := 'JOB';
        WHEN 'invoice' THEN
            v_prefix := 'INV';
        WHEN 'payment' THEN
            v_prefix := 'PAY';
        WHEN 'expense' THEN
            v_prefix := 'EXP';
        ELSE
            RAISE EXCEPTION 'Unsupported document type.';
    END CASE;

    v_year := COALESCE(
        p_year,
        EXTRACT(YEAR FROM CURRENT_DATE)::INTEGER
    );

    IF v_year < 2000 OR v_year > 9999 THEN
        RAISE EXCEPTION 'Invalid document year.';
    END IF;

    -- Atomic increment prevents duplicate numbers
    -- when multiple users generate documents simultaneously.

    INSERT INTO public.document_sequences (
        business_id,
        document_type,
        document_year,
        last_number
    )
    VALUES (
        p_business_id,
        p_document_type,
        v_year,
        1
    )
    ON CONFLICT (
        business_id,
        document_type,
        document_year
    )
    DO UPDATE SET
        last_number = public.document_sequences.last_number + 1
    RETURNING last_number INTO v_number;

    RETURN FORMAT(
        '%s-%s-%s',
        v_prefix,
        v_year,
        LPAD(v_number::TEXT, 4, '0')
    );
END;
$$;

-- Do not allow anonymous users to generate document numbers.

REVOKE ALL ON FUNCTION public.generate_document_number(
    UUID,
    TEXT,
    INTEGER
) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.generate_document_number(
    UUID,
    TEXT,
    INTEGER
) TO authenticated;

-- ------------------------------------------------------------
-- 9. TABLE PRIVILEGES
-- ------------------------------------------------------------

GRANT SELECT, INSERT, UPDATE
ON public.business_settings
TO authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE
ON public.business_vat_rates
TO authenticated;

-- No direct permissions on document_sequences.
-- The SECURITY DEFINER function manages sequence updates.

REVOKE ALL ON public.document_sequences FROM PUBLIC;
REVOKE ALL ON public.document_sequences FROM anon;
REVOKE ALL ON public.document_sequences FROM authenticated;

COMMIT;

-- ============================================================
-- END OF MIGRATION 001
-- ============================================================
