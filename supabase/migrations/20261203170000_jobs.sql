
-- ============================================================
-- PAYCHASE
-- MIGRATION 003: JOBS
-- Date: 2026-12-03
--
-- Creates:
--   1. jobs
--   2. job_assignees
--   3. job_attachments
--   4. job_events
--
-- Also creates:
--   - Secure job numbering
--   - Quotation validation and revision tracking
--   - Job identity protection
--   - Completion timestamp management
--   - Assignment membership validation
--   - Automatic activity logging
--   - Row Level Security policies
--   - Private Supabase Storage bucket and policies
--
-- Invoice relationships will be added in the invoice migration.
-- ============================================================


-- ============================================================
-- 1. JOBS TABLE
-- ============================================================

CREATE TABLE public.jobs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL
        REFERENCES public.businesses(id) ON DELETE CASCADE,

    customer_id UUID NOT NULL,

    created_by UUID NOT NULL
        REFERENCES auth.users(id),

    job_number TEXT NOT NULL,

    quote_id UUID NULL,

    source_quote_root_id UUID NULL,

    title TEXT NOT NULL,
    description TEXT NULL,

    status TEXT NOT NULL DEFAULT 'scheduled',

    priority TEXT NOT NULL DEFAULT 'normal',

    scheduled_start_date DATE NULL,
    due_date DATE NULL,
    completed_at TIMESTAMPTZ NULL,

    location_name TEXT NULL,
    address_line_1 TEXT NULL,
    address_line_2 TEXT NULL,
    suburb TEXT NULL,
    city TEXT NULL,
    province TEXT NULL,
    postal_code TEXT NULL,

    notes TEXT NULL,

    archived_at TIMESTAMPTZ NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT jobs_title_not_empty
        CHECK (length(trim(title)) > 0),

    CONSTRAINT jobs_status_check
        CHECK (
            status IN (
                'scheduled',
                'in_progress',
                'on_hold',
                'completed',
                'cancelled'
            )
        ),

    CONSTRAINT jobs_priority_check
        CHECK (
            priority IN (
                'low',
                'normal',
                'high',
                'urgent'
            )
        ),

    CONSTRAINT jobs_valid_dates_check
        CHECK (
            due_date IS NULL
            OR scheduled_start_date IS NULL
            OR due_date >= scheduled_start_date
        ),

    CONSTRAINT jobs_completed_at_check
        CHECK (
            (status = 'completed' AND completed_at IS NOT NULL)
            OR
            (status <> 'completed' AND completed_at IS NULL)
        ),

    CONSTRAINT jobs_customer_business_fk
        FOREIGN KEY (business_id, customer_id)
        REFERENCES public.customers (business_id, id),

    CONSTRAINT jobs_quote_business_fk
        FOREIGN KEY (business_id, quote_id)
        REFERENCES public.quotes (business_id, id),

    CONSTRAINT jobs_quote_root_business_fk
        FOREIGN KEY (business_id, source_quote_root_id)
        REFERENCES public.quotes (business_id, id),

    CONSTRAINT jobs_business_job_number_unique
        UNIQUE (business_id, job_number)
);


-- Supports composite foreign keys from related job tables.
CREATE UNIQUE INDEX jobs_business_id_id_unique
    ON public.jobs (business_id, id);


-- Only one job can originate from a quotation root.
CREATE UNIQUE INDEX jobs_source_quote_root_unique
    ON public.jobs (business_id, source_quote_root_id)
    WHERE source_quote_root_id IS NOT NULL;


CREATE INDEX jobs_business_idx
    ON public.jobs (business_id);

CREATE INDEX jobs_customer_idx
    ON public.jobs (business_id, customer_id);

CREATE INDEX jobs_status_idx
    ON public.jobs (business_id, status);

CREATE INDEX jobs_priority_idx
    ON public.jobs (business_id, priority);

CREATE INDEX jobs_start_date_idx
    ON public.jobs (business_id, scheduled_start_date);

CREATE INDEX jobs_due_date_idx
    ON public.jobs (business_id, due_date);

