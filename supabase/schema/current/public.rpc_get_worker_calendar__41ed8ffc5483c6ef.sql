CREATE OR REPLACE FUNCTION public.rpc_get_worker_calendar(p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_profile_id uuid;
  v_events jsonb;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;
  if p_from is null or p_to is null or p_from >= p_to or not isfinite(p_from) or not isfinite(p_to) then
    raise exception 'CALENDAR_RANGE_INVALID' using errcode = '22023';
  end if;

  select p.id into v_profile_id
  from public.app_profiles p
  where p.account_id = v_uid and p.kind = 'WORKER';

  if v_profile_id is null then
    return jsonb_build_object(
      'from', p_from,
      'to', p_to,
      'events', '[]'::jsonb,
      'authoritative', true
    );
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'eventId', e.id,
        'agreementId', e.agreement_id,
        'agreementVersion', e.agreement_version,
        'startsAt', e.starts_at,
        'endsAt', e.ends_at,
        'agreementStatus', e.agreement_status,
        'source', 'AGREEMENT'
      ) order by e.starts_at, e.ends_at, e.id
    ),
    '[]'::jsonb
  ) into v_events
  from private.worker_calendar_events e
  where e.worker_account_id = v_uid
    and e.worker_profile_id = v_profile_id
    and e.state = 'BLOCKING'
    and e.starts_at < p_to
    and e.ends_at > p_from;

  return jsonb_build_object(
    'from', p_from,
    'to', p_to,
    'events', v_events,
    'authoritative', true
  );
end;
$function$
