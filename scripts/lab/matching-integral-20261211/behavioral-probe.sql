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
