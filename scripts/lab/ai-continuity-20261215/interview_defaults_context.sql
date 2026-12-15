-- Apply as one transaction via Supabase migrations. No user-data or budget mutation.
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::integer/10000<>17
 OR current_setting('check_function_bodies')<>'on'
 OR (SELECT system_identifier::text FROM pg_control_system())<>'7703760980994770283'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'INTERVIEW_WRONG_TARGET';END IF;
END $target$;
SELECT pg_advisory_xact_lock(hashtextextended('uskoci:operational850:source-admission',0));
LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions,
 private.processor_map_sets,private.processor_provider_inventory,private.closure_source_v5,private.closure_erasure_source_v5,
 private.retention_jobs,private.retention_storage_actions,private.closure_executions_v5,private.closure_actions_v5,
 public.data_export_requests,private.data_export_artifacts IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE storage.objects IN SHARE MODE;
DO $guard$ BEGIN
 IF private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_erasure_binding_v5() IS NULL OR private.data_export_policy_binding() IS NULL
 OR private.closure_source_digest_v5() IS DISTINCT FROM '807a2c99e3cfdd4a7201620795fe7bec8c1d5bd23d109314900a811c41c757d5'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '7fb10a9fc3b1af400b4b4a817def3e5c18038b7aea68966e208578a751e2d002'
 OR EXISTS (SELECT 1 FROM (VALUES
 ('public.rpc_ai_prepare_input_service(uuid,uuid,uuid,uuid,text,jsonb)','f706be19d2fb447a61a371ccedee05fd','{postgres=X/postgres,service_role=X/postgres}'),
 ('public.rpc_claim_worker_ai_turn_service(uuid,uuid,uuid,text)','a67f32714af116470424dedb4323999f','{postgres=X/postgres,service_role=X/postgres}'),
 ('public.rpc_read_worker_ai_context_service(uuid,uuid)','f7d0b176366e311c1659fa1a5713e36b','{postgres=X/postgres,service_role=X/postgres}'),
 ('private.retention_ai_source_ready()','32e2022455a8ee20e748457b5fb1ce2d','{postgres=X/postgres}'))
 x(sig,body,acl) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.sig)
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body OR p.proacl::text IS DISTINCT FROM x.acl
 OR pg_get_userbyid(p.proowner)<>'postgres' OR NOT p.prosecdef
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'INTERVIEW_PRE_DRIFT'; END IF;
END $guard$;
-- In-memory fixtures also exercise this exact change against the historical R06 body.
DO $sampling$ DECLARE d text; BEGIN
 d:=pg_get_functiondef('public.rpc_ai_prepare_input_service(uuid,uuid,uuid,uuid,text,jsonb)'::regprocedure);
 d:=replace(d,$was$  OR jsonb_typeof(request#>'{generationConfig,temperature}') IS DISTINCT FROM 'number'
  OR NOT((request#>>'{generationConfig,temperature}')::numeric BETWEEN 0 AND 1)$was$,$now$  OR ((request->'generationConfig')?'temperature' AND
      (jsonb_typeof(request#>'{generationConfig,temperature}') IS DISTINCT FROM 'number'
       OR NOT((request#>>'{generationConfig,temperature}')::numeric BETWEEN 0 AND 1)))$now$);
 d:=replace(d,$was$  OR request#>'{generationConfig,thinkingConfig}' IS DISTINCT FROM '{"thinkingBudget":0}'::jsonb$was$,$now$  OR ((request->'generationConfig')?'thinkingConfig' AND request#>'{generationConfig,thinkingConfig}' NOT IN
     ('{"thinkingBudget":0}'::jsonb,'{"thinkingLevel":"LOW"}'::jsonb,'{"thinkingLevel":"MEDIUM"}'::jsonb))$now$);
 EXECUTE d;
END $sampling$;

DO $context$ DECLARE d text; BEGIN
 d:=pg_get_functiondef('public.rpc_claim_worker_ai_turn_service(uuid,uuid,uuid,text)'::regprocedure);
 d:=replace(d,$was$ perform public.rpc_read_worker_ai_context_service(p_account_id,p_conversation_id);
$was$,$now$$now$);
 d:=replace(d,$was$ return jsonb_build_object('acquired',true,'turn',private.worker_ai_turn_document(t.turn_id));$was$,$now$ -- Resolve the context once, after attaching the owned input. Refusal of a
 -- closed, stale or blocked profile rolls back the entire claim and message.
 return jsonb_build_object('acquired',true,'turn',private.worker_ai_turn_document(t.turn_id),
   'context',public.rpc_read_worker_ai_context_service(p_account_id,p_conversation_id));$now$);
 EXECUTE d;
END $context$;

-- The reviewed generation shape is part of the existing erasure program digest.
-- Bind only the computed postimage. Never copy an arbitrary live digest.
DO $seal$ DECLARE d text; BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM '1a0fb8bead079f0d494245b54f4eed59dcdab94c0ef10aeb813f2e6f583199dd'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '99caafe8aa13afc6849f18c6bebf6ed8e6ed9ae52963d3cecd14ada573a2f390'
 THEN RAISE EXCEPTION 'INTERVIEW_UNEXPECTED_PROGRAM'; END IF;
 d:=pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure);
 EXECUTE replace(d,'807a2c99e3cfdd4a7201620795fe7bec8c1d5bd23d109314900a811c41c757d5','1a0fb8bead079f0d494245b54f4eed59dcdab94c0ef10aeb813f2e6f583199dd');
 UPDATE private.closure_erasure_source_v5 SET sha256='1a0fb8bead079f0d494245b54f4eed59dcdab94c0ef10aeb813f2e6f583199dd'
 WHERE singleton AND sha256='807a2c99e3cfdd4a7201620795fe7bec8c1d5bd23d109314900a811c41c757d5';
 IF NOT FOUND THEN RAISE EXCEPTION 'INTERVIEW_SEAL_CHANGED'; END IF;
END $seal$;
DO $guard$ BEGIN
 IF private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_erasure_binding_v5() IS NULL OR private.data_export_policy_binding() IS NULL
 OR private.closure_source_digest_v5() IS DISTINCT FROM '1a0fb8bead079f0d494245b54f4eed59dcdab94c0ef10aeb813f2e6f583199dd'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '99caafe8aa13afc6849f18c6bebf6ed8e6ed9ae52963d3cecd14ada573a2f390'
 OR EXISTS (SELECT 1 FROM (VALUES
 ('public.rpc_ai_prepare_input_service(uuid,uuid,uuid,uuid,text,jsonb)','c1dfa6c2b4bf1b9c317384beeb9805d5','{postgres=X/postgres,service_role=X/postgres}'),
 ('public.rpc_claim_worker_ai_turn_service(uuid,uuid,uuid,text)','f503691d06e2f6c999b01c925e377f1f','{postgres=X/postgres,service_role=X/postgres}'),
 ('public.rpc_read_worker_ai_context_service(uuid,uuid)','f7d0b176366e311c1659fa1a5713e36b','{postgres=X/postgres,service_role=X/postgres}'),
 ('private.retention_ai_source_ready()','fbaed2294a9a330a0e3913ef9c42104e','{postgres=X/postgres}'))
 x(sig,body,acl) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.sig)
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body OR p.proacl::text IS DISTINCT FROM x.acl
 OR pg_get_userbyid(p.proowner)<>'postgres' OR NOT p.prosecdef
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'INTERVIEW_POST_DRIFT'; END IF;
END $guard$;
