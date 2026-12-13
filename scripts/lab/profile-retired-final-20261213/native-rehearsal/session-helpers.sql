-- Temporary evidence only; existing owned PG17 target/capture helpers are reused.
CREATE FUNCTION pg_temp.profile_physical() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $physical$
 SELECT jsonb_build_object('relnatts',c.relnatts,'attributes',
 (SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid))
 FROM pg_class c WHERE c.oid='public.app_profiles'::regclass
$physical$;

CREATE FUNCTION pg_temp.profile_seal() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $seal$
 SELECT pg_temp.wi70_seal()||jsonb_build_object('export_projection_digest',private.data_export_projection_sha_v5())
$seal$;

CREATE FUNCTION pg_temp.profile_phase(p_phase text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $phase$
DECLARE expected_stage text; snapshot jsonb; seals jsonb; expected jsonb; physical jsonb;
BEGIN
 expected_stage:=CASE p_phase WHEN 'PROFILE_BASELINE' THEN 'PROFILE_BASELINE'
 WHEN 'PROFILE_SAVEPOINT_RESTORED' THEN 'PROFILE_BASELINE'
 WHEN 'PROFILE_FORWARD' THEN 'PROFILE_AFTER' WHEN 'PROFILE_FINAL' THEN 'PROFILE_AFTER' END;
 IF expected_stage IS NULL OR current_setting('check_function_bodies')<>'on' THEN
 RAISE EXCEPTION 'PROFILE_NATIVE_PHASE_OR_BODY_CHECKS_INVALID'; END IF;
 PERFORM pg_temp.wi70_assert_metadata(expected_stage);
 SELECT seal INTO expected FROM pg_temp.wi70_seals WHERE stage=expected_stage;
 seals:=pg_temp.profile_seal();
 IF expected IS NULL OR expected IS DISTINCT FROM seals
 OR (SELECT count(*) FROM jsonb_object_keys(seals))<>4
 OR EXISTS(SELECT 1 FROM jsonb_each_text(seals) x WHERE value IS NULL OR value !~ '^[a-f0-9]{64}$') THEN
 RAISE EXCEPTION 'PROFILE_NATIVE_EXACT_SEAL_MISMATCH'; END IF;
 snapshot:=pg_temp.wi70_snapshot(); physical:=pg_temp.profile_physical();
 RETURN jsonb_build_object('phase',p_phase,'scope','ISOLATED_NATIVE_REHEARSAL',
 'checkFunctionBodies',current_setting('check_function_bodies'),
 'applicationFunctions',(SELECT count(*) FROM jsonb_array_elements(snapshot->'catalog_sections'->'function_inventory') f
 WHERE f->>'schema' IN('public','private','rls_private')),
 'applicationRelations',jsonb_array_length(snapshot->'catalog_sections'->'application_relations'),
 'metadataSha256',encode(sha256(convert_to(snapshot::text,'UTF8')),'hex'),
 'functionDefinitionsSha256',encode(sha256(convert_to((snapshot->'function_definitions')::text,'UTF8')),'hex'),
 'physicalSha256',encode(sha256(convert_to(physical::text,'UTF8')),'hex'),
 'seals',seals,'readiness',private.retention_ai_source_ready(),
 'bindingsUnbound',private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL
 AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL,
 'buckets',pg_temp.wi70_buckets());
END $phase$;
