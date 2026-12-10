-- Dopuna 9 t.19: completion and blind ratings through the real functions (lab only, synthetic load set, rolled back).
-- The owner selects an application (a real Dogovor with the exact place opened), the worker reports the work done, the owner
-- confirms it, then the ratings: the first one stays hidden from the public reputation until the other side rates too (or the
-- 336 h window closes), a second rating by the same person and a rating by an outsider are refused by name.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE r(k text, ok boolean, info text);
CREATE FUNCTION pg_temp.act(u uuid) RETURNS void LANGUAGE plpgsql AS $$ BEGIN
  RESET ROLE;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;
END $$;
DO $s$
DECLARE need uuid; owner uuid; rid uuid; h text; worker uuid; outsider uuid; agr uuid; ver int; rep_before jsonb; rep_mid jsonb; rep_after jsonb;
  e text; nrev int;
BEGIN
  SELECT n.id, n.requester_account_id, n.revision, x.id, v.content_hash, x.worker_account_id
    INTO need, owner, nrev, rid, h, worker
    FROM public.needs n JOIN auth.users u ON u.id = n.requester_account_id
    JOIN public.marketplace_responses x ON x.need_id = n.id AND x.status = 'SUBMITTED'
    JOIN public.marketplace_response_versions v ON v.response_id = x.id AND v.version = x.current_version
   WHERE u.email LIKE '%@load.uskoci.invalid' AND n.status = 'PUBLISHED' AND n.required_slots = 1
     AND NOT EXISTS (SELECT 1 FROM public.need_selections s WHERE s.need_id = n.id)
     AND private.worker_need_match_v1(n.id, x.worker_profile_id)
   ORDER BY md5(n.id::text) LIMIT 1;
  SELECT a.id INTO outsider FROM public.app_accounts a JOIN auth.users u ON u.id = a.id
   WHERE u.email LIKE '%@load.uskoci.invalid' AND a.id NOT IN (owner, worker) ORDER BY a.id LIMIT 1;

  PERFORM pg_temp.act(owner);
  PERFORM public.rpc_select_response(need, nrev, rid, 1, h, 'lab-rating-select');
  RESET ROLE;
  SELECT a.id, a.current_version INTO agr, ver FROM public.agreements a WHERE a.need_id = need;
  INSERT INTO r VALUES ('dogovor_confirmed', (SELECT status = 'CONFIRMED' FROM public.agreements WHERE id = agr), agr::text);
  INSERT INTO r VALUES ('exact_place_granted', EXISTS (SELECT 1 FROM public.access_grants g WHERE g.agreement_id = agr
    AND g.channel = 'EXACT_LOCATION' AND g.status = 'GRANTED' AND g.granted_to_account_id = worker), null);

  -- A rating before completion is refused.
  PERFORM pg_temp.act(owner);
  BEGIN PERFORM public.rpc_submit_agreement_review_v2(agr, worker, '5'::jsonb, '[]'::jsonb, gen_random_uuid()); e := 'accepted';
  EXCEPTION WHEN others THEN e := sqlerrm; END;
  RESET ROLE; INSERT INTO r VALUES ('review_before_completion_refused', e = 'REVIEW_NOT_COMPLETED', e);

  PERFORM pg_temp.act(worker);
  PERFORM public.rpc_mark_work_done(agr, ver);
  RESET ROLE;
  SELECT current_version INTO ver FROM public.agreements WHERE id = agr;
  PERFORM pg_temp.act(owner);
  PERFORM public.rpc_confirm_completion(agr, ver);
  RESET ROLE;
  INSERT INTO r VALUES ('completed', (SELECT status = 'COMPLETED' FROM public.agreements WHERE id = agr), null);

  PERFORM pg_temp.act(outsider); rep_before := public.rpc_get_account_reputation(worker); RESET ROLE;
  PERFORM pg_temp.act(owner);
  PERFORM public.rpc_submit_agreement_review_v2(agr, worker, '5'::jsonb, '[]'::jsonb, gen_random_uuid(), to_jsonb('Tačno i pažljivo.'::text));
  BEGIN PERFORM public.rpc_submit_agreement_review_v2(agr, worker, '4'::jsonb, '[]'::jsonb, gen_random_uuid()); e := 'accepted';
  EXCEPTION WHEN others THEN e := sqlerrm; END;
  RESET ROLE; INSERT INTO r VALUES ('second_review_refused', e = 'REVIEW_ALREADY_SUBMITTED', e);

  PERFORM pg_temp.act(outsider);
  rep_mid := public.rpc_get_account_reputation(worker);
  BEGIN PERFORM public.rpc_submit_agreement_review_v2(agr, worker, '1'::jsonb, '[]'::jsonb, gen_random_uuid()); e := 'accepted';
  EXCEPTION WHEN others THEN e := sqlerrm; END;
  RESET ROLE;
  INSERT INTO r VALUES ('outsider_review_refused', e = 'REVIEW_NOT_ALLOWED', e);
  INSERT INTO r VALUES ('first_review_hidden_until_counterpart', rep_mid->'reviewCount' = rep_before->'reviewCount', rep_before::text || ' -> ' || rep_mid::text);

  PERFORM pg_temp.act(worker);
  PERFORM public.rpc_submit_agreement_review_v2(agr, owner, '4'::jsonb, '[]'::jsonb, gen_random_uuid());
  RESET ROLE;
  PERFORM pg_temp.act(outsider); rep_after := public.rpc_get_account_reputation(worker); RESET ROLE;
  INSERT INTO r VALUES ('both_reviews_published', (rep_after->>'reviewCount')::int = (rep_before->>'reviewCount')::int + 1, rep_after::text);
END $s$;
SELECT k, ok, left(info, 140) FROM r;
DO $c$ BEGIN
  IF EXISTS (SELECT 1 FROM r WHERE ok IS NOT TRUE) OR (SELECT count(*) FROM r) <> 8 THEN
    RAISE EXCEPTION 'LAB_RATING_FLOW_FAIL %', (SELECT string_agg(k, ',') FROM r WHERE ok IS NOT TRUE); END IF;
  RAISE NOTICE 'LAB_RATING_FLOW_PASS 8/8';
END $c$;
ROLLBACK;
