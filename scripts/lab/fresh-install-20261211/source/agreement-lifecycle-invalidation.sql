-- UI-011 LAB migration. Preserve the existing two-column Realtime projection.
-- The client refreshes on SUBSCRIBED, reconnect and foreground recovery.
begin;

do $guard$
begin
  if to_regclass('public.agreement_invalidations_v1') is null
    or to_regclass('public.agreements') is null
    or to_regclass('public.agreement_execution') is null
    or to_regclass('public.agreement_change_proposals') is null
    or not exists (
      select 1 from pg_publication_tables
      where pubname='supabase_realtime' and schemaname='public'
        and tablename='agreement_invalidations_v1'
    ) then raise exception 'UI011_PREIMAGE_NOT_READY'; end if;
  -- A changed invalidation function changes agreement_invalidation_surface_v1()
  -- and therefore closure_source_digest_v5(). Do not stale an admitted erasure.
  if exists (select 1 from private.account_closure_requests where state in('READY','EXECUTING','FAILED'))
    or exists (select 1 from private.closure_executions_v5 where state='EXECUTING')
    or private.closure_erasure_binding_v5() is not null then
    raise exception 'UI011_R10_REATTESTATION_REQUIRED';
  end if;
end
$guard$;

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
      or ag.status not in('CONFIRMED','SUPERSEDED','CANCELLED','COMPLETED') then return false; end if;
    -- RLS is evaluated for each committed WAL event. Terminal changes remain
    -- visible only to the same open participants who can read the workspace.
    perform private.closure_assert_open(ag.requester_account_id,ag.worker_account_id);
    perform private.support_auth_v5(u);
    return true;
  exception when sqlstate '28000' or sqlstate '42501' then return false;
  end;
end
$function$;

-- Reuse the existing hint table and its closure-erasure DELETE scope. No
-- terms, sender, status, participant or message data enter this projection.
-- The parent row lock serializes child updates with participant replacement
-- and closure. Closed accounts delete the hint and cannot recreate it.
create or replace function private.agreement_invalidation_cleanup_v1()
returns trigger language plpgsql security definer set search_path to 'pg_catalog'
as $function$
declare aid uuid; ag public.agreements;
begin
  if tg_relid='public.agreements'::regclass then
    aid:=new.id;
    if tg_op='UPDATE' then
      if new.requester_account_id is distinct from old.requester_account_id
        or new.worker_account_id is distinct from old.worker_account_id then
        delete from public.agreement_invalidations_v1 where agreement_id=aid;
        return new;
      end if;
    end if;
  elsif tg_relid in('public.agreement_execution'::regclass,'public.agreement_change_proposals'::regclass) then
    aid:=new.agreement_id;
  else
    raise exception 'UI011_UNEXPECTED_TRIGGER_RELATION';
  end if;
  select * into ag from public.agreements where id=aid for share;
  if not found or ag.status not in('CONFIRMED','SUPERSEDED','CANCELLED','COMPLETED')
    or private.closure_account_restricted(ag.requester_account_id)
    or private.closure_account_restricted(ag.worker_account_id) then
    delete from public.agreement_invalidations_v1 where agreement_id=aid;
    return new;
  end if;
  insert into public.agreement_invalidations_v1 as cache(agreement_id,revision) values(aid,1)
  on conflict(agreement_id) do update set revision=cache.revision+1;
  return new;
end
$function$;

drop trigger chat_b3c_invalidation_lifecycle on public.agreements;
create trigger chat_b3c_invalidation_lifecycle
after insert or update of status, current_version, requester_account_id, worker_account_id
on public.agreements for each row
execute function private.agreement_invalidation_cleanup_v1();
create trigger chat_b3c_invalidation_execution
after insert or update on public.agreement_execution for each row
execute function private.agreement_invalidation_cleanup_v1();
create trigger chat_b3c_invalidation_proposal
after insert or update on public.agreement_change_proposals for each row
execute function private.agreement_invalidation_cleanup_v1();

-- Existing rows need no backfill: SUBSCRIBED performs a fresh read, and the
-- next lifecycle write inserts the first hint. R10 still owns erasure of rows
-- for either participant; this migration must not rewrite its certificate.
commit;

SELECT jsonb_build_object('status','UI011_AGREEMENT_INVALIDATION_PASS','visibleMd5',(SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_agreement_invalidation_visible_v1(uuid)')),'cleanupMd5',(SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.agreement_invalidation_cleanup_v1()')),'triggerCount',(SELECT count(*) FROM pg_trigger WHERE tgname IN ('chat_b3c_invalidation_lifecycle','chat_b3c_invalidation_execution','chat_b3c_invalidation_proposal') AND tgfoid=to_regprocedure('private.agreement_invalidation_cleanup_v1()') AND NOT tgisinternal));
