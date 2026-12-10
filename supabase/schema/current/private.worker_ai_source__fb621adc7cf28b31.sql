CREATE OR REPLACE FUNCTION private.worker_ai_source(aid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('profile',to_jsonb(p)-ARRAY['worker_dispatch_eligible_since','worker_dispatch_clock_source'],'location',private.worker_location_document(p.id),
  'availability',private.worker_availability_document(p.id),'capacity',private.worker_capacity_document(p.id),
  'workAreas',private.worker_saved_areas_v1(aid))
 from public.app_profiles p where p.account_id=aid and p.kind='WORKER';
$function$
