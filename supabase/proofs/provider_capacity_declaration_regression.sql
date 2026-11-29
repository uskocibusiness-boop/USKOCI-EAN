-- Synthetic owner/session and versioning checks; all fixtures rolled back.
DO $test$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); sa uuid:=gen_random_uuid(); sb uuid:=gen_random_uuid(); k uuid:=gen_random_uuid(); v jsonb; x jsonb; r private.provider_capacity_declarations_v1; before_count bigint; cfg jsonb;
BEGIN
 SELECT count(*) INTO before_count FROM private.provider_capacity_declarations_v1;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud) VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated'),(b,b::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 INSERT INTO auth.sessions(id,user_id) VALUES(sa,a),(sb,b);
 PERFORM set_config('request.jwt.claim.sub',a::text,true);PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',sa)::text,true);
 v:=public.rpc_get_my_provider_capacity_v1();
 IF v->>'accountId' IS DISTINCT FROM a::text OR v->>'capacity' IS DISTINCT FROM 'UNKNOWN' OR v->>'revision' IS DISTINCT FROM '0' THEN RAISE EXCEPTION 'DEFAULT_NOT_UNKNOWN';END IF;
 v:=public.rpc_declare_my_provider_capacity_v1('PRIVATE',0,k);
 x:=public.rpc_declare_my_provider_capacity_v1('PRIVATE',0,k);
 IF v->>'accountId' IS DISTINCT FROM a::text OR v IS DISTINCT FROM x OR v->>'revision' IS DISTINCT FROM '1' THEN RAISE EXCEPTION 'REPLAY_FAILED';END IF;
 BEGIN PERFORM public.rpc_declare_my_provider_capacity_v1('BUSINESS',0,k);RAISE EXCEPTION 'KEY_REUSE';EXCEPTION WHEN invalid_parameter_value THEN IF SQLERRM<>'IDEMPOTENCY_KEY_REUSED' THEN RAISE;END IF;END;
 BEGIN PERFORM public.rpc_declare_my_provider_capacity_v1('BUSINESS',0,gen_random_uuid());RAISE EXCEPTION 'STALE_BYPASS';EXCEPTION WHEN SQLSTATE 'PT409' THEN IF SQLERRM<>'PROVIDER_CAPACITY_STALE' THEN RAISE;END IF;END;
 v:=public.rpc_declare_my_provider_capacity_v1('BUSINESS',1,gen_random_uuid());
 IF v->>'revision' IS DISTINCT FROM '2' OR NOT EXISTS(SELECT 1 FROM private.provider_capacity_declarations_v1 WHERE account_id=a AND revision=1 AND capacity='PRIVATE') THEN RAISE EXCEPTION 'HISTORY_LOST';END IF;
 SELECT * INTO STRICT r FROM private.provider_capacity_declarations_v1 WHERE account_id=a AND revision=2;
 IF private.closure_redaction_patch_v5('private.provider_capacity_declarations_v1',to_jsonb(r),a,gen_random_uuid()) IS DISTINCT FROM '{"operation":"DELETE","patch":{}}'::jsonb OR private.closure_redaction_patch_v5('private.provider_capacity_declarations_v1',to_jsonb(r),b,gen_random_uuid()) IS NOT NULL THEN RAISE EXCEPTION 'OWNER_PATCH';END IF;
 cfg:='{"delivery":{"datasets":[{"key":"ownProviderCapacityDeclarations","mode":"INCLUDE","fields":["revision","capacity","declaredAt"]}]}}';
 v:=private.data_export_snapshot(a,gen_random_uuid(),cfg,clock_timestamp())::jsonb;
 x:=private.data_export_snapshot(b,gen_random_uuid(),cfg,clock_timestamp())::jsonb;
 IF (v#>>'{datasetCounts,ownProviderCapacityDeclarations}')::int IS DISTINCT FROM 2 OR (x#>>'{datasetCounts,ownProviderCapacityDeclarations}')::int IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'EXPORT_SCOPE';END IF;
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',sb)::text,true);
 BEGIN PERFORM public.rpc_get_my_provider_capacity_v1();RAISE EXCEPTION 'FOREIGN_SESSION';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_NOT_ELIGIBLE' THEN RAISE;END IF;END;
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',sa)::text,true);
 INSERT INTO private.account_closure_requests(account_id,state,revision) VALUES(a,'READY',1);
 BEGIN PERFORM public.rpc_declare_my_provider_capacity_v1('PRIVATE',2,gen_random_uuid());RAISE EXCEPTION 'CLOSING_BYPASS';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE;END IF;END;
 RAISE EXCEPTION 'rollback' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b)) OR (SELECT count(*) FROM private.provider_capacity_declarations_v1)<>before_count THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: unknown default, explicit declaration, replay, stale revision, immutable history, owner export/erasure plan, foreign session and closing fences, rollback' result;