CREATE OR REPLACE FUNCTION private.worker_availability_document(pid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
 SET "DateStyle" TO 'ISO, YMD'
AS $function$
  with material as (
    select jsonb_build_object('profileId',p.id,'accountId',p.account_id,
      'timezone',coalesce(pref.timezone,'Europe/Belgrade'),'availableNow',p.available_now,
      'rules',coalesce((select jsonb_agg(jsonb_build_object(
        'id',r.id,'weekdays',r.weekdays,'startTime',r.start_time::text,'endTime',r.end_time::text,
        'startsOn',r.starts_on::text,'endsOn',r.ends_on::text,'label',r.label,'active',r.active)
        order by r.id) from public.profile_availability_rules r where r.profile_id=p.id),'[]'::jsonb),
      'windows',coalesce((select jsonb_agg(jsonb_build_object(
        'id',w.id,'startsAt',to_char(w.starts_at,'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
        'endsAt',to_char(w.ends_at,'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
        'state',w.availability_state,'label',w.label) order by w.id)
        from public.profile_availability_windows w where w.profile_id=p.id),'[]'::jsonb)) as doc
    from public.app_profiles p left join public.worker_match_preferences pref on pref.worker_profile_id=p.id
    where p.id=pid and p.kind='WORKER'
  ) select doc||jsonb_build_object('revision',encode(extensions.digest(doc::text,'sha256'),'hex')) from material;
$function$
