-- Run only on isolated LAB with the synthetic paired profile fixture.
-- Every write, including the receipt, is rolled back.
BEGIN;
DO $probe$
DECLARE v_account uuid; v_requester uuid; v_revision text;
 v_req uuid:=gen_random_uuid(); v_receipt jsonb; v_replay jsonb;
BEGIN
 SELECT account_id,(array_agg(id) filter(where kind='REQUESTER'))[1]
 INTO v_account,v_requester FROM public.app_profiles GROUP BY account_id
 HAVING count(*) filter(where kind='REQUESTER')=1
    AND count(*) filter(where kind='WORKER')=1 LIMIT 1;
 IF v_account IS NULL THEN RAISE EXCEPTION 'ONE_NAME_FIXTURE_MISSING'; END IF;
 PERFORM set_config('request.jwt.claim.sub',v_account::text,true);
 v_revision:=private.requester_identity_document(v_requester)->>'revision';
 v_receipt:=public.rpc_save_requester_profile(v_revision,to_jsonb('LAB one-name probe'::text),v_req);
 IF (SELECT count(DISTINCT display_name) FROM public.app_profiles
      WHERE account_id=v_account AND kind IN ('REQUESTER','WORKER'))<>1
    OR (SELECT min(display_name) FROM public.app_profiles
      WHERE account_id=v_account AND kind IN ('REQUESTER','WORKER'))<>'LAB one-name probe'
 THEN RAISE EXCEPTION 'ONE_NAME_ATOMIC_RESULT_FAILED'; END IF;
 v_replay:=public.rpc_save_requester_profile(v_revision,to_jsonb('LAB one-name probe'::text),v_req);
 IF v_receipt->>'saved'<>'true' OR v_replay->>'idempotentReplay'<>'true'
 THEN RAISE EXCEPTION 'ONE_NAME_RECEIPT_FAILED'; END IF;
END $probe$;
ROLLBACK;
