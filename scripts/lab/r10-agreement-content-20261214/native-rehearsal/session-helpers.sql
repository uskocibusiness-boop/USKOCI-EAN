-- Temporary evidence helpers for one owned PG17 session only.
-- No application authority, permanent policy or source attestation is created.

DO $local_target_before_temp_objects$ BEGIN
 IF current_setting('check_function_bodies')<>'on' THEN
 RAISE EXCEPTION 'WI70_NATIVE_FUNCTION_BODY_CHECKS_REQUIRED'; END IF;
 IF current_database()<>'postgres' OR current_user<>'postgres' OR session_user<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR inet_server_addr()::text NOT IN ('127.0.0.1','127.0.0.1/32','::1','::1/128')
 OR inet_server_addr() IS NULL OR inet_server_port()<>5432
 OR to_regclass('uskoci_lab.environment_marker') IS NOT NULL
 OR to_regnamespace('uskoci_lab') IS NOT NULL THEN
 RAISE EXCEPTION 'WI70_NATIVE_HOSTED_TARGET_REFUSED'; END IF;
 IF (SELECT rolsuper FROM pg_roles WHERE rolname='postgres') IS DISTINCT FROM false
 OR NOT EXISTS(SELECT 1 FROM pg_settings s JOIN pg_roles r ON r.rolname=s.setting
 WHERE s.name='supautils.privileged_role' AND s.setting='supabase_privileged_role'
 AND s.context='sighup' AND pg_has_role(current_user,r.oid,'USAGE')) THEN
 RAISE EXCEPTION 'WI70_NATIVE_PLATFORM_AUTHORITY_CHANGED'; END IF;
END $local_target_before_temp_objects$;


CREATE FUNCTION pg_temp.wi70_target() RETURNS void LANGUAGE plpgsql SET search_path=pg_catalog AS $target$
BEGIN
 IF current_database()<>'postgres' OR current_user<>'postgres' OR session_user<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR inet_server_addr()::text NOT IN ('127.0.0.1','127.0.0.1/32','::1','::1/128')
 OR inet_server_addr() IS NULL OR inet_server_port()<>5432
 OR to_regclass('uskoci_lab.environment_marker') IS NOT NULL
 OR to_regnamespace('uskoci_lab') IS NOT NULL THEN
 RAISE EXCEPTION 'WI70_NATIVE_HOSTED_TARGET_REFUSED'; END IF;
 IF (SELECT rolsuper FROM pg_roles WHERE rolname='postgres') IS DISTINCT FROM false
 OR NOT EXISTS(SELECT 1 FROM pg_settings s JOIN pg_roles r ON r.rolname=s.setting
 WHERE s.name='supautils.privileged_role' AND s.setting='supabase_privileged_role'
 AND s.context='sighup' AND pg_has_role(current_user,r.oid,'USAGE')) THEN
 RAISE EXCEPTION 'WI70_NATIVE_PLATFORM_AUTHORITY_CHANGED'; END IF;
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
 OR EXISTS(SELECT 1 FROM private.account_closure_requests WHERE state IN ('READY','EXECUTING','FAILED')) THEN
 RAISE EXCEPTION 'WI70_NATIVE_R10_GATES_NOT_CLOSED'; END IF;
 -- This rehearsal precedes every behavior fixture on a new owned stack.
 -- Refuse accidental reuse; never delete data merely to make rollback pass.
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
 OR EXISTS(SELECT 1 FROM private.data_export_artifacts)
 OR EXISTS(SELECT 1 FROM public.data_export_requests)
 OR EXISTS(SELECT 1 FROM cron.job) THEN
 RAISE EXCEPTION 'WI70_NATIVE_EMPTY_OWNED_LIFECYCLE_REQUIRED'; END IF;
END $target$;

CREATE FUNCTION pg_temp.wi70_snapshot() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $capture$
 SELECT value-ARRAY[__NORMALIZE_FIELDS__] FROM (
__CAPTURE_QUERY__
 ) source(value)
$capture$;

