CREATE OR REPLACE FUNCTION public.rpc_record_push_readiness(p_sender_version text, p_observation text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare t timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_sender_version is distinct from 'PRE_V3_PUSH_READINESS_V1' or p_observation is null
 or p_observation not in('PROBE_ENABLED','PROBE_DISABLED','TICK_OK','TICK_DEGRADED','TICK_FAILED') then
  raise exception 'PUSH_READINESS_INPUT_INVALID' using errcode='22023'; end if;
 -- Timestamp AFTER serialization, so concurrent reports cannot move observed_at
 -- backwards or put last_success_at beyond a newer failed/disabled observation.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:push-runtime-readiness',11122));t:=clock_timestamp();
 insert into private.push_runtime_readiness(singleton,sender_version,observation,observed_at,last_success_at)
 values(true,p_sender_version,p_observation,t,case when p_observation='TICK_OK' then t end)
 on conflict(singleton) do update set sender_version=excluded.sender_version,observation=excluded.observation,observed_at=excluded.observed_at,
  last_success_at=case when excluded.observation='TICK_OK' then excluded.observed_at else private.push_runtime_readiness.last_success_at end;
 return jsonb_build_object('recorded',true,'observation',p_observation,'observedAt',t,'authoritative',true);
end;
$function$
