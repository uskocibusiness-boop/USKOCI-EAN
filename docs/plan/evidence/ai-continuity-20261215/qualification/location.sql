-- The signed worker review, map writes and checks run on LAB. Model receipts are controlled fixtures.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL statement_timeout='20s';
SET LOCAL lock_timeout='2s';
DO $target$ BEGIN IF NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') OR EXISTS(SELECT 1 FROM auth.users WHERE id::text ~ '^00000000-0000-4000-8000-00000000(aa|ab|d2|d1|c6)') THEN RAISE EXCEPTION 'LAB_GUARD';END IF;END $target$;

-- Controlled public-reference fixtures. No geocoder, model, push or HTTP call.
-- Every fixture and definition is reverted by the enclosing native probe.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $m01_reference_behavior$
DECLARE receipt jsonb; replay jsonb; other jsonb;
 g jsonb:='{"type":"Polygon","coordinates":[[[20,44],[20.0194,44],[20.0194,44.02],[20,44.02],[20,44]],[[20.008,44.008],[20.012,44.008],[20.012,44.012],[20.008,44.012],[20.008,44.008]]]}';
BEGIN
 receipt:=public.rpc_store_locality_boundary_service('osm:relation:9000000000000000001','RS','village',g);
 replay:=public.rpc_store_locality_boundary_service('osm:relation:9000000000000000001','RS','village',g);
 IF receipt IS DISTINCT FROM replay OR receipt->'ready' IS DISTINCT FROM 'true'::jsonb THEN
  RAISE EXCEPTION 'M01_REFERENCE_REPLAY_FAILED'; END IF;
 other:=public.rpc_store_locality_boundary_service('osm:relation:9000000000000000002','RS','village',
  '{"type":"Polygon","coordinates":[[[21,45],[21.02,45],[21.02,45.02],[21,45.02],[21,45]]]}');
 IF public.rpc_read_locality_boundaries_service(ARRAY['osm:relation:9000000000000000002','osm:relation:9000000000000000001','osm:node:9000000000000000003'])
  IS DISTINCT FROM '["osm:relation:9000000000000000001","osm:relation:9000000000000000002"]'::jsonb THEN
  RAISE EXCEPTION 'M01_REFERENCE_READ_INVALID'; END IF;
 BEGIN
  PERFORM public.rpc_store_locality_boundary_service('osm:relation:9000000000000000001','RS','village',
   '{"type":"Polygon","coordinates":[[[20,44],[20.03,44],[20.03,44.02],[20,44.02],[20,44]]]}');
  RAISE EXCEPTION 'M01_IMMUTABLE_REFERENCE_WAS_REPLACED';
 EXCEPTION WHEN invalid_parameter_value THEN IF SQLERRM<>'LOCALITY_REFERENCE_CHANGED' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.rpc_store_locality_boundary_service('osm:node:9000000000000000003','RS','village','{"type":"Point","coordinates":[20,44]}');
  RAISE EXCEPTION 'M01_POINT_INVENTED_A_BOUNDARY';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 BEGIN
  PERFORM public.rpc_store_locality_boundary_service('osm:relation:9000000000000000003','RS','village',
   '{"type":"Polygon","coordinates":[[[20,44],[20.02,44.02],[20.02,44],[20,44.02],[20,44]]]}');
  RAISE EXCEPTION 'M01_INVALID_TOPOLOGY_ACCEPTED';
 EXCEPTION WHEN invalid_parameter_value THEN IF SQLERRM<>'LOCALITY_GEOMETRY_INVALID' THEN RAISE; END IF; END;
END $m01_reference_behavior$;
RESET ROLE;

DO $m01_exact_boundary$
DECLARE a jsonb:='[{"kind":"CITY","countryCode":"RS","city":"Kamenica","sourceRef":"osm:relation:9000000000000000001"}]';
 b jsonb:='[{"kind":"CITY","countryCode":"RS","city":"Kamenica","sourceRef":"osm:relation:9000000000000000002"}]';
