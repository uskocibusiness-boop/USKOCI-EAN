-- STATUS: APPLIED on DEV 2026-12-04 as wi34_push_preference_one_rule_20261204 (ledger 423->424); R10 digests unchanged.
-- WI-34 (F-143, FA-031, FA-032): one effective push preference. Before: the settings screen showed a missing role row as
-- push OFF, emission inherited the other role's push or ON, the send recheck allowed it; equal quiet-hour bounds silenced
-- the whole day. Now private.push_preference_suppression_v1 decides PUSH for emission (here) and for the send recheck
-- (push_suppression, R10-sealed: wi34_push_suppression_one_rule_20261204.candidate.sql, next R10 package).
-- IN_APP and every other emission step are unchanged. Neither function is in an R10 digest.
-- Expected post md5 emit_event=bb525106caa7797ee867e39fa81582b4 helper=4869dab069e2a4562c5d05ca87e86989
DO $preflight$ BEGIN
  IF md5(pg_get_functiondef('private.emit_event(uuid,text,text,text,uuid,integer,text,text,text,text,jsonb,timestamp with time zone)'::regprocedure)) <> '6816fb465e04b97d5aeaa6649aa96baf'
  THEN RAISE EXCEPTION 'WI34_EMIT_EVENT_PREIMAGE_DRIFT'; END IF;
  IF to_regprocedure('private.push_preference_suppression_v1(uuid,text,text,timestamp with time zone)') IS NOT NULL THEN RAISE EXCEPTION 'WI34_HELPER_EXISTS'; END IF;
END $preflight$;
CREATE FUNCTION private.push_preference_suppression_v1(p_user uuid, p_role text, p_event_type text, p_at timestamp with time zone)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.notification_preferences%rowtype; enabled boolean; t time;
begin
 -- WI-34: one effective push preference for emission, the send recheck and the settings screen.
 -- A missing row for this role is push OFF, exactly what rpc_get_notification_preferences shows (revision 0).
 select * into p from public.notification_preferences where user_id=p_user and role_context=p_role;
 if not found or not p.push_enabled then return 'PUSH_OFF'; end if;
 enabled:=case private.category_of_event(p_event_type)
   when 'opportunities' then p.opportunities_enabled when 'responses' then p.responses_enabled
   when 'dogovor' then p.dogovor_enabled when 'execution' then p.execution_enabled
   when 'recovery' then p.recovery_enabled else p.account_enabled end;
 if not enabled then return 'CATEGORY_OFF'; end if;
 -- Equal start and end is not a whole-day silence: there is no window. Bounds stay inclusive as before.
 if p.quiet_hours_enabled and p.quiet_start is not null and p.quiet_end is not null and p.quiet_start<>p.quiet_end then
  t:=(p_at at time zone p.quiet_timezone)::time;
  if (case when p.quiet_start<p.quiet_end then t between p.quiet_start and p.quiet_end
           else t>=p.quiet_start or t<=p.quiet_end end) then return 'QUIET_HOURS'; end if;
 end if;
 return null;
