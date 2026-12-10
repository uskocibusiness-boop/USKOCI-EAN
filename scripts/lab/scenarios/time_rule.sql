-- Lab scenario (synthetic data only, rolled back): Dopuna 7/8 task time rule through the real DEV functions.
-- Setup rows are inserted with triggers disabled (session_replication_role=replica); every checked step then runs the
-- actual function with triggers on and, where a person acts, a request.jwt.claims identity like on hosted Supabase.
BEGIN;
SET LOCAL session_replication_role = replica;
CREATE TEMP TABLE ids(k text primary key, v uuid) ON COMMIT DROP;
INSERT INTO ids SELECT k, gen_random_uuid() FROM unnest(array['req','reqp','w1','w1p','w2','w2p','w3','w3p',
 'fixed_none','fixed_partial','flex_open','today_old','flex_end','fixed_full','flex_partial']) k;
CREATE FUNCTION pg_temp.i(k text) RETURNS uuid LANGUAGE sql AS $$ SELECT v FROM ids WHERE ids.k=i.k $$;
INSERT INTO auth.users(id,email) SELECT v, k||'@lab.invalid' FROM ids WHERE k IN ('req','w1','w2','w3');
INSERT INTO public.app_accounts(id,email) SELECT v, k||'@lab.invalid' FROM ids WHERE k IN ('req','w1','w2','w3');
INSERT INTO public.app_profiles(id,account_id,kind,profile_status) VALUES
 (pg_temp.i('reqp'),pg_temp.i('req'),'REQUESTER','ACTIVE'),(pg_temp.i('w1p'),pg_temp.i('w1'),'WORKER','ACTIVE'),
 (pg_temp.i('w2p'),pg_temp.i('w2'),'WORKER','ACTIVE'),(pg_temp.i('w3p'),pg_temp.i('w3'),'WORKER','ACTIVE');
-- Tasks: k, status, kind, starts, ends, published, slots.
INSERT INTO public.needs(id,requester_account_id,requester_profile_id,title,description,category,mode,status,schedule_kind,
  starts_at,ends_at,published_at,required_slots,revision,task_timezone)
SELECT pg_temp.i(k),pg_temp.i('req'),pg_temp.i('reqp'),'Lab '||k,'Sintetički zadatak '||k,'Lab','MY_PRICE',st,sk,sa,ea,pa,slots,1,'Europe/Belgrade'
FROM (VALUES
 ('fixed_none','PUBLISHED','FIXED_WINDOW',now()-interval '3 days',now()-interval '2 days',now()-interval '5 days',1),
 ('fixed_partial','SELECTION','FIXED_WINDOW',now()-interval '3 days',now()-interval '2 days',now()-interval '5 days',5),
 ('flex_open','PUBLISHED','FLEXIBLE',NULL,NULL,now()-interval '400 days',1),
 ('today_old','PUBLISHED','TODAY_FLEXIBLE',NULL,NULL,now()-interval '2 days',1),
 ('flex_end','PUBLISHED','FLEXIBLE',now()-interval '10 days',now()-interval '1 hour',now()-interval '11 days',1),
 ('fixed_full','ACTIVE','FIXED_WINDOW',now()-interval '3 days',now()-interval '2 days',now()-interval '5 days',2),
 ('flex_partial','SELECTION','FLEXIBLE',now()+interval '1 day',NULL,now()-interval '3 days',3)
) t(k,st,sk,sa,ea,pa,slots);
-- Selected people with CONFIRMED Dogovori: fixed_partial 2/5, fixed_full 2/2, flex_partial 1/3.
CREATE TEMP TABLE sel(need text, w text, rid uuid, sid uuid, aid uuid) ON COMMIT DROP;
INSERT INTO sel SELECT need,w,gen_random_uuid(),gen_random_uuid(),gen_random_uuid() FROM (VALUES
 ('fixed_partial','w1'),('fixed_partial','w2'),('fixed_full','w1'),('fixed_full','w2'),('flex_partial','w3')) x(need,w);
INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,response_kind,status,submitted_against_need_revision,price_rsd,current_version,covered_slots)
 SELECT rid,pg_temp.i(need),pg_temp.i(w),pg_temp.i(w||'p'),'APPLICATION','SELECTED',1,1000,1,1 FROM sel;
