CREATE OR REPLACE FUNCTION private.worker_location_document(pid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  with material as (
    select jsonb_build_object('profileId',p.id,'accountId',p.account_id,'operatingCountryCode',p.operating_country_code,'city',p.city,'radiusKm',p.radius_km,
      'approximatePosition',case when w.approximate_lat is not null and w.approximate_lng is not null then
        jsonb_build_object('latitude',w.approximate_lat,'longitude',w.approximate_lng) else null end) as doc
    from public.app_profiles p left join public.worker_match_preferences w on w.worker_profile_id=p.id where p.id=pid and p.kind='WORKER'
  ) select doc||jsonb_build_object('revision',encode(extensions.digest(doc::text,'sha256'),'hex')) from material;
$function$
