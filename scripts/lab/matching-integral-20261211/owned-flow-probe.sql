-- Native owned-data path. All accounts, model fixtures and points are synthetic
-- and remain inside the enclosing rollback transaction. Provider HTTP is absent.
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,created_at,raw_user_meta_data) VALUES
 ('00000000-0000-4000-8000-00000000d201','synthetic-m01-worker@lab.uskoci.invalid',now(),'{"full_name":"Sintetički M01 pružalac","adult_self_attested_v1":true}'),
 ('00000000-0000-4000-8000-00000000d202','synthetic-m01-requester@lab.uskoci.invalid',now(),'{"full_name":"Sintetički M01 naručilac","adult_self_attested_v1":true}');

DO $m01_catalog_fixture$ DECLARE c record; BEGIN
 SELECT cat.id,cat.label INTO c FROM private.work_taxonomy_categories cat
 JOIN private.work_taxonomy_category_modes mode ON mode.category_id=cat.id
 WHERE cat.state='ESTABLISHED' AND cat.node_kind='SERVICE' AND mode.execution_scope='ON_SITE'
 ORDER BY cat.id LIMIT 1;
 IF c.id IS NULL THEN RAISE EXCEPTION 'M01_REAL_ON_SITE_CATALOG_REQUIRED'; END IF;
 PERFORM set_config('uskoci.m01_category_id',c.id::text,true);
 PERFORM set_config('uskoci.m01_category_label',c.label,true);
 PERFORM set_config('uskoci.m01_requester_profile',(SELECT id::text FROM public.app_profiles
   WHERE account_id='00000000-0000-4000-8000-00000000d202' AND kind='REQUESTER'),true);
END $m01_catalog_fixture$;

INSERT INTO public.ai_conversations(id,account_id,purpose,status)
 VALUES('00000000-0000-4000-8000-00000000d210','00000000-0000-4000-8000-00000000d201','PROFILE','OPEN');
INSERT INTO private.worker_ai_sessions
 (conversation_id,account_id,open_request_id,profile_id,base_hash,candidate,revision,safety,provider_capacity_draft)
 SELECT '00000000-0000-4000-8000-00000000d210',p.account_id,'00000000-0000-4000-8000-00000000d230',p.id,
 private.worker_ai_source_hash(p.account_id),
 jsonb_set(jsonb_set(private.worker_ai_initial(p.account_id),'{skills}',jsonb_build_array(current_setting('uskoci.m01_category_label'))),
  '{workAreas}','[{"kind":"CITY","countryCode":"RS","label":"Kamenica","city":"Kamenica","sourceRef":"osm:relation:9000000000000000001","latitude":44.01,"longitude":20.01,"radiusKm":null}]'),
 1,'ALLOW',jsonb_build_array(jsonb_build_object('service',current_setting('uskoci.m01_category_label'),
   'categoryId',current_setting('uskoci.m01_category_id'),'capacity','PRIVATE','previousRevision',0))
 FROM public.app_profiles p WHERE p.account_id='00000000-0000-4000-8000-00000000d201' AND p.kind='WORKER';
INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
 (id,purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,source_fingerprint,catalog_version,catalog_resolution,proposals,payload_digest)
 SELECT '00000000-0000-4000-8000-00000000d231','WORKER_CAPABILITY',s.account_id,s.conversation_id,
 '00000000-0000-4000-8000-00000000d232','00000000-0000-4000-8000-00000000d233','00000000-0000-4000-8000-00000000d234',
 encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex'),
 (snap.doc#>>'{snapshot,version}')::bigint,
 jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED','catalogFingerprint',snap.doc->>'catalogFingerprint',
  'inputDigest',encode(extensions.digest(proposal.plans::text,'sha256'),'hex')),
 proposal.plans,encode(extensions.digest(proposal.plans::text,'sha256'),'hex')
 FROM private.worker_ai_sessions s CROSS JOIN LATERAL (SELECT private.taxonomy_catalog_snapshot_v2() AS doc) snap
 CROSS JOIN LATERAL (SELECT jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',snap.doc#>'{snapshot,version}',
 'catalogFingerprint',snap.doc->>'catalogFingerprint','action','REUSE_EXISTING','service',current_setting('uskoci.m01_category_label'),
 'mode','ON_SITE','categoryId',current_setting('uskoci.m01_category_id'))) AS plans) proposal
 WHERE s.conversation_id='00000000-0000-4000-8000-00000000d210';

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d201","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $m01_owned_worker_save$ DECLARE r jsonb; saved jsonb; replay jsonb; BEGIN
 r:=public.rpc_prepare_worker_ai_review_taxonomy('00000000-0000-4000-8000-00000000d210',1,false);
 IF r->>'classificationState' IS DISTINCT FROM 'READY' OR r->'canAccept' IS DISTINCT FROM 'true'::jsonb THEN
  RAISE EXCEPTION 'M01_SIGNED_WORKER_REVIEW_NOT_READY: %',r; END IF;
 saved:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000d235');
 replay:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000d235');
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb OR replay IS DISTINCT FROM saved THEN
  RAISE EXCEPTION 'M01_SIGNED_WORKER_SAVE_OR_REPLAY_FAILED'; END IF;
END $m01_owned_worker_save$;
RESET ROLE;

CREATE TEMP TABLE m01_need_fixtures(
 cid uuid PRIMARY KEY,expected boolean NOT NULL,geography jsonb NOT NULL,points jsonb,
 pin_revision text,need_id uuid) ON COMMIT DROP;
GRANT SELECT,UPDATE ON m01_need_fixtures TO authenticated,service_role;
INSERT INTO m01_need_fixtures(cid,expected,geography,points) VALUES
 ('00000000-0000-4000-8000-00000000d211',true,
  '{"mode":"STATIONARY","start":{"city":"Drugi javni naziv"}}',
  '[{"slot":"start","latitudeE6":44005000,"longitudeE6":20019300,"origin":{"kind":"MANUAL_PIN"}}]'),
 ('00000000-0000-4000-8000-00000000d212',true,
  '{"mode":"POINT_TO_POINT","start":{"city":"Drugi javni naziv"},"end":{"city":"Kamenica"}}',
  '[{"slot":"start","latitudeE6":44005000,"longitudeE6":20019300,"origin":{"kind":"MANUAL_PIN"}},{"slot":"end","latitudeE6":45005000,"longitudeE6":21005000,"origin":{"kind":"MANUAL_PIN"}}]'),
 ('00000000-0000-4000-8000-00000000d213',true,
  '{"mode":"MULTI_STOP","start":{"city":"Drugi javni naziv"},"waypoints":[{"city":"Kamenica"}],"end":{"city":"Treći naziv"}}',
  '[{"slot":"start","latitudeE6":44005000,"longitudeE6":20019300,"origin":{"kind":"MANUAL_PIN"}},{"slot":"waypoints/0","latitudeE6":45005000,"longitudeE6":21005000,"origin":{"kind":"MANUAL_PIN"}},{"slot":"end","latitudeE6":45006000,"longitudeE6":21006000,"origin":{"kind":"MANUAL_PIN"}}]'),
 ('00000000-0000-4000-8000-00000000d214',true,
  '{"mode":"AREA_BASED","start":{"city":"Kamenica"},"serviceArea":{"city":"Drugi javni naziv"}}',
  '[{"slot":"start","latitudeE6":45005000,"longitudeE6":21005000,"origin":{"kind":"MANUAL_PIN"}},{"slot":"serviceArea","latitudeE6":44005000,"longitudeE6":20019300,"origin":{"kind":"MANUAL_PIN"}}]'),
 ('00000000-0000-4000-8000-00000000d215',false,
  '{"mode":"AREA_BASED","start":{"city":"Drugi javni naziv"},"serviceArea":{"city":"Kamenica"}}',
  '[{"slot":"start","latitudeE6":44005000,"longitudeE6":20019300,"origin":{"kind":"MANUAL_PIN"}}]'),
 ('00000000-0000-4000-8000-00000000d216',true,
  '{"mode":"AREA_BASED","start":{"city":"Drugi javni naziv"}}',
  '[{"slot":"start","latitudeE6":44005000,"longitudeE6":20019300,"origin":{"kind":"MANUAL_PIN"}}]'),
 ('00000000-0000-4000-8000-00000000d217',false,
  '{"mode":"STATIONARY","start":{"city":"Kamenica"}}',null),
 ('00000000-0000-4000-8000-00000000d218',false,
  '{"mode":"STATIONARY","start":{"city":"Kamenica"}}',
  '[{"slot":"start","latitudeE6":45005000,"longitudeE6":21005000,"origin":{"kind":"MANUAL_PIN"}}]'),
 ('00000000-0000-4000-8000-00000000d219',false,
  '{"mode":"STATIONARY","start":{"city":"Kamenica"}}',
  '[{"slot":"start","latitudeE6":44010000,"longitudeE6":20010000,"origin":{"kind":"MANUAL_PIN"}}]');

INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 SELECT cid,'00000000-0000-4000-8000-00000000d202','NEED_INTAKE','OPEN','NEED_FACT_V2' FROM m01_need_fixtures;
INSERT INTO public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source,scope,
 confidence,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
 SELECT '00000000-0000-4000-8000-00000000d202',fixture.cid,f.key,f.value,'CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',
  1,'00000000-0000-4000-8000-00000000d202',statement_timestamp(),'NEED_FACT_V2',r.value_type,
  CASE WHEN jsonb_typeof(f.value)='string' THEN f.value#>>'{}' ELSE f.value::text END
 FROM m01_need_fixtures fixture
 CROSS JOIN LATERAL jsonb_each(jsonb_build_object(
  'need.title','Sintetička provera područja rada','need.description','Kontrolisana provera pripadnosti potvrđene lokacije području rada.',
  'need.category',current_setting('uskoci.m01_category_label'),'need.price_mode','MY_PRICE','need.price_rsd',1200,'need.price_basis','TOTAL',
  'need.schedule_kind','FLEXIBLE','need.people_needed',1,'need.task_country_code','RS','need.task_geography',fixture.geography)) f
 JOIN private.need_fact_registry r ON r.fact_key=f.key AND r.schema_version='NEED_FACT_V2';

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d202","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $m01_owned_location_save$ DECLARE f record; r jsonb; saved jsonb; v jsonb; BEGIN
 FOR f IN SELECT * FROM pg_temp.m01_need_fixtures WHERE points IS NOT NULL ORDER BY cid LOOP
  r:=public.rpc_get_need_location_review(f.cid);
  v:=jsonb_build_object('taskCountryCode','RS','geography',f.geography,'exactAddress',null,'accessNotes',null,
   'resolvedLocation',jsonb_build_object('version',1,'binding',jsonb_build_object('taskCountryCode','RS','geography',f.geography,'exactAddress',null),'points',f.points));
  saved:=public.rpc_save_need_location_review(f.cid,r->>'revision',v,true);
  IF saved->'saved' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'M01_LOCATION_SAVE_FAILED'; END IF;
  UPDATE pg_temp.m01_need_fixtures SET pin_revision=saved#>>'{review,revision}' WHERE cid=f.cid;
 END LOOP;
END $m01_owned_location_save$;
RESET ROLE;

