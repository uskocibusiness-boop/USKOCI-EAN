-- STATUS: APPLIED on DEV 2026-12-06 (ledger 431->432, migration 20261206094637). Postflight passed; rolled-back readback seen=ALREADY_SEEN, unseen=NULL. Not PROD.
-- R10 re-seal package 2026-12-06 (2): O-30 (owner, 06.12.2026: „Nema slanja push-a, samo ono što nismo videli“).
-- One reviewed change to private.push_suppression (sealed by closure_source_digest_v5 and closure_erasure_program_digest_v5):
--   an event the person already read in the app (read_at set: opened in the list, or its message displayed) returns
--   ALREADY_SEEN, so it is suppressed at first claim and again right before SEND_STARTED (both call this helper).
-- Every R10 gate must be closed before and after; only the live digests move (recorded in the plan). ACL unchanged.
-- Preimage: functiondef md5 2395042a9235a67ea160e051b0a427f4, prosrc md5 ad236177b89b8dbf872ec642be8385e8 (post-image of
-- r10_reseal_package_20261205.sql). Expected post prosrc md5 7db451ec7743d79272d764d74737f0bf.
DO $r10_preflight$
BEGIN
  IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
     OR private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready()
  THEN RAISE EXCEPTION 'R10_RESEAL_EXPECTED_CLOSED_GATES'; END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM 'ad236177b89b8dbf872ec642be8385e8'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_PREIMAGE_DRIFT: private.push_suppression'; END IF;
END
$r10_preflight$;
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
end $function$
;
DO $r10_postflight$
BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '7db451ec7743d79272d764d74737f0bf'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_POSTFLIGHT: private.push_suppression'; END IF;
  IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
     OR private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready()
  THEN RAISE EXCEPTION 'R10_RESEAL_EXPECTED_CLOSED_GATES_AFTER'; END IF;
END
$r10_postflight$;
