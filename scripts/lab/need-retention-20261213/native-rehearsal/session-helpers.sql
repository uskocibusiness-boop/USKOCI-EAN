-- Reuses WI70's owned target/snapshot/strict metadata helpers in this session.
__RETENTION_SEAL_INPUT_HELPERS__

CREATE TEMP TABLE retention_replay_checks(proof jsonb NOT NULL) ON COMMIT DROP;

CREATE FUNCTION pg_temp.retention_validate_seal_observation(p jsonb) RETURNS void
LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $validate_inputs$
BEGIN
 IF p IS NULL OR jsonb_typeof(p)<>'object'
 OR p-ARRAY['rowTypeName','rowTypeOid','rawInputs','seals']<>'{}'::jsonb
 OR p->>'rowTypeName' IS DISTINCT FROM 'private.retention_storage_actions'
 OR coalesce(p->>'rowTypeOid','') !~ '^[1-9][0-9]{0,9}$'
 OR jsonb_typeof(p->'rawInputs') IS DISTINCT FROM 'object'
 OR jsonb_typeof(p->'seals') IS DISTINCT FROM 'object' THEN
  RAISE EXCEPTION 'NEED_RETENTION_REPLAY_INPUT_SHAPE_CHANGED'; END IF;
 IF (p->>'rowTypeOid')::bigint>4294967295
 OR (SELECT array_agg(key ORDER BY key) FROM jsonb_each(p->'rawInputs'))
    IS DISTINCT FROM ARRAY['erasure_digest','schema_digest','source_digest']::text[]
 OR (SELECT array_agg(key ORDER BY key) FROM jsonb_each(p->'seals'))
    IS DISTINCT FROM ARRAY['erasure_digest','schema_digest','source_digest']::text[]
 OR EXISTS(SELECT 1 FROM jsonb_each(p->'rawInputs') x WHERE jsonb_typeof(value)<>'string')
 OR EXISTS(SELECT 1 FROM jsonb_each(p->'seals') x WHERE jsonb_typeof(value)<>'string'
    OR coalesce(p->'seals'->>key,'') !~ '^[a-f0-9]{64}$') THEN
  RAISE EXCEPTION 'NEED_RETENTION_REPLAY_INPUT_SHAPE_CHANGED'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_each_text(p->'rawInputs') x
  WHERE encode(sha256(convert_to(value,'UTF8')),'hex') IS DISTINCT FROM p->'seals'->>key) THEN
  RAISE EXCEPTION 'NEED_RETENTION_REPLAY_RAW_INPUT_HASH_MISMATCH'; END IF;
END $validate_inputs$;

CREATE FUNCTION pg_temp.retention_seal_observation() RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $observe_inputs$
DECLARE observation jsonb;
BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_each_text(__RETENTION_SEAL_BODY_PINS__::jsonb) pin
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(pin.key)
  WHERE md5(p.prosrc) IS DISTINCT FROM pin.value) THEN
  RAISE EXCEPTION 'NEED_RETENTION_REPLAY_DIGEST_DEFINITION_CHANGED'; END IF;
 observation:=jsonb_build_object('rowTypeName','private.retention_storage_actions',
  'rowTypeOid',(SELECT c.reltype::text FROM pg_class c
    WHERE c.oid='private.retention_storage_actions'::regclass
    AND c.reltype='private.retention_storage_actions'::regtype::oid),
  'rawInputs',jsonb_build_object('schema_digest',pg_temp.retention_schema_digest_input(),
    'erasure_digest',pg_temp.retention_erasure_digest_input(),
    'source_digest',pg_temp.retention_source_digest_input()),'seals',pg_temp.wi70_seal());
 PERFORM pg_temp.retention_validate_seal_observation(observation);
 RETURN observation;
END $observe_inputs$;

CREATE FUNCTION pg_temp.retention_compare_replay_inputs(first_input jsonb,last_input jsonb) RETURNS jsonb
LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $compare_inputs$
DECLARE before_erasure jsonb; after_erasure jsonb; old_oid text; new_oid text;
 signature text; argument_index integer; position integer; matching integer;
 before_row jsonb; after_row jsonb; before_args text[]; after_args text[];
 first_prefix text; last_prefix text; normalized_source text; changes jsonb:='[]';