-- One still-pending application on each past task (must end as EXPIRED, never be selectable later).
INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,response_kind,status,submitted_against_need_revision,price_rsd,current_version,covered_slots)
 VALUES (gen_random_uuid(),pg_temp.i('fixed_partial'),pg_temp.i('w3'),pg_temp.i('w3p'),'APPLICATION','SUBMITTED',1,1000,1,1),
        (gen_random_uuid(),pg_temp.i('fixed_none'),pg_temp.i('w3'),pg_temp.i('w3p'),'APPLICATION','SUBMITTED',1,1000,1,1);
INSERT INTO public.need_selections(id,need_id,need_revision,selected_by_account_id,client_request_id,covered_slots,response_id,worker_account_id,worker_profile_id,status)
 SELECT sid,pg_temp.i(need),1,pg_temp.i('req'),'lab-'||sid,1,rid,pg_temp.i(w),pg_temp.i(w||'p'),'SELECTED' FROM sel;
INSERT INTO public.agreements(id,need_id,selection_id,selected_response_id,requester_account_id,requester_profile_id,worker_account_id,worker_profile_id,current_version,status)
 SELECT aid,pg_temp.i(need),sid,rid,pg_temp.i('req'),pg_temp.i('reqp'),pg_temp.i(w),pg_temp.i(w||'p'),1,'CONFIRMED' FROM sel;
INSERT INTO public.agreement_execution(agreement_id,agreement_version,state) SELECT aid,1,'CONFIRMED' FROM sel;
INSERT INTO public.agreement_versions(agreement_id,version,status,terms,content_hash,created_by_account_id)
 SELECT aid,1,'CONFIRMED','{"price_rsd":1000}'::jsonb,md5(aid::text),pg_temp.i('req') FROM sel;
SET LOCAL session_replication_role = origin;

DO $s$
DECLARE r jsonb; r2 jsonb; c int; st text; a_before jsonb; a_after jsonb; err text; a_partial uuid; a_flex uuid;
 f text[] := '{}';
 PROCEDURE_FAIL text;
