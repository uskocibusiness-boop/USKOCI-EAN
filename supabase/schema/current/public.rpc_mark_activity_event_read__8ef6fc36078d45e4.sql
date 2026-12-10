CREATE OR REPLACE FUNCTION public.rpc_mark_activity_event_read(p_event_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid := auth.uid(); v_read_at timestamptz;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  update public.user_activity_events e set read_at=coalesce(read_at,statement_timestamp())
    where id=p_event_id and recipient_user_id=v_uid
      and exists(select 1 from public.notification_deliveries visible
        where visible.event_id=e.id and visible.recipient_user_id=v_uid
          and visible.channel='IN_APP' and visible.state<>'SUPPRESSED') returning read_at into v_read_at;
  if not found then raise exception 'EVENT_NOT_FOUND' using errcode='P0002'; end if;
  return v_read_at;
end
$function$
