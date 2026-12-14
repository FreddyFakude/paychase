-- PayChase Migration 007: Email and Customer Communication.
-- Apply once, after Migrations 001-006 have been successfully applied.

-- PayChase Migration 007
-- Email delivery, customer communication, invoice reminders and business branding.
-- Database infrastructure only. Resend integration, PDF generation, secure link
-- creation/validation, sending workers and webhook handlers belong in application code.
-- The email worker applies automatic retries after 5 minutes, 30 minutes and 2 hours;
-- it must retry temporary failures only and hold uncertain outcomes for reconciliation.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Business branding and email-copy preference
-- ---------------------------------------------------------------------------

ALTER TABLE public.business_settings
    ADD COLUMN IF NOT EXISTS email_copy_to_business BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS logo_storage_path TEXT,
    ADD COLUMN IF NOT EXISTS brand_primary_color TEXT,
    ADD COLUMN IF NOT EXISTS brand_secondary_color TEXT;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.business_settings'::regclass
          AND conname = 'business_settings_brand_primary_color_check'
    ) THEN
        ALTER TABLE public.business_settings
            ADD CONSTRAINT business_settings_brand_primary_color_check
            CHECK (brand_primary_color IS NULL OR brand_primary_color ~ '^#[0-9A-Fa-f]{6}$');
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.business_settings'::regclass
          AND conname = 'business_settings_brand_secondary_color_check'
    ) THEN
        ALTER TABLE public.business_settings
            ADD CONSTRAINT business_settings_brand_secondary_color_check
            CHECK (brand_secondary_color IS NULL OR brand_secondary_color ~ '^#[0-9A-Fa-f]{6}$');
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.business_settings'::regclass
          AND conname = 'business_settings_logo_storage_path_check'
    ) THEN
        ALTER TABLE public.business_settings
            ADD CONSTRAINT business_settings_logo_storage_path_check
            CHECK (
                logo_storage_path IS NULL
                OR logo_storage_path LIKE business_id::TEXT || '/logo/%'
            );
    END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Business email templates and invoice reminder settings
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.business_email_templates (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL
        REFERENCES public.businesses(id) ON DELETE RESTRICT,
    template_type TEXT NOT NULL,
    greeting TEXT,
    message TEXT,
    signature TEXT,
    subject_template TEXT,
    is_custom BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT business_email_templates_type_check
        CHECK (template_type IN ('quote', 'invoice', 'payment_reminder')),
    CONSTRAINT business_email_templates_business_type_key
        UNIQUE (business_id, template_type),
    CONSTRAINT business_email_templates_business_id_id_key
        UNIQUE (business_id, id)
);

CREATE TABLE IF NOT EXISTS public.invoice_reminder_settings (
    business_id UUID PRIMARY KEY
        REFERENCES public.businesses(id) ON DELETE RESTRICT,
    automatic_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    reminder_days INTEGER[] NOT NULL DEFAULT ARRAY[-3, 0, 3, 7, 14]::INTEGER[],
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT invoice_reminder_settings_days_check
        CHECK (cardinality(reminder_days) BETWEEN 0 AND 20)
);

CREATE TABLE IF NOT EXISTS public.invoice_reminder_overrides (
    business_id UUID NOT NULL,
    invoice_id UUID NOT NULL,
    reminders_paused BOOLEAN NOT NULL DEFAULT FALSE,
    paused_at TIMESTAMPTZ,
    paused_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    pause_reason TEXT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (business_id, invoice_id),
    CONSTRAINT invoice_reminder_overrides_invoice_fk
        FOREIGN KEY (business_id, invoice_id)
        REFERENCES public.invoices (business_id, id) ON DELETE RESTRICT,
    CONSTRAINT invoice_reminder_overrides_pause_state_check
        CHECK (
            (reminders_paused = FALSE AND paused_at IS NULL)
            OR (reminders_paused = TRUE AND paused_at IS NOT NULL)
        )
);

-- ---------------------------------------------------------------------------
-- 3. Email message, attempt and provider-event history
-- ---------------------------------------------------------------------------

-- These composite unique indexes allow tenant-safe foreign keys to public links.
CREATE UNIQUE INDEX IF NOT EXISTS quote_public_links_business_id_id_uidx
    ON public.quote_public_links (business_id, id);
CREATE UNIQUE INDEX IF NOT EXISTS invoice_public_links_business_id_id_uidx
    ON public.invoice_public_links (business_id, id);

