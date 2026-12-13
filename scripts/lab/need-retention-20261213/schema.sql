-- NEED_PUBLIC / O-10. This extends the existing retention job ledger; it does
-- not publish a policy, attest a source, schedule a new Cron, or start a worker.
ALTER TABLE public.needs
  ADD COLUMN retention_terminal_at timestamptz,
  ADD COLUMN retention_terminal_clock_source text,
  ADD COLUMN retention_location_erased_at timestamptz,
  ADD COLUMN retention_content_erased_at timestamptz;
ALTER TABLE public.needs ADD CONSTRAINT needs_retention_terminal_clock_check
  CHECK ((retention_terminal_at IS NULL AND retention_terminal_clock_source IS NULL)
    OR (retention_terminal_at IS NOT NULL AND status IN ('CANCELLED','EXPIRED')
      AND retention_terminal_clock_source IN ('TRANSITION','OBSERVED_TERMINAL')));
ALTER TABLE public.needs ADD CONSTRAINT needs_retention_location_clock_check
  CHECK (retention_location_erased_at IS NULL OR
    (retention_terminal_at IS NOT NULL AND retention_location_erased_at >= retention_terminal_at));
ALTER TABLE public.needs ADD CONSTRAINT needs_retention_content_clock_check
  CHECK (retention_content_erased_at IS NULL OR
    (retention_terminal_at IS NOT NULL AND retention_content_erased_at>=retention_terminal_at+interval '2592000 seconds'));
CREATE INDEX needs_retention_terminal_pending_idx ON public.needs(retention_terminal_at,id)
  WHERE status IN ('CANCELLED','EXPIRED') AND retention_terminal_at IS NOT NULL;
GRANT SELECT(retention_terminal_at,retention_terminal_clock_source,retention_location_erased_at,retention_content_erased_at)
  ON public.needs TO authenticated;

ALTER TABLE private.retention_jobs ALTER COLUMN conversation_id DROP NOT NULL;
ALTER TABLE private.retention_jobs ADD COLUMN need_id uuid,
  ADD COLUMN phase text NOT NULL DEFAULT 'RETENTION_END',
  ADD COLUMN source_scope jsonb,
  ADD COLUMN mutation_certificate jsonb;
ALTER TABLE private.retention_jobs DROP CONSTRAINT retention_jobs_dataset_check;
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_dataset_check
  CHECK (dataset IN ('AI_ABANDONED_UNBOUND','NEED_TERMINAL_UNAGREED'));
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_subject_check
  CHECK ((dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL AND phase='RETENTION_END')
    OR (dataset='NEED_TERMINAL_UNAGREED' AND conversation_id IS NULL AND need_id IS NOT NULL
      AND phase IN ('PURPOSE_END','RETENTION_END')));
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_need_id_key UNIQUE(need_id);
ALTER TABLE private.retention_jobs DROP CONSTRAINT retention_jobs_attempt_number_check;
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_attempt_number_check
  CHECK (attempt_number>=1 AND (dataset='NEED_TERMINAL_UNAGREED' OR attempt_number<=5));
ALTER TABLE private.retention_jobs DROP CONSTRAINT retention_jobs_status_check;
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_status_check
  CHECK (status IN ('CLAIMED','SUCCEEDED','BLOCKED','FAILED','WAITING'));
ALTER TABLE private.retention_jobs DROP CONSTRAINT retention_jobs_last_code_check;
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_last_code_check
  CHECK (last_code IN ('HELD','POLICY_CHANGED','SOURCE_CHANGED','LEASE_EXPIRED','EXECUTION_FAILED',
    'SHARED_REFERENCE','PRODUCER_UNSETTLED','STORAGE_PENDING','TERMINAL_CLOCK_MISSING'));
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_mutation_certificate_check
  CHECK (mutation_certificate IS NULL OR
    (dataset='NEED_TERMINAL_UNAGREED' AND status='CLAIMED' AND jsonb_typeof(mutation_certificate)='object'
      AND octet_length(mutation_certificate::text)<=8192));

-- One immutable path per job, with the same dispatch/reconciliation boundary
-- used by account closure. No byte payload or user narrative is copied here.
CREATE TABLE private.retention_storage_actions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  job_id uuid NOT NULL REFERENCES private.retention_jobs(id) ON DELETE CASCADE,
  account_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  asset_id uuid NOT NULL,
  bucket text NOT NULL CHECK(bucket='profile-media'),
  object_path text NOT NULL,
  state text NOT NULL DEFAULT 'PENDING' CHECK(state IN ('PENDING','DISPATCHED','VERIFIED')),
  attempt_id uuid NOT NULL DEFAULT gen_random_uuid(),
  first_dispatched_at timestamptz,
  dispatched_at timestamptz,
  verified_at timestamptz,
  last_checked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  UNIQUE(job_id,bucket,object_path),
  CHECK(object_path LIKE account_id::text||'/%'),
  CHECK((state='PENDING' AND dispatched_at IS NULL AND verified_at IS NULL)
    OR (state='DISPATCHED' AND first_dispatched_at IS NOT NULL AND dispatched_at IS NOT NULL AND verified_at IS NULL)
    OR (state='VERIFIED' AND first_dispatched_at IS NOT NULL AND dispatched_at IS NOT NULL AND verified_at IS NOT NULL))
);
ALTER TABLE private.retention_storage_actions ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.retention_storage_actions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.retention_storage_actions FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE private.retention_scan_cursors ADD COLUMN next_dataset text NOT NULL DEFAULT 'NEED_TERMINAL_UNAGREED'
  CHECK(next_dataset IN ('NEED_TERMINAL_UNAGREED','AI_ABANDONED_UNBOUND'));

-- Holds retain their existing meaning: account-wide or one conversation.
-- Need-specific safety/support evidence is read through its existing immutable
-- need/reference scope. No new hold type silently widens another lifecycle.