end $function$
;
REVOKE ALL ON FUNCTION private.push_preference_suppression_v1(uuid,text,text,timestamp with time zone) FROM public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION private.emit_event(p_recipient uuid, p_role text, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_title text, p_body text, p_dedupe_key text, p_urgency text DEFAULT 'NORMAL'::text, p_payload jsonb DEFAULT '{}'::jsonb, p_expires_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_event_id uuid;
  v_prefs public.notification_preferences%rowtype;
  v_cat text := private.category_of_event(p_event_type);
  v_cat_on boolean;
  v_prio text := 'NORMAL';
  v_suppress text;
begin
  p_urgency := 'NORMAL';
  p_title := private.notification_copy_v5(p_title);
  p_body := private.notification_copy_v5(p_body);
  -- 1) durable event, idempotentno
  insert into public.user_activity_events
    (recipient_user_id, recipient_role, event_type, entity_type, entity_id,
     entity_version, urgency, payload, dedupe_key)
  values (p_recipient, p_role, p_event_type, p_entity_type, p_entity_id,
     p_entity_version, p_urgency, p_payload, p_dedupe_key)
  on conflict (dedupe_key) do nothing
  returning id into v_event_id;

  if v_event_id is null then
    return null;  -- vec emitovano; nista se ne duplira
  end if;

  -- 2) preference; ako red ne postoji, za IN_APP vaze podrazumevane vrednosti. PUSH odlucuje jedan pomocnik (WI-34).
  select * into v_prefs from public.notification_preferences
   where user_id = p_recipient and role_context = p_role;
  if not found then
    v_prefs.in_app_enabled := true;
    v_prefs.quiet_hours_enabled := false;
      v_prefs.opportunities_enabled := true; v_prefs.responses_enabled := true;
    v_prefs.dogovor_enabled := true; v_prefs.execution_enabled := true;
    v_prefs.recovery_enabled := true; v_prefs.account_enabled := true;
  end if;

  v_cat_on := case v_cat
    when 'opportunities' then v_prefs.opportunities_enabled
    when 'responses'     then v_prefs.responses_enabled
    when 'dogovor'       then v_prefs.dogovor_enabled
    when 'execution'     then v_prefs.execution_enabled
    when 'recovery'      then v_prefs.recovery_enabled
    else v_prefs.account_enabled end;

  -- 3) IN_APP
  insert into public.notification_deliveries
    (event_id, recipient_user_id, recipient_role, channel, priority, state,
     suppression_reason, title, body, dedupe_key, expires_at)
  values (v_event_id, p_recipient, p_role, 'IN_APP', v_prio,
     case when v_prefs.in_app_enabled and v_cat_on then 'CREATED' else 'SUPPRESSED' end,
     case when v_prefs.in_app_enabled and v_cat_on then null
          when not v_cat_on then 'CATEGORY_OFF' else 'IN_APP_OFF' end,
     p_title, p_body, p_dedupe_key || ':in_app', p_expires_at)
  on conflict (dedupe_key) do nothing;

  -- 4) PUSH — ista odluka kao provera pre slanja i prikaz podesavanja (WI-34): bez reda nema push-a
  v_suppress := private.push_preference_suppression_v1(p_recipient, p_role, p_event_type, statement_timestamp());

  insert into public.notification_deliveries
    (event_id, recipient_user_id, recipient_role, channel, priority, state,
     suppression_reason, title, body, dedupe_key, expires_at)
  values (v_event_id, p_recipient, p_role, 'PUSH', v_prio,
     case when v_suppress is null then 'CREATED' else 'SUPPRESSED' end,
     v_suppress, p_title, p_body, p_dedupe_key || ':push', p_expires_at)
  on conflict (dedupe_key) do nothing;

  return v_event_id;
end;
$function$
;
DO $postflight$ BEGIN
  IF md5(pg_get_functiondef('private.emit_event(uuid,text,text,text,uuid,integer,text,text,text,text,jsonb,timestamp with time zone)'::regprocedure)) <> 'bb525106caa7797ee867e39fa81582b4'
     OR md5(pg_get_functiondef('private.push_preference_suppression_v1(uuid,text,text,timestamp with time zone)'::regprocedure)) <> '4869dab069e2a4562c5d05ca87e86989'
     OR (SELECT proacl::text FROM pg_proc WHERE oid='private.push_preference_suppression_v1(uuid,text,text,timestamp with time zone)'::regprocedure) <> '{postgres=X/postgres}'
     OR (SELECT proacl::text FROM pg_proc WHERE oid='private.emit_event(uuid,text,text,text,uuid,integer,text,text,text,text,jsonb,timestamp with time zone)'::regprocedure) <> '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'WI34_POSTFLIGHT_DRIFT'; END IF;
END $postflight$;
