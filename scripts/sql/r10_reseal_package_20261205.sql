-- STATUS: APPLIED on DEV 2026-12-05 (ledger 425->426, migration 20261205212447; owner: „Prihvatam predloge“). Postflight passed. Not PROD.
-- R10 re-seal package 2026-12-05: three reviewed changes to bodies sealed by R10 digests, applied together.
--   1. WI-34 private.push_suppression: the send recheck uses the same preference helper as emission (wi34_push_suppression_one_rule_20261204.candidate.sql)
--   2. WI-37 / FA-027 private.agreement_photo_context_v5: a NULL actor is refused (wi37_photo_context_null_actor_20261204.candidate.sql)
--   3. WI-33 / F-360 private.safety_guard_delivery: keeps an ACCOUNT_CLOSING reason (f360_safety_delivery_keeps_closing_reason_20261205.candidate.sql)
-- Every R10 gate must be closed before and after (bindings NULL, retention_ai_source_ready false). No pin, binding or
-- readiness literal is written: only the live digests move, and the new values are recorded in docs/plan/CODEX_PLAN_RADA.md
-- as the DEV baseline. ACLs, triggers and tables are unchanged (CREATE OR REPLACE only).
-- Expected post md5 suppression=2395042a9235a67ea160e051b0a427f4 photo=34727877cafe444d2be02f8e547e2f3b safety=50f9fb2c612470a01c2ae46928bccfc4
DO $r10_preflight$
BEGIN
  IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
     OR private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready()
  THEN RAISE EXCEPTION 'R10_RESEAL_EXPECTED_CLOSED_GATES'; END IF;
  IF to_regprocedure('private.push_preference_suppression_v1(uuid,text,text,timestamp with time zone)') IS NULL
  THEN RAISE EXCEPTION 'R10_RESEAL_MISSING_DEPENDENCY: private.push_preference_suppression_v1'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.push_suppression(notification_deliveries)'))) IS DISTINCT FROM '71cd0cd83db42b2da3c65b919aac8c8f'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_PREIMAGE_DRIFT: %','private.push_suppression(notification_deliveries)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.agreement_photo_context_v5(uuid,uuid,integer,boolean)'))) IS DISTINCT FROM 'ba30d6019f4b233e032496cf2ff4a57c'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.agreement_photo_context_v5(uuid,uuid,integer,boolean)')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_PREIMAGE_DRIFT: %','private.agreement_photo_context_v5(uuid,uuid,integer,boolean)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.safety_guard_delivery()'))) IS DISTINCT FROM 'e4de630880bc9b21e13e3ee8209d15fb'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.safety_guard_delivery()')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_PREIMAGE_DRIFT: %','private.safety_guard_delivery()'; END IF;
END
$r10_preflight$;
-- Expected post md5 2395042a9235a67ea160e051b0a427f4
-- WI-34: the send recheck uses the same helper as emission. A missing row is push OFF (was ON); equal quiet-hour bounds are
-- no window (were the whole day). Delivery/event/ALREADY_RESPONDED checks are unchanged and come first as before.
DO $preflight$ BEGIN
  IF md5(pg_get_functiondef('private.push_suppression(notification_deliveries)'::regprocedure)) <> '71cd0cd83db42b2da3c65b919aac8c8f'
     OR to_regprocedure('private.push_preference_suppression_v1(uuid,text,text,timestamp with time zone)') IS NULL
  THEN RAISE EXCEPTION 'WI34_PUSH_SUPPRESSION_PREIMAGE_DRIFT'; END IF;
END $preflight$;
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
-- Expected post md5 34727877cafe444d2be02f8e547e2f3b
-- WI-37 / FA-027: the photo context helper used `a not in(requester, worker)`, which is NULL (not true) for a NULL actor
-- and so did not refuse. Both agreement columns are NOT NULL and every public caller derives the actor from auth.uid(),
-- so this is defence in depth: the helper now refuses a NULL actor exactly like agreement_voice_context_v1.
DO $preflight$ BEGIN
  IF md5(pg_get_functiondef('private.agreement_photo_context_v5(uuid,uuid,integer,boolean)'::regprocedure)) <> 'ba30d6019f4b233e032496cf2ff4a57c'
  THEN RAISE EXCEPTION 'WI37_PHOTO_CONTEXT_PREIMAGE_DRIFT'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION private.agreement_photo_context_v5(a uuid, g uuid, v integer, writing boolean)
 RETURNS agreements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare ag public.agreements;begin
 select * into ag from public.agreements where id=g;
 if not found or a is null or (a is distinct from ag.requester_account_id and a is distinct from ag.worker_account_id) then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 if writing then
  perform private.closure_assert_open(ag.requester_account_id,ag.worker_account_id);
  perform pg_advisory_xact_lock(private.agreement_photo_key_v5(a));
  select * into ag from public.agreements where id=g for share;
  perform private.safety_assert_pair(ag.requester_account_id,ag.worker_account_id);
  if ag.status not in('CONFIRMED','SUPERSEDED') then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
  if v is null or v<>ag.current_version then raise exception 'MEDIA_VERSION_CONFLICT' using errcode='PT409';end if;
  if not exists(select 1 from public.agreement_versions where agreement_id=g and version=v and status in('CONFIRMED','SUPERSEDED')) then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
 end if;return ag;
end $function$
;
-- Expected post md5 50f9fb2c612470a01c2ae46928bccfc4
-- WI-33 / F-360: two BEFORE INSERT triggers on notification_deliveries both suppress. pre_v3_closure_delivery fires first
-- (name order) and writes ACCOUNT_CLOSING; pre_v3_safety_delivery then overwrote it with ACCOUNT_BLOCKED, so a closing
-- account's delivery recorded the wrong reason. The state (SUPPRESSED) was right either way. The safety guard now keeps an
-- ACCOUNT_CLOSING reason; every other case is unchanged (it still suppresses and still outranks a preference reason).
DO $preflight$ BEGIN
  IF md5(pg_get_functiondef('private.safety_guard_delivery()'::regprocedure)) <> 'e4de630880bc9b21e13e3ee8209d15fb'
  THEN RAISE EXCEPTION 'F360_SAFETY_DELIVERY_PREIMAGE_DRIFT'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION private.safety_guard_delivery()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e public.user_activity_events;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 select * into e from public.user_activity_events where id=new.event_id;
 if found and new.suppression_reason is distinct from 'ACCOUNT_CLOSING' and private.safety_event_blocked(e) then new.state:='SUPPRESSED';new.suppression_reason:='ACCOUNT_BLOCKED';end if;
 return new;
end;
$function$
;
DO $r10_postflight$
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('private.push_suppression(notification_deliveries)'))) IS DISTINCT FROM '2395042a9235a67ea160e051b0a427f4'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_POSTFLIGHT: %','private.push_suppression(notification_deliveries)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.agreement_photo_context_v5(uuid,uuid,integer,boolean)'))) IS DISTINCT FROM '34727877cafe444d2be02f8e547e2f3b'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.agreement_photo_context_v5(uuid,uuid,integer,boolean)')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_POSTFLIGHT: %','private.agreement_photo_context_v5(uuid,uuid,integer,boolean)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.safety_guard_delivery()'))) IS DISTINCT FROM '50f9fb2c612470a01c2ae46928bccfc4'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.safety_guard_delivery()')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_POSTFLIGHT: %','private.safety_guard_delivery()'; END IF;
  IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
     OR private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready()
  THEN RAISE EXCEPTION 'R10_RESEAL_GATES_OPENED'; END IF;
END
$r10_postflight$;
