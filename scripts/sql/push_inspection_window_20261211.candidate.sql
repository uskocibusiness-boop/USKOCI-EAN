-- SOURCE-ONLY CANDIDATE: a 64-row FIFO inspection without a lease is not an empty queue.
-- Transplant into the final SQL package after R10 digest review. Direct execution is refused.
DO $source_only$ BEGIN RAISE EXCEPTION 'PUSH_WINDOW_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preimage$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc p
    WHERE p.oid='public.rpc_claim_push_transport(text)'::regprocedure
      AND md5(p.prosrc)='60d39927470ef866f7757212ea1ddfe1'
      AND p.prosecdef AND p.provolatile='v'
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND pg_get_userbyid(p.proowner)='postgres'
      AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}')
  THEN RAISE EXCEPTION 'PUSH_WINDOW_PREIMAGE_DRIFT'; END IF;
END $preimage$;
CREATE OR REPLACE FUNCTION public.rpc_claim_push_transport(p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare d public.notification_deliveries%rowtype; a public.notification_push_attempts%rowtype; v_now timestamptz:=clock_timestamp(); why text; dev record; num integer; inspected integer:=0; paused_recipients uuid[]:=array[]::uuid[];
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_kind is null or p_kind not in ('SEND','RECEIPT') then raise exception 'INVALID_PUSH_ACTION' using errcode='22023'; end if;
 -- Cross-isolate dispatch throttle and SKIP LOCKED delivery ownership. No
 -- in-memory limit is mistaken for a project-wide limiter.
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) then return jsonb_build_object('kind','WAIT','retryAfterMs',100); end if;
 if (select count(*) from public.notification_push_attempts where lease_until>v_now)>=6 then return jsonb_build_object('kind','WAIT','retryAfterMs',250); end if;
 if (select count(*) from public.notification_push_attempts where last_claimed_at>v_now-interval '1 second')>=60 then return jsonb_build_object('kind','WAIT','retryAfterMs',1000); end if;
 -- Only the already rate-bounded last second is examined. Limit any one
 -- recipient to four claims/second across devices; receipts count too and
 -- can only defer, never discard, a later send. The global advisory lock
 -- serializes the check plus lease, including other Edge isolates.
 if p_kind='SEND' then
  select coalesce(array_agg(q.recipient_user_id),array[]::uuid[]) into paused_recipients
  from (select d1.recipient_user_id
    from public.notification_push_attempts a1
    join public.notification_deliveries d1 on d1.id=a1.delivery_id
    where a1.last_claimed_at>v_now-interval '1 second'
    group by d1.recipient_user_id having count(*)>=4) q;
 end if;
 for d in select * from public.notification_deliveries x where x.channel='PUSH'
  and (p_kind<>'SEND' or not(x.recipient_user_id=any(paused_recipients))) and not exists(select 1 from public.notification_push_attempts admitted where admitted.delivery_id=x.id and admitted.single_target_admission is not null) and
  ((p_kind='SEND' and x.push_started_at is null and x.state in ('CREATED','QUEUED','FAILED_RETRYABLE') and not exists(select 1 from public.notification_push_attempts z where z.delivery_id=x.id))
   or exists(select 1 from public.notification_push_attempts z where z.delivery_id=x.id and
    ((p_kind='SEND' and z.transport_state in ('PENDING','RETRYABLE','SEND_LEASED','SEND_STARTED')) or (p_kind='RECEIPT' and z.transport_state in ('TICKET_PENDING','RECEIPT_LEASED')))
    and (z.next_attempt_at<=v_now or z.lease_until<=v_now)))
  -- FIFO ordering: historical priority metadata never changes delivery order.
  order by x.created_at,x.id limit 64 for update skip locked loop
  inspected:=inspected+1;
  if d.push_started_at is null and p_kind='SEND' then
   why:=private.push_suppression(d);
   if why is not null then update public.notification_deliveries set state='SUPPRESSED',suppression_reason=why,push_started_at=v_now where id=d.id; continue; end if;
   -- Historical attempts are not reinterpreted or resent by the new transport.
   if exists(select 1 from public.notification_push_attempts where delivery_id=d.id) then continue; end if;
   num:=0;
   for dev in select * from public.notification_push_devices x where x.user_id=d.recipient_user_id and x.active and x.bound_revision=x.revision and private.push_session_valid(x.user_id,x.bound_session_id) and x.platform in ('IOS','ANDROID') order by x.id loop
    num:=num+1;
    insert into public.notification_push_attempts(delivery_id,device_id,attempt_no,outcome,transport_state,device_revision,next_attempt_at)
    values(d.id,dev.id,num,'QUEUED','PENDING',dev.revision,v_now);
   end loop;
   update public.notification_deliveries set push_started_at=v_now,queued_at=v_now,state=case when num=0 then 'SUPPRESSED' else 'QUEUED' end,suppression_reason=case when num=0 then 'NO_ACTIVE_DEVICE' else null end where id=d.id;
  end if;
  -- Losing a worker after begin may have produced a real push. Never resend it.
  update public.notification_push_attempts set transport_state='UNKNOWN',outcome='FATAL',error_code='SEND_OUTCOME_UNKNOWN',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='SEND_STARTED' and lease_until<=v_now;
  update public.notification_push_attempts set transport_state='PENDING',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='SEND_LEASED' and lease_until<=v_now;
  update public.notification_push_attempts set transport_state='TICKET_PENDING',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='RECEIPT_LEASED' and lease_until<=v_now;
  update public.notification_push_attempts set transport_state='UNKNOWN',outcome='FATAL',error_code='RECEIPT_UNAVAILABLE',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='TICKET_PENDING' and ticket_received_at<=v_now-interval '24 hours';
  select * into a from public.notification_push_attempts where delivery_id=d.id and next_attempt_at<=v_now and
   ((p_kind='SEND' and transport_state in ('PENDING','RETRYABLE') and send_count<3) or (p_kind='RECEIPT' and transport_state='TICKET_PENDING')) order by attempt_no limit 1 for update;
  if not found then continue; end if;
  if p_kind='SEND' then
   why:=private.push_suppression(d);
   if why is not null then update public.notification_push_attempts set transport_state='SUPPRESSED',outcome='FATAL',error_code=why where id=a.id; continue; end if;
   select * into dev from public.notification_push_devices x where x.id=a.device_id and x.user_id=d.recipient_user_id and x.active and x.revision=a.device_revision and x.bound_revision=x.revision and private.push_session_valid(x.user_id,x.bound_session_id);
   if not found then update public.notification_push_attempts set transport_state='SUPPRESSED',outcome='FATAL',error_code='DEVICE_CHANGED' where id=a.id; continue; end if;
  end if;
  update public.notification_push_attempts set transport_state=case when p_kind='SEND' then 'SEND_LEASED' else 'RECEIPT_LEASED' end,lease_id=extensions.gen_random_uuid(),lease_until=v_now+interval '90 seconds',next_attempt_at=v_now,last_claimed_at=v_now where id=a.id returning * into a;
  return jsonb_build_object('kind',p_kind,'attemptId',a.id,'leaseId',a.lease_id,'leaseExpiresAt',a.lease_until,'ticketId',a.provider_ticket_id);
 end loop;
 -- A full inspection window is not proof that the remaining queue is empty.
 if inspected=64 then return jsonb_build_object('kind','WAIT','retryAfterMs',100); end if;
 if p_kind='SEND' and cardinality(paused_recipients)>0 then
  return jsonb_build_object('kind','WAIT','retryAfterMs',1000);
 end if;
 return jsonb_build_object('kind','NONE');
end $function$;

DO $postimage$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc p
    WHERE p.oid='public.rpc_claim_push_transport(text)'::regprocedure
      AND md5(p.prosrc)='97eb39ee34189c7ba8b4a8d826bbc35e'
      AND p.prosecdef AND p.provolatile='v'
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND pg_get_userbyid(p.proowner)='postgres'
      AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}')
  THEN RAISE EXCEPTION 'PUSH_WINDOW_POSTIMAGE_DRIFT'; END IF;
END $postimage$;
COMMIT;
