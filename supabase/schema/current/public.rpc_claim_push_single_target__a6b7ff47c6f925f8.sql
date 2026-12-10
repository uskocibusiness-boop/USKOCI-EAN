CREATE OR REPLACE FUNCTION public.rpc_claim_push_single_target(p_admission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.notification_push_attempts%rowtype; d public.notification_deliveries%rowtype;
 dev public.notification_push_devices%rowtype; why text; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_admission_id is null then raise exception 'INVALID_PUSH_ADMISSION' using errcode='22023'; end if;
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) then return jsonb_build_object('kind','NONE'); end if;
 v_now:=clock_timestamp();
 if (select count(*) from public.notification_push_attempts where lease_until>v_now)>=6
  or (select count(*) from public.notification_push_attempts where last_claimed_at>v_now-interval '1 second')>=60
 then return jsonb_build_object('kind','NONE'); end if;
 select x.* into d from public.notification_deliveries x join public.notification_push_attempts y on y.delivery_id=x.id
  where y.id=p_admission_id and y.single_target_admission is not null for update of x;
 if not found then return jsonb_build_object('kind','NONE'); end if;
 select * into a from public.notification_push_attempts where id=p_admission_id for update;
 -- Never return a previously granted lease, even if no begin/provider call occurred.
 if not found or a.single_target_admission is null or a.single_target_claimed_at is not null
  or a.transport_state<>'PENDING' or a.send_count<>0 or a.lease_id is not null
 then return jsonb_build_object('kind','NONE'); end if;
 v_now:=clock_timestamp();
 why:=private.push_suppression(d);
 if why is null and ((a.single_target_admission->>'expiresAt')::timestamptz<=v_now
  or d.push_started_at is not null or d.event_id::text<>a.single_target_admission->>'eventId'
  or d.recipient_user_id::text<>a.single_target_admission->>'recipientAccountId'
  or d.recipient_role<>a.single_target_admission->>'recipientRole') then why:='SINGLE_TARGET_EXPIRED_OR_CHANGED'; end if;
 select * into dev from public.notification_push_devices where id=a.device_id;
 if why is null and (dev.id is null or not dev.active or dev.user_id<>d.recipient_user_id
  or dev.revision<>a.device_revision or dev.bound_revision is distinct from dev.revision
  or dev.bound_session_id::text is distinct from a.single_target_admission->>'boundSessionId'
  or not private.push_session_valid(dev.user_id,dev.bound_session_id)) then why:='DEVICE_CHANGED'; end if;
 if why is not null then
  update public.notification_push_attempts set single_target_claimed_at=v_now,transport_state='SUPPRESSED',outcome='FATAL',error_code=why,next_attempt_at=null where id=a.id;
  return jsonb_build_object('kind','NONE');
 end if;
 update public.notification_deliveries set push_started_at=v_now,queued_at=v_now,state='QUEUED' where id=d.id;
 update public.notification_push_attempts set single_target_claimed_at=v_now,transport_state='SEND_LEASED',
  lease_id=extensions.gen_random_uuid(),lease_until=least(v_now+interval '90 seconds',(single_target_admission->>'expiresAt')::timestamptz),
  next_attempt_at=null,last_claimed_at=v_now where id=a.id returning * into a;
 return jsonb_build_object('kind','SEND','attemptId',a.id,'leaseId',a.lease_id,'leaseExpiresAt',a.lease_until,'ticketId',null);
end $function$
