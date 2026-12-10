-- Dopuna 10 t.28 (lab, synthetic, rolled back): one mixed task (on site OR remote) through the real application path.
-- A task for two people whose service the catalogue admits both ways is bound to ["ON_SITE","REMOTE"]; one worker offers the
-- service on site in the task's area, another remotely. Each reads the real capacity answer (matchingExecutionScopes), applies with
-- rpc_submit_response_with_scope_v2 in the mode the answer offers, the owner selects both with rpc_select_response, and every
-- business trigger is on. Checks: the offered modes, the stored scope of each application, two Dogovori whose execution modes follow
-- the applications, the exact address opened ONLY for the on-site worker, and an application without a chosen mode refused.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL session_replication_role = replica;
CREATE TEMP TABLE r(k text, ok boolean, info text);
CREATE TEMP TABLE ids(k text primary key, v uuid);
INSERT INTO ids SELECT k, gen_random_uuid() FROM unnest(array['own','ownp','won','wonp','wre','wrep','need','rev_n','key_n','rev_on','key_on','rev_re','key_re']) k;
CREATE FUNCTION pg_temp.i(k text) RETURNS uuid LANGUAGE sql AS $$ SELECT v FROM ids WHERE ids.k=i.k $$;
CREATE FUNCTION pg_temp.act(u uuid) RETURNS void LANGUAGE plpgsql AS $$ BEGIN
  RESET ROLE; PERFORM set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true); SET LOCAL ROLE authenticated; END $$;
-- A service the catalogue admits both ways, on a valid rooted path for each.
CREATE TEMP TABLE cat AS SELECT c.id FROM private.work_taxonomy_categories c
 WHERE c.state='ESTABLISHED' AND c.node_kind='SERVICE'
   AND EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(c.id,'ON_SITE') w WHERE w.depth=0 AND w.mode_supported)
   AND EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(c.id,'REMOTE') w WHERE w.depth=0 AND w.mode_supported)
 ORDER BY c.id LIMIT 1;
INSERT INTO auth.users(id,email) SELECT v, k||'@lab-mixed.invalid' FROM ids WHERE k IN ('own','won','wre');
INSERT INTO public.app_accounts(id,email) SELECT v, k||'@lab-mixed.invalid' FROM ids WHERE k IN ('own','won','wre');
INSERT INTO public.app_profiles(id,account_id,display_name,kind,profile_status,city,operating_country_code,worker_dispatch_eligible_since,worker_dispatch_clock_source,skills,radius_km) VALUES
 (pg_temp.i('ownp'),pg_temp.i('own'),'Lab Vlasnik','REQUESTER','ACTIVE','Novi Sad','RS',null,null,'{}',15),
 (pg_temp.i('wonp'),pg_temp.i('won'),'Lab Teren','WORKER','ACTIVE','Novi Sad','RS',now()-interval '30 days','FIRST_ACTIVATION','{Usluga}',20),
 (pg_temp.i('wrep'),pg_temp.i('wre'),'Lab Daljina','WORKER','ACTIVE','Beograd','RS',now()-interval '30 days','FIRST_ACTIVATION','{Usluga}',20);
INSERT INTO public.worker_match_preferences(worker_profile_id,worker_account_id,timezone,approximate_lat,approximate_lng) VALUES
 (pg_temp.i('wonp'),pg_temp.i('won'),'Europe/Belgrade',45.25,19.84),(pg_temp.i('wrep'),pg_temp.i('wre'),'Europe/Belgrade',44.80,20.46);
-- Workers: the signed JA MOGU chain, one ON_SITE and one REMOTE (no hand-over of goods needed).
INSERT INTO private.work_taxonomy_worker_capabilities(worker_account_id,category_id,confirmed_at,origin,updated_at)
 SELECT pg_temp.i(w), (SELECT id FROM cat), now()-interval '10 days', 'WORKER_CONFIRMED', now()-interval '10 days' FROM unnest(array['won','wre']) w;
INSERT INTO private.taxonomy_confirmed_worker_modes_v1(worker_account_id,category_id,execution_scope,source_review_id,source_request_key,confirmed_at,active,handoff) VALUES
 (pg_temp.i('won'),(SELECT id FROM cat),'ON_SITE',pg_temp.i('rev_on'),pg_temp.i('key_on'),now()-interval '10 days',true,null),
 (pg_temp.i('wre'),(SELECT id FROM cat),'REMOTE',pg_temp.i('rev_re'),pg_temp.i('key_re'),now()-interval '10 days',true,'{"required":false}'::jsonb);
