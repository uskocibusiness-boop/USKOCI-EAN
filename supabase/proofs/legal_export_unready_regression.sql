-- DEV: synthetic account, no activation or user-visible artifacts.
DO $test$
DECLARE a uuid:=gen_random_uuid();sid uuid:=gen_random_uuid();b jsonb;before_exports bigint;before_acceptance bigint;
BEGIN
 SELECT count(*) INTO before_exports FROM public.data_export_requests;
 SELECT count(*) INTO before_acceptance FROM public.account_legal_acceptance_events;
 IF private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'UNEXPECTED_ACTIVE_EXPORT';END IF;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud) VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 INSERT INTO auth.sessions(id,user_id) VALUES(sid,a);
 PERFORM set_config('request.jwt.claim.sub',a::text,true);PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',sid)::text,true);
 b:=public.rpc_get_legal_bundle();
 IF b->'ready' IS DISTINCT FROM 'false'::jsonb OR b->'documents' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'UNPUBLISHED_BUNDLE_EXPOSED';END IF;
 BEGIN
 PERFORM public.rpc_accept_reviewed_legal_bundle('fixture-legal-unpublished-001',repeat('1',64),repeat('2',64));
 RAISE EXCEPTION 'UNPUBLISHED_ACCEPTANCE';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'LEGAL_DOCUMENTS_NOT_PUBLISHED' THEN RAISE;END IF;END;
 BEGIN
 PERFORM public.rpc_request_data_export('fixture-export-unpublished-001');
 RAISE EXCEPTION 'UNFULFILLABLE_EXPORT_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'DATA_EXPORT_POLICY_NOT_READY' THEN RAISE;END IF;END;
 IF EXISTS(SELECT 1 FROM public.data_export_requests WHERE account_id=a) OR EXISTS(SELECT 1 FROM public.account_legal_acceptance_events WHERE account_id=a) THEN RAISE EXCEPTION 'UNSAFE_WRITE';END IF;
 RAISE EXCEPTION 'rollback' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id=a) OR (SELECT count(*) FROM public.data_export_requests)<>before_exports OR (SELECT count(*) FROM public.account_legal_acceptance_events)<>before_acceptance THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: unpublished legal bundle and unready export reject writes, synthetic account rolled back' result;