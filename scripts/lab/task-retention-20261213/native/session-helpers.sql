-- Lokalni privremeni helperi dopunjuju postojeći owned target/capture/seal ugovor.
CREATE FUNCTION pg_temp.o10_physical() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $physical$
 SELECT jsonb_object_agg(c.oid::regclass::text,jsonb_build_object('relnatts',c.relnatts,'attributes',
  (SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid)))
 FROM pg_class c WHERE c.oid IN('private.retention_jobs'::regclass,'private.retention_scan_cursors'::regclass,'public.needs'::regclass)
$physical$;

CREATE FUNCTION pg_temp.o10_manual_physical() RETURNS void LANGUAGE plpgsql SET search_path=pg_catalog AS $manual$
DECLARE previous jsonb;actual jsonb;r record;old_count integer;delta integer;
BEGIN
 SELECT value INTO previous FROM pg_temp.o10_physical_before;actual:=pg_temp.o10_physical();
 FOR r IN SELECT key,value FROM jsonb_each(previous) LOOP
  old_count:=(r.value->>'relnatts')::integer;delta:=CASE r.key WHEN 'public.needs' THEN 1 ELSE 3 END;
  IF (actual#>>ARRAY[r.key,'relnatts'])::integer<>old_count+delta
  OR (SELECT jsonb_agg(a ORDER BY (a->>'attnum')::integer) FROM jsonb_array_elements(actual#>ARRAY[r.key,'attributes']) a
   WHERE (a->>'attnum')::integer<=old_count) IS DISTINCT FROM r.value->'attributes'
  OR (SELECT count(*) FROM jsonb_array_elements(actual#>ARRAY[r.key,'attributes']) a WHERE (a->>'attisdropped')::boolean)
   <>(SELECT count(*) FROM jsonb_array_elements(r.value->'attributes') a WHERE (a->>'attisdropped')::boolean)+delta
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(actual#>ARRAY[r.key,'attributes']) a
   WHERE (a->>'attnum')::integer>old_count AND NOT(a->>'attisdropped')::boolean)
  THEN RAISE EXCEPTION 'O10_NATIVE_MANUALNI_RESTORE_ODSTUPANJE';END IF;
 END LOOP;
END $manual$;

CREATE FUNCTION pg_temp.o10_phase(p_phase text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $phase$
DECLARE expected_stage text;image jsonb;
BEGIN
 expected_stage:=CASE p_phase WHEN 'O10_BASELINE' THEN 'BASELINE' WHEN 'O10_FORWARD' THEN 'O10_AFTER'
  WHEN 'O10_MANUAL_ROLLBACK' THEN 'O10_MANUAL' WHEN 'O10_SAVEPOINT_RESTORED' THEN 'BASELINE' WHEN 'O10_FINAL' THEN 'O10_AFTER' END;
 IF expected_stage IS NULL OR current_setting('check_function_bodies')<>'on' THEN RAISE EXCEPTION 'O10_NATIVE_NEPOZNATA_FAZA';END IF;
 PERFORM pg_temp.o10_assert_metadata(expected_stage);
 PERFORM pg_temp.o10_assert_seal(CASE WHEN expected_stage='O10_MANUAL' THEN 'BASELINE' ELSE expected_stage END);
 image:=pg_temp.o10_snapshot();
 RETURN jsonb_build_object('phase',p_phase,'scope','ISOLATED_NATIVE_REHEARSAL','checkFunctionBodies',current_setting('check_function_bodies'),
  'applicationFunctions',(SELECT count(*) FROM jsonb_array_elements(image->'function_inventory') x WHERE x->>'schema' IN('private','public','rls_private')),
  'applicationRelations',jsonb_array_length(image#>'{catalog_sections,application_relations}'),
  'metadataSha256',encode(sha256(convert_to(image::text,'UTF8')),'hex'),
  'seals',pg_temp.o10_seal(),'physicalSha256',encode(sha256(convert_to(pg_temp.o10_physical()::text,'UTF8')),'hex'),
  'readiness',private.retention_ai_source_ready(),'bindingsUnbound',private.closure_binding_v5() IS NULL
   AND private.closure_erasure_binding_v5() IS NULL AND private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL);
END $phase$;
