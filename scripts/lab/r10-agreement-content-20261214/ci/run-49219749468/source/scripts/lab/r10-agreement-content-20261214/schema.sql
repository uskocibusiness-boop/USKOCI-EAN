-- Successor to the independently qualified 797-function source.
-- Existing retention queue and existing Storage worker remain the only owners.
ALTER TABLE private.retention_jobs
 ADD COLUMN agreement_id uuid,
 ADD COLUMN group_id uuid;
ALTER TABLE private.retention_jobs
 DROP CONSTRAINT retention_jobs_dataset_check,
 DROP CONSTRAINT retention_jobs_subject_check,
 DROP CONSTRAINT retention_jobs_attempt_number_check,
 DROP CONSTRAINT retention_jobs_mutation_certificate_check,
 ADD CONSTRAINT retention_jobs_dataset_check CHECK
  (dataset IN ('AI_ABANDONED_UNBOUND','NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES')),
 ADD CONSTRAINT retention_jobs_subject_check CHECK (
  (dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL
   AND agreement_id IS NULL AND group_id IS NULL AND phase='RETENTION_END')
  OR (dataset='NEED_TERMINAL_UNAGREED' AND conversation_id IS NULL AND need_id IS NOT NULL
   AND agreement_id IS NULL AND group_id IS NULL AND phase IN ('PURPOSE_END','RETENTION_END'))
  OR (dataset='AGREEMENT_MESSAGES' AND conversation_id IS NULL AND need_id IS NULL
   AND ((agreement_id IS NOT NULL) <> (group_id IS NOT NULL)) AND phase='RETENTION_END')),
 ADD CONSTRAINT retention_jobs_attempt_number_check CHECK
  (attempt_number>=1 AND (dataset IN ('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES') OR attempt_number<=5)),
 ADD CONSTRAINT retention_jobs_mutation_certificate_check CHECK
  (mutation_certificate IS NULL OR (dataset IN ('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES')
   AND status='CLAIMED' AND jsonb_typeof(mutation_certificate)='object' AND octet_length(mutation_certificate::text)<=8192)),
 ADD CONSTRAINT retention_jobs_account_agreement_key UNIQUE(account_id,agreement_id),
 ADD CONSTRAINT retention_jobs_account_group_key UNIQUE(account_id,group_id);
ALTER TABLE private.retention_storage_actions
 DROP CONSTRAINT retention_storage_actions_bucket_check,
 ADD CONSTRAINT retention_storage_actions_bucket_check CHECK(bucket IN ('profile-media','agreement-voice'));

CREATE INDEX agreement_execution_retention_completed_idx ON public.agreement_execution(completed_at,agreement_id)
 WHERE state='COMPLETED' AND completed_at IS NOT NULL;