CREATE INDEX jobs_created_at_idx
    ON public.jobs (business_id, created_at DESC);


-- ============================================================
-- 2. JOB ASSIGNEES TABLE
-- ============================================================

CREATE TABLE public.job_assignees (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,

    job_id UUID NOT NULL,

    assigned_user_id UUID NOT NULL
        REFERENCES auth.users(id) ON DELETE CASCADE,

    assigned_by UUID NULL
        REFERENCES auth.users(id) ON DELETE SET NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT job_assignees_unique
        UNIQUE (business_id, job_id, assigned_user_id),

    CONSTRAINT job_assignees_job_business_fk
        FOREIGN KEY (business_id, job_id)
        REFERENCES public.jobs (business_id, id)
        ON DELETE CASCADE
);


CREATE INDEX job_assignees_user_idx
    ON public.job_assignees (business_id, assigned_user_id);

CREATE INDEX job_assignees_job_idx
    ON public.job_assignees (business_id, job_id);


-- ============================================================
-- 3. JOB ATTACHMENTS TABLE
-- ============================================================

CREATE TABLE public.job_attachments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,

    job_id UUID NOT NULL,

    uploaded_by UUID NOT NULL
        REFERENCES auth.users(id),

    category TEXT NOT NULL DEFAULT 'other',

    file_name TEXT NOT NULL,

    storage_path TEXT NOT NULL,

    mime_type TEXT NOT NULL,

    file_size_bytes BIGINT NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT job_attachments_category_check
        CHECK (
            category IN (
                'photo',
                'receipt',
                'document',
                'other'
            )
        ),

    CONSTRAINT job_attachments_file_size_check
        CHECK (
            file_size_bytes > 0
            AND file_size_bytes <= 20971520
        ),

    CONSTRAINT job_attachments_file_name_check
        CHECK (length(trim(file_name)) > 0),

    CONSTRAINT job_attachments_storage_path_check
        CHECK (
            storage_path LIKE (
                business_id::TEXT
                || '/'
                || job_id::TEXT
                || '/%'
            )
        ),

    CONSTRAINT job_attachments_storage_path_unique
        UNIQUE (business_id, storage_path),

    CONSTRAINT job_attachments_job_business_fk
        FOREIGN KEY (business_id, job_id)
        REFERENCES public.jobs (business_id, id)
        ON DELETE CASCADE
);


CREATE INDEX job_attachments_job_idx
    ON public.job_attachments (business_id, job_id);


-- ============================================================
-- 4. JOB EVENTS TABLE
-- ============================================================

CREATE TABLE public.job_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    business_id UUID NOT NULL,

    job_id UUID NOT NULL,

    actor_user_id UUID NULL
        REFERENCES auth.users(id) ON DELETE SET NULL,

    actor_type TEXT NOT NULL DEFAULT 'user',

    event_type TEXT NOT NULL,

    description TEXT NULL,

    metadata JSONB NOT NULL DEFAULT '{}'::JSONB,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT job_events_actor_type_check
        CHECK (actor_type IN ('user', 'system')),

    CONSTRAINT job_events_type_not_empty
        CHECK (length(trim(event_type)) > 0),

    CONSTRAINT job_events_job_business_fk
        FOREIGN KEY (business_id, job_id)
        REFERENCES public.jobs (business_id, id)
        ON DELETE CASCADE
);


CREATE INDEX job_events_job_idx
    ON public.job_events (
        business_id,
        job_id,
        created_at DESC
    );


-- ============================================================
-- 5. JOB NUMBERING AND QUOTATION VALIDATION
-- ============================================================

CREATE OR REPLACE FUNCTION public.paychase_prepare_job()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_quote_customer_id UUID;
    v_quote_status TEXT;
    v_quote_root_id UUID;
