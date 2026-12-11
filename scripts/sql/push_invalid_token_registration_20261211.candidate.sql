-- SOURCE ONLY. Expo InvalidPushToken is a per-registration permanent refusal.
-- Keep its exact outcome, and retire only the same user's unchanged revision.
-- R10 must reseal this SQL with the final combined source package.
DO $source_only$ BEGIN RAISE EXCEPTION 'PUSH_INVALID_TOKEN_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ BEGIN
 IF current_user <> 'postgres'
  OR md5(pg_get_functiondef('public.rpc_complete_push_transport(uuid,uuid,text,text)'::regprocedure))
    IS DISTINCT FROM '21937f77924133fad67ead5923403823'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid='public.rpc_complete_push_transport(uuid,uuid,text,text)'::regprocedure)
    IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
  OR private.retention_execution_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'PUSH_INVALID_TOKEN_PREIMAGE_OR_R10_CHANGED'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION public.rpc_complete_push_transport(p_attempt_id uuid, p_lease_id uuid, p_result text, p_ticket_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.notification_push_attempts%rowtype; d public.notification_deliveries%rowtype; token text; receipt boolean; v_now timestamptz:=clock_timestamp(); next_state text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_result is null or p_result not in ('TICKET','PROVIDER_ACCEPTED','DEVICE_NOT_REGISTERED','INVALID_PUSH_TOKEN','RETRYABLE','RECEIPT_RATE_EXCEEDED','FATAL','UNKNOWN','RECEIPT_PENDING') or
  (p_result='TICKET' and (p_ticket_id is null or p_ticket_id!~'^[A-Za-z0-9_-]{1,200}$')) or (p_result<>'TICKET' and p_ticket_id is not null) then raise exception 'INVALID_PUSH_RESULT' using errcode='22023'; end if;
 select x.expo_push_token into token from public.notification_push_devices x join public.notification_push_attempts y on y.device_id=x.id where y.id=p_attempt_id;
 if token is not null then perform pg_advisory_xact_lock(hashtextextended('uskoci:push-token:'||token,0)); end if;
 select x.* into d from public.notification_deliveries x join public.notification_push_attempts y on y.delivery_id=x.id where y.id=p_attempt_id for update of x;
 select * into a from public.notification_push_attempts where id=p_attempt_id for update;
 if not found or a.lease_id is distinct from p_lease_id or a.lease_until<=clock_timestamp() or a.transport_state not in ('SEND_STARTED','RECEIPT_LEASED') then raise exception 'PUSH_LEASE_STALE' using errcode='PT409'; end if;
 receipt:=a.transport_state='RECEIPT_LEASED';
 if (receipt and (p_result='TICKET' or a.provider_ticket_id is null)) or (not receipt and p_result in ('PROVIDER_ACCEPTED','RECEIPT_PENDING','RECEIPT_RATE_EXCEEDED'))
 or (p_result='TICKET' and p_ticket_id=any(a.rejected_ticket_ids)) then raise exception 'INVALID_PUSH_RESULT' using errcode='22023'; end if;
 -- A documented receipt MessageRateExceeded is a known rejection of this
 -- message, unlike HTTP429 while merely looking up a receipt. Only the former
 -- permits a new send, with current-device/consent revalidation and max3 sends.
 next_state:=case p_result when 'TICKET' then 'TICKET_PENDING' when 'PROVIDER_ACCEPTED' then 'PROVIDER_ACCEPTED' when 'DEVICE_NOT_REGISTERED' then 'FINAL' when 'UNKNOWN' then 'UNKNOWN' when 'RECEIPT_PENDING' then 'TICKET_PENDING' when 'RECEIPT_RATE_EXCEEDED' then case when a.send_count<3 then 'RETRYABLE' else 'FINAL' end when 'RETRYABLE' then case when receipt then 'TICKET_PENDING' when a.send_count<3 then 'RETRYABLE' else 'FINAL' end else 'FINAL' end;
 -- A one-shot admission never regains send permission, including known provider throttles.
 if a.single_target_admission is not null and next_state='RETRYABLE' then next_state:='FINAL'; end if;
 update public.notification_push_attempts set transport_state=next_state,
  outcome=case when next_state='PROVIDER_ACCEPTED' then 'OK' when next_state='RETRYABLE' then 'RETRYABLE' when next_state in ('TICKET_PENDING') then 'QUEUED' else 'FATAL' end,
  error_code=case when p_result in ('TICKET','PROVIDER_ACCEPTED') then null else p_result end,
  rejected_ticket_ids=case when p_result='RECEIPT_RATE_EXCEEDED' and next_state='RETRYABLE' then array_append(rejected_ticket_ids,provider_ticket_id) else rejected_ticket_ids end,
  provider_ticket_id=case when p_result='TICKET' then p_ticket_id when p_result='RECEIPT_RATE_EXCEEDED' and next_state='RETRYABLE' then null else provider_ticket_id end,
  ticket_received_at=case when p_result='TICKET' then v_now when p_result='RECEIPT_RATE_EXCEEDED' and next_state='RETRYABLE' then null else ticket_received_at end,
  receipt_checked_at=case when receipt then v_now else receipt_checked_at end,
  next_attempt_at=case when next_state='TICKET_PENDING' then v_now+interval '15 minutes' when next_state='RETRYABLE' then v_now+make_interval(secs=>power(2,a.send_count)::integer*30) else null end,
  lease_id=null,lease_until=null where id=a.id;
 if p_result in ('DEVICE_NOT_REGISTERED','INVALID_PUSH_TOKEN') then
  -- Token rebind / revoke / re-registration changes revision. An old provider
  -- result must never disable a different user's or a newer registration.
  update public.notification_push_devices set active=false,revision=revision+1,bound_session_id=null,bound_revision=null
  where id=a.device_id and user_id=d.recipient_user_id and revision=a.device_revision and active;
 end if;
 if p_result='TICKET' and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE') then update public.notification_deliveries set state='SENT',sent_at=coalesce(sent_at,v_now) where id=d.id; end if;
 -- DELIVERED and delivered_at are deliberately never written by this adapter.
 return jsonb_build_object('attemptId',a.id,'state',next_state);
end $function$;
COMMIT;
