-- Membership assertions above have already reactivated the late worker and
-- deactivated worker1. Component sums are recorded transparently, not compared
-- as if the eligibility fixture had remained unchanged.
SELECT pg_temp.m02_component('after','timeInputs',
 $$WITH n AS MATERIALIZED(SELECT private.worker_need_time_context_v1(n,statement_timestamp()) context
  FROM public.needs n WHERE id=md5('m02-bench-need')::uuid)
 SELECT to_jsonb(sum(coalesce(private.worker_need_time_tier_inputs_v1(p.id,p.profile_status,n.context),-1)))
 FROM n CROSS JOIN public.app_profiles p WHERE p.kind='WORKER'$$);
SELECT pg_temp.m02_component('after','worldInputs',
 $$WITH n AS MATERIALIZED(SELECT private.account_visibility_world(requester_account_id) world
  FROM public.needs WHERE id=md5('m02-bench-need')::uuid)
 SELECT to_jsonb(sum(CASE WHEN n.world=private.account_visibility_world(p.account_id) THEN 1 ELSE 0 END))
 FROM n CROSS JOIN public.app_profiles p WHERE p.kind='WORKER'$$);
SELECT pg_temp.m02_component('after','geographyInputs',
 $$SELECT to_jsonb(sum(coalesce((private.worker_need_geo_area_inputs_v1(n,p,'[]'::jsonb,
  pref.approximate_lat,pref.approximate_lng,NULL,NULL)).dist,-1)))
 FROM public.needs n CROSS JOIN public.app_profiles p LEFT JOIN public.worker_match_preferences pref ON pref.worker_profile_id=p.id
 WHERE n.id=md5('m02-bench-need')::uuid AND p.kind='WORKER'$$);
SELECT pg_temp.m02_component('after','fullBatch',
 $$SELECT jsonb_build_object('rows',count(*),'eligible',count(*) FILTER(WHERE dispatch_current))
 FROM private.worker_need_fit_batch_v1(md5('m02-bench-need')::uuid,NULL)$$);