INSERT INTO private.worker_ai_saves(review_id,account_id,client_request_id,receipt,created_at) VALUES
 (pg_temp.i('rev_on'),pg_temp.i('won'),pg_temp.i('key_on'),jsonb_build_object('saved',true,'authoritative',true,'profileStatus','ACTIVE','profileId',pg_temp.i('wonp')),now()-interval '11 days'),
 (pg_temp.i('rev_re'),pg_temp.i('wre'),pg_temp.i('key_re'),jsonb_build_object('saved',true,'authoritative',true,'profileStatus','ACTIVE','profileId',pg_temp.i('wrep')),now()-interval '11 days');
INSERT INTO private.work_taxonomy_review_batches_v1(owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 SELECT pg_temp.i(w), pg_temp.i('key_'||s), 'WORKER_CAPABILITY', pg_temp.i('rev_'||s), md5(w)||md5(s), md5(s)||md5(w), '[]'::jsonb,
   (SELECT coalesce(max(catalog_version),1) FROM private.work_taxonomy_categories),
   jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2','items',jsonb_build_array(
     jsonb_build_object('categoryId',(SELECT id FROM cat),'mode',m) || CASE WHEN m='REMOTE' THEN '{"handoff":{"required":false}}'::jsonb ELSE '{}'::jsonb END))
 FROM (VALUES ('won','on','ON_SITE'),('wre','re','REMOTE')) x(w,s,m);
INSERT INTO private.work_taxonomy_worker_bindings_v1(owner_account_id,request_key,source_review_id,profile_id,catalog_version,result,bound_at)
 SELECT pg_temp.i(w), pg_temp.i('key_'||s), pg_temp.i('rev_'||s), pg_temp.i(w||'p'), (SELECT coalesce(max(catalog_version),1) FROM private.work_taxonomy_categories),
   '{"status":"BOUND_WORKER_SERVICES_V2"}'::jsonb, now()-interval '10 days'
 FROM (VALUES ('won','on'),('wre','re')) x(w,s);
INSERT INTO private.worker_execution_mode_choices(worker_profile_id,worker_account_id,modes,consent_source,confirmed_at) VALUES
 (pg_temp.i('wonp'),pg_temp.i('won'),array['ON_SITE'],'EXPLICIT_PROFILE_REVIEW',now()-interval '10 days'),
 (pg_temp.i('wrep'),pg_temp.i('wre'),array['REMOTE'],'EXPLICIT_PROFILE_REVIEW',now()-interval '10 days');
-- The mixed task: a place in Novi Sad that also accepts remote work, two people, the signed NEED_SERVICE chain bound to both modes.
INSERT INTO public.needs(id,requester_account_id,requester_profile_id,status,title,description,category,category_id,approximate_city,approximate_area,
  approximate_lat,approximate_lng,schedule_kind,required_slots,mode,requester_price_rsd,price_basis,revision,published_at,execution_location_mode,task_country_code,task_timezone)
VALUES (pg_temp.i('need'),pg_temp.i('own'),pg_temp.i('ownp'),'PUBLISHED','Lab kombinovani zadatak','Sintetički zadatak na licu mesta ili na daljinu.','Usluga',
  (SELECT id FROM cat),'Novi Sad','',45.25,19.84,'FLEXIBLE',2,'MY_PRICE',3000,'TOTAL',1,now()-interval '1 hour','STATIONARY','RS','Europe/Belgrade');
INSERT INTO public.need_geography(need_id,public_topology) VALUES (pg_temp.i('need'),'{"mode":"STATIONARY","start":{"city":"Novi Sad"},"acceptsRemote":true}'::jsonb);
INSERT INTO public.need_requirement_details(need_id,handoff) VALUES (pg_temp.i('need'),'{"required":false}'::jsonb);
INSERT INTO public.need_sensitive(need_id,exact_address,exact_lat,exact_lng,resolved_location)
SELECT pg_temp.i('need'),'Laboratorijska 7',45.25,19.84, jsonb_build_object('confirmedByAccountId',pg_temp.i('own')::text,'confirmedAt',to_jsonb(now()-interval '2 hours'),
  'value',private.normalize_resolved_location(jsonb_build_object('version',1,'binding',jsonb_build_object('taskCountryCode','RS','geography',g,'exactAddress','Laboratorijska 7'),
    'points',jsonb_build_array(jsonb_build_object('slot','start','latitudeE6',45250000,'longitudeE6',19840000,'origin',jsonb_build_object('kind','MANUAL_PIN'),'address','Laboratorijska 7'))),'RS',g,'Laboratorijska 7'))
