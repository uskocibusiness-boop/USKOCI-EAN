-- Exact per-row fence; unrelated mutations retain their original guards.
CREATE TRIGGER retention_upload_owned_row_fence BEFORE DELETE OR UPDATE ON private.owned_media_assets
FOR EACH ROW EXECUTE FUNCTION private.retention_upload_row_fence();
CREATE TRIGGER retention_upload_agreement_photo_row_fence BEFORE DELETE OR UPDATE ON private.agreement_photo_uploads_v5
FOR EACH ROW EXECUTE FUNCTION private.retention_upload_row_fence();
CREATE TRIGGER retention_upload_agreement_voice_row_fence BEFORE DELETE OR UPDATE ON private.agreement_voice_uploads_v1
FOR EACH ROW EXECUTE FUNCTION private.retention_upload_row_fence();
CREATE TRIGGER retention_upload_group_row_fence BEFORE DELETE OR UPDATE ON private.group_media_uploads_v5
FOR EACH ROW EXECUTE FUNCTION private.retention_upload_row_fence();

-- Internal helpers are executed only through the existing postgres-owned owner.
REVOKE ALL ON FUNCTION private.retention_upload_binding() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_binding() TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_document(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_document(text,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_candidate(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_candidate(text,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_blocker(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_blocker(jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_lock(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_lock(text,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_retired(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_retired(text,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_project(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_project(text,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_row_fence() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_row_fence() TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_apply_row(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_apply_row(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.claim_upload_retention_job(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.claim_upload_retention_job(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.execute_upload_retention_job(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.execute_upload_retention_job(uuid,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_maintenance(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_maintenance(integer) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_storage_delete_allowed(text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_storage_delete_allowed(text,text,uuid) TO postgres;
