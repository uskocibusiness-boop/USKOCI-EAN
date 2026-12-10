-- Lab scenario (synthetic, rolled back), Dopuna 9 t.14: cancelling a Dogovor at the edges of the search.
--  A  past_open:   fixed time already passed, minute tick NOT yet run, 2 of 3 places agreed, one is cancelled.
--  B  flex_closed: flexible task without an end, the owner closed the remaining search, its ONLY Dogovor is cancelled.
--  C  live_open:   control — valid time, open search, 1 of 2 agreed, cancelled: the place must reopen and dispatch.
-- Each cancel is the real rpc_cancel_agreement as the requester; then the real expire_lifecycle tick runs.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL session_replication_role = replica;
CREATE TEMP TABLE ids(k text primary key, v uuid);
INSERT INTO ids SELECT k, gen_random_uuid() FROM unnest(array['req','reqp','w1','w1p','w2','w2p','past_open','flex_closed','live_open']) k;
CREATE FUNCTION pg_temp.i(k text) RETURNS uuid LANGUAGE sql AS $$ SELECT v FROM ids WHERE ids.k=i.k $$;
INSERT INTO auth.users(id,email) SELECT v, k||'@lab.invalid' FROM ids WHERE k IN ('req','w1','w2');
INSERT INTO public.app_accounts(id,email) SELECT v, k||'@lab.invalid' FROM ids WHERE k IN ('req','w1','w2');
INSERT INTO public.app_profiles(id,account_id,kind,profile_status) VALUES
 (pg_temp.i('reqp'),pg_temp.i('req'),'REQUESTER','ACTIVE'),(pg_temp.i('w1p'),pg_temp.i('w1'),'WORKER','ACTIVE'),(pg_temp.i('w2p'),pg_temp.i('w2'),'WORKER','ACTIVE');
INSERT INTO public.needs(id,requester_account_id,requester_profile_id,title,description,category,mode,status,schedule_kind,
  starts_at,ends_at,published_at,required_slots,revision,task_timezone,remaining_search_closed_at,remaining_search_closed_by_account_id)
SELECT pg_temp.i(k),pg_temp.i('req'),pg_temp.i('reqp'),'Lab '||k,'Sintetički zadatak '||k,'Lab','MY_PRICE',st,sk,sa,ea,pa,slots,1,'Europe/Belgrade',
  case when closed then now()-interval '1 hour' end, case when closed then pg_temp.i('req') end
FROM (VALUES
 ('past_open','SELECTION','FIXED_WINDOW',now()-interval '3 hours',now()-interval '1 hour',now()-interval '2 days',3,false),
 ('flex_closed','ACTIVE','FLEXIBLE',NULL::timestamptz,NULL::timestamptz,now()-interval '2 days',3,true),
 ('live_open','ACTIVE','FLEXIBLE',NULL::timestamptz,NULL::timestamptz,now()-interval '2 days',2,false)
) t(k,st,sk,sa,ea,pa,slots,closed);
CREATE TEMP TABLE sel(need text, w text, rid uuid, sid uuid, aid uuid);
INSERT INTO sel SELECT need,w,gen_random_uuid(),gen_random_uuid(),gen_random_uuid() FROM (VALUES
 ('past_open','w1'),('past_open','w2'),('flex_closed','w1'),('live_open','w1'),('live_open','w2')) x(need,w);
-- live_open has 2 places and 2 Dogovori would fill it; keep it 1 of 2: drop w2 there.
DELETE FROM sel WHERE need='live_open' AND w='w2';
INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,response_kind,status,submitted_against_need_revision,price_rsd,current_version,covered_slots)
 SELECT rid,pg_temp.i(need),pg_temp.i(w),pg_temp.i(w||'p'),'APPLICATION','SELECTED',1,1000,1,1 FROM sel;
INSERT INTO public.need_selections(id,need_id,need_revision,selected_by_account_id,client_request_id,covered_slots,response_id,worker_account_id,worker_profile_id,status)
 SELECT sid,pg_temp.i(need),1,pg_temp.i('req'),'lab-'||sid,1,rid,pg_temp.i(w),pg_temp.i(w||'p'),'SELECTED' FROM sel;
INSERT INTO public.agreements(id,need_id,selection_id,selected_response_id,requester_account_id,requester_profile_id,worker_account_id,worker_profile_id,current_version,status)
 SELECT aid,pg_temp.i(need),sid,rid,pg_temp.i('req'),pg_temp.i('reqp'),pg_temp.i(w),pg_temp.i(w||'p'),1,'CONFIRMED' FROM sel;
