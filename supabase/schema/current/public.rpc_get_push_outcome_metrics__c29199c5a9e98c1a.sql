CREATE OR REPLACE FUNCTION public.rpc_get_push_outcome_metrics(p_window_hours integer DEFAULT 24)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_now timestamptz:=clock_timestamp(); v_from timestamptz; r record;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_window_hours is null or p_window_hours not between 1 and 720 then raise exception 'WINDOW_INVALID' using errcode='22023'; end if;
 v_from:=v_now-make_interval(hours=>p_window_hours);
 select count(*) filter (where a.transport_state='PROVIDER_ACCEPTED') receipt_ok,
        count(*) filter (where a.transport_state='TICKET_PENDING') awaiting_receipt,
        count(*) filter (where a.transport_state='UNKNOWN') unknown,
        count(*) filter (where a.transport_state='FINAL' and a.error_code='DEVICE_NOT_REGISTERED') device_not_registered,
        count(*) filter (where a.transport_state='FINAL' and a.error_code is distinct from 'DEVICE_NOT_REGISTERED') final_other,
        count(*) filter (where a.transport_state in ('PENDING','SEND_LEASED','RETRYABLE','SEND_STARTED','RECEIPT_LEASED')) in_progress,
        count(*) filter (where a.transport_state='SUPPRESSED') suppressed,
        count(*) total
   into r from public.notification_push_attempts a where a.created_at>=v_from;
 return jsonb_build_object('observedAt',v_now,'windowHours',p_window_hours,'attempts',r.total,
  'deliveredByReceipt',r.receipt_ok,'awaitingReceipt',r.awaiting_receipt,'unknown',r.unknown,
  'deviceNotRegistered',r.device_not_registered,'finalOther',r.final_other,'inProgress',r.in_progress,'suppressed',r.suppressed,
  'receiptOkRate',case when r.receipt_ok+r.unknown+r.device_not_registered+r.final_other=0 then null
   else round(r.receipt_ok::numeric/(r.receipt_ok+r.unknown+r.device_not_registered+r.final_other),4) end);
end $function$
