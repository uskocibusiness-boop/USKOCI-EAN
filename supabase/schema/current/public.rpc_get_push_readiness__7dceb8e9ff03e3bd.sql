CREATE OR REPLACE FUNCTION public.rpc_get_push_readiness()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r private.push_runtime_readiness; t timestamptz:=statement_timestamp(); fresh boolean; expired boolean; overdue boolean; state text; reason text;
begin
 if auth.uid() is null and auth.role() is distinct from 'service_role' then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into r from private.push_runtime_readiness where singleton;
 fresh:=r.observed_at is not null and r.observed_at<=t and r.observed_at>t-interval '300 seconds';
 -- Existence uses existing partial lease/delivery indexes; no per-user lists,
 -- token/attempt IDs or full backlog counts escape through the read model.
 expired:=exists(select 1 from public.notification_push_attempts where lease_until<=t);
 overdue:=exists(select 1 from public.notification_deliveries d where d.channel='PUSH' and d.state in('CREATED','QUEUED','FAILED_RETRYABLE')
  and d.created_at<t-interval '15 minutes' and (d.expires_at is null or d.expires_at>t));
 if not fresh then state:='UNKNOWN';reason:=case when r.observed_at is null then 'NO_RUNTIME_OBSERVATION' else 'STALE_RUNTIME_OBSERVATION' end;
 elsif r.observation='PROBE_DISABLED' then state:='NOT_READY';reason:='DEPLOYMENT_DISABLED';
 elsif expired or overdue then state:='DEGRADED';reason:=case when expired then 'EXPIRED_LEASE' else 'OVERDUE_BACKLOG' end;
 elsif r.observation in('TICK_DEGRADED','TICK_FAILED') then state:='DEGRADED';reason:='LAST_TICK_UNHEALTHY';
 elsif r.observation='TICK_OK' and r.last_success_at=r.observed_at then state:='OPERATIONAL';reason:='HEALTHY_TRANSPORT_TICK';
 else state:='UNKNOWN';reason:='SUCCESSFUL_TICK_NOT_OBSERVED';end if;
 return jsonb_build_object('state',state,'reason',reason,'checkedAt',t,'observedAt',r.observed_at,'lastSuccessAt',r.last_success_at,
  'freshnessSeconds',300,'overdueWindowSeconds',900,'fresh',fresh,'senderVersion',r.sender_version,
  'senderDeployment',case when fresh then 'RUNTIME_OBSERVED' else 'UNKNOWN' end,
  'senderConfiguration',case when not fresh then 'UNKNOWN' when r.observation='PROBE_DISABLED' then 'DISABLED' else 'ENABLED' end,
  'expiredLease',expired,'overdueBacklog',overdue,'evidenceScope','TRANSPORT_ONLY','authoritative',true);
end;
$function$