FROM (SELECT private.normalize_task_geography('{"mode":"STATIONARY","start":{"city":"Novi Sad"},"acceptsRemote":true}'::jsonb) g) z;
INSERT INTO private.work_taxonomy_need_snapshots(need_id,need_revision,category_id,catalog_version,reviewed_by_requester,source,classification_state)
 SELECT pg_temp.i('need'),1,(SELECT id FROM cat),(SELECT coalesce(max(catalog_version),1) FROM private.work_taxonomy_categories),true,'AI_PROPOSED','CONFIRMED';
INSERT INTO private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,source_hash,policy_binding,envelope,created_at,expires_at)
 VALUES (pg_temp.i('rev_n'),pg_temp.i('own'),gen_random_uuid(),pg_temp.i('ownp'),md5('a')||md5('b'),'{}','{}',now()-interval '2 hours',now()+interval '1 day');
INSERT INTO private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state)
 VALUES (pg_temp.i('rev_n'),pg_temp.i('own'),pg_temp.i('key_n'),pg_temp.i('need'),1,'ACCEPTED');
INSERT INTO private.work_taxonomy_review_batches_v1(owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 SELECT pg_temp.i('own'),pg_temp.i('key_n'),'NEED_SERVICE',pg_temp.i('rev_n'),md5('n1')||md5('n2'),md5('n3')||md5('n4'),'[]'::jsonb,
   (SELECT coalesce(max(catalog_version),1) FROM private.work_taxonomy_categories),
   jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2','items',jsonb_build_array(
     jsonb_build_object('categoryId',(SELECT id FROM cat),'mode','ON_SITE'),jsonb_build_object('categoryId',(SELECT id FROM cat),'mode','REMOTE','handoff',jsonb_build_object('required',false))));
INSERT INTO private.work_taxonomy_need_bindings_v1(owner_account_id,request_key,source_review_id,need_id,need_revision,category_id,catalog_version,result)
 SELECT pg_temp.i('own'),pg_temp.i('key_n'),pg_temp.i('rev_n'),pg_temp.i('need'),1,(SELECT id FROM cat),(SELECT coalesce(max(catalog_version),1) FROM private.work_taxonomy_categories),
   '{"status":"BOUND_NEED_REVISION_V2","executionScopes":["ON_SITE","REMOTE"]}'::jsonb;
SET LOCAL session_replication_role = origin;

DO $s$
DECLARE need uuid := pg_temp.i('need'); own uuid := pg_temp.i('own'); won uuid := pg_temp.i('won'); wre uuid := pg_temp.i('wre');
  wonp uuid := pg_temp.i('wonp'); wrep uuid := pg_temp.i('wrep'); cap jsonb; cap_re jsonb; res jsonb; e text; r_on uuid; r_re uuid; h_on text; h_re text; v int;
