ALTER TABLE private.group_media_uploads_v5 ADD CONSTRAINT group_media_failure_state_v5 CHECK(failure_reason IS NULL OR state='FAILED');
ALTER TABLE private.group_media_uploads_v5 ADD CONSTRAINT group_media_ready_transfer_v5 CHECK(state<>'READY' OR(dispatch_state='SETTLED' AND dispatch_outcome='STORED' AND storage_path IS NOT NULL));
DROP INDEX private.group_media_uploads_unattached_v5;
CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5(account_id,group_id,admitted_at DESC)
 WHERE attached_message_id IS NULL AND(state NOT IN('FAILED','CANCELLED') OR dispatch_state='DISPATCHING');
