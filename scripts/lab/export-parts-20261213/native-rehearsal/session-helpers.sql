-- Temporary, transaction-scoped evidence helpers. No application object,
-- readiness literal, reference row, policy or hosted marker is installed here.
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

CREATE TEMP TABLE wi70_expected(stage text PRIMARY KEY,metadata jsonb NOT NULL,buckets jsonb NOT NULL) ON COMMIT DROP;
CREATE TEMP TABLE wi70_seals(stage text PRIMARY KEY,seal jsonb NOT NULL) ON COMMIT DROP;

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

CREATE FUNCTION pg_temp.wi70_assert_metadata(p_stage text) RETURNS void LANGUAGE plpgsql SET search_path=pg_catalog AS $metadata$
DECLARE actual jsonb; expected jsonb; expected_buckets jsonb;
BEGIN
 PERFORM pg_temp.wi70_target();
 SELECT metadata,buckets INTO expected,expected_buckets FROM pg_temp.wi70_expected WHERE stage=p_stage;
 IF expected IS NULL OR expected_buckets IS NULL THEN RAISE EXCEPTION 'WI70_NATIVE_EXPECTATION_MISSING'; END IF;
 actual:=pg_temp.wi70_snapshot();
 IF actual IS DISTINCT FROM expected THEN
 RAISE EXCEPTION 'WI70_NATIVE_FULL_METADATA_MISMATCH' USING DETAIL=jsonb_build_object('stage',p_stage,
 'expectedSha256',encode(sha256(convert_to(expected::text,'UTF8')),'hex'),
 'actualSha256',encode(sha256(convert_to(actual::text,'UTF8')),'hex'),
 'changedTopLevelKeys',(SELECT jsonb_agg(key ORDER BY key) FROM jsonb_each(expected) x
 WHERE actual->key IS DISTINCT FROM value))::text; END IF;
 IF pg_temp.wi70_buckets() IS DISTINCT FROM expected_buckets THEN
 RAISE EXCEPTION 'WI70_NATIVE_STORAGE_METADATA_MISMATCH' USING DETAIL=p_stage; END IF;
END $metadata$;

CREATE FUNCTION pg_temp.wi70_seal() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $seals$
 SELECT jsonb_build_object('schema_digest',private.closure_schema_digest_v5_139(),
 'erasure_digest',private.closure_erasure_program_digest_v5(),'source_digest',private.closure_source_digest_v5())
$seals$;

CREATE FUNCTION pg_temp.wi70_assert_seal(p_stage text) RETURNS void LANGUAGE plpgsql SET search_path=pg_catalog AS $assert_seal$
DECLARE expected jsonb; actual jsonb;
BEGIN
 SELECT seal INTO expected FROM pg_temp.wi70_seals WHERE stage=p_stage;
 actual:=pg_temp.wi70_seal();
 IF expected IS NULL OR (SELECT count(*) FROM jsonb_object_keys(expected))<>3
 OR EXISTS(SELECT 1 FROM jsonb_each_text(expected) x WHERE value IS NULL OR value !~ '^[a-f0-9]{64}$')
 OR actual IS DISTINCT FROM expected THEN RAISE EXCEPTION 'WI70_NATIVE_LOCAL_SEAL_MISMATCH' USING DETAIL=p_stage; END IF;
END $assert_seal$;

CREATE FUNCTION pg_temp.wi70_physical() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $physical$
 SELECT jsonb_build_object('relnatts',c.relnatts,'attributes',
 (SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid))
 FROM pg_class c WHERE c.oid='private.data_export_artifacts'::regclass
$physical$;

