-- SOURCE-ONLY CANDIDATE: recheck pair blocks at push claim and immediately before SEND_STARTED.
-- Transplant into the final SQL package after R10 digest review. Direct execution is refused.
DO $source_only$ BEGIN RAISE EXCEPTION 'PUSH_BLOCK_RECHECK_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preimage$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc p
    WHERE p.oid='private.push_suppression(public.notification_deliveries)'::regprocedure
      AND md5(p.prosrc)='7db451ec7743d79272d764d74737f0bf'
      AND p.prosecdef AND p.provolatile='v'
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND pg_get_userbyid(p.proowner)='postgres'
      AND p.proacl::text='{postgres=X/postgres}')
  THEN RAISE EXCEPTION 'PUSH_BLOCK_RECHECK_PREIMAGE_DRIFT'; END IF;
END $preimage$;
CREATE OR REPLACE FUNCTION private.push_suppression(p_delivery notification_deliveries)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  e public.user_activity_events%rowtype;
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

  -- Recheck blocks under the same pair lock used by account-block writes.
  if private.safety_event_blocked(e) then
    return 'ACCOUNT_BLOCKED';
  end if;

  -- O-30 (owner, 06.12.2026): no push for what the person has already seen in the app. A read event (opened in the list or
  -- its message displayed) is suppressed at first claim and again right before SEND_STARTED.
  if e.read_at is not null then
    return 'ALREADY_SEEN';
  end if;

  -- F20: the event's immutable Need revision is the notification identity.
  -- Recheck before both first claim and SEND_STARTED. A later Need edit must not reinterpret an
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

  -- WI-34: the same effective preference as emission and the settings screen (a missing row is push OFF;
  -- equal quiet-hour bounds are no window).
  return private.push_preference_suppression_v1(p_delivery.recipient_user_id, p_delivery.recipient_role, e.event_type, clock_timestamp());
end $function$;

DO $postimage$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc p
    WHERE p.oid='private.push_suppression(public.notification_deliveries)'::regprocedure
      AND md5(p.prosrc)='8404411a7c856627ece2c28f5b3cc350'
      AND p.prosecdef AND p.provolatile='v'
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND pg_get_userbyid(p.proowner)='postgres'
      AND p.proacl::text='{postgres=X/postgres}')
  THEN RAISE EXCEPTION 'PUSH_BLOCK_RECHECK_POSTIMAGE_DRIFT'; END IF;
END $postimage$;
COMMIT;