BEGIN
 SELECT jsonb_agg(to_jsonb(a) ORDER BY a.id) INTO a_before FROM public.agreements a JOIN sel ON sel.aid=a.id;
 r := private.expire_lifecycle();
 -- 1. Concrete time passed, nobody selected -> EXPIRED; pending application -> EXPIRED.
 SELECT status INTO st FROM public.needs WHERE id=pg_temp.i('fixed_none');
 IF st<>'EXPIRED' THEN f:=f||('fixed_none status '||st); END IF;
 IF EXISTS(SELECT 1 FROM public.marketplace_responses WHERE need_id=pg_temp.i('fixed_none') AND status<>'EXPIRED') THEN f:=f||'fixed_none pending app not expired'::text; END IF;
 -- 2. Concrete time passed, 2/5 selected -> search closed, still SELECTION, pending app EXPIRED, Dogovori unchanged.
 SELECT status INTO st FROM public.needs WHERE id=pg_temp.i('fixed_partial');
 IF st<>'SELECTION' OR (SELECT remaining_search_closed_at FROM public.needs WHERE id=pg_temp.i('fixed_partial')) IS NULL THEN f:=f||('fixed_partial '||st); END IF;
 IF EXISTS(SELECT 1 FROM public.marketplace_responses WHERE need_id=pg_temp.i('fixed_partial') AND status NOT IN ('SELECTED','EXPIRED')) THEN f:=f||'fixed_partial pending app'::text; END IF;
 SELECT jsonb_agg(to_jsonb(a) ORDER BY a.id) INTO a_after FROM public.agreements a JOIN sel ON sel.aid=a.id;
 IF a_before IS DISTINCT FROM a_after THEN f:=f||'Dogovori changed by expiry'::text; END IF;
 -- 3. Flexible without an end never expires (400 days old).
 IF (SELECT status FROM public.needs WHERE id=pg_temp.i('flex_open'))<>'PUBLISHED' THEN f:=f||'flex_open expired'::text; END IF;
 IF NOT private.need_search_time_admitted_v1(pg_temp.i('flex_open')) THEN f:=f||'flex_open not admitted'::text; END IF;
 -- 4. "Danas" published two days ago (Belgrade day) -> EXPIRED. 5. Flexible with an explicit past end -> EXPIRED.
 IF (SELECT status FROM public.needs WHERE id=pg_temp.i('today_old'))<>'EXPIRED' THEN f:=f||'today_old'::text; END IF;
 IF (SELECT status FROM public.needs WHERE id=pg_temp.i('flex_end'))<>'EXPIRED' THEN f:=f||'flex_end'::text; END IF;
 -- 6. Full ACTIVE whose time passed: search closed silently (no notice), status stays ACTIVE.
 IF (SELECT status FROM public.needs WHERE id=pg_temp.i('fixed_full'))<>'ACTIVE' OR (SELECT remaining_search_closed_at FROM public.needs WHERE id=pg_temp.i('fixed_full')) IS NULL THEN f:=f||'fixed_full'::text; END IF;
 -- 7. Flexible partial task, time still valid: untouched, search open.
 IF (SELECT remaining_search_closed_at FROM public.needs WHERE id=pg_temp.i('flex_partial')) IS NOT NULL THEN f:=f||'flex_partial closed'::text; END IF;
 -- 8. Owner notices: exactly one each for fixed_none and fixed_partial, none for full/flexible; a second tick adds none.
 r2 := private.expire_lifecycle();
 SELECT count(*) INTO c FROM public.user_activity_events WHERE event_type='NEED_SEARCH_ENDED' AND recipient_user_id=pg_temp.i('req');
 IF c<>4 THEN f:=f||('owner notices '||c); END IF; -- fixed_none, fixed_partial, today_old, flex_end
 IF EXISTS(SELECT 1 FROM public.user_activity_events WHERE event_type='NEED_SEARCH_ENDED' AND entity_id IN (pg_temp.i('fixed_full'),pg_temp.i('flex_open'),pg_temp.i('flex_partial'))) THEN f:=f||'notice for full/open task'::text; END IF;
 IF (r2->>'remainingSearchClosed')::int<>0 OR (r2->>'needsExpired')::int<>0 THEN f:=f||('second tick not idempotent '||r2::text); END IF;
 -- 9. Cancelling one Dogovor of the past partial task recounts but never reopens the search or the map.
 SELECT aid INTO a_partial FROM sel WHERE need='fixed_partial' AND w='w1'; SELECT aid INTO a_flex FROM sel WHERE need='flex_partial';
 PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',pg_temp.i('req'),'role','authenticated')::text, true);
 PERFORM set_config('role','authenticated',true);
 BEGIN
  PERFORM public.rpc_cancel_agreement(a_partial,'Lab: plan promenjen',(select current_version from public.agreements where id=a_partial));
 EXCEPTION WHEN others THEN err:=SQLERRM; END;
 PERFORM set_config('role','supabase_admin',true);
 IF err IS NOT NULL THEN f:=f||('cancel failed: '||err); END IF;
 IF (SELECT remaining_search_closed_at FROM public.needs WHERE id=pg_temp.i('fixed_partial')) IS NULL THEN f:=f||'cancel reopened search'::text; END IF;
 IF (SELECT status FROM public.agreements WHERE id=(SELECT aid FROM sel WHERE need='fixed_partial' AND w='w2'))<>'CONFIRMED' THEN f:=f||'other Dogovor affected'::text; END IF;
 IF public.fn_need_covered_slots(pg_temp.i('fixed_partial'))<>1 THEN f:=f||'covered not 1'::text; END IF;
 -- 10. Cancelling one Dogovor on the valid flexible partial task reopens its seat (search still allowed).
 err:=NULL;
 PERFORM set_config('role','authenticated',true);
 BEGIN
  PERFORM public.rpc_cancel_agreement(a_flex,'Lab: plan promenjen',(select current_version from public.agreements where id=a_flex));
 EXCEPTION WHEN others THEN err:=SQLERRM; END;
 PERFORM set_config('role','supabase_admin',true);
 IF err IS NOT NULL THEN f:=f||('flex cancel failed: '||err); END IF;
 IF (SELECT status FROM public.needs WHERE id=pg_temp.i('flex_partial'))<>'SELECTION' OR (SELECT remaining_search_closed_at FROM public.needs WHERE id=pg_temp.i('flex_partial')) IS NOT NULL THEN f:=f||'flex_partial not reopened'::text; END IF;
 RAISE NOTICE 'TICK1 %', r;
 IF cardinality(f)>0 THEN RAISE EXCEPTION 'LAB_TIME_RULE_FAIL: %', f; END IF;
 RAISE NOTICE 'LAB_TIME_RULE_PASS 10/10';
END $s$;
ROLLBACK;