BEGIN

    NEW.created_by := COALESCE(
        NEW.created_by,
        auth.uid()
    );

    NEW.job_number := public.generate_document_number(
        NEW.business_id,
        'job'
    );

    -- A manually created job does not require a quotation.
    IF NEW.quote_id IS NULL THEN

        NEW.source_quote_root_id := NULL;

    ELSE

        SELECT
            q.customer_id,
            q.status
        INTO
            v_quote_customer_id,
            v_quote_status
        FROM public.quotes q
        WHERE q.id = NEW.quote_id
          AND q.business_id = NEW.business_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION
                'The selected quotation does not belong to this business.';
        END IF;

        IF v_quote_status NOT IN ('approved', 'converted') THEN
            RAISE EXCEPTION
                'Only approved or converted quotations can be linked to jobs.';
        END IF;

        IF NEW.customer_id <> v_quote_customer_id THEN
            RAISE EXCEPTION
                'The job customer must match the quotation customer.';
        END IF;

        -- Follow the quotation revision chain to its original quotation.
        WITH RECURSIVE quote_chain AS (
            SELECT
                q.id,
                q.revision_of_quote_id,
                ARRAY[q.id] AS visited_ids
            FROM public.quotes q
            WHERE q.id = NEW.quote_id
              AND q.business_id = NEW.business_id

            UNION ALL

            SELECT
                parent.id,
                parent.revision_of_quote_id,
                chain.visited_ids || parent.id
            FROM public.quotes parent
            INNER JOIN quote_chain chain
                ON parent.id = chain.revision_of_quote_id
            WHERE parent.business_id = NEW.business_id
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

        NEW.source_quote_root_id := v_quote_root_id;

    END IF;

    -- Completion timestamps are controlled by the database.
    IF NEW.status = 'completed' THEN
        NEW.completed_at := COALESCE(NEW.completed_at, NOW());
    ELSE
        NEW.completed_at := NULL;
    END IF;

    RETURN NEW;

END;
$function$;


CREATE TRIGGER jobs_prepare_before_insert
BEFORE INSERT ON public.jobs
FOR EACH ROW
EXECUTE FUNCTION public.paychase_prepare_job();


-- ============================================================
-- 6. PROTECT JOB IDENTITY AND MANAGE COMPLETION
-- ============================================================

CREATE OR REPLACE FUNCTION public.paychase_protect_job_identity()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN

    IF NEW.business_id IS DISTINCT FROM OLD.business_id THEN
        RAISE EXCEPTION
            'A job cannot be moved to another business.';
    END IF;

    IF NEW.job_number IS DISTINCT FROM OLD.job_number THEN
        RAISE EXCEPTION
            'A job number cannot be changed.';
    END IF;

    IF NEW.created_by IS DISTINCT FROM OLD.created_by THEN
        RAISE EXCEPTION
            'The original job creator cannot be changed.';
    END IF;

    IF NEW.customer_id IS DISTINCT FROM OLD.customer_id THEN
        RAISE EXCEPTION
            'The customer linked to a job cannot be changed.';
    END IF;

    IF NEW.quote_id IS DISTINCT FROM OLD.quote_id THEN
        RAISE EXCEPTION
            'The quotation linked to a job cannot be changed.';
    END IF;

    IF NEW.source_quote_root_id IS DISTINCT FROM OLD.source_quote_root_id THEN
        RAISE EXCEPTION
            'The original quotation reference cannot be changed.';
    END IF;

    -- Set completion time when a job becomes completed.
    IF NEW.status = 'completed'
       AND OLD.status <> 'completed' THEN

        NEW.completed_at := NOW();

    ELSIF NEW.status <> 'completed' THEN

        NEW.completed_at := NULL;

    ELSE

        -- Do not allow clients to modify the completion timestamp
        -- while the job remains completed.
        NEW.completed_at := OLD.completed_at;

    END IF;

    RETURN NEW;

END;
$function$;


CREATE TRIGGER jobs_protect_identity
BEFORE UPDATE ON public.jobs
FOR EACH ROW
EXECUTE FUNCTION public.paychase_protect_job_identity();


-- ============================================================
-- 7. VALIDATE JOB ASSIGNEES
-- ============================================================

CREATE OR REPLACE FUNCTION public.paychase_validate_job_assignee()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN

    IF NOT EXISTS (
        SELECT 1
        FROM public.business_memberships bm
        WHERE bm.business_id = NEW.business_id
          AND bm.user_id = NEW.assigned_user_id
    ) THEN

        RAISE EXCEPTION
            'The assigned user is not a member of this business.';

    END IF;

    -- The assigning user must be the authenticated user.
    NEW.assigned_by := auth.uid();

    RETURN NEW;

END;
$function$;


CREATE TRIGGER job_assignees_validate_before_insert
BEFORE INSERT ON public.job_assignees
FOR EACH ROW
EXECUTE FUNCTION public.paychase_validate_job_assignee();


-- ============================================================
-- 8. AUTOMATIC JOB ACTIVITY LOGGING
-- ============================================================

CREATE OR REPLACE FUNCTION public.paychase_log_job_event()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN

    IF TG_OP = 'INSERT' THEN

        INSERT INTO public.job_events (
            business_id,
            job_id,
            actor_user_id,
            actor_type,
            event_type,
            description,
            metadata
        )
        VALUES (
            NEW.business_id,
            NEW.id,
            auth.uid(),
            CASE
                WHEN auth.uid() IS NULL THEN 'system'
                ELSE 'user'
            END,
            'job_created',
            'Job created',
            jsonb_build_object(
                'job_number', NEW.job_number,
                'status', NEW.status
            )
        );

    ELSIF TG_OP = 'UPDATE' THEN

        INSERT INTO public.job_events (
            business_id,
            job_id,
            actor_user_id,
            actor_type,
            event_type,
            description,
            metadata
        )
        VALUES (
            NEW.business_id,
            NEW.id,
            auth.uid(),
            CASE
                WHEN auth.uid() IS NULL THEN 'system'
                ELSE 'user'
            END,
            'status_changed',
            'Job status changed',
            jsonb_build_object(
                'old_status', OLD.status,
                'new_status', NEW.status
            )
        );

    END IF;

    RETURN NEW;

END;
$function$;


CREATE TRIGGER jobs_log_after_insert
AFTER INSERT ON public.jobs
FOR EACH ROW
EXECUTE FUNCTION public.paychase_log_job_event();


CREATE TRIGGER jobs_log_status_change
AFTER UPDATE OF status ON public.jobs
FOR EACH ROW
WHEN (OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION public.paychase_log_job_event();


-- ============================================================
-- 9. UPDATED_AT TRIGGER
-- ============================================================

CREATE TRIGGER jobs_updated_at
BEFORE UPDATE ON public.jobs
FOR EACH ROW
EXECUTE FUNCTION public.paychase_set_updated_at();


-- ============================================================
-- 10. ENABLE ROW LEVEL SECURITY
-- ============================================================

ALTER TABLE public.jobs ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.job_assignees ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.job_attachments ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.job_events ENABLE ROW LEVEL SECURITY;


-- ============================================================
-- 11. JOBS RLS POLICIES
-- ============================================================

CREATE POLICY jobs_select_business_members
ON public.jobs
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);


CREATE POLICY jobs_insert_business_staff
ON public.jobs
FOR INSERT
TO authenticated
WITH CHECK (
    created_by = (SELECT auth.uid())
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);


CREATE POLICY jobs_update_business_staff
ON public.jobs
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


-- No direct DELETE policy.
-- Jobs are archived rather than silently deleted.


-- ============================================================
-- 12. JOB ASSIGNEES RLS POLICIES
-- ============================================================

CREATE POLICY job_assignees_select_business_members
ON public.job_assignees
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);


