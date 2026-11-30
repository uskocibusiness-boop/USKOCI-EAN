-- DEV/disposable only. All fixtures roll back; never enable a policy or call Storage.
DO $test$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); p uuid:=gen_random_uuid();
 r uuid:=gen_random_uuid(); g uuid:=gen_random_uuid(); k uuid:=gen_random_uuid(); token uuid;
 t timestamptz:=clock_timestamp(); v jsonb; x private.data_export_artifacts;
BEGIN
 IF private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'EXPECTED_CLOSED_EXPORT'; END IF;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud)
 VALUES(a,a::text||'@example.invalid',t,'{}','{}','authenticated','authenticated'),
 (b,b::text||'@example.invalid',t,'{}','{}','authenticated','authenticated');
 -- Retired synthetic FK target only. No active legal/retention policy.
 INSERT INTO private.retention_policy_sets(id,policy_version,counsel_reference,effective_at,published_at,retired_at)
 VALUES(p,'fixture-'||p::text,'Synthetic rollback fixture only',t-interval '3 days',t-interval '4 days',t-interval '2 days');
 IF private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'UNSAFE_POLICY_ACTIVATION'; END IF;
 INSERT INTO public.data_export_requests(id,account_id,client_request_id,status,requested_at,completed_at)
 VALUES(r,a,'fixture-'||r::text,'READY',t-interval '2 days',t-interval '1 day');
 INSERT INTO private.data_export_artifacts(id,receipt_id,account_id,attempt_number,policy_id,policy_sha256,policy_binding,
 snapshot_text,byte_length,sha256,md5,object_path,created_at,lease_until,artifact_expires_at,snapshot_expires_at,verified_at,
 download_grant_id,download_grant_expires_at,cleanup_not_before)
 VALUES(g,r,a,1,p,repeat('1',64),'{}','{}',2,encode(extensions.digest(convert_to('{}','UTF8'),'sha256'),'hex'),md5('{}'),
 a::text||'/'||r::text||'/'||g::text||'.json',t-interval '2 days',t-interval '1 day',t-interval '1 hour',t-interval '1 hour',
 t-interval '1 day',k,t-interval '1 hour',t-interval '1 hour');
 UPDATE public.data_export_requests SET active_export_attempt_id=g,export_attempt_count=1 WHERE id=r;
 PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',b)::text,true);
 BEGIN
  PERFORM public.rpc_claim_data_export_cleanup(r,a);
  RAISE EXCEPTION 'UNAUTHORIZED_CLEANUP';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.role','service_role',true);
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 v:=public.rpc_claim_data_export_cleanup(r,b);
 IF v->>'kind' IS DISTINCT FROM 'NONE' THEN RAISE EXCEPTION 'CROSS_OWNER_CLAIM'; END IF;
 v:=public.rpc_claim_data_export_cleanup(r,a);
 IF v->>'kind' IS DISTINCT FROM 'CLAIMED' OR v->>'artifactGeneration' IS DISTINCT FROM g::text
 OR v->>'accountId' IS DISTINCT FROM a::text OR v->>'objectPath' IS DISTINCT FROM a::text||'/'||r::text||'/'||g::text||'.json' THEN RAISE EXCEPTION 'WRONG_CLAIM'; END IF;
 token:=(v->>'cleanupAttemptId')::uuid;
 SELECT * INTO STRICT x FROM private.data_export_artifacts WHERE id=g;
 IF x.download_grant_id IS NOT NULL OR (SELECT status FROM public.data_export_requests WHERE id=r)<>'EXPIRED' THEN RAISE EXCEPTION 'GRANT_NOT_REVOKED'; END IF;
 IF public.rpc_claim_data_export_cleanup(r,a)->>'kind' IS DISTINCT FROM 'NONE' THEN RAISE EXCEPTION 'DUPLICATE_CLAIM'; END IF;
 BEGIN
  PERFORM public.rpc_complete_data_export_cleanup(r,g,gen_random_uuid(),true);
  RAISE EXCEPTION 'STALE_COMPLETION_ACCEPTED';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL; END;
 -- Simulate a failed Storage result. No external calls; no physical-deletion claim.
 v:=public.rpc_complete_data_export_cleanup(r,g,token,false);
 IF v->'deleted' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'FAILURE_NOT_RECORDED'; END IF;
 SELECT * INTO STRICT x FROM private.data_export_artifacts WHERE id=g;
 IF x.deleted_at IS NOT NULL OR x.cleanup_next_at<=clock_timestamp() OR x.snapshot_text IS NOT NULL THEN RAISE EXCEPTION 'FAILURE_OR_SNAPSHOT_STATE'; END IF;
 IF public.rpc_claim_data_export_cleanup(r,a)->>'kind' IS DISTINCT FROM 'NONE' THEN RAISE EXCEPTION 'EARLY_RETRY'; END IF;
 -- Advance only the synthetic fixture's retry clock.
 UPDATE private.data_export_artifacts SET cleanup_next_at=clock_timestamp()-interval '1 second' WHERE id=g;
 v:=public.rpc_claim_data_export_cleanup(r,a);
 IF v->>'kind' IS DISTINCT FROM 'CLAIMED' OR v->>'cleanupAttemptId' IS NOT DISTINCT FROM token::text THEN RAISE EXCEPTION 'RETRY_NOT_FENCED'; END IF;
 token:=(v->>'cleanupAttemptId')::uuid;
 -- Simulated positive receipt checks the ledger, not Storage.
 v:=public.rpc_complete_data_export_cleanup(r,g,token,true);
 IF v->'deleted' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'COMPLETION_INVALID'; END IF;
 SELECT * INTO STRICT x FROM private.data_export_artifacts WHERE id=g;
 IF x.deleted_at IS NULL OR x.cleanup_deleted IS DISTINCT FROM true OR x.snapshot_text IS NOT NULL THEN RAISE EXCEPTION 'COMPLETION_STATE_INVALID'; END IF;
 IF public.rpc_complete_data_export_cleanup(r,g,token,true) IS DISTINCT FROM v THEN RAISE EXCEPTION 'REPLAY_INVALID'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'POLICY_CHANGED'; END IF;
 RAISE EXCEPTION 'rollback fixture' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b)) OR EXISTS(SELECT 1 FROM private.retention_policy_sets WHERE id=p)
 OR EXISTS(SELECT 1 FROM public.data_export_requests WHERE id=r) OR EXISTS(SELECT 1 FROM private.data_export_artifacts WHERE id=g)
 THEN RAISE EXCEPTION 'ROLLBACK_FAILED'; END IF;
END $test$;
SELECT 'PASS: expired export cleanup ownership, lease, stale completion, failure, retry, replay and rollback (simulated Storage receipt)' AS result;
