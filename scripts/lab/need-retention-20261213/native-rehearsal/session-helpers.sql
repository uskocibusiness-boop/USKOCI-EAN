-- Reuses WI70's owned target/snapshot/strict metadata helpers in this session.
CREATE FUNCTION pg_temp.retention_physical() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $physical$
 SELECT jsonb_object_agg(n.nspname||'.'||c.relname,jsonb_build_object('relnatts',c.relnatts,'attributes',
 (SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid)))
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE (n.nspname,c.relname) IN (('public','needs'),('private','retention_jobs'),('private','retention_scan_cursors'))
$physical$;

CREATE FUNCTION pg_temp.retention_phase(p_phase text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $phase$
DECLARE expected_stage text; snapshot jsonb; physical jsonb;
BEGIN
 expected_stage:=CASE p_phase WHEN 'RETENTION_BASELINE' THEN 'RETENTION_BASELINE'
 WHEN 'RETENTION_FORWARD' THEN 'RETENTION_AFTER' WHEN 'RETENTION_MANUAL_ROLLBACK' THEN 'RETENTION_MANUAL'
 WHEN 'RETENTION_SAVEPOINT_RESTORED' THEN 'RETENTION_BASELINE' WHEN 'RETENTION_FINAL' THEN 'RETENTION_AFTER' END;
 IF expected_stage IS NULL OR current_setting('check_function_bodies')<>'on' THEN
 RAISE EXCEPTION 'NEED_RETENTION_NATIVE_INVALID_PHASE'; END IF;
 PERFORM pg_temp.wi70_assert_metadata(expected_stage);
 PERFORM pg_temp.wi70_assert_seal(CASE WHEN expected_stage='RETENTION_MANUAL' THEN 'RETENTION_BASELINE' ELSE expected_stage END);
 snapshot:=pg_temp.wi70_snapshot(); physical:=pg_temp.retention_physical();
 RETURN jsonb_build_object('phase',p_phase,'scope','ISOLATED_NATIVE_REHEARSAL',
 'applicationFunctions',(SELECT count(*) FROM jsonb_array_elements(snapshot->'catalog_sections'->'function_inventory') f
  WHERE f->>'schema' IN ('public','private','rls_private')),
 'applicationRelations',jsonb_array_length(snapshot->'catalog_sections'->'application_relations'),
 'metadataSha256',encode(sha256(convert_to(snapshot::text,'UTF8')),'hex'),
 'seals',pg_temp.wi70_seal(),'readiness',private.retention_ai_source_ready(),
 'bindingsUnbound',private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL
  AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL,
 'checkFunctionBodies',current_setting('check_function_bodies'),
 'buckets',pg_temp.wi70_buckets(),'physicalSha256',encode(sha256(convert_to(physical::text,'UTF8')),'hex'));
END $phase$;