CREATE FUNCTION pg_temp.wi70_manual_physical() RETURNS void LANGUAGE plpgsql SET search_path=pg_catalog AS $manual$
DECLARE before_image jsonb; actual jsonb;
BEGIN
 SELECT value INTO before_image FROM pg_temp.wi70_physical_before;
 actual:=pg_temp.wi70_physical();
 IF (before_image->>'relnatts')::integer<>25 OR (actual->>'relnatts')::integer<>28
 OR (SELECT jsonb_agg(a ORDER BY (a->>'attnum')::integer) FROM jsonb_array_elements(actual->'attributes') a
 WHERE (a->>'attnum')::integer<=25) IS DISTINCT FROM before_image->'attributes'
 OR (SELECT jsonb_agg((a->>'attnum')::integer ORDER BY (a->>'attnum')::integer)
 FROM jsonb_array_elements(actual->'attributes') a WHERE (a->>'attisdropped')::boolean)
 IS DISTINCT FROM '[26,27,28]'::jsonb
 OR (SELECT count(*) FROM jsonb_array_elements(actual->'attributes'))
 <> jsonb_array_length(before_image->'attributes')+3 THEN
 RAISE EXCEPTION 'WI70_NATIVE_MANUAL_RESTORE_PHYSICAL_DELTA_UNREVIEWED'; END IF;
END $manual$;

CREATE FUNCTION pg_temp.wi70_phase(p_phase text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $phase$
DECLARE snapshot jsonb; seal jsonb; physical jsonb; expected_stage text;
BEGIN
 expected_stage:=CASE p_phase WHEN 'BASELINE' THEN 'BASELINE'
 WHEN 'SQL006_FORWARD' THEN 'SQL006_AFTER' WHEN 'SQL006_RESTORED' THEN 'BASELINE'
 WHEN 'SQL006_FINAL' THEN 'SQL006_AFTER' WHEN 'WI70_FORWARD' THEN 'WI70_AFTER'
 WHEN 'WI70_MANUAL_ROLLBACK' THEN 'WI70_MANUAL' WHEN 'WI70_SAVEPOINT_RESTORED' THEN 'SQL006_AFTER'
 WHEN 'WI70_FINAL' THEN 'WI70_AFTER' END;
 IF expected_stage IS NULL THEN RAISE EXCEPTION 'WI70_NATIVE_UNKNOWN_PHASE'; END IF;
 IF current_setting('check_function_bodies')<>'on' THEN
 RAISE EXCEPTION 'WI70_NATIVE_FUNCTION_BODY_CHECKS_REQUIRED'; END IF;
 PERFORM pg_temp.wi70_assert_metadata(expected_stage);
 PERFORM pg_temp.wi70_assert_seal(CASE WHEN expected_stage='WI70_MANUAL' THEN 'SQL006_AFTER' ELSE expected_stage END);
 snapshot:=pg_temp.wi70_snapshot(); seal:=pg_temp.wi70_seal(); physical:=pg_temp.wi70_physical();
 RETURN jsonb_build_object('phase',p_phase,'scope','ISOLATED_NATIVE_REHEARSAL',
 'checkFunctionBodies',current_setting('check_function_bodies'),
 'applicationFunctions',(SELECT count(*) FROM jsonb_array_elements(snapshot->'catalog_sections'->'function_inventory') f
 WHERE f->>'schema' IN ('public','private','rls_private')),
 'applicationRelations',jsonb_array_length(snapshot->'catalog_sections'->'application_relations'),
 'metadataSha256',encode(sha256(convert_to(snapshot::text,'UTF8')),'hex'),
 'functionDefinitionsSha256',encode(sha256(convert_to((snapshot->'function_definitions')::text,'UTF8')),'hex'),
 'catalogSectionSha256',(SELECT jsonb_object_agg(key,encode(sha256(convert_to(value::text,'UTF8')),'hex'))
 FROM jsonb_each(snapshot->'catalog_sections')),
 'seals',seal,'readiness',private.retention_ai_source_ready(),
 'bindingsUnbound',private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL
 AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL,
 'buckets',pg_temp.wi70_buckets(),'physicalSha256',encode(sha256(convert_to(physical::text,'UTF8')),'hex'),
 'relnatts',(physical->>'relnatts')::integer,
 'droppedAttributePositions',(SELECT coalesce(jsonb_agg((a->>'attnum')::integer ORDER BY (a->>'attnum')::integer),'[]'::jsonb)
 FROM jsonb_array_elements(physical->'attributes') a WHERE (a->>'attisdropped')::boolean),
 'exportArtifacts',(SELECT count(*) FROM private.data_export_artifacts),
 'exportRequests',(SELECT count(*) FROM public.data_export_requests));
END $phase$;
