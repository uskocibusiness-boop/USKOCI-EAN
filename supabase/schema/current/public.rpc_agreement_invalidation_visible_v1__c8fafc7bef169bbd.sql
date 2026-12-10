CREATE OR REPLACE FUNCTION public.rpc_agreement_invalidation_visible_v1(p_agreement_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid; ag public.agreements;
begin
  if p_agreement_id is null then return false; end if;
  begin
    u:=private.support_auth_v5(auth.uid());
    select * into ag from public.agreements where id=p_agreement_id;
    if not found or (u is distinct from ag.requester_account_id and u is distinct from ag.worker_account_id)
      or ag.status not in('CONFIRMED','SUPERSEDED') then return false; end if;
    -- Per-event RLS: no cached channel-membership decision and no client-supplied account ID.
    perform private.closure_assert_open(ag.requester_account_id,ag.worker_account_id);
    perform private.support_auth_v5(u);
    return true;
  exception when sqlstate '28000' or sqlstate '42501' then return false;
  end;
end
$function$
