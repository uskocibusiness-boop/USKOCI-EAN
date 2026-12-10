CREATE OR REPLACE FUNCTION public.rpc_get_push_transport_metrics()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
 v_now timestamptz:=clock_timestamp();
 pending_count bigint; send_count bigint; receipt_count bigint; lease_count bigint;
 oldest_pending timestamptz; oldest_send timestamptz; oldest_receipt timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 -- Counts are labelled by ledger unit: an unprepared delivery is not yet one
 -- device attempt. No token, account, event identity or message body is exposed.
 select count(*),min(d.created_at) into pending_count,oldest_pending
 from public.notification_deliveries d
 where d.channel='PUSH' and d.push_started_at is null
  and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE')
  and not exists(select 1 from public.notification_push_attempts a where a.delivery_id=d.id);
 select count(*),min(a.next_attempt_at) into send_count,oldest_send
 from public.notification_push_attempts a
 where a.single_target_admission is null and a.transport_state in ('PENDING','RETRYABLE')
  and a.send_count<3 and a.next_attempt_at<=v_now;
 select count(*),min(a.next_attempt_at) into receipt_count,oldest_receipt
 from public.notification_push_attempts a
 where a.single_target_admission is null and a.transport_state='TICKET_PENDING' and a.next_attempt_at<=v_now;
 select count(*) into lease_count from public.notification_push_attempts where lease_until>v_now;
 return jsonb_build_object('observedAt',v_now,
  'pendingDeliveries',pending_count,'sendAttemptsDue',send_count,'receiptAttemptsDue',receipt_count,'activeLeases',lease_count,
  'oldestPendingDeliverySeconds',case when oldest_pending is null then null else greatest(0,extract(epoch from v_now-oldest_pending)) end,
  'oldestSendAttemptSeconds',case when oldest_send is null then null else greatest(0,extract(epoch from v_now-oldest_send)) end,
  'oldestReceiptAttemptSeconds',case when oldest_receipt is null then null else greatest(0,extract(epoch from v_now-oldest_receipt)) end);
end
$function$
