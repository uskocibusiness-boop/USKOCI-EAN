-- Exact private helper admission; no public/service execution grant is added.
REVOKE ALL ON FUNCTION private.retention_core_binding() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_binding() TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_candidate(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_candidate(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_blocker(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_blocker(jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_lock(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_lock(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_relations() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_relations() TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_scope(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_scope(text) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_patch(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_patch(text,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_mutation_allowed(oid,text,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_mutation_allowed(oid,text,jsonb,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_job_admitted(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_job_admitted(jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_apply_row(uuid,text,tid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_apply_row(uuid,text,tid,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.claim_core_retention_job(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.claim_core_retention_job(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.execute_core_retention_job(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.execute_core_retention_job(uuid,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_maintenance(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_maintenance(integer) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_subject(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_subject(text,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_row_fence() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_row_fence() TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_document(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_document(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_read_projection(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_read_projection(text,jsonb) TO postgres;
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.agreement_versions
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.agreement_change_proposals
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.agreement_execution
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.agreement_location_points
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.agreement_personal_periods
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.worker_calendar_events
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.access_grants
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.media_evidence_refs_v5
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.agreement_media_snapshots_v5
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.marketplace_responses
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.marketplace_response_versions
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.response_application_snapshots
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.response_submit_commands
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
