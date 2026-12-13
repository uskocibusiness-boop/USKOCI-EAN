-- Pozivalac drži SAVEPOINT pre svih ovih privremenih objekata i radi ROLLBACK.
CREATE TEMP TABLE o10_behavior_observations(name text PRIMARY KEY,value jsonb NOT NULL) ON COMMIT DROP;
CREATE TEMP TABLE o10_ready_original ON COMMIT DROP AS
 SELECT pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure) definition,
  private.closure_source_digest_v5() source_sha,private.closure_erasure_program_digest_v5() erasure_sha;
CREATE FUNCTION pg_temp.o10_fixture_seal() RETURNS void LANGUAGE plpgsql SET search_path=pg_catalog AS $fixture_seal$
DECLARE original text;historical text;candidate text;actual text;erasure text;
BEGIN
 SELECT definition INTO STRICT original FROM pg_temp.o10_ready_original;
 SELECT (regexp_match(original,$pattern$closure_source_digest_v5\(\)\s*=\s*'([a-f0-9]{64})'$pattern$))[1] INTO historical;
 actual:=private.closure_source_digest_v5();erasure:=private.closure_erasure_program_digest_v5();
 IF historical IS NULL OR actual IS NULL OR erasure IS NULL
 OR (length(original)-length(replace(original,historical,'')))/64<>1
 THEN RAISE EXCEPTION 'O10_NATIVE_TEHNICKI_ULAZ_NEODREDJEN';END IF;
 candidate:=replace(original,historical,actual);
 EXECUTE candidate;
 IF private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_source_digest_v5() IS DISTINCT FROM actual
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM erasure
 THEN RAISE EXCEPTION 'O10_NATIVE_STRUKTURNI_GATE_PROMENJEN';END IF;
END $fixture_seal$;
DO $activate_fixture$ BEGIN
 IF private.retention_ai_source_ready() IS DISTINCT FROM false THEN RAISE EXCEPTION 'O10_NATIVE_POCETNI_GATE_OTVOREN';END IF;
 PERFORM pg_temp.o10_fixture_seal();
END $activate_fixture$;

__FIXTURE_SQL__

DO $business$ DECLARE
 a uuid:='00000000-0000-4000-8000-00000000d101';b uuid:='00000000-0000-4000-8000-00000000d102';j jsonb;r jsonb;v jsonb;
 task_id uuid:='00000000-0000-4000-8000-00000000d120';g uuid:='00000000-0000-4000-8000-00000000d190';
