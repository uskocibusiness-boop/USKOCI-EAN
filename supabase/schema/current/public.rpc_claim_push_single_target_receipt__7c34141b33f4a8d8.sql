CREATE OR REPLACE FUNCTION public.rpc_claim_push_single_target_receipt(p_admission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.notification_push_attempts%rowtype; d public.notification_deliveries%rowtype; v_now timestamptz;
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
 if not found or a.single_target_admission is null or a.single_target_claimed_at is null then return jsonb_build_object('kind','NONE'); end if;
 v_now:=clock_timestamp();
 -- Expired sends never return to PENDING. This is target-only retirement, not a scan of backlog.
 if a.transport_state in ('SEND_LEASED','SEND_STARTED') and a.lease_until<=v_now then
  update public.notification_push_attempts set transport_state=case when a.transport_state='SEND_STARTED' then 'UNKNOWN' else 'FINAL' end,
   outcome='FATAL',error_code=case when a.transport_state='SEND_STARTED' then 'SEND_OUTCOME_UNKNOWN' else 'ADMISSION_LEASE_EXPIRED' end,
   lease_id=null,lease_until=null,next_attempt_at=null where id=a.id;
  return jsonb_build_object('kind','NONE');
 end if;
 if a.transport_state not in ('TICKET_PENDING','RECEIPT_LEASED') then return jsonb_build_object('kind','NONE'); end if;
 if (a.single_target_admission->>'receiptDeadline')::timestamptz<=v_now or a.ticket_received_at<=v_now-interval '24 hours' then
  update public.notification_push_attempts set transport_state='UNKNOWN',outcome='FATAL',error_code='RECEIPT_UNAVAILABLE',lease_id=null,lease_until=null,next_attempt_at=null where id=a.id;
  return jsonb_build_object('kind','NONE');
 end if;
 if a.transport_state='RECEIPT_LEASED' and a.lease_until>v_now then return jsonb_build_object('kind','NONE'); end if;
 if a.send_count<>1 or a.provider_ticket_id is null or (a.transport_state='TICKET_PENDING' and a.next_attempt_at>v_now)
 then return jsonb_build_object('kind','NONE'); end if;
 update public.notification_push_attempts set transport_state='RECEIPT_LEASED',lease_id=extensions.gen_random_uuid(),
  lease_until=least(v_now+interval '90 seconds',(single_target_admission->>'receiptDeadline')::timestamptz),last_claimed_at=v_now
  where id=a.id returning * into a;
 return jsonb_build_object('kind','RECEIPT','attemptId',a.id,'leaseId',a.lease_id,'leaseExpiresAt',a.lease_until,'ticketId',a.provider_ticket_id);
end $function$