CREATE POLICY job_assignees_insert_business_staff
ON public.job_assignees
FOR INSERT
TO authenticated
WITH CHECK (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);


CREATE POLICY job_assignees_delete_business_staff
ON public.job_assignees
FOR DELETE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);


-- ============================================================
-- 13. JOB ATTACHMENTS RLS POLICIES
-- ============================================================

CREATE POLICY job_attachments_select_business_members
ON public.job_attachments
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);


CREATE POLICY job_attachments_insert_business_staff
ON public.job_attachments
FOR INSERT
TO authenticated
WITH CHECK (
    uploaded_by = (SELECT auth.uid())
    AND public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);


CREATE POLICY job_attachments_delete_business_staff
ON public.job_attachments
FOR DELETE
TO authenticated
USING (
    public.has_business_role(
        business_id,
        ARRAY['owner', 'admin', 'staff']
    )
);


-- ============================================================
-- 14. JOB EVENTS RLS POLICIES
-- ============================================================

CREATE POLICY job_events_select_business_members
ON public.job_events
FOR SELECT
TO authenticated
USING (
    public.is_business_member(business_id)
);


-- No direct INSERT, UPDATE or DELETE policies.
-- Events are written automatically by database triggers.


-- ============================================================
-- 15. TABLE PERMISSIONS
-- ============================================================