ALTER TABLE public.invoice_public_links
    ADD COLUMN IF NOT EXISTS last_viewed_at TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS public.email_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL
        REFERENCES public.businesses(id) ON DELETE RESTRICT,
    customer_id UUID NOT NULL,
    quote_id UUID,
    invoice_id UUID,
    quote_public_link_id UUID,
    invoice_public_link_id UUID,
    email_type TEXT NOT NULL,
    recipient_email TEXT NOT NULL,
    cc_email TEXT,
    reply_to_email TEXT,
    sender_name_snapshot TEXT,
    subject TEXT NOT NULL,
    -- Rendered content is saved once and reused for retries so a later template
    -- edit cannot change the content of an already queued email.
    rendered_html_body TEXT,
    rendered_text_body TEXT,
    rendered_at TIMESTAMPTZ,
    attachment_storage_path TEXT,
    attachment_file_name TEXT,
    attachment_sha256 TEXT,
    status TEXT NOT NULL DEFAULT 'queued',
    provider TEXT NOT NULL DEFAULT 'resend',
    provider_message_id TEXT,
    idempotency_key TEXT NOT NULL,
    scheduled_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    next_attempt_at TIMESTAMPTZ,
    sent_at TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    failed_at TIMESTAMPTZ,
    failure_reason TEXT,
    attempt_count INTEGER NOT NULL DEFAULT 0,
    is_transactional BOOLEAN NOT NULL DEFAULT TRUE,
    metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT email_messages_type_check
        CHECK (email_type IN ('quote', 'invoice', 'payment_reminder', 'marketing')),
    CONSTRAINT email_messages_status_check
        CHECK (status IN ('queued', 'sending', 'sent', 'delivered', 'bounced', 'complained', 'failed', 'cancelled', 'unknown')),
    CONSTRAINT email_messages_recipient_check
        CHECK (length(trim(recipient_email)) > 3),
    CONSTRAINT email_messages_attempt_count_check CHECK (attempt_count >= 0),
    CONSTRAINT email_messages_idempotency_key_check CHECK (length(trim(idempotency_key)) > 0),
    CONSTRAINT email_messages_transactional_check
        CHECK (
            (email_type = 'marketing' AND is_transactional = FALSE)
            OR (email_type <> 'marketing' AND is_transactional = TRUE)
        ),
    CONSTRAINT email_messages_document_check
        CHECK (
            (email_type = 'quote'
                AND quote_id IS NOT NULL AND quote_public_link_id IS NOT NULL
                AND invoice_id IS NULL AND invoice_public_link_id IS NULL)
            OR (email_type IN ('invoice', 'payment_reminder')
                AND invoice_id IS NOT NULL AND invoice_public_link_id IS NOT NULL
                AND quote_id IS NULL AND quote_public_link_id IS NULL)
            OR (email_type = 'marketing'
                AND quote_id IS NULL AND quote_public_link_id IS NULL
                AND invoice_id IS NULL AND invoice_public_link_id IS NULL)
        ),
    CONSTRAINT email_messages_attachment_snapshot_check
        CHECK (
            (attachment_storage_path IS NULL AND attachment_file_name IS NULL AND attachment_sha256 IS NULL)
            OR (
                attachment_storage_path IS NOT NULL
                AND attachment_file_name IS NOT NULL
                AND attachment_sha256 ~ '^[0-9a-f]{64}$'
                AND attachment_storage_path LIKE (business_id::TEXT || '/' || id::TEXT || '/%')
            )
        ),
    CONSTRAINT email_messages_rendered_snapshot_check
        CHECK (
            rendered_at IS NULL
            OR (
                rendered_html_body IS NOT NULL
                AND rendered_text_body IS NOT NULL
                AND (
                    (email_type IN ('quote', 'invoice') AND attachment_storage_path IS NOT NULL)
                    OR email_type IN ('payment_reminder', 'marketing')
                )
            )
        ),
    CONSTRAINT email_messages_business_id_id_key UNIQUE (business_id, id),
    CONSTRAINT email_messages_business_idempotency_key UNIQUE (business_id, idempotency_key),
    CONSTRAINT email_messages_customer_fk
        FOREIGN KEY (business_id, customer_id)
        REFERENCES public.customers (business_id, id) ON DELETE RESTRICT,
    CONSTRAINT email_messages_quote_fk
        FOREIGN KEY (business_id, quote_id)
        REFERENCES public.quotes (business_id, id) ON DELETE RESTRICT,
    CONSTRAINT email_messages_invoice_fk
        FOREIGN KEY (business_id, invoice_id)
        REFERENCES public.invoices (business_id, id) ON DELETE RESTRICT,
    CONSTRAINT email_messages_quote_link_fk
        FOREIGN KEY (business_id, quote_public_link_id)
        REFERENCES public.quote_public_links (business_id, id) ON DELETE RESTRICT,
    CONSTRAINT email_messages_invoice_link_fk
        FOREIGN KEY (business_id, invoice_public_link_id)
        REFERENCES public.invoice_public_links (business_id, id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS email_messages_business_created_idx
    ON public.email_messages (business_id, created_at DESC);
CREATE INDEX IF NOT EXISTS email_messages_customer_created_idx
    ON public.email_messages (business_id, customer_id, created_at DESC);
CREATE INDEX IF NOT EXISTS email_messages_status_next_attempt_idx
    ON public.email_messages (status, next_attempt_at)
    WHERE status IN ('queued', 'sending', 'failed', 'unknown');
CREATE INDEX IF NOT EXISTS email_messages_quote_idx
    ON public.email_messages (business_id, quote_id)
    WHERE quote_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS email_messages_invoice_idx
    ON public.email_messages (business_id, invoice_id)
    WHERE invoice_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS email_messages_provider_message_idx
    ON public.email_messages (provider, provider_message_id)
    WHERE provider_message_id IS NOT NULL;

-- Rendered PDF attachments are retained privately so retries resend the same
-- document snapshot. Only trusted server-side workers use this bucket.
INSERT INTO storage.buckets (
    id, name, public, file_size_limit, allowed_mime_types
)
VALUES (
    'paychase-email-attachments',
    'paychase-email-attachments',
    FALSE,
    20971520,
    ARRAY['application/pdf']
)
ON CONFLICT (id) DO UPDATE
SET public = FALSE,
    file_size_limit = 20971520,
    allowed_mime_types = ARRAY['application/pdf'];

CREATE OR REPLACE FUNCTION public.paychase_validate_email_message_customer()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
    document_customer_id UUID;
    linked_document_id UUID;
BEGIN
    IF NEW.quote_id IS NOT NULL THEN
        SELECT customer_id INTO document_customer_id
        FROM public.quotes
        WHERE business_id = NEW.business_id AND id = NEW.quote_id;

        SELECT quote_id INTO linked_document_id
        FROM public.quote_public_links
        WHERE business_id = NEW.business_id AND id = NEW.quote_public_link_id;
    ELSIF NEW.invoice_id IS NOT NULL THEN
        SELECT customer_id INTO document_customer_id
        FROM public.invoices
        WHERE business_id = NEW.business_id AND id = NEW.invoice_id;

        SELECT invoice_id INTO linked_document_id
        FROM public.invoice_public_links
        WHERE business_id = NEW.business_id AND id = NEW.invoice_public_link_id;
    END IF;

    IF document_customer_id IS NOT NULL AND document_customer_id <> NEW.customer_id THEN
        RAISE EXCEPTION 'Email customer must match the linked document customer';
    END IF;

    IF NEW.quote_id IS NOT NULL AND linked_document_id IS DISTINCT FROM NEW.quote_id THEN
        RAISE EXCEPTION 'Quotation email link must belong to the linked quotation';
    END IF;

    IF NEW.invoice_id IS NOT NULL AND linked_document_id IS DISTINCT FROM NEW.invoice_id THEN
        RAISE EXCEPTION 'Invoice email link must belong to the linked invoice';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.paychase_validate_email_message_customer()
FROM PUBLIC, anon, authenticated;

CREATE TRIGGER email_messages_validate_customer
BEFORE INSERT OR UPDATE OF
    business_id,
    customer_id,
    quote_id,
    invoice_id,
    quote_public_link_id,
    invoice_public_link_id
ON public.email_messages
FOR EACH ROW EXECUTE FUNCTION public.paychase_validate_email_message_customer();

CREATE OR REPLACE FUNCTION public.paychase_protect_rendered_email_snapshot()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
    IF OLD.rendered_at IS NOT NULL AND (
        NEW.email_type IS DISTINCT FROM OLD.email_type
        OR NEW.customer_id IS DISTINCT FROM OLD.customer_id
        OR NEW.quote_id IS DISTINCT FROM OLD.quote_id
        OR NEW.invoice_id IS DISTINCT FROM OLD.invoice_id
        OR NEW.quote_public_link_id IS DISTINCT FROM OLD.quote_public_link_id
        OR NEW.invoice_public_link_id IS DISTINCT FROM OLD.invoice_public_link_id
        OR NEW.recipient_email IS DISTINCT FROM OLD.recipient_email
        OR NEW.cc_email IS DISTINCT FROM OLD.cc_email
        OR NEW.reply_to_email IS DISTINCT FROM OLD.reply_to_email
        OR NEW.sender_name_snapshot IS DISTINCT FROM OLD.sender_name_snapshot
        OR NEW.subject IS DISTINCT FROM OLD.subject
        OR NEW.rendered_html_body IS DISTINCT FROM OLD.rendered_html_body
        OR NEW.rendered_text_body IS DISTINCT FROM OLD.rendered_text_body
        OR NEW.rendered_at IS DISTINCT FROM OLD.rendered_at
        OR NEW.attachment_storage_path IS DISTINCT FROM OLD.attachment_storage_path
        OR NEW.attachment_file_name IS DISTINCT FROM OLD.attachment_file_name
        OR NEW.attachment_sha256 IS DISTINCT FROM OLD.attachment_sha256
    ) THEN
        RAISE EXCEPTION 'A rendered email snapshot cannot be changed; create a new email message instead';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.paychase_protect_rendered_email_snapshot()
FROM PUBLIC, anon, authenticated;

CREATE TRIGGER email_messages_protect_rendered_snapshot
BEFORE UPDATE ON public.email_messages
FOR EACH ROW EXECUTE FUNCTION public.paychase_protect_rendered_email_snapshot();

CREATE TABLE IF NOT EXISTS public.email_attempts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    email_message_id UUID NOT NULL,
    attempt_number INTEGER NOT NULL,
    provider TEXT NOT NULL,
    status TEXT NOT NULL,
    provider_message_id TEXT,
    failure_code TEXT,
    failure_reason TEXT,
    is_temporary_failure BOOLEAN NOT NULL DEFAULT FALSE,
    attempted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMPTZ,
    metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
    CONSTRAINT email_attempts_number_check CHECK (attempt_number > 0),
    CONSTRAINT email_attempts_status_check
        CHECK (status IN ('sending', 'accepted', 'delivered', 'temporary_failure', 'permanent_failure', 'unknown')),
    CONSTRAINT email_attempts_message_number_key UNIQUE (email_message_id, attempt_number),
    CONSTRAINT email_attempts_message_fk
        FOREIGN KEY (business_id, email_message_id)
        REFERENCES public.email_messages (business_id, id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS email_attempts_business_attempted_idx
    ON public.email_attempts (business_id, attempted_at DESC);

CREATE TABLE IF NOT EXISTS public.email_provider_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID,
    email_message_id UUID,
    provider TEXT NOT NULL,
    provider_event_id TEXT,
    provider_message_id TEXT,
    event_type TEXT NOT NULL,
    payload JSONB NOT NULL DEFAULT '{}'::JSONB,
    received_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    processed_at TIMESTAMPTZ,
    processing_error TEXT,
    CONSTRAINT email_provider_events_message_pair_check
        CHECK ((business_id IS NULL AND email_message_id IS NULL)
            OR (business_id IS NOT NULL AND email_message_id IS NOT NULL)),
    CONSTRAINT email_provider_events_business_fk
        FOREIGN KEY (business_id)
        REFERENCES public.businesses (id) ON DELETE RESTRICT,
    CONSTRAINT email_provider_events_message_fk
        FOREIGN KEY (business_id, email_message_id)
        REFERENCES public.email_messages (business_id, id) ON DELETE RESTRICT
);

CREATE UNIQUE INDEX IF NOT EXISTS email_provider_events_provider_event_uidx
    ON public.email_provider_events (provider, provider_event_id)
    WHERE provider_event_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS email_provider_events_message_idx
    ON public.email_provider_events (business_id, email_message_id, received_at DESC);
CREATE INDEX IF NOT EXISTS email_provider_events_provider_message_idx
    ON public.email_provider_events (provider, provider_message_id)
    WHERE provider_message_id IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 4. Scheduled reminder jobs
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.invoice_reminder_jobs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    invoice_id UUID NOT NULL,
    invoice_due_date DATE NOT NULL,
    reminder_offset_days INTEGER NOT NULL,
    scheduled_for TIMESTAMPTZ NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending',
    email_message_id UUID,
    processed_at TIMESTAMPTZ,
    skip_reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT invoice_reminder_jobs_status_check
        CHECK (status IN ('pending', 'queued', 'sent', 'skipped', 'failed', 'cancelled')),
    CONSTRAINT invoice_reminder_jobs_unique_schedule
        UNIQUE (business_id, invoice_id, invoice_due_date, reminder_offset_days),
    CONSTRAINT invoice_reminder_jobs_invoice_fk
        FOREIGN KEY (business_id, invoice_id)
        REFERENCES public.invoices (business_id, id) ON DELETE RESTRICT,
    CONSTRAINT invoice_reminder_jobs_email_fk
        FOREIGN KEY (business_id, email_message_id)
        REFERENCES public.email_messages (business_id, id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS invoice_reminder_jobs_due_idx
    ON public.invoice_reminder_jobs (scheduled_for)
    WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS invoice_reminder_jobs_business_invoice_idx
    ON public.invoice_reminder_jobs (business_id, invoice_id);

-- Uses the same allocation-minus-refund calculation as invoice payment reconciliation.
CREATE OR REPLACE VIEW public.invoice_payment_balances
WITH (security_invoker = TRUE)
AS
WITH allocated AS (
    SELECT
        pa.business_id,
        pa.invoice_id,
        SUM(pa.amount_cents)::BIGINT AS gross_allocated_cents
    FROM public.payment_allocations AS pa
    JOIN public.payments AS p
      ON p.business_id = pa.business_id
     AND p.id = pa.payment_id
    WHERE p.status = 'recorded'
    GROUP BY pa.business_id, pa.invoice_id
),
adjusted AS (
    SELECT
        pa.business_id,
        pa.invoice_id,
        SUM(paa.amount_cents)::BIGINT AS adjusted_allocated_cents
    FROM public.payment_adjustment_allocations AS paa
    JOIN public.payment_allocations AS pa
      ON pa.business_id = paa.business_id
     AND pa.id = paa.payment_allocation_id
    JOIN public.payments AS p
      ON p.business_id = pa.business_id
     AND p.id = pa.payment_id
    WHERE p.status = 'recorded'
    GROUP BY pa.business_id, pa.invoice_id
),
balances AS (
    SELECT
        i.business_id,
        i.id AS invoice_id,
        i.total_cents,
        GREATEST(
            COALESCE(a.gross_allocated_cents, 0)
            - COALESCE(r.adjusted_allocated_cents, 0),
            0
        )::BIGINT AS net_paid_cents
    FROM public.invoices AS i
    LEFT JOIN allocated AS a
      ON a.business_id = i.business_id AND a.invoice_id = i.id
    LEFT JOIN adjusted AS r
      ON r.business_id = i.business_id AND r.invoice_id = i.id
)
SELECT
    business_id,
    invoice_id,
    total_cents,
    net_paid_cents,
    GREATEST(total_cents - net_paid_cents, 0)::BIGINT AS outstanding_cents
FROM balances;

-- ---------------------------------------------------------------------------
-- 5. Customer marketing preferences, consent history and unsubscribe tokens
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.customer_email_preferences (
    business_id UUID NOT NULL,
    customer_id UUID NOT NULL,
    marketing_opt_in BOOLEAN NOT NULL DEFAULT FALSE,
    consent_recorded_at TIMESTAMPTZ,
    consent_source TEXT,
    unsubscribed_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (business_id, customer_id),
    CONSTRAINT customer_email_preferences_customer_fk
        FOREIGN KEY (business_id, customer_id)
        REFERENCES public.customers (business_id, id) ON DELETE RESTRICT,
    CONSTRAINT customer_email_preferences_consent_check
        CHECK (marketing_opt_in = FALSE OR consent_recorded_at IS NOT NULL)
);

CREATE TABLE IF NOT EXISTS public.customer_email_consent_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    customer_id UUID NOT NULL,
    event_type TEXT NOT NULL,
    source TEXT NOT NULL,
    evidence JSONB NOT NULL DEFAULT '{}'::JSONB,
    actor_user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT customer_email_consent_event_type_check
        CHECK (event_type IN ('marketing_opt_in', 'marketing_opt_out', 'unsubscribe', 'resubscribe')),
    CONSTRAINT customer_email_consent_customer_fk
        FOREIGN KEY (business_id, customer_id)
        REFERENCES public.customers (business_id, id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS customer_email_consent_customer_idx
    ON public.customer_email_consent_events (business_id, customer_id, occurred_at DESC);

CREATE TABLE IF NOT EXISTS public.customer_email_unsubscribe_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL,
    customer_id UUID NOT NULL,
    token_hash TEXT NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    used_at TIMESTAMPTZ,
    revoked_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT customer_email_unsubscribe_token_hash_check
        CHECK (token_hash ~ '^[0-9a-f]{64}$'),
    CONSTRAINT customer_email_unsubscribe_token_hash_key UNIQUE (token_hash),
    CONSTRAINT customer_email_unsubscribe_customer_fk
        FOREIGN KEY (business_id, customer_id)
        REFERENCES public.customers (business_id, id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS customer_email_unsubscribe_active_idx
    ON public.customer_email_unsubscribe_tokens (expires_at)
    WHERE used_at IS NULL AND revoked_at IS NULL;

CREATE OR REPLACE FUNCTION public.paychase_set_customer_marketing_preference(
    p_business_id UUID,
    p_customer_id UUID,
    p_marketing_opt_in BOOLEAN,
    p_source TEXT,
    p_evidence JSONB DEFAULT '{}'::JSONB
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    consent_event TEXT;
    prior_unsubscribed_at TIMESTAMPTZ;
BEGIN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(
            p_business_id,
            ARRAY['owner', 'admin', 'staff']::TEXT[]
       ) THEN
        RAISE EXCEPTION 'Not authorised to update this customer email preference';
    END IF;

    IF p_source IS NULL OR length(trim(p_source)) = 0 THEN
        RAISE EXCEPTION 'A consent source is required';
    END IF;

    SELECT unsubscribed_at
    INTO prior_unsubscribed_at
    FROM public.customer_email_preferences
    WHERE business_id = p_business_id
      AND customer_id = p_customer_id
    FOR UPDATE;

    consent_event := CASE
        WHEN p_marketing_opt_in AND prior_unsubscribed_at IS NOT NULL THEN 'resubscribe'
        WHEN p_marketing_opt_in THEN 'marketing_opt_in'
        ELSE 'marketing_opt_out'
    END;

    INSERT INTO public.customer_email_preferences (
        business_id, customer_id, marketing_opt_in,
        consent_recorded_at, consent_source, unsubscribed_at
    )
    VALUES (
        p_business_id, p_customer_id, p_marketing_opt_in,
        CASE WHEN p_marketing_opt_in THEN NOW() ELSE NULL END,
        CASE WHEN p_marketing_opt_in THEN p_source ELSE NULL END,
        CASE WHEN p_marketing_opt_in THEN NULL ELSE NOW() END
    )
    ON CONFLICT (business_id, customer_id) DO UPDATE
    SET marketing_opt_in = EXCLUDED.marketing_opt_in,
        consent_recorded_at = EXCLUDED.consent_recorded_at,
        consent_source = EXCLUDED.consent_source,
        unsubscribed_at = EXCLUDED.unsubscribed_at,
        updated_at = NOW();

    INSERT INTO public.customer_email_consent_events (
        business_id, customer_id, event_type, source, evidence, actor_user_id
    )
    VALUES (
        p_business_id, p_customer_id, consent_event, p_source,
        COALESCE(p_evidence, '{}'::JSONB), auth.uid()
    );
END;
$$;

REVOKE ALL ON FUNCTION public.paychase_set_customer_marketing_preference(UUID, UUID, BOOLEAN, TEXT, JSONB)
FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.paychase_set_customer_marketing_preference(UUID, UUID, BOOLEAN, TEXT, JSONB)
TO authenticated;

-- ---------------------------------------------------------------------------
-- 6. Seed defaults for existing businesses and future businesses
-- ---------------------------------------------------------------------------

INSERT INTO public.business_email_templates (
    business_id, template_type, greeting, message, signature, subject_template
)
SELECT b.id, t.template_type, t.greeting, t.message, t.signature, t.subject_template
FROM public.businesses AS b
CROSS JOIN (VALUES
    (
        'quote',
        'Hello {{customer_name}},',
        'Please find quotation {{quote_number}} attached. You can review the quotation and respond using the secure link below.',
        E'Regards,\n{{business_name}}',
        'Quotation {{quote_number}} from {{business_name}}'
    ),
    (
        'invoice',
        'Hello {{customer_name}},',
        'Please find invoice {{invoice_number}} attached. You can view the invoice and payment instructions using the secure link below.',
        E'Regards,\n{{business_name}}',
        'Invoice {{invoice_number}} from {{business_name}}'
    ),
    (
        'payment_reminder',
        'Hello {{customer_name}},',
        'This is a friendly reminder that invoice {{invoice_number}} has an outstanding balance of {{outstanding_balance}} due on {{due_date}}.',
        E'Regards,\n{{business_name}}',
        'Payment reminder for invoice {{invoice_number}}'
    )
) AS t(template_type, greeting, message, signature, subject_template)
ON CONFLICT (business_id, template_type) DO NOTHING;

INSERT INTO public.invoice_reminder_settings (business_id)
SELECT id FROM public.businesses
ON CONFLICT (business_id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.paychase_create_business_email_defaults()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    INSERT INTO public.business_email_templates (
        business_id, template_type, greeting, message, signature, subject_template
    )
    VALUES
        (NEW.id, 'quote', 'Hello {{customer_name}},',
         'Please find quotation {{quote_number}} attached. You can review the quotation and respond using the secure link below.',
         E'Regards,\n{{business_name}}', 'Quotation {{quote_number}} from {{business_name}}'),
        (NEW.id, 'invoice', 'Hello {{customer_name}},',
         'Please find invoice {{invoice_number}} attached. You can view the invoice and payment instructions using the secure link below.',
         E'Regards,\n{{business_name}}', 'Invoice {{invoice_number}} from {{business_name}}'),
        (NEW.id, 'payment_reminder', 'Hello {{customer_name}},',
         'This is a friendly reminder that invoice {{invoice_number}} has an outstanding balance of {{outstanding_balance}} due on {{due_date}}.',
         E'Regards,\n{{business_name}}', 'Payment reminder for invoice {{invoice_number}}')
    ON CONFLICT (business_id, template_type) DO NOTHING;

    INSERT INTO public.invoice_reminder_settings (business_id)
    VALUES (NEW.id)
    ON CONFLICT (business_id) DO NOTHING;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.paychase_create_business_email_defaults()
FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS businesses_create_email_defaults ON public.businesses;
CREATE TRIGGER businesses_create_email_defaults
AFTER INSERT ON public.businesses
FOR EACH ROW
EXECUTE FUNCTION public.paychase_create_business_email_defaults();

-- ---------------------------------------------------------------------------
-- 7. updated_at triggers
-- ---------------------------------------------------------------------------

DROP TRIGGER IF EXISTS business_email_templates_updated_at ON public.business_email_templates;
CREATE TRIGGER business_email_templates_updated_at
BEFORE UPDATE ON public.business_email_templates
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS invoice_reminder_settings_updated_at ON public.invoice_reminder_settings;
CREATE TRIGGER invoice_reminder_settings_updated_at
BEFORE UPDATE ON public.invoice_reminder_settings
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS invoice_reminder_overrides_updated_at ON public.invoice_reminder_overrides;
CREATE TRIGGER invoice_reminder_overrides_updated_at
BEFORE UPDATE ON public.invoice_reminder_overrides
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS customer_email_preferences_updated_at ON public.customer_email_preferences;
CREATE TRIGGER customer_email_preferences_updated_at
BEFORE UPDATE ON public.customer_email_preferences
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 8. Row-level security and explicit table privileges
-- ---------------------------------------------------------------------------

ALTER TABLE public.business_email_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoice_reminder_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoice_reminder_overrides ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.email_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.email_attempts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.email_provider_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoice_reminder_jobs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_email_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_email_consent_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_email_unsubscribe_tokens ENABLE ROW LEVEL SECURITY;

REVOKE ALL PRIVILEGES ON TABLE
    public.business_email_templates,
    public.invoice_reminder_settings,
    public.invoice_reminder_overrides,
    public.email_messages,
    public.email_attempts,
    public.email_provider_events,
    public.invoice_reminder_jobs,
    public.customer_email_preferences,
    public.customer_email_consent_events,
    public.customer_email_unsubscribe_tokens
FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE ON public.business_email_templates TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.invoice_reminder_settings TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.invoice_reminder_overrides TO authenticated;
GRANT SELECT ON public.email_messages TO authenticated;
GRANT SELECT ON public.email_attempts TO authenticated;
GRANT SELECT ON public.invoice_reminder_jobs TO authenticated;
GRANT SELECT ON public.customer_email_preferences TO authenticated;
GRANT SELECT ON public.customer_email_consent_events TO authenticated;
REVOKE ALL PRIVILEGES ON public.invoice_payment_balances FROM anon, authenticated;
GRANT SELECT ON public.invoice_payment_balances TO authenticated;

GRANT ALL PRIVILEGES ON TABLE
    public.business_email_templates,
    public.invoice_reminder_settings,
    public.invoice_reminder_overrides,
    public.email_messages,
    public.email_attempts,
    public.email_provider_events,
    public.invoice_reminder_jobs,
    public.customer_email_preferences,
    public.customer_email_consent_events,
    public.customer_email_unsubscribe_tokens
TO service_role;

CREATE POLICY business_email_templates_member_read
ON public.business_email_templates FOR SELECT TO authenticated
USING (public.is_business_member(business_id));

CREATE POLICY business_email_templates_admin_manage
ON public.business_email_templates FOR ALL TO authenticated
USING (public.has_business_role(business_id, ARRAY['owner', 'admin']::TEXT[]))
WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']::TEXT[]));

CREATE POLICY invoice_reminder_settings_member_read
ON public.invoice_reminder_settings FOR SELECT TO authenticated
USING (public.is_business_member(business_id));

CREATE POLICY invoice_reminder_settings_admin_manage
ON public.invoice_reminder_settings FOR ALL TO authenticated
USING (public.has_business_role(business_id, ARRAY['owner', 'admin']::TEXT[]))
WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']::TEXT[]));

CREATE POLICY invoice_reminder_overrides_member_read
ON public.invoice_reminder_overrides FOR SELECT TO authenticated
USING (public.is_business_member(business_id));

CREATE POLICY invoice_reminder_overrides_staff_manage
ON public.invoice_reminder_overrides FOR ALL TO authenticated
USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'staff']::TEXT[]))
WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin', 'staff']::TEXT[]));

CREATE POLICY email_messages_member_read
ON public.email_messages FOR SELECT TO authenticated
USING (public.is_business_member(business_id));

CREATE POLICY email_attempts_member_read
ON public.email_attempts FOR SELECT TO authenticated
USING (public.is_business_member(business_id));

CREATE POLICY invoice_reminder_jobs_member_read
ON public.invoice_reminder_jobs FOR SELECT TO authenticated
USING (public.is_business_member(business_id));

CREATE POLICY customer_email_preferences_member_read
ON public.customer_email_preferences FOR SELECT TO authenticated
USING (public.is_business_member(business_id));

CREATE POLICY customer_email_consent_member_read
ON public.customer_email_consent_events FOR SELECT TO authenticated
USING (public.is_business_member(business_id));

-- Provider events and unsubscribe tokens intentionally have no authenticated
-- policies. Trusted server-side code uses the service_role key for these tasks.

-- ---------------------------------------------------------------------------
-- 9. Private business-branding storage bucket
-- ---------------------------------------------------------------------------

INSERT INTO storage.buckets (
    id, name, public, file_size_limit, allowed_mime_types
)
VALUES (
    'paychase-business-branding',
    'paychase-business-branding',
    FALSE,
    5242880,
    ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE
SET public = FALSE,
    file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp'];

DROP POLICY IF EXISTS paychase_business_branding_member_read ON storage.objects;
CREATE POLICY paychase_business_branding_member_read
ON storage.objects FOR SELECT TO authenticated
USING (
    bucket_id = 'paychase-business-branding'
    AND (storage.foldername(name))[2] = 'logo'
    AND public.is_business_member(((storage.foldername(name))[1])::UUID)
);

DROP POLICY IF EXISTS paychase_business_branding_admin_insert ON storage.objects;
CREATE POLICY paychase_business_branding_admin_insert
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (
    bucket_id = 'paychase-business-branding'
    AND (storage.foldername(name))[2] = 'logo'
    AND public.has_business_role(
        ((storage.foldername(name))[1])::UUID,
        ARRAY['owner', 'admin']::TEXT[]
    )
);

DROP POLICY IF EXISTS paychase_business_branding_admin_update ON storage.objects;
CREATE POLICY paychase_business_branding_admin_update
ON storage.objects FOR UPDATE TO authenticated
USING (
    bucket_id = 'paychase-business-branding'
    AND (storage.foldername(name))[2] = 'logo'
    AND public.has_business_role(
        ((storage.foldername(name))[1])::UUID,
        ARRAY['owner', 'admin']::TEXT[]
    )
)
WITH CHECK (
    bucket_id = 'paychase-business-branding'
    AND (storage.foldername(name))[2] = 'logo'
    AND public.has_business_role(
        ((storage.foldername(name))[1])::UUID,
        ARRAY['owner', 'admin']::TEXT[]
    )
);

DROP POLICY IF EXISTS paychase_business_branding_admin_delete ON storage.objects;
CREATE POLICY paychase_business_branding_admin_delete
ON storage.objects FOR DELETE TO authenticated
USING (
    bucket_id = 'paychase-business-branding'
    AND (storage.foldername(name))[2] = 'logo'
    AND public.has_business_role(
        ((storage.foldername(name))[1])::UUID,
        ARRAY['owner', 'admin']::TEXT[]
    )
);

-- ---------------------------------------------------------------------------
-- 10. Restrict invoice public links to trusted server-side access
-- ---------------------------------------------------------------------------

REVOKE ALL PRIVILEGES
ON TABLE public.invoice_public_links
FROM anon, authenticated;

-- Commit the complete Migration 007 changes.
COMMIT;