BEGIN
 PERFORM pg_temp.retention_validate_seal_observation(first_input);
 PERFORM pg_temp.retention_validate_seal_observation(last_input);
 old_oid:=first_input->>'rowTypeOid'; new_oid:=last_input->>'rowTypeOid';
 IF old_oid=new_oid THEN RAISE EXCEPTION 'NEED_RETENTION_REPLAY_ROWTYPE_NOT_REALLOCATED'; END IF;
 IF first_input->'rawInputs'->>'schema_digest' IS DISTINCT FROM last_input->'rawInputs'->>'schema_digest' THEN
  RAISE EXCEPTION 'NEED_RETENTION_REPLAY_SCHEMA_INPUT_CHANGED'; END IF;
 before_erasure:=(first_input->'rawInputs'->>'erasure_digest')::jsonb;
 after_erasure:=(last_input->'rawInputs'->>'erasure_digest')::jsonb;
 IF jsonb_typeof(before_erasure->'functions') IS DISTINCT FROM 'array'
 OR jsonb_typeof(after_erasure->'functions') IS DISTINCT FROM 'array'
 OR before_erasure::text IS DISTINCT FROM first_input->'rawInputs'->>'erasure_digest'
 OR after_erasure::text IS DISTINCT FROM last_input->'rawInputs'->>'erasure_digest' THEN
  RAISE EXCEPTION 'NEED_RETENTION_REPLAY_ERASURE_INPUT_SHAPE_CHANGED'; END IF;
 FOR signature,argument_index IN SELECT * FROM (VALUES
  ('private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)',1),
  ('private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)',0)) reviewed(signature,argument_index)
 LOOP
  SELECT count(*),min(ordinality)::integer-1 INTO matching,position
   FROM jsonb_array_elements(before_erasure->'functions') WITH ORDINALITY r(value,ordinality)
   WHERE value->>'signature'=signature;
  IF matching<>1 OR (SELECT count(*) FROM jsonb_array_elements(after_erasure->'functions') r
    WHERE r->>'signature'=signature)<>1 THEN
   RAISE EXCEPTION 'NEED_RETENTION_REPLAY_TYPED_SIGNATURE_CHANGED'; END IF;
  before_row:=before_erasure->'functions'->position;
  after_row:=after_erasure->'functions'->position;
  before_args:=string_to_array(before_row->>'args',' ');
  after_args:=string_to_array(after_row->>'args',' ');
  IF after_row->>'signature' IS DISTINCT FROM signature
  OR coalesce(before_row->>'args','') !~ '^[1-9][0-9]* [1-9][0-9]*$'
  OR coalesce(after_row->>'args','') !~ '^[1-9][0-9]* [1-9][0-9]*$'
  OR before_args[argument_index+1] IS DISTINCT FROM old_oid
  OR after_args[argument_index+1] IS DISTINCT FROM new_oid
  OR before_args[2-argument_index] IS DISTINCT FROM after_args[2-argument_index]
  OR before_args[2-argument_index] IN(old_oid,new_oid) THEN
   RAISE EXCEPTION 'NEED_RETENTION_REPLAY_ARGUMENT_CHANGE'; END IF;
  -- Only this one field in these two exact rows may change. Every other
  -- function/ACL/owner/body/result/config and every other payload key stays raw.
  after_erasure:=jsonb_set(after_erasure,ARRAY['functions',position::text,'args'],before_row->'args',false);
  changes:=changes||jsonb_build_array(jsonb_build_object('signature',signature,
   'argumentIndex',argument_index,'beforeArgs',before_row->>'args','afterArgs',after_row->>'args'));
 END LOOP;
 IF after_erasure::text IS DISTINCT FROM first_input->'rawInputs'->>'erasure_digest' THEN
  RAISE EXCEPTION 'NEED_RETENTION_REPLAY_ERASURE_INPUT_CHANGED'; END IF;
 first_prefix:=(first_input->'seals'->>'schema_digest')||':'||(first_input->'seals'->>'erasure_digest')||':';
 last_prefix:=(last_input->'seals'->>'schema_digest')||':'||(last_input->'seals'->>'erasure_digest')||':';
 IF left(first_input->'rawInputs'->>'source_digest',length(first_prefix)) IS DISTINCT FROM first_prefix
 OR left(last_input->'rawInputs'->>'source_digest',length(last_prefix)) IS DISTINCT FROM last_prefix THEN
  RAISE EXCEPTION 'NEED_RETENTION_REPLAY_SOURCE_ENVELOPE_CHANGED'; END IF;
 normalized_source:=first_prefix||substring(last_input->'rawInputs'->>'source_digest' FROM length(last_prefix)+1);
 IF normalized_source IS DISTINCT FROM first_input->'rawInputs'->>'source_digest' THEN
  RAISE EXCEPTION 'NEED_RETENTION_REPLAY_SOURCE_INPUT_CHANGED'; END IF;
 RETURN jsonb_build_object('status','EXACT_TWO_SIGNATURE_ROWTYPE_OID_REPLAY_INPUTS_PASS',
  'rawOidDelta',jsonb_build_object('type','private.retention_storage_actions',
    'before',old_oid,'after',new_oid,'functions',changes),
  'firstForwardSeals',first_input->'seals','finalReplaySeals',last_input->'seals',
  'normalizedInputSha256',jsonb_build_object(
    'schema_digest',encode(sha256(convert_to(first_input->'rawInputs'->>'schema_digest','UTF8')),'hex'),
    'erasure_digest',encode(sha256(convert_to(after_erasure::text,'UTF8')),'hex'),
    'source_digest',encode(sha256(convert_to(normalized_source,'UTF8')),'hex')));
