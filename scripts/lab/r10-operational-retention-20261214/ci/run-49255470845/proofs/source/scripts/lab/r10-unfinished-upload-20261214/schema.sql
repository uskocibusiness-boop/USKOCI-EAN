-- Separate successor to the declared 812-routine Agreement content source.
-- One existing retention queue and Storage owner; no new scheduler or table.
ALTER TABLE private.retention_jobs
 ADD COLUMN media_relation text,
 ADD COLUMN media_asset_id uuid;
ALTER TABLE private.retention_jobs
 DROP CONSTRAINT retention_jobs_dataset_check,
 DROP CONSTRAINT retention_jobs_subject_check,
 DROP CONSTRAINT retention_jobs_attempt_number_check,
 DROP CONSTRAINT retention_jobs_mutation_certificate_check,
 ADD CONSTRAINT retention_jobs_dataset_check CHECK
  (dataset IN('AI_ABANDONED_UNBOUND','NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED')),
 ADD CONSTRAINT retention_jobs_subject_check CHECK (
  (dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_relation IS NULL AND media_asset_id IS NULL AND phase='RETENTION_END')
  OR(dataset='NEED_TERMINAL_UNAGREED' AND conversation_id IS NULL AND need_id IS NOT NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_relation IS NULL AND media_asset_id IS NULL AND phase IN('PURPOSE_END','RETENTION_END'))
  OR(dataset='AGREEMENT_MESSAGES' AND conversation_id IS NULL AND need_id IS NULL
   AND ((agreement_id IS NOT NULL)<>(group_id IS NOT NULL)) AND media_relation IS NULL AND media_asset_id IS NULL AND phase='RETENTION_END')
  OR(dataset='MEDIA_UPLOAD_UNFINISHED' AND conversation_id IS NULL AND need_id IS NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_asset_id IS NOT NULL
   AND media_relation IS NOT NULL AND media_relation IN('private.owned_media_assets','private.agreement_photo_uploads_v5',
    'private.agreement_voice_uploads_v1','private.group_media_uploads_v5') AND phase='RETENTION_END')),
 ADD CONSTRAINT retention_jobs_attempt_number_check CHECK
  (attempt_number>=1 AND(dataset IN('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED') OR attempt_number<=5)),
 ADD CONSTRAINT retention_jobs_mutation_certificate_check CHECK
  (mutation_certificate IS NULL OR(dataset IN('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED')
   AND status='CLAIMED' AND jsonb_typeof(mutation_certificate)='object' AND octet_length(mutation_certificate::text)<=8192)),
 ADD CONSTRAINT retention_jobs_media_subject_key UNIQUE(media_relation,media_asset_id);

CREATE INDEX owned_media_unfinished_retention_idx ON private.owned_media_assets(created_at,id)
 WHERE state IN('PROCESSING','STAGED');
CREATE INDEX agreement_photo_unfinished_retention_idx ON private.agreement_photo_uploads_v5(admitted_at,id)
 WHERE state IN('PROCESSING','STAGED') AND admitted_at IS NOT NULL;
CREATE INDEX agreement_voice_unfinished_retention_idx ON private.agreement_voice_uploads_v1(admitted_at,id)
 WHERE state IN('PROCESSING','STAGED') AND admitted_at IS NOT NULL;
CREATE INDEX group_media_unfinished_retention_idx ON private.group_media_uploads_v5(admitted_at,id)
 WHERE state IN('PROCESSING','STAGED');

CREATE INDEX retention_upload_retired_path_idx ON private.retention_jobs((source_scope->>'objectPath'))
 WHERE dataset='MEDIA_UPLOAD_UNFINISHED' AND source_scope->>'objectPath' IS NOT NULL;