GRANT SELECT, INSERT, UPDATE
ON public.jobs
TO authenticated;

GRANT SELECT, INSERT, DELETE
ON public.job_assignees
TO authenticated;

GRANT SELECT, INSERT, DELETE
ON public.job_attachments
TO authenticated;

GRANT SELECT
ON public.job_events
TO authenticated;


-- ============================================================
-- 16. PRIVATE JOB ATTACHMENTS STORAGE BUCKET
-- ============================================================

INSERT INTO storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
VALUES (
    'paychase-job-attachments',
    'paychase-job-attachments',
    FALSE,
    20971520,
    ARRAY[
        'image/jpeg',
        'image/png',
        'image/webp',
        'application/pdf',
        'text/plain',
        'application/msword',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'application/vnd.ms-excel',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
    ]
)
ON CONFLICT (id) DO NOTHING;


-- ============================================================
-- 17. STORAGE ACCESS POLICIES
--
-- Expected storage path:
-- business_id/job_id/filename
-- ============================================================

DROP POLICY IF EXISTS job_attachments_storage_select
ON storage.objects;

CREATE POLICY job_attachments_storage_select
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'paychase-job-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.jobs j
        WHERE j.business_id::TEXT = split_part(name, '/', 1)
          AND j.id::TEXT = split_part(name, '/', 2)
          AND public.is_business_member(j.business_id)
    )
);


DROP POLICY IF EXISTS job_attachments_storage_insert
ON storage.objects;

CREATE POLICY job_attachments_storage_insert
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id = 'paychase-job-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.jobs j
        WHERE j.business_id::TEXT = split_part(name, '/', 1)
          AND j.id::TEXT = split_part(name, '/', 2)
          AND public.has_business_role(
              j.business_id,
              ARRAY['owner', 'admin', 'staff']
          )
    )
);


DROP POLICY IF EXISTS job_attachments_storage_update
ON storage.objects;

CREATE POLICY job_attachments_storage_update
ON storage.objects
FOR UPDATE
TO authenticated
USING (
    bucket_id = 'paychase-job-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.jobs j
        WHERE j.business_id::TEXT = split_part(name, '/', 1)
          AND j.id::TEXT = split_part(name, '/', 2)
          AND public.has_business_role(
              j.business_id,
              ARRAY['owner', 'admin', 'staff']
          )
    )
)
WITH CHECK (
    bucket_id = 'paychase-job-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.jobs j
        WHERE j.business_id::TEXT = split_part(name, '/', 1)
          AND j.id::TEXT = split_part(name, '/', 2)
          AND public.has_business_role(
              j.business_id,
              ARRAY['owner', 'admin', 'staff']
          )
    )
);


DROP POLICY IF EXISTS job_attachments_storage_delete
ON storage.objects;

CREATE POLICY job_attachments_storage_delete
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id = 'paychase-job-attachments'
    AND EXISTS (
        SELECT 1
        FROM public.jobs j
        WHERE j.business_id::TEXT = split_part(name, '/', 1)
          AND j.id::TEXT = split_part(name, '/', 2)
          AND public.has_business_role(
              j.business_id,
              ARRAY['owner', 'admin', 'staff']
          )
    )
);


-- ============================================================
-- END OF MIGRATION 003
-- ============================================================