BEGIN
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 PERFORM pg_temp.o10_task('00000000-0000-4000-8000-00000000d123',29,false);
 PERFORM pg_temp.o10_task('00000000-0000-4000-8000-00000000d124',NULL,false);
 IF public.rpc_claim_retention_job(a)->>'kind'<>'NONE' THEN RAISE EXCEPTION 'O10_NATIVE_PRERANO_BRISANJE';END IF;
 PERFORM pg_temp.o10_task(task_id,31,true);
 BEGIN DELETE FROM private.need_publication_decisions WHERE need_id=task_id;
  RAISE EXCEPTION 'O10_NATIVE_ODLUKA_NIJE_IMUTABILNA';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE '%PUBLICATION_DECISION_IMMUTABLE%' THEN RAISE;END IF;END;
 INSERT INTO public.ai_conversations(id,account_id,purpose,status) VALUES(g,b,'NEED_INTAKE','OPEN');
 INSERT INTO private.retention_scan_cursors(scope_id,conversation_id,abandoned_at,need_id,terminal_at)
 SELECT '00000000-0000-0000-0000-000000000000',g,clock_timestamp(),id,retention_terminal_at FROM public.needs WHERE id=task_id;
 j:=public.rpc_claim_retention_job(a);
 IF j->>'kind'<>'CLAIMED' OR j->>'dataset'<>'NEED_TERMINAL_NO_AGREEMENT' THEN RAISE EXCEPTION 'O10_NATIVE_CLAIM_NEUSPEO';END IF;
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 IF r->>'status'<>'SUCCEEDED' OR r->'deletedTask' IS DISTINCT FROM 'true'::jsonb
 OR EXISTS(SELECT 1 FROM public.needs WHERE id=task_id)
 OR EXISTS(SELECT 1 FROM public.need_sensitive WHERE need_id=task_id)
 OR EXISTS(SELECT 1 FROM private.need_publication_decisions WHERE need_id=task_id)
 OR EXISTS(SELECT 1 FROM public.opportunity_deliveries WHERE need_id=task_id)
 OR EXISTS(SELECT 1 FROM private.dispatch_match_facts_v1 WHERE need_id=task_id AND source_kind IN(13,14))
 THEN RAISE EXCEPTION 'O10_NATIVE_POTPUNI_DELETE_NEUSPEO' USING DETAIL=r::text;END IF;
 IF public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid)->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'O10_NATIVE_REPLAY_NEUSPEO';END IF;
 BEGIN PERFORM public.rpc_execute_retention_job((j->>'jobId')::uuid,gen_random_uuid());RAISE EXCEPTION 'O10_NATIVE_STARI_ATTEMPT_PRIHVACEN';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL;END;
 SELECT private.closure_redaction_patch_v5('private.retention_scan_cursors',to_jsonb(t),a,g) INTO v
 FROM private.retention_scan_cursors t WHERE scope_id='00000000-0000-0000-0000-000000000000';
 IF v IS DISTINCT FROM '{"operation":"UPDATE","patch":{"need_id":null,"terminal_at":null}}'::jsonb
 THEN RAISE EXCEPTION 'O10_NATIVE_GLOBALNI_CURSOR_OWNERSHIP_NEUSPEO';END IF;
 v:=private.data_export_snapshot(a,gen_random_uuid(),jsonb_build_object('delivery',jsonb_build_object('datasets',
  (SELECT jsonb_agg(x||'{"mode":"INCLUDE"}'::jsonb) FROM jsonb_array_elements(private.data_export_dataset_catalog()) x
   WHERE x->>'key' IN('needs','ownRetentionCursor')))),clock_timestamp())::jsonb;
 IF jsonb_array_length(v#>'{datasets,needs}')<>2 OR jsonb_array_length(v#>'{datasets,ownRetentionCursor}')<>1
 OR NOT((v#>'{datasets,ownRetentionCursor,0}')?'lastDataset')
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v#>'{datasets,needs}') x WHERE x?'retentionTerminalAt')
 THEN RAISE EXCEPTION 'O10_NATIVE_EXPORT_KOLONE_NEDOSTAJU';END IF;
 INSERT INTO pg_temp.o10_behavior_observations VALUES('potpuniDelete',jsonb_build_object('status',r->>'status','deletedRows',r->'deletedRows',
  'idempotentReplay',true,'staleAttemptRejected',true,'globalCursorPeerPreserved',true,'exportColumnsIncluded',true));
END $business$;

-- Kasni pad: stvarni DELETE program mora vratiti prethodno obrisanu decu.
CREATE FUNCTION pg_temp.o10_fail_delete() RETURNS trigger LANGUAGE plpgsql AS $failure$
BEGIN RAISE EXCEPTION 'O10_SINTETICKI_KASNI_PAD';END $failure$;
CREATE TRIGGER o10_synthetic_late_failure BEFORE DELETE ON public.needs FOR EACH ROW EXECUTE FUNCTION pg_temp.o10_fail_delete();
DO $retry$ DECLARE a uuid:='00000000-0000-4000-8000-00000000d101';n uuid:='00000000-0000-4000-8000-00000000d121';j jsonb;r jsonb;retry jsonb;
BEGIN
 PERFORM pg_temp.o10_fixture_seal();
 PERFORM pg_temp.o10_task(n,31,true);
 j:=public.rpc_claim_retention_job(a);r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 IF r->>'code'<>'EXECUTION_FAILED' OR NOT EXISTS(SELECT 1 FROM public.needs WHERE id=n)
 OR NOT EXISTS(SELECT 1 FROM public.need_sensitive WHERE need_id=n)
 OR NOT EXISTS(SELECT 1 FROM private.need_publication_decisions WHERE need_id=n)
 OR NOT EXISTS(SELECT 1 FROM public.opportunity_deliveries WHERE need_id=n)
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE execution_backend_pid IS NOT NULL OR execution_transaction_id IS NOT NULL)
 THEN RAISE EXCEPTION 'O10_NATIVE_PODTRANSAKCIJA_NIJE_VRACENA' USING DETAIL=r::text;END IF;
 DROP TRIGGER o10_synthetic_late_failure ON public.needs;
 PERFORM pg_temp.o10_fixture_seal();
 UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp()-interval '1 second' WHERE id=(j->>'jobId')::uuid;
 retry:=public.rpc_claim_retention_job(a);r:=public.rpc_execute_retention_job((retry->>'jobId')::uuid,(retry->>'attemptId')::uuid);
 IF retry->>'attemptId'=j->>'attemptId' OR r->>'status'<>'SUCCEEDED' THEN RAISE EXCEPTION 'O10_NATIVE_RETRY_NEUSPEO' USING DETAIL=r::text;END IF;
 INSERT INTO pg_temp.o10_behavior_observations VALUES('kasniPadIRetry','{"childrenRestored":true,"newAttempt":true,"status":"SUCCEEDED"}');
END $retry$;

DO $hold$ DECLARE a uuid:='00000000-0000-4000-8000-00000000d101';b uuid:='00000000-0000-4000-8000-00000000d102';
 n uuid:='00000000-0000-4000-8000-00000000d122';j jsonb;r jsonb;
BEGIN
 PERFORM pg_temp.o10_task(n,31,true);j:=public.rpc_claim_retention_job(a);
 INSERT INTO private.retention_holds(account_id,hold_key,active,revision) VALUES(b,'o10_native_recipient_hold',true,1);
 IF private.retention_task_candidate(n)->>'code'<>'HELD' THEN RAISE EXCEPTION 'O10_NATIVE_HOLD_PRIMAOCA_IZOSTAVLJEN';END IF;
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 IF r->>'code'<>'HELD' OR NOT EXISTS(SELECT 1 FROM public.opportunity_deliveries WHERE need_id=n AND worker_account_id=b)
 THEN RAISE EXCEPTION 'O10_NATIVE_HOLD_POSLE_CLAIM_NEUSPEO';END IF;
 UPDATE private.retention_holds SET active=false,revision=revision+1 WHERE account_id=b;
 UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp()-interval '1 second' WHERE id=(j->>'jobId')::uuid;
 j:=public.rpc_claim_retention_job(a);r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 IF r->>'status'<>'SUCCEEDED' THEN RAISE EXCEPTION 'O10_NATIVE_HOLD_RELEASE_RETRY_NEUSPEO' USING DETAIL=r::text;END IF;
 INSERT INTO pg_temp.o10_behavior_observations VALUES('holdPrimaoca','{"afterClaim":"HELD","recipientRowsPreserved":true,"afterRelease":"SUCCEEDED"}');
END $hold$;

DO $private_acl$ BEGIN
 IF has_function_privilege('service_role','private.execute_retention_task(private.retention_jobs)','EXECUTE')
 OR has_function_privilege('authenticated','private.claim_retention_task(uuid,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'O10_NATIVE_PRIVATNI_EXECUTOR_JAVNO_DOSTUPAN';END IF;
END $private_acl$;
SELECT jsonb_build_object('status','O10_NATIVE_POSLOVNI_TOKOVI_PASS','scope','OWNED_TRANSACTION_ONLY_TECHNICAL_FIXTURE',
 'observations',(SELECT jsonb_object_agg(name,value ORDER BY name) FROM pg_temp.o10_behavior_observations),
 'realTriggerGraph',true,'fixtureReadiness',private.retention_ai_source_ready(),'permanentPolicyActivated',false);
