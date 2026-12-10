CREATE OR REPLACE FUNCTION private.support_safe_exit_v5(a uuid, b uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid;begin
 perform pg_advisory_xact_lock(private.support_operator_key_v5());
 for u in select distinct v from unnest(array[a,b]) v where v is not null order by v loop
  perform pg_advisory_xact_lock_shared(private.closure_account_key(u));
  -- AF22 partial erasure retains a real rights/support exit until the exact Auth
  -- producer has been dispatched. Reads and opaque cancellation remain separate.
  if private.closure_auth_dispatched_v5(u) or exists(select 1 from private.closure_executions_v5 where account_id=u and binding->>'adapterVersion' is distinct from 'OWNER_AF_D22_EVENT_ERASURE_V1') then raise exception 'ACCOUNT_CLOSING' using errcode='42501';end if;
 end loop;
end $function$
