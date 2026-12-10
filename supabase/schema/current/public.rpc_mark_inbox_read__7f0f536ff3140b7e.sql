CREATE OR REPLACE FUNCTION public.rpc_mark_inbox_read(p_through timestamp with time zone, p_role text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid := auth.uid(); v_count integer;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_through is null or p_through>statement_timestamp()
     or (p_role is not null and p_role not in ('REQUESTER','WORKER')) then
    raise exception 'INVALID_READ_BOUNDARY' using errcode='22023'; end if;
  update public.user_activity_events e set read_at=statement_timestamp()
    where recipient_user_id=v_uid and (p_role is null or recipient_role=p_role)
      and created_at<=p_through and read_at is null
      and exists(select 1 from public.notification_deliveries visible
        where visible.event_id=e.id and visible.recipient_user_id=v_uid
          and visible.channel='IN_APP' and visible.state<>'SUPPRESSED');
  get diagnostics v_count=row_count;
  return v_count;
end
$function$
