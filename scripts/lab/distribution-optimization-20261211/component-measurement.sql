-- Measure actual invoked components; COUNT alone would let SQL discard an
-- unused scalar expression. Every checksum consumes the function's result.
CREATE TEMP TABLE m02_component_results(ordinal integer GENERATED ALWAYS AS IDENTITY,
 phase text,component text,elapsed_ms numeric,checksum jsonb) ON COMMIT DROP;
CREATE FUNCTION pg_temp.m02_component(phase text,component text,query text) RETURNS void
LANGUAGE plpgsql AS $body$
DECLARE started timestamptz:=clock_timestamp();value jsonb;
BEGIN
 EXECUTE query INTO value;
 INSERT INTO m02_component_results(phase,component,elapsed_ms,checksum)
 VALUES(phase,component,extract(epoch FROM clock_timestamp()-started)*1000,value);
END $body$;
SELECT pg_temp.m02_component('before','time',
 $$SELECT to_jsonb(sum(coalesce(private.worker_need_time_tier_v1(n.id,p.id),-1)))
 FROM public.needs n CROSS JOIN public.app_profiles p WHERE n.id=md5('m02-bench-need')::uuid AND p.kind='WORKER'$$);
SELECT pg_temp.m02_component('before','world',
 $$SELECT to_jsonb(sum(CASE WHEN private.accounts_same_world(n.requester_account_id,p.account_id) THEN 1 ELSE 0 END))
 FROM public.needs n CROSS JOIN public.app_profiles p WHERE n.id=md5('m02-bench-need')::uuid AND p.kind='WORKER'$$);
SELECT pg_temp.m02_component('before','blocks',
 $$SELECT to_jsonb(sum(CASE WHEN private.safety_pair_blocked(n.requester_account_id,p.account_id) THEN 1 ELSE 0 END))
 FROM public.needs n CROSS JOIN public.app_profiles p WHERE n.id=md5('m02-bench-need')::uuid AND p.kind='WORKER'$$);
SELECT pg_temp.m02_component('before','savedAreas',
 $$SELECT to_jsonb(sum(jsonb_array_length(private.worker_saved_areas_v1(p.account_id))))
 FROM public.app_profiles p WHERE p.kind='WORKER'$$);
SELECT pg_temp.m02_component('before','geography',
 $$SELECT to_jsonb(sum(coalesce((private.worker_need_geo_area_v1(n,p)).dist,-1)))
 FROM public.needs n CROSS JOIN public.app_profiles p WHERE n.id=md5('m02-bench-need')::uuid AND p.kind='WORKER'$$);
SELECT pg_temp.m02_component('before','taxonomyOnSite',
 $$SELECT to_jsonb(count(*)) FROM private.taxonomy_scope_fit_batch_v2(md5('m02-bench-need')::uuid,NULL,'ON_SITE')$$);
SELECT pg_temp.m02_component('before','fullBatch',
 $$SELECT jsonb_build_object('rows',count(*),'eligible',count(*) FILTER(WHERE dispatch_current))
 FROM private.worker_need_fit_batch_v1(md5('m02-bench-need')::uuid,NULL)$$);
