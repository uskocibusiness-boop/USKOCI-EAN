-- Temporary native evidence only. No application source or reference fixture.
CREATE FUNCTION pg_temp.agreement_physical() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $physical$
 SELECT coalesce(jsonb_agg(jsonb_build_object('relation',c.oid::regclass::text,'relnatts',c.relnatts,
 'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid))
 ORDER BY c.oid::regclass::text),'[]'::jsonb)
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m')
$physical$;

-- PostgreSQL17.12 gives each ADD COLUMN a new WAL-LSN pg_attver, including
-- after SAVEPOINT rollback (upstream bcbcbd5a23c6740a55d024a5e24c003fc1f2891a).
-- Keep the complete raw image above. Only the four declared new columns may
-- replace this internal token in the separate forward/replay comparison image.
CREATE FUNCTION pg_temp.agreement_replay_physical(p_image jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $replay_physical$
DECLARE result jsonb:=p_image; versions jsonb:='{}'; r record; a record;
 identity text; options jsonb; token text; version numeric;
BEGIN
 IF current_setting('composite_type_mismatch',true) IS DISTINCT FROM 'error' THEN
  RAISE EXCEPTION 'AGREEMENT_CONTENT_NATIVE_COMPOSITE_SAFETY_REQUIRED'; END IF;
 FOR r IN SELECT value,ordinality FROM jsonb_array_elements(p_image) WITH ORDINALITY LOOP
  FOR a IN SELECT value,ordinality FROM jsonb_array_elements(r.value->'attributes') WITH ORDINALITY LOOP
   identity:=(r.value->>'relation')||'.'||(a.value->>'attname');
   IF identity=ANY(ARRAY['private.retention_jobs.agreement_id','private.retention_jobs.group_id',
      'public.agreement_execution.cancelled_at','public.agreement_execution.cancelled_at_source']) THEN
    options:=a.value->'attoptions';
    IF jsonb_typeof(options) IS DISTINCT FROM 'array' OR jsonb_array_length(options)<>1
      OR (a.value->>'attisdropped')::boolean OR (a.value->>'attnum')::integer<=0
      OR versions ? identity THEN
     RAISE EXCEPTION 'AGREEMENT_CONTENT_NATIVE_NEW_COLUMN_OPTIONS_INVALID'; END IF;
    token:=options->>0;
    -- reloptions.c attoptions_set_version stores the WAL LSN with %llu,
    -- not pg_lsn's slash notation. Preserve the exact decimal engine token.
    IF token IS NULL OR token !~ '^pg_attver=[1-9][0-9]{0,19}$' THEN
     RAISE EXCEPTION 'AGREEMENT_CONTENT_NATIVE_ATTRIBUTE_VERSION_INVALID'; END IF;
    version:=substring(token FROM 11)::numeric;
    IF version<=0 OR version>18446744073709551615 THEN
     RAISE EXCEPTION 'AGREEMENT_CONTENT_NATIVE_ATTRIBUTE_VERSION_RANGE'; END IF;
    versions:=versions||jsonb_build_object(identity,substring(token FROM 11));
    result:=jsonb_set(result,ARRAY[(r.ordinality-1)::text,'attributes',(a.ordinality-1)::text,'attoptions'],
      '["pg_attver=DECLARED_NEW_COLUMN_VERSION"]'::jsonb,false);
   END IF;
  END LOOP;
 END LOOP;
 RETURN jsonb_build_object('physical',result,'versions',versions);
END $replay_physical$;

CREATE FUNCTION pg_temp.agreement_seal() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $seal$
 SELECT pg_temp.wi70_seal()||jsonb_build_object('export_projection_digest',private.data_export_projection_sha_v5())
$seal$;

CREATE FUNCTION pg_temp.agreement_phase(p_phase text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $phase$
DECLARE expected_stage text; snapshot jsonb; seals jsonb; expected jsonb; physical jsonb; replay jsonb;
BEGIN
 expected_stage:=CASE p_phase WHEN 'AGREEMENT_BASELINE' THEN 'AGREEMENT_BASELINE'
 WHEN 'AGREEMENT_SAVEPOINT_RESTORED' THEN 'AGREEMENT_BASELINE'
 WHEN 'AGREEMENT_FORWARD' THEN 'AGREEMENT_AFTER' WHEN 'AGREEMENT_FINAL' THEN 'AGREEMENT_AFTER' END;
 IF expected_stage IS NULL OR current_setting('check_function_bodies')<>'on' THEN
 RAISE EXCEPTION 'AGREEMENT_CONTENT_NATIVE_PHASE_OR_BODY_CHECKS_INVALID'; END IF;
 PERFORM pg_temp.wi70_assert_metadata(expected_stage);
 SELECT seal INTO expected FROM pg_temp.wi70_seals WHERE stage=expected_stage;
 seals:=pg_temp.agreement_seal();
 IF expected IS NULL OR expected IS DISTINCT FROM seals
 OR (SELECT count(*) FROM jsonb_object_keys(seals))<>4
 OR EXISTS(SELECT 1 FROM jsonb_each_text(seals) x WHERE value IS NULL OR value !~ '^[a-f0-9]{64}$') THEN
 RAISE EXCEPTION 'AGREEMENT_CONTENT_NATIVE_EXACT_SEAL_MISMATCH'; END IF;
 snapshot:=pg_temp.wi70_snapshot(); physical:=pg_temp.agreement_physical();
 replay:=pg_temp.agreement_replay_physical(physical);
 IF expected_stage='AGREEMENT_BASELINE'
 AND physical IS DISTINCT FROM (SELECT value FROM pg_temp.agreement_physical_before) THEN
 RAISE EXCEPTION 'AGREEMENT_CONTENT_NATIVE_PHYSICAL_SAVEPOINT_RESTORE_MISMATCH'; END IF;
 RETURN jsonb_build_object('phase',p_phase,'scope','ISOLATED_NATIVE_REHEARSAL',
 'checkFunctionBodies',current_setting('check_function_bodies'),
 'applicationFunctions',(SELECT count(*) FROM jsonb_array_elements(snapshot->'catalog_sections'->'function_inventory') f
 WHERE f->>'schema' IN('public','private','rls_private')),
 'applicationRelations',jsonb_array_length(snapshot->'catalog_sections'->'application_relations'),
 'applicationTables',(SELECT count(*) FROM jsonb_array_elements(snapshot->'catalog_sections'->'application_relations') r WHERE r->>'kind' IN('r','p')),
 'metadataSha256',encode(sha256(convert_to(snapshot::text,'UTF8')),'hex'),
 'functionDefinitionsSha256',encode(sha256(convert_to((snapshot->'function_definitions')::text,'UTF8')),'hex'),
 'physicalSha256',encode(sha256(convert_to(physical::text,'UTF8')),'hex'),
 'physicalReplaySha256',encode(sha256(convert_to((replay->'physical')::text,'UTF8')),'hex'),
 'newColumnVersions',replay->'versions',
 'attributeVersionEncoding','UNSIGNED_DECIMAL_WAL_LSN',
 'compositeTypeMismatch',current_setting('composite_type_mismatch'),
 'physicalLayoutSha256',(SELECT encode(sha256(convert_to(jsonb_agg(
   jsonb_build_array(r->>'relation',r->'relnatts') ORDER BY r->>'relation')::text,'UTF8')),'hex')
   FROM jsonb_array_elements(physical) r),
 'physicalFieldsSha256',(SELECT jsonb_object_agg(field,field_sha ORDER BY field) FROM (
   SELECT p.key field,encode(sha256(convert_to(jsonb_agg(
     jsonb_build_array(r->>'relation',(a->>'attnum')::integer,p.value)
     ORDER BY r->>'relation',(a->>'attnum')::integer)::text,'UTF8')),'hex') field_sha
   FROM jsonb_array_elements(physical) r
   CROSS JOIN LATERAL jsonb_array_elements(r->'attributes') a
   CROSS JOIN LATERAL jsonb_each(a) p GROUP BY p.key) field_hashes),
 'seals',seals,'readiness',private.retention_ai_source_ready(),
 'bindingsUnbound',private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL
 AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL,
 'buckets',pg_temp.wi70_buckets());
END $phase$;
