-- SOURCE ONLY: the LAB wrapper pins the active preimage and project marker.
-- The mobile decoder only consumes these ten fields. Do not resurrect retired
-- equipment or team-capacity facts in this owned profile reader.
CREATE OR REPLACE FUNCTION public.rpc_get_worker_profile_for_edit()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER';
  if not found then return null; end if;
  if p.profile_status not in ('DRAFT','ACTIVE','SUSPENDED') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  return jsonb_build_object('id',p.id,'account_id',p.account_id,'kind',p.kind,
    'display_name',p.display_name,'city',p.city,'bio',p.bio,'skills',p.skills,
    'profile_status',p.profile_status,'radius_km',p.radius_km,
    'work_areas',private.worker_saved_areas_v1(p.account_id));
end;
$function$;