CREATE FUNCTION pg_temp.wi70_buckets() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $buckets$
 SELECT jsonb_agg(jsonb_build_object('id',id,'name',name,'public',public,
 'fileSizeLimit',file_size_limit,'allowedMimeTypes',allowed_mime_types) ORDER BY id) FROM storage.buckets
$buckets$;


CREATE FUNCTION pg_temp.wi70_seal() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $seals$
 SELECT jsonb_build_object('schema_digest',private.closure_schema_digest_v5_139(),
 'erasure_digest',private.closure_erasure_program_digest_v5(),'source_digest',private.closure_source_digest_v5())
$seals$;


CREATE FUNCTION pg_temp.agreement_physical() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $physical$
 SELECT coalesce(jsonb_agg(jsonb_build_object(
 'relation',c.oid::regclass::text,'oid',c.oid,'relnatts',c.relnatts,
 'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid))
 ORDER BY c.oid::regclass::text),'[]'::jsonb)
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m','S','f')
$physical$;

CREATE FUNCTION pg_temp.agreement_seals() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $seal$
 SELECT pg_temp.wi70_seal()||jsonb_build_object('export_projection_digest',private.data_export_projection_sha_v5())
$seal$;

CREATE FUNCTION pg_temp.agreement_phase(p_phase text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $phase$
DECLARE snapshot jsonb; seals jsonb; physical jsonb; expected_count integer;
BEGIN
 expected_count:=CASE p_phase WHEN 'AGREEMENT_BASELINE797' THEN 797
 WHEN 'AGREEMENT_FORWARD812' THEN 812 WHEN 'AGREEMENT_SAVEPOINT_RESTORED797' THEN 797
 WHEN 'AGREEMENT_FINAL812' THEN 812 END;
 IF expected_count IS NULL OR current_setting('check_function_bodies')<>'on' THEN
 RAISE EXCEPTION 'R10_AGREEMENT_NATIVE_PHASE_OR_BODY_CHECKS_INVALID'; END IF;
 PERFORM pg_temp.wi70_target();
 snapshot:=pg_temp.wi70_snapshot(); seals:=pg_temp.agreement_seals(); physical:=pg_temp.agreement_physical();
 IF (SELECT count(*) FROM jsonb_object_keys(seals))<>4
 OR EXISTS(SELECT 1 FROM jsonb_each_text(seals) x WHERE value IS NULL OR value !~ '^[a-f0-9]{64}$')
 OR (SELECT count(*) FROM jsonb_array_elements(snapshot->'catalog_sections'->'function_inventory') f
 WHERE f->>'schema' IN('public','private','rls_private'))<>expected_count
 OR jsonb_array_length(snapshot->'catalog_sections'->'application_relations')<>170
 OR jsonb_array_length(physical)<>170 THEN
 RAISE EXCEPTION 'R10_AGREEMENT_NATIVE_PHASE_CENSUS_OR_SEALS_INVALID'; END IF;
 RETURN jsonb_build_object('phase',p_phase,'scope','ISOLATED_NATIVE_REHEARSAL',
 'checkFunctionBodies',current_setting('check_function_bodies'),
 'applicationRoutines',expected_count,'applicationFunctions',expected_count-1,'applicationProcedures',1,
 'applicationRelations',170,
 'metadataSha256',encode(sha256(convert_to(snapshot::text,'UTF8')),'hex'),
 'functionDefinitionsSha256',encode(sha256(convert_to((snapshot->'function_definitions')::text,'UTF8')),'hex'),
 'physicalSha256',encode(sha256(convert_to(physical::text,'UTF8')),'hex'),
 'catalogSectionSha256',(SELECT jsonb_object_agg(key,encode(sha256(convert_to(value::text,'UTF8')),'hex'))
 FROM jsonb_each(snapshot->'catalog_sections')),
 'seals',seals,'readiness',private.retention_ai_source_ready(),
 'bindingsUnbound',private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL
 AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL,
 'buckets',pg_temp.wi70_buckets());
END $phase$;
