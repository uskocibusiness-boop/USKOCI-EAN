CREATE OR REPLACE FUNCTION private.refresh_worker_calendar_event(p_agreement_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  a public.agreements%rowtype;
  terms jsonb;
  interval_start timestamptz;
  interval_end timestamptz;
begin
  select ag.* into a from public.agreements ag where ag.id=p_agreement_id;
  if not found then return; end if; -- deletion cascades its projection
  select av.terms into terms from public.agreement_versions av
    where av.agreement_id=a.id and av.version=a.current_version;
  if not found then raise exception 'AGREEMENT_CALENDAR_VERSION_MISSING' using errcode='P0001'; end if;
  if not exists(select 1 from public.app_profiles p where p.id=a.worker_profile_id
    and p.account_id=a.worker_account_id and p.kind='WORKER') then
    raise exception 'AGREEMENT_CALENDAR_WORKER_MISMATCH' using errcode='P0001';
  end if;

  -- Always serialize acquisition, movement, cancellation and completion.
  -- The subsequent query gets a fresh READ COMMITTED snapshot; a stale higher
  -- isolation transaction must abort on the fence update, not double-book.
  insert into private.worker_calendar_serialization(worker_profile_id) values(a.worker_profile_id)
    on conflict(worker_profile_id) do update set touched_at=statement_timestamp();
  if a.status<>'CONFIRMED' then
    update private.worker_calendar_events set state='RELEASED',agreement_status=a.status,
      agreement_version=a.current_version,updated_at=statement_timestamp() where agreement_id=a.id;
    return;
  end if;

  select i.starts_at,i.ends_at into interval_start,interval_end
    from private.agreement_calendar_interval(terms) i;
  if interval_start is null then
    delete from private.worker_calendar_events where agreement_id=a.id;
    return;
  end if;
  -- A price/scope-only version must not invalidate legitimate grandfathered
  -- overlap. Only an unchanged existing interval qualifies for this exception.
  if not exists(select 1 from private.worker_calendar_events e where e.agreement_id=a.id
      and e.worker_profile_id=a.worker_profile_id and e.worker_account_id=a.worker_account_id
      and e.state='BLOCKING' and e.starts_at=interval_start and e.ends_at=interval_end)
     and private.worker_calendar_conflict(a.worker_profile_id,interval_start,interval_end,a.id) then
    raise exception 'WORKER_CALENDAR_CONFLICT' using errcode='P0001',detail='CALENDAR_CONFLICT';
  end if;
  insert into private.worker_calendar_events(agreement_id,worker_account_id,worker_profile_id,
    agreement_version,starts_at,ends_at,state,agreement_status)
  values(a.id,a.worker_account_id,a.worker_profile_id,a.current_version,interval_start,interval_end,'BLOCKING',a.status)
  on conflict(agreement_id) do update set worker_account_id=excluded.worker_account_id,
    worker_profile_id=excluded.worker_profile_id,agreement_version=excluded.agreement_version,
    starts_at=excluded.starts_at,ends_at=excluded.ends_at,state=excluded.state,
    agreement_status=excluded.agreement_status,updated_at=statement_timestamp();
end;
$function$
