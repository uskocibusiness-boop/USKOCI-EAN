CREATE OR REPLACE FUNCTION public.rpc_mark_agreement_messages_read(p_agreement_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid := auth.uid(); v_count integer;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_agreement_id is null then raise exception 'INVALID_AGREEMENT' using errcode = '22023'; end if;
  -- Only a party of this Dogovor may settle its notifications; anyone else is told what the workspace tells them.
  if not exists (select 1 from public.agreements a where a.id = p_agreement_id
                   and v_uid in (a.requester_account_id, a.worker_account_id)) then
    raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002';
  end if;
  -- The same visibility rule as rpc_mark_activity_event_read: only an event with an in-app delivery counts.
  update public.user_activity_events e set read_at = statement_timestamp()
    where e.recipient_user_id = v_uid and e.entity_type = 'AGREEMENT' and e.entity_id = p_agreement_id
      and e.event_type = 'MESSAGE_RECEIVED' and not(e.payload ? 'group_message_id') and e.read_at is null
      and exists (select 1 from public.notification_deliveries visible
        where visible.event_id = e.id and visible.recipient_user_id = v_uid
          and visible.channel = 'IN_APP' and visible.state <> 'SUPPRESSED');
  get diagnostics v_count = row_count;
  return v_count;
end
$function$
