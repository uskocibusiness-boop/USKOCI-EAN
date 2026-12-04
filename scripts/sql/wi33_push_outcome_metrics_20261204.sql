-- STATUS: APPLIED on DEV 2026-12-04 as wi33_push_outcome_metrics_20261204 (ledger 422->423); post md5 bbc48274d77fa009fcf6cbb802fe9a83; R10 digests unchanged.
-- WI-33 / F-053, FA-020: delivery is counted only by the provider receipt. A ticket (delivery SENT) is provider intake, not
-- delivery; UNKNOWN stays unknown. New service-only function, additive: rpc_get_push_transport_metrics() and Edge
-- uskoci-push-transport v60 (which validates that function's exact keys) are untouched. No token, account, event or body.
DO $preflight$ BEGIN
  IF to_regprocedure('public.rpc_get_push_outcome_metrics(integer)') IS NOT NULL THEN RAISE EXCEPTION 'WI33_OUTCOME_METRICS_EXISTS'; END IF;
  IF (SELECT count(*) FROM information_schema.columns WHERE table_schema='public' AND table_name='notification_push_attempts'
      AND column_name IN ('transport_state','created_at','send_count','error_code')) <> 4 THEN RAISE EXCEPTION 'WI33_OUTCOME_METRICS_SHAPE'; END IF;
END $preflight$;
CREATE FUNCTION public.rpc_get_push_outcome_metrics(p_window_hours integer DEFAULT 24)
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
end $function$;
REVOKE ALL ON FUNCTION public.rpc_get_push_outcome_metrics(integer) FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_get_push_outcome_metrics(integer) TO service_role;
