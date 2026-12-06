-- WI-34 DEV preimage: private.push_suppression(notification_deliveries) md5 71cd0cd83db42b2da3c65b919aac8c8f; ACL postgres only; sealed by closure_source_digest_v5 and closure_erasure_program_digest_v5
CREATE OR REPLACE FUNCTION private.push_suppression(p_delivery notification_deliveries)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  p public.notification_preferences%rowtype;
  e public.user_activity_events%rowtype;
  enabled boolean;
  local_time time;
begin
  if p_delivery.channel<>'PUSH' or p_delivery.state in ('SUPPRESSED','EXPIRED','READ','DELIVERED','FAILED_FINAL') then
    return 'DELIVERY_CLOSED';
  end if;
  if p_delivery.expires_at<=clock_timestamp() then
    return 'EXPIRED';
  end if;
  select * into e from public.user_activity_events where id=p_delivery.event_id;
  if not found or e.recipient_user_id<>p_delivery.recipient_user_id or e.recipient_role<>p_delivery.recipient_role then
    return 'EVENT_UNAVAILABLE';
  end if;

  -- F20: the event's immutable Need revision is the notification identity.
  -- Recheck before both first claim and SEND_STARTED, including the default-ON
  -- path with no preferences row. A later Need edit must not reinterpret an
  -- older event, and an opportunity status alone cannot prove a manual offer.
  if e.event_type='OPPORTUNITY_AVAILABLE' and e.entity_type='NEED'
     and e.recipient_role='WORKER' and exists (
       select 1 from public.marketplace_responses r
       where r.need_id=e.entity_id
         and r.worker_account_id=e.recipient_user_id
         and r.submitted_against_need_revision=e.entity_version
         and r.response_kind='OFFER'
         and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')) then
    return 'ALREADY_RESPONDED';
  end if;

  -- Match the authoritative rpc_submit_response final-withdrawal rule.
  if e.event_type='OPPORTUNITY_AVAILABLE' and e.entity_type='NEED'
     and e.recipient_role='WORKER' and
     (select r.status from public.marketplace_responses r
          where r.need_id = e.entity_id and r.worker_account_id = e.recipient_user_id and r.status <> 'DRAFT'
          order by r.created_at desc, r.id desc limit 1) = 'WITHDRAWN' then
    return 'ALREADY_RESPONDED';
  end if;

  select * into p from public.notification_preferences where user_id=p_delivery.recipient_user_id and role_context=p_delivery.recipient_role;
  if not found then
    -- When preferences row does not exist yet, default all categories and push to ON
    return null;
  end if;

  if not coalesce(p.push_enabled, true) then
    return 'PUSH_OFF';
  end if;

  enabled:=case private.category_of_event(e.event_type)
    when 'opportunities' then coalesce(p.opportunities_enabled, true)
    when 'responses' then coalesce(p.responses_enabled, true)
    when 'dogovor' then coalesce(p.dogovor_enabled, true)
    when 'execution' then coalesce(p.execution_enabled, true)
    when 'recovery' then coalesce(p.recovery_enabled, true)
    else coalesce(p.account_enabled, true)
  end;
  if not enabled then
    return 'CATEGORY_OFF';
  end if;

  local_time:=(clock_timestamp() at time zone coalesce(p.quiet_timezone, 'UTC'))::time;
  if coalesce(p.quiet_hours_enabled, false)
     and (case when p.quiet_start<p.quiet_end then local_time between p.quiet_start and p.quiet_end else local_time>=p.quiet_start or local_time<=p.quiet_end end)
 then
    return 'QUIET_HOURS';
  end if;

  return null;
end $function$
