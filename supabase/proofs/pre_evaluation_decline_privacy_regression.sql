-- DEV/disposable only; synthetic writes rolled back.
DO $test$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); rv uuid:=gen_random_uuid(); rv2 uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); g uuid:=gen_random_uuid(); att uuid; v jsonb; e private.ai_task_review_pre_evaluations; d private.response_decline_commands; config jsonb; before_a bigint;before_d bigint;
BEGIN
 SELECT count(*) INTO before_a FROM private.ai_task_review_pre_evaluations;
 SELECT count(*) INTO before_d FROM private.response_decline_commands;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud) VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated'),(b,b::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 PERFORM set_config('request.jwt.claim.role','service_role',true);
 INSERT INTO private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,source_hash,policy_binding,envelope,expires_at) VALUES
 (rv,a,c,gen_random_uuid(),repeat('1',64),'{}','{}',clock_timestamp()+interval '1 hour'),
 (rv2,b,gen_random_uuid(),gen_random_uuid(),repeat('2',64),'{}','{}',clock_timestamp()+interval '1 hour');
 v:=public.rpc_claim_ai_task_review_pre_evaluation_service(a,rv,repeat('1',64),repeat('3',64));
 IF v->>'state' IS DISTINCT FROM 'ACQUIRED' THEN RAISE EXCEPTION 'CLAIM_FAILED';END IF;
 att:=(v->>'attemptId')::uuid;
 IF NOT ('PENDING_WORKFLOW'=ANY(private.closure_blockers_v5(a))) THEN RAISE EXCEPTION 'INFLIGHT_NOT_BLOCKED';END IF;
 v:=public.rpc_claim_ai_task_review_pre_evaluation_service(a,rv,repeat('1',64),repeat('3',64));
 IF v->>'state' IS DISTINCT FROM 'PENDING' OR v->>'attemptId' IS NOT NULL THEN RAISE EXCEPTION 'DUPLICATE_CLAIM';END IF;
 v:=public.rpc_complete_ai_task_review_pre_evaluation_service(a,repeat('1',64),att,'ALLOW',ARRAY['RULE_A'],ARRAY['SAFE_A'],'test-model');
 IF v->>'state' IS DISTINCT FROM 'DECIDED' THEN RAISE EXCEPTION 'SETTLEMENT_FAILED';END IF;
 v:=public.rpc_read_ai_task_review_pre_evaluation_service(a,repeat('1',64),repeat('3',64));
 IF v->>'outcome' IS DISTINCT FROM 'ALLOW' THEN RAISE EXCEPTION 'READ_FAILED';END IF;
 SELECT * INTO STRICT e FROM private.ai_task_review_pre_evaluations WHERE account_id=a;
 IF private.closure_redaction_patch_v5('private.ai_task_review_pre_evaluations',to_jsonb(e),a,g) IS DISTINCT FROM '{"operation":"DELETE","patch":{}}'::jsonb OR private.closure_redaction_patch_v5('private.ai_task_review_pre_evaluations',to_jsonb(e),b,g) IS NOT NULL THEN RAISE EXCEPTION 'PRE_EVALUATION_OWNER_PATCH';END IF;
 INSERT INTO private.response_decline_commands(requester_account_id,client_request_id,request_hash,response_id,response_version,result) VALUES(a,'fixture-a',repeat('a',64),gen_random_uuid(),1,'{"status":"NOT_SELECTED"}'),(b,'fixture-b',repeat('b',64),gen_random_uuid(),1,'{"status":"NOT_SELECTED"}');
 SELECT * INTO STRICT d FROM private.response_decline_commands WHERE requester_account_id=a;
 IF private.closure_redaction_patch_v5('private.response_decline_commands',to_jsonb(d),a,g) IS DISTINCT FROM '{"operation":"DELETE","patch":{}}'::jsonb OR private.closure_redaction_patch_v5('private.response_decline_commands',to_jsonb(d),b,g) IS NOT NULL THEN RAISE EXCEPTION 'DECLINE_OWNER_PATCH';END IF;
 config:='{"delivery":{"datasets":[{"key":"ownTaskPreEvaluations","mode":"INCLUDE","fields":["reviewId","outcome"]},{"key":"ownResponseDeclines","mode":"INCLUDE","fields":["responseId","status"]}]}}';
 v:=private.data_export_snapshot(a,gen_random_uuid(),config,clock_timestamp())::jsonb;
 IF v#>>'{datasets,ownTaskPreEvaluations,0,reviewId}' IS DISTINCT FROM rv::text OR (v#>>'{datasetCounts,ownResponseDeclines}')::int IS DISTINCT FROM 1 OR v#>>'{datasets,ownResponseDeclines,0,responseId}' IS DISTINCT FROM d.response_id::text THEN RAISE EXCEPTION 'OWNER_EXPORT_FAILED';END IF;
 INSERT INTO private.account_closure_requests(account_id,state,revision) VALUES(a,'READY',1);
 BEGIN PERFORM public.rpc_read_ai_task_review_pre_evaluation_service(a,repeat('1',64),repeat('3',64));RAISE EXCEPTION 'READ_BYPASS';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE;END IF;END;
 BEGIN PERFORM public.rpc_complete_ai_task_review_pre_evaluation_service(a,repeat('1',64),att,'ALLOW',ARRAY['RULE_A'],ARRAY['SAFE_A'],'test-model');RAISE EXCEPTION 'COMPLETE_BYPASS';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE;END IF;END;
 PERFORM set_config('request.jwt.claim.sub',a::text,true);PERFORM set_config('request.jwt.claim.role','authenticated',true);
 BEGIN PERFORM public.rpc_decline_response(gen_random_uuid(),1,1,'fixture-close');RAISE EXCEPTION 'DECLINE_BYPASS';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE;END IF;END;
 RAISE EXCEPTION 'rollback' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b)) OR (SELECT count(*) FROM private.ai_task_review_pre_evaluations)<>before_a OR (SELECT count(*) FROM private.response_decline_commands)<>before_d THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: pre-evaluation claim/replay/settle/read, active workflow blocker, owner patches and projections, closing guards, rollback' result;