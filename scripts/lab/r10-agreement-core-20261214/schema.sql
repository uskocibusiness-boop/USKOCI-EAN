-- Declared preimage: the separate827-routine unfinished-upload successor.
-- Shared jobs stay in one table. An Agreement now has distinct MESSAGE/CORE
-- subjects; changing this key is necessary before both datasets can coexist.
ALTER TABLE private.retention_jobs
 DROP CONSTRAINT retention_jobs_dataset_check,
 DROP CONSTRAINT retention_jobs_subject_check,
 DROP CONSTRAINT retention_jobs_attempt_number_check,
 DROP CONSTRAINT retention_jobs_mutation_certificate_check,
 DROP CONSTRAINT retention_jobs_last_code_check,
 DROP CONSTRAINT retention_jobs_account_agreement_key,
 ADD CONSTRAINT retention_jobs_dataset_check CHECK
  (dataset IN('AI_ABANDONED_UNBOUND','NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED','AGREEMENT_CORE')),
 ADD CONSTRAINT retention_jobs_subject_check CHECK(
  (dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_relation IS NULL AND media_asset_id IS NULL AND phase='RETENTION_END')
  OR(dataset='NEED_TERMINAL_UNAGREED' AND conversation_id IS NULL AND need_id IS NOT NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_relation IS NULL AND media_asset_id IS NULL AND phase IN('PURPOSE_END','RETENTION_END'))
  OR(dataset='AGREEMENT_MESSAGES' AND conversation_id IS NULL AND need_id IS NULL
   AND((agreement_id IS NOT NULL)<>(group_id IS NOT NULL)) AND media_relation IS NULL AND media_asset_id IS NULL AND phase='RETENTION_END')
  OR(dataset='MEDIA_UPLOAD_UNFINISHED' AND conversation_id IS NULL AND need_id IS NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_asset_id IS NOT NULL
   AND media_relation IS NOT NULL AND media_relation IN('private.owned_media_assets','private.agreement_photo_uploads_v5',
    'private.agreement_voice_uploads_v1','private.group_media_uploads_v5') AND phase='RETENTION_END')
  OR(dataset='AGREEMENT_CORE' AND conversation_id IS NULL AND need_id IS NULL
   AND agreement_id IS NOT NULL AND group_id IS NULL AND media_relation IS NULL AND media_asset_id IS NULL AND phase='RETENTION_END')),
 ADD CONSTRAINT retention_jobs_attempt_number_check CHECK
  (attempt_number>=1 AND(dataset IN('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED','AGREEMENT_CORE') OR attempt_number<=5)),
 ADD CONSTRAINT retention_jobs_mutation_certificate_check CHECK
  (mutation_certificate IS NULL OR(dataset IN('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED','AGREEMENT_CORE')
   AND status='CLAIMED' AND jsonb_typeof(mutation_certificate)='object' AND octet_length(mutation_certificate::text)<=8192)),
 ADD CONSTRAINT retention_jobs_last_code_check CHECK(
  last_code IN('HELD','POLICY_CHANGED','SOURCE_CHANGED','LEASE_EXPIRED','EXECUTION_FAILED','SHARED_REFERENCE','PRODUCER_UNSETTLED','STORAGE_PENDING','TERMINAL_CLOCK_MISSING')
  OR(dataset='AGREEMENT_CORE' AND last_code='ROWS_REMAIN')),
 ADD CONSTRAINT retention_jobs_account_agreement_key UNIQUE(account_id,dataset,agreement_id);

-- Detailed terms are physically absent after the approved lifetime. Existing
-- positive price constraints remain; the added row fence rejects NULL in every
-- ordinary producer and admits it only through an exact retirement certificate.
ALTER TABLE public.marketplace_responses ALTER COLUMN price_rsd DROP NOT NULL;
ALTER TABLE public.marketplace_response_versions ALTER COLUMN price_rsd DROP NOT NULL;