BEGIN
 IF private.worker_area_fit_v1(a,'STATIONARY','RS','Kamenica',44.005,20.005) IS DISTINCT FROM true
  OR private.worker_area_fit_v1(b,'STATIONARY','RS','Kamenica',44.005,20.005) IS DISTINCT FROM false
  OR private.worker_area_fit_v1(a,'STATIONARY','RS','Drugi javni naziv',44.005,20.005) IS DISTINCT FROM true
  OR private.worker_area_fit_v1(a,'STATIONARY','RS','Kamenica',45.005,21.005) IS DISTINCT FROM false
  OR private.worker_area_fit_v1(a,'STATIONARY','RS','Kamenica',44,20.005) IS DISTINCT FROM true
  OR private.worker_area_fit_v1(a,'STATIONARY','RS','Kamenica',44.01,20.01) IS DISTINCT FROM false
  OR private.worker_area_fit_v1(a,'STATIONARY','RS','Kamenica',NULL,NULL) IS DISTINCT FROM false
  OR private.worker_area_fit_v1(a,'REMOTE','RS','Kamenica',44.005,20.005) IS NOT NULL
  OR private.worker_area_fit_v1(a,'STATIONARY','BA','Kamenica',44.005,20.005) IS DISTINCT FROM false THEN
  RAISE EXCEPTION 'M01_IDENTITY_BOUNDARY_HOLE_OR_SCOPE_FAILED'; END IF;
 IF private.worker_area_fit_v1('[{"kind":"COUNTRY","countryCode":"RS"}]','STATIONARY','RS',NULL,NULL,NULL) IS DISTINCT FROM true
  OR private.worker_area_fit_v1('[{"kind":"RADIUS","latitude":44,"longitude":20,"radiusKm":2}]','STATIONARY','RS',NULL,44.005,20.005) IS DISTINCT FROM true
  OR private.worker_area_fit_v1('[{"kind":"RADIUS","latitude":44,"longitude":20,"radiusKm":2}]','STATIONARY','RS',NULL,45,21) IS DISTINCT FROM false
  OR private.worker_area_fit_v1('[{"kind":"REGION","sourceRef":"region:RS-06"}]','STATIONARY','RS',NULL,45.26,19.84) IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'M01_EXISTING_COUNTRY_RADIUS_REGION_CHANGED'; END IF;
END $m01_exact_boundary$;

SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-00000000d101"}',true);
SET LOCAL ROLE authenticated;
DO $m01_access$ BEGIN
 BEGIN PERFORM public.rpc_read_locality_boundaries_service(ARRAY['osm:relation:9000000000000000001']);
  RAISE EXCEPTION 'M01_REFERENCE_RPC_EXPOSED'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM public.rpc_store_locality_boundary_service('osm:relation:9000000000000000001','RS','village','{}');
  RAISE EXCEPTION 'M01_REFERENCE_WRITER_EXPOSED'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM private.worker_area_fit_v1('[]','REMOTE','RS',NULL,NULL,NULL);
  RAISE EXCEPTION 'M01_PRIVATE_MATCHER_EXPOSED'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM 1 FROM private.locality_boundaries_v1;
  RAISE EXCEPTION 'M01_REFERENCE_TABLE_EXPOSED'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $m01_access$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{}',true);
DO $m01_reference_service_guard$ BEGIN
 BEGIN PERFORM public.rpc_read_locality_boundaries_service(ARRAY['osm:relation:9000000000000000001']);
  RAISE EXCEPTION 'M01_REFERENCE_ROLE_GUARD_MISSING'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 IF EXISTS(SELECT 1 FROM net.http_request_queue) THEN RAISE EXCEPTION 'M01_UNEXPECTED_EXTERNAL_EFFECT'; END IF;
END $m01_reference_service_guard$;
SELECT jsonb_build_object('native_postgis',true,'same_name_different_objects_rejected',true,
 'boundary_included',true,'hole_excluded',true,'missing_identity_no_name_fallback',true,
 'radius_region_country_remote_preserved',true,'service_only_reference_writer',true,
 'reference_replay_and_conflict',true,'external_provider',false,'device',false) AS m01_behavior;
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
 IF c.id IS NULL THEN RAISE EXCEPTION 'FIXTURE_CATALOG_REQUIRED'; END IF;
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
  RAISE EXCEPTION 'M01_SIGNED_WORKER_REVIEW_NOT_READY'; END IF;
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