INSERT INTO public.agreement_execution(agreement_id,agreement_version,state) SELECT aid,1,'CONFIRMED' FROM sel;
INSERT INTO public.agreement_versions(agreement_id,version,status,terms,content_hash,created_by_account_id)
 SELECT aid,1,'CONFIRMED','{"price_rsd":1000}'::jsonb,md5(aid::text),pg_temp.i('req') FROM sel;
SET LOCAL session_replication_role = origin;
GRANT SELECT ON ids, sel TO authenticated;

CREATE TEMP TABLE outcome(step text, need text, status text, closed boolean, queued boolean, covered int, agreements text);
CREATE FUNCTION pg_temp.snap(p_step text) RETURNS void LANGUAGE sql AS $$
 INSERT INTO outcome SELECT p_step, k, n.status, n.remaining_search_closed_at IS NOT NULL,
   EXISTS(SELECT 1 FROM private.dispatch_schedule s WHERE s.need_id=n.id), public.fn_need_covered_slots(n.id),
   (SELECT string_agg(a.status, ',' ORDER BY a.status) FROM public.agreements a WHERE a.need_id=n.id)
 FROM ids JOIN public.needs n ON n.id=ids.v WHERE k IN ('past_open','flex_closed','live_open') $$;

DO $s$ DECLARE a1 uuid; a2 uuid; a3 uuid; BEGIN
 DELETE FROM private.dispatch_schedule WHERE need_id IN (SELECT v FROM ids);
 SELECT aid INTO a1 FROM sel WHERE need='past_open' AND w='w1';
 SELECT aid INTO a2 FROM sel WHERE need='flex_closed';
 SELECT aid INTO a3 FROM sel WHERE need='live_open';
 PERFORM pg_temp.snap('0 before');
 PERFORM set_config('request.jwt.claims', json_build_object('sub',pg_temp.i('req'),'role','authenticated')::text, true);
 SET LOCAL ROLE authenticated;
 PERFORM public.rpc_cancel_agreement(a1,'Lab: otkazivanje posle isteka termina',(select current_version from public.agreements where id=a1));
 PERFORM public.rpc_cancel_agreement(a2,'Lab: poslednji Dogovor uz zatvorenu potragu',(select current_version from public.agreements where id=a2));
 PERFORM public.rpc_cancel_agreement(a3,'Lab: kontrolno otkazivanje',(select current_version from public.agreements where id=a3));
 RESET ROLE;
 PERFORM pg_temp.snap('1 after cancel');
 PERFORM private.expire_lifecycle();
 PERFORM pg_temp.snap('2 after expiry tick');
 -- First in the queue, ahead of any other due task (a full queue must not hide the scenario's own tasks from this tick).
 UPDATE private.dispatch_schedule SET next_run_at = now() - interval '100 years', locked_until = NULL WHERE need_id IN (SELECT v FROM ids);
 PERFORM private.dispatch_tick(25, now());
 PERFORM pg_temp.snap('3 after dispatch tick');
END $s$;
SELECT step, need, status, closed, queued, covered, agreements FROM outcome ORDER BY need, step;
-- Expected (Dopuna 7 t.5, Dopuna 9 t.14): A keeps its other Dogovor, its search ends with its time and it leaves the queue;
-- B stays closed (no automatic reopening) with no Dogovor left and leaves the queue; C reopens one place and stays queued.
DO $c$ DECLARE f text[] := '{}'; BEGIN
 IF NOT EXISTS(SELECT 1 FROM outcome WHERE step='3 after dispatch tick' AND need='past_open' AND closed AND NOT queued AND covered=1 AND agreements='CANCELLED,CONFIRMED') THEN f := f||'A'::text; END IF;
 IF NOT EXISTS(SELECT 1 FROM outcome WHERE step='3 after dispatch tick' AND need='flex_closed' AND closed AND NOT queued AND covered=0 AND agreements='CANCELLED') THEN f := f||'B'::text; END IF;
 IF NOT EXISTS(SELECT 1 FROM outcome WHERE step='3 after dispatch tick' AND need='live_open' AND NOT closed AND queued AND covered=0 AND status='SELECTION') THEN f := f||'C'::text; END IF;
 IF cardinality(f) > 0 THEN RAISE EXCEPTION 'LAB_CANCEL_EDGES_FAIL %', f; END IF;
 RAISE NOTICE 'LAB_CANCEL_EDGES_PASS 3/3';
END $c$;
ROLLBACK;
