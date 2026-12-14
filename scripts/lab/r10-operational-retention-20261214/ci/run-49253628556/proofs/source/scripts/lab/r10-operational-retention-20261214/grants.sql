-- New helpers are callable only by the existing trusted database executor.
ALTER FUNCTION private.retention_operational_binding(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_binding(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_binding(text) TO postgres;
ALTER FUNCTION private.retention_operational_candidate(text,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_candidate(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_candidate(text,jsonb) TO postgres;
ALTER FUNCTION private.retention_operational_lock(jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_lock(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_lock(jsonb) TO postgres;
ALTER FUNCTION private.retention_operational_delete_allowed(oid,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_delete_allowed(oid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_delete_allowed(oid,jsonb) TO postgres;
ALTER FUNCTION private.retention_operational_apply_row(text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_apply_row(text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_apply_row(text,text) TO postgres;
ALTER FUNCTION private.retention_operational_maintenance(integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_maintenance(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_maintenance(integer) TO postgres;
