-- R10 re-seal package 2026-12-05 rollback: restores the three byte-exact DEV preimages. Refuses unless the live bodies are
-- exactly the package post-images and every R10 gate is closed. Not a security rollback: use it only for a functional fault.
DO $r10_rb_pre$
BEGIN
  IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
     OR private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready()
  THEN RAISE EXCEPTION 'R10_RESEAL_ROLLBACK_EXPECTED_CLOSED_GATES'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.push_suppression(notification_deliveries)'))) IS DISTINCT FROM '2395042a9235a67ea160e051b0a427f4'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_ROLLBACK_DRIFT: %','private.push_suppression(notification_deliveries)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.agreement_photo_context_v5(uuid,uuid,integer,boolean)'))) IS DISTINCT FROM '34727877cafe444d2be02f8e547e2f3b'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.agreement_photo_context_v5(uuid,uuid,integer,boolean)')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_ROLLBACK_DRIFT: %','private.agreement_photo_context_v5(uuid,uuid,integer,boolean)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.safety_guard_delivery()'))) IS DISTINCT FROM '50f9fb2c612470a01c2ae46928bccfc4'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.safety_guard_delivery()')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_ROLLBACK_DRIFT: %','private.safety_guard_delivery()'; END IF;
END
$r10_rb_pre$;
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
;
CREATE OR REPLACE FUNCTION private.agreement_photo_context_v5(a uuid, g uuid, v integer, writing boolean)
 RETURNS agreements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare ag public.agreements;begin
 select * into ag from public.agreements where id=g;
 if not found or a not in(ag.requester_account_id,ag.worker_account_id) then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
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
 if found and private.safety_event_blocked(e) then new.state:='SUPPRESSED';new.suppression_reason:='ACCOUNT_BLOCKED';end if;
 return new;
end;
$function$
;
DO $r10_rb_post$
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('private.push_suppression(notification_deliveries)'))) IS DISTINCT FROM '71cd0cd83db42b2da3c65b919aac8c8f'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_ROLLBACK_POSTFLIGHT: %','private.push_suppression(notification_deliveries)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.agreement_photo_context_v5(uuid,uuid,integer,boolean)'))) IS DISTINCT FROM 'ba30d6019f4b233e032496cf2ff4a57c'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.agreement_photo_context_v5(uuid,uuid,integer,boolean)')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_ROLLBACK_POSTFLIGHT: %','private.agreement_photo_context_v5(uuid,uuid,integer,boolean)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.safety_guard_delivery()'))) IS DISTINCT FROM 'e4de630880bc9b21e13e3ee8209d15fb'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.safety_guard_delivery()')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_ROLLBACK_POSTFLIGHT: %','private.safety_guard_delivery()'; END IF;
END
$r10_rb_post$;
