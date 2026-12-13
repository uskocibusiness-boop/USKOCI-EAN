-- UI-011 source rollback candidate. Use only after a hosted preimage and R10
-- closure binding review; this file is not a standalone deployment instruction.
begin;

do $guard$
begin
  if exists (select 1 from private.account_closure_requests where state in('READY','EXECUTING','FAILED'))
    or exists (select 1 from private.closure_executions_v5 where state='EXECUTING')
    or private.closure_erasure_binding_v5() is not null then
    raise exception 'UI011_R10_ROLLBACK_REVIEW_REQUIRED';
  end if;
end
$guard$;

drop trigger chat_b3c_invalidation_proposal on public.agreement_change_proposals;
drop trigger chat_b3c_invalidation_execution on public.agreement_execution;
drop trigger chat_b3c_invalidation_lifecycle on public.agreements;

create or replace function public.rpc_agreement_invalidation_visible_v1(p_agreement_id uuid)
returns boolean language plpgsql security definer set search_path to 'pg_catalog'
as $function$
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
$function$;

create or replace function private.agreement_invalidation_cleanup_v1()
returns trigger language plpgsql security definer set search_path to 'pg_catalog'
as $function$
begin
  if new.status not in('CONFIRMED','SUPERSEDED')
    or new.requester_account_id is distinct from old.requester_account_id
    or new.worker_account_id is distinct from old.worker_account_id then
    delete from public.agreement_invalidations_v1 where agreement_id=new.id;
  end if;
  return new;
end
$function$;

delete from public.agreement_invalidations_v1 h
using public.agreements a
where h.agreement_id=a.id and a.status not in('CONFIRMED','SUPERSEDED');

create trigger chat_b3c_invalidation_lifecycle
after update of status, requester_account_id, worker_account_id on public.agreements
for each row execute function private.agreement_invalidation_cleanup_v1();

commit;
