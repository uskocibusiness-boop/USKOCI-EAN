CREATE OR REPLACE FUNCTION private.worker_ai_initial(aid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
 select * into p from public.app_profiles where account_id=aid and kind='WORKER';
 if found and p.profile_status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 return jsonb_build_object('displayName',coalesce(p.display_name,''),'bio',coalesce(p.bio,''),
  'skills',coalesce(to_jsonb(p.skills),'[]'::jsonb),'tools',coalesce(to_jsonb(p.tools),'[]'::jsonb),
  'vehicles',coalesce(to_jsonb(p.vehicles),'[]'::jsonb),'licenses',coalesce(to_jsonb(p.licenses),'[]'::jsonb),
  'teamCapacity',coalesce(p.team_capacity,1),'workAreas',private.worker_saved_areas_v1(aid),
  'location',coalesce(private.worker_location_document(p.id)-array['profileId','accountId','revision'],
    jsonb_build_object('operatingCountryCode',null,'city','','radiusKm',15,'approximatePosition',null)),
  'availability',coalesce(private.worker_availability_document(p.id)-array['profileId','accountId','revision'],
    jsonb_build_object('timezone','Europe/Belgrade','availableNow',false,'rules','[]'::jsonb,'windows','[]'::jsonb)));
end $function$
