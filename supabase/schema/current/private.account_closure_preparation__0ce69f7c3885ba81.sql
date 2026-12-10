CREATE OR REPLACE FUNCTION private.account_closure_preparation(a uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare blockers jsonb:='[]'; reasons jsonb:='[]'; legal jsonb; retention jsonb;
begin
 -- PKG-034: the certified executor owns hard blockers; preparation only
 -- projects them into the five existing receipt codes for installed clients.
 -- Detailed storage blockers remain available in the execution review.
 select coalesce(jsonb_agg(code order by first_seen),'[]'::jsonb) into blockers
 from (
   select case when c in ('ACTIVE_AGREEMENT','OPEN_TASK','ACTIVE_APPLICATION','PENDING_WORKFLOW','RETENTION_HOLD')
     then c else 'PENDING_WORKFLOW' end as code, min(ord) as first_seen
   from unnest(private.closure_erasure_hard_blockers_v5(a)) with ordinality x(c,ord)
   group by 1
 ) projected;
 legal:=public.rpc_get_legal_bundle();
 retention:=public.rpc_get_retention_policy_status();
 if (legal->>'ready')::boolean is distinct from true then reasons:=reasons||'"LEGAL_POLICY_NOT_READY"'::jsonb; end if;
 if (retention->>'ready')::boolean is distinct from true then reasons:=reasons||'"RETENTION_POLICY_NOT_READY"'::jsonb; end if;
 -- The existing P3 adapter covers AI_ABANDONED_UNBOUND only. Neither a legal
 -- document nor a schedule admits account erasure, auth closure or media cleanup.
 -- A future implementation must bind real approved coverage before removing this
 -- source gate. There is intentionally NO operator flag to bypass missing code.
 reasons:=reasons||'"CLOSURE_EXECUTION_NOT_READY"'::jsonb;
 return jsonb_build_object('observedAt',clock_timestamp(),'blockers',blockers,'notReadyReasons',reasons,
  'legalReady',coalesce((legal->>'ready')::boolean,false),'retentionReady',coalesce((retention->>'ready')::boolean,false),
  'executionReady',false,'authClosureReady',false,'mediaCleanupReady',false);
end;
$function$