BEGIN
  INSERT INTO r VALUES ('mixed_declared', private.taxonomy_need_mixed_declared_v2(need), null);
  INSERT INTO r VALUES ('location_complete', (private.need_publication_location_readiness(need)->>'complete')::boolean, null);
  PERFORM pg_temp.act(won);
  cap := public.rpc_get_application_provider_capacity_v1(need, 1, wonp);
  RESET ROLE;
  -- The task offers both modes to every applicant the rule admits; the applicant chooses (manual application is not limited to
  -- the modes of his own profile, Dopuna 10 t.4).
  INSERT INTO r VALUES ('both_modes_offered_on_site_worker', cap->'matchingExecutionScopes' = '["ON_SITE","REMOTE"]'::jsonb, cap->>'matchingExecutionScopes');
  PERFORM pg_temp.act(wre);
  cap_re := public.rpc_get_application_provider_capacity_v1(need, 1, wrep);
  BEGIN
    PERFORM public.rpc_submit_response_with_scope_v2(need,1,wrep,1,1500,null,null,null,'lab-mixed-nomode',
      'PRIVATE',coalesce((cap_re->>'revision')::int,0),null); e := 'accepted';
  EXCEPTION WHEN others THEN e := sqlerrm; END;
  RESET ROLE;
  INSERT INTO r VALUES ('both_modes_offered_remote_worker', cap_re->'matchingExecutionScopes' = '["ON_SITE","REMOTE"]'::jsonb, cap_re->>'matchingExecutionScopes');
  INSERT INTO r VALUES ('mixed_task_application_without_mode_refused', e = 'APPLICATION_EXECUTION_SCOPE_REQUIRED', e);
  PERFORM pg_temp.act(won);
  PERFORM public.rpc_submit_response_with_scope_v2(need,1,wonp,1,1500,null,null,null,'lab-mixed-on','PRIVATE',coalesce((cap->>'revision')::int,0),'ON_SITE');
  PERFORM pg_temp.act(wre);
  PERFORM public.rpc_submit_response_with_scope_v2(need,1,wrep,1,1500,null,null,null,'lab-mixed-re','PRIVATE',coalesce((cap_re->>'revision')::int,0),'REMOTE');
  RESET ROLE;
  SELECT x.id, v2.content_hash, x.current_version INTO r_on, h_on, v FROM public.marketplace_responses x JOIN public.marketplace_response_versions v2 ON v2.response_id=x.id AND v2.version=x.current_version
   WHERE x.need_id=need AND x.worker_account_id=won;
  SELECT x.id, v2.content_hash INTO r_re, h_re FROM public.marketplace_responses x JOIN public.marketplace_response_versions v2 ON v2.response_id=x.id AND v2.version=x.current_version
   WHERE x.need_id=need AND x.worker_account_id=wre;
  INSERT INTO r VALUES ('stored_scopes', (SELECT string_agg(s.execution_scope, ',' ORDER BY s.execution_scope) FROM private.response_application_snapshots s WHERE s.response_id IN (r_on, r_re)) = 'ON_SITE,REMOTE', null);
  PERFORM pg_temp.act(own);
  PERFORM public.rpc_select_response(need,1,r_on,1,h_on,'lab-mixed-sel-on');
  RESET ROLE;
  SELECT x.current_version, v2.content_hash INTO v, h_re FROM public.marketplace_responses x JOIN public.marketplace_response_versions v2 ON v2.response_id=x.id AND v2.version=x.current_version WHERE x.id=r_re;
  INSERT INTO r VALUES ('second_application_still_selectable', (SELECT status FROM public.marketplace_responses WHERE id=r_re) IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED'), (SELECT status FROM public.marketplace_responses WHERE id=r_re));
  PERFORM pg_temp.act(own);
  PERFORM public.rpc_select_response(need,(SELECT revision FROM public.needs WHERE id=need),r_re,v,h_re,'lab-mixed-sel-re');
  RESET ROLE;
  INSERT INTO r VALUES ('two_dogovori_modes_follow_applications',
    (SELECT string_agg(x.mode, ',' ORDER BY x.mode) FROM public.agreements a JOIN public.agreement_execution x ON x.agreement_id=a.id WHERE a.need_id=need AND a.status='CONFIRMED') = 'PHYSICAL,REMOTE', null);
  INSERT INTO r VALUES ('exact_address_only_on_site',
    (SELECT string_agg(a.worker_account_id::text, ',') FROM public.agreements a JOIN public.access_grants g ON g.agreement_id=a.id AND g.channel='EXACT_LOCATION' AND g.status='GRANTED' WHERE a.need_id=need)
      = won::text, null);
END $s$;
SELECT k, ok, left(info, 160) FROM r;
DO $c$ BEGIN
  IF EXISTS(SELECT 1 FROM r WHERE ok IS NOT TRUE) OR (SELECT count(*) FROM r) <> 9 THEN
    RAISE EXCEPTION 'LAB_MIXED_APPLICATION_FAIL %', (SELECT string_agg(k, ',') FROM r WHERE ok IS NOT TRUE); END IF;
  RAISE NOTICE 'LAB_MIXED_APPLICATION_PASS 9/9';
END $c$;
ROLLBACK;