-- AI04 is deliberately exercised without a model request: the controlled
-- completion input still obeys its durable service context and exact binding.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $m01_confirmed_pin_event$ DECLARE f record; c jsonb; BEGIN
 FOR f IN SELECT * FROM pg_temp.m01_need_fixtures WHERE points IS NOT NULL ORDER BY cid LOOP
  c:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000d202',f.cid,f.pin_revision);
  IF c->>'state' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'M01_PIN_CONTEXT_NOT_READY'; END IF;
  PERFORM public.rpc_ai_store_confirmed_pin_result_service('00000000-0000-4000-8000-00000000d202',f.cid,f.pin_revision,c->>'contextHash','Lokacija je potvrđena.',false,null,false,null);
  PERFORM public.rpc_ai_complete_confirmed_pin_event_service('00000000-0000-4000-8000-00000000d202',f.cid,f.pin_revision,c->>'contextHash','Lokacija je potvrđena.',false,null,false,null);
 END LOOP;
END $m01_confirmed_pin_event$;
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d202","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $m01_owned_draft_save$ DECLARE f record; d jsonb; replay jsonb; BEGIN
 FOR f IN SELECT * FROM pg_temp.m01_need_fixtures ORDER BY cid LOOP
  d:=public.rpc_save_need_draft_from_review(f.cid,current_setting('uskoci.m01_requester_profile')::uuid,'m01-draft-'||f.cid::text);
  replay:=public.rpc_save_need_draft_from_review(f.cid,current_setting('uskoci.m01_requester_profile')::uuid,'m01-draft-'||f.cid::text);
  IF d->>'status' IS DISTINCT FROM 'DRAFT' OR d->'authoritative' IS DISTINCT FROM 'true'::jsonb
   OR (replay-'idempotentReplay') IS DISTINCT FROM (d-'idempotentReplay') THEN RAISE EXCEPTION 'M01_NEED_SAVE_OR_REPLAY_FAILED'; END IF;
  UPDATE pg_temp.m01_need_fixtures SET need_id=(d->>'needId')::uuid WHERE cid=f.cid;
 END LOOP;
END $m01_owned_draft_save$;
RESET ROLE;

DO $m01_owned_matching$ DECLARE f record; n public.needs; p public.app_profiles; result record; areas jsonb; BEGIN
 SELECT * INTO p FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000d201' AND kind='WORKER';
 areas:=private.worker_saved_areas_v1(p.account_id);
 IF areas#>>'{0,sourceRef}' IS DISTINCT FROM 'osm:relation:9000000000000000001' THEN
  RAISE EXCEPTION 'M01_SIGNED_AREA_NOT_SAVED'; END IF;
 FOR f IN SELECT * FROM m01_need_fixtures ORDER BY cid LOOP
  SELECT * INTO n FROM public.needs WHERE id=f.need_id;
  SELECT * INTO result FROM private.worker_need_geo_area_v1(n,p);
  IF result.area IS DISTINCT FROM f.expected OR result.dist IS NOT NULL OR result.radius IS NOT NULL THEN
   RAISE EXCEPTION 'M01_PRIVATE_ANCHOR_MATCH_FAILED: %, %, %',f.cid,f.expected,result; END IF;
  IF f.expected AND private.worker_area_fit_v1(areas,n.execution_location_mode,n.task_country_code,n.approximate_city,n.approximate_lat,n.approximate_lng)
    IS DISTINCT FROM false THEN RAISE EXCEPTION 'M01_FIXTURE_MUST_PROVE_PRIVATE_NOT_ROUNDED_POINT'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM net.http_request_queue) THEN RAISE EXCEPTION 'M01_OWNED_FLOW_EXTERNAL_EFFECT'; END IF;
END $m01_owned_matching$;
-- Force the real deferred binding constraints before fixtures are rolled back.
SET CONSTRAINTS ALL IMMEDIATE;
SELECT jsonb_build_object('signed_worker_review_save',true,'worker_replay',true,
 'owned_location_save',true,'durable_pin_event',true,'owned_need_draft_save',true,
 'all_four_geographic_modes',true,'area_service_anchor_without_fallback',true,
 'private_point_not_public_rounding',true,'same_name_other_location_rejected',true,
 'missing_point_rejected',true,'private_coordinate_leak',false,'external_provider_called',false) AS m01_owned_flow;