-- Synthetic history only. IDs point to this test's own title and description.
INSERT INTO private.ai_need_turn_commands(account_id,client_request_id,conversation_id,request_hash,state,receipt)
select f.account_id,gen_random_uuid(),f.conversation_id,repeat('b',64),'SUCCEEDED',
 jsonb_build_object('authoritative',true,'copyContract',jsonb_build_object('version','LOCATION_SEPARATE_V1',
 'factIds',jsonb_agg(f.id::text)))
 from public.ai_structured_facts f join pg_temp.m01_need_fixtures x on x.cid=f.conversation_id
 where f.fact_key in ('need.title','need.description') group by f.account_id,f.conversation_id;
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



RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d202","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $move$
DECLARE cid0 uuid:='00000000-0000-4000-8000-00000000d211'; initial jsonb; moved jsonb; saved jsonb; replay jsonb;
BEGIN
 initial:=public.rpc_get_need_location_review(cid0);
 moved:=jsonb_set(jsonb_set(jsonb_set(initial->'value','{geography,start,city}','"Novi naziv"'),'{resolvedLocation,binding,geography,start,city}','"Novi naziv"'),'{resolvedLocation,points,0,latitudeE6}','44006000');
 saved:=public.rpc_save_need_location_review(cid0,initial->>'revision',moved,true);
 replay:=public.rpc_save_need_location_review(cid0,initial->>'revision',moved,true);
 IF replay->>'idempotentReplay' IS DISTINCT FROM 'true' OR saved->'review' IS DISTINCT FROM replay->'review' OR saved#>>'{review,value,geography,start,city}' IS DISTINCT FROM 'Novi naziv' THEN RAISE EXCEPTION 'MOVED_NOT_CONFIRMED';END IF;
 BEGIN
  PERFORM public.rpc_save_need_location_review(cid0,initial->>'revision',initial->'value',true);
  RAISE EXCEPTION 'STALE_WRITE';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN IF SQLERRM<>'LOCATION_VERSION_CONFLICT' THEN RAISE; END IF;
 END;
 UPDATE pg_temp.m01_need_fixtures SET pin_revision=saved#>>'{review,revision}' WHERE cid=cid0;
END $move$;
RESET ROLE;
DO $ctx$
DECLARE doc jsonb:=private.ai_need_turn_context('00000000-0000-4000-8000-00000000d211');
BEGIN
 IF position('Novi naziv' in doc::text)=0 OR position('Drugi javni naziv' in doc::text)>0 THEN RAISE EXCEPTION 'STALE_CONTEXT'; END IF;
END $ctx$;

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $pins$ DECLARE f record; c jsonb; BEGIN
 FOR f IN SELECT * FROM pg_temp.m01_need_fixtures WHERE points IS NOT NULL ORDER BY cid LOOP
  c:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000d202',f.cid,f.pin_revision);
  IF c->>'state' IS DISTINCT FROM 'SETTLED' THEN RAISE EXCEPTION 'PIN_STATE %',c->>'state'; END IF;
 END LOOP;
END $pins$;
RESET ROLE;
DO $facts$ BEGIN
 IF (SELECT count(*) FROM public.ai_structured_facts f JOIN pg_temp.m01_need_fixtures m ON f.conversation_id=m.cid WHERE f.superseded_at IS NULL AND f.status='CONFIRMED' AND ((f.fact_key='need.price_rsd' AND f.fact_value='1200') OR (f.fact_key='need.price_basis' AND f.fact_value='"TOTAL"') OR (f.fact_key='need.people_needed' AND f.fact_value='1') OR (f.fact_key='need.schedule_kind' AND f.fact_value='"FLEXIBLE"')))<>36 THEN RAISE EXCEPTION 'FACTS LOST'; END IF;
END $facts$;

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
 'owned_location_save',true,'pin_settled_without_model',true,'independent_facts',36,'owned_need_draft_save',true,
 'all_four_geographic_modes',true,'area_service_anchor_without_fallback',true,
 'private_point_not_public_rounding',true,'same_name_other_location_rejected',true,
 'missing_point_rejected',true,'private_coordinate_leak',false,'external_provider_called',false) AS m01_owned_flow;

ROLLBACK;