END $compare_inputs$;

CREATE FUNCTION pg_temp.retention_admit_final_replay(first_input jsonb) RETURNS void
LANGUAGE plpgsql SET search_path=pg_catalog AS $admit_inputs$
DECLARE last_input jsonb; proof jsonb;
BEGIN
 PERFORM pg_temp.wi70_assert_metadata('RETENTION_AFTER');
 IF EXISTS(SELECT 1 FROM pg_temp.wi70_seals WHERE stage='RETENTION_AFTER')
 OR EXISTS(SELECT 1 FROM pg_temp.retention_replay_checks) THEN
  RAISE EXCEPTION 'NEED_RETENTION_REPLAY_ALREADY_BOUND'; END IF;
 last_input:=pg_temp.retention_seal_observation();
 proof:=pg_temp.retention_compare_replay_inputs(first_input,last_input);
 -- Binding is allowed only after full expected metadata and exact raw input
 -- comparisons. Later phases/connections must keep this final actual seal.
 INSERT INTO pg_temp.wi70_seals VALUES('RETENTION_AFTER',last_input->'seals');
 INSERT INTO pg_temp.retention_replay_checks VALUES(proof);
END $admit_inputs$;

CREATE FUNCTION pg_temp.retention_physical() RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $physical$
 SELECT jsonb_object_agg(n.nspname||'.'||c.relname,jsonb_build_object('relnatts',c.relnatts,'attributes',
 (SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid)))
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE (n.nspname,c.relname) IN (('public','needs'),('private','retention_jobs'),('private','retention_scan_cursors'))
$physical$;

CREATE FUNCTION pg_temp.retention_phase(p_phase text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $phase$
DECLARE expected_stage text; snapshot jsonb; physical jsonb; replay_proof jsonb;
BEGIN
 expected_stage:=CASE p_phase WHEN 'RETENTION_BASELINE' THEN 'RETENTION_BASELINE'
 WHEN 'RETENTION_FORWARD' THEN 'RETENTION_AFTER' WHEN 'RETENTION_MANUAL_ROLLBACK' THEN 'RETENTION_MANUAL'
 WHEN 'RETENTION_SAVEPOINT_RESTORED' THEN 'RETENTION_BASELINE' WHEN 'RETENTION_FINAL' THEN 'RETENTION_AFTER' END;
 IF expected_stage IS NULL OR current_setting('check_function_bodies')<>'on' THEN
 RAISE EXCEPTION 'NEED_RETENTION_NATIVE_INVALID_PHASE'; END IF;
 PERFORM pg_temp.wi70_assert_metadata(expected_stage);
 PERFORM pg_temp.wi70_assert_seal(CASE WHEN expected_stage='RETENTION_MANUAL' THEN 'RETENTION_BASELINE' ELSE expected_stage END);
 IF p_phase='RETENTION_FINAL' THEN
  IF (SELECT count(*) FROM pg_temp.retention_replay_checks)<>1 THEN
   RAISE EXCEPTION 'NEED_RETENTION_REPLAY_INPUT_PROOF_REQUIRED'; END IF;
  SELECT proof INTO replay_proof FROM pg_temp.retention_replay_checks;
  IF replay_proof->'finalReplaySeals' IS DISTINCT FROM pg_temp.wi70_seal() THEN
   RAISE EXCEPTION 'NEED_RETENTION_REPLAY_FINAL_SEAL_CHANGED'; END IF;
 END IF;
 snapshot:=pg_temp.wi70_snapshot(); physical:=pg_temp.retention_physical();
 RETURN jsonb_build_object('phase',p_phase,'scope','ISOLATED_NATIVE_REHEARSAL',
 'applicationFunctions',(SELECT count(*) FROM jsonb_array_elements(snapshot->'catalog_sections'->'function_inventory') f
  WHERE f->>'schema' IN ('public','private','rls_private')),
 'applicationRelations',jsonb_array_length(snapshot->'catalog_sections'->'application_relations'),
 'metadataSha256',encode(sha256(convert_to(snapshot::text,'UTF8')),'hex'),
 'seals',pg_temp.wi70_seal(),'sealReplay',replay_proof,'readiness',private.retention_ai_source_ready(),
 'bindingsUnbound',private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL
  AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL,
 'checkFunctionBodies',current_setting('check_function_bodies'),
 'buckets',pg_temp.wi70_buckets(),'physicalSha256',encode(sha256(convert_to(physical::text,'UTF8')),'hex'));
END $phase$;
