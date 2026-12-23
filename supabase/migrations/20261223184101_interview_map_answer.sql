-- A map search may need a short, separate model reply *after* its result.
-- Never alias the main receipt or the optional correction. Persist only the
-- server's receipt key and the terminal decision, not a prompt, label or pin.
alter table private.turns
  add column map_answer_id uuid,
  add column map_answer_state text,
  add constraint map_answer_receipt check (
    (map_answer_id is null and map_answer_state is null) or
    (map_answer_id is not null and map_answer_id<>request_id and map_answer_id is distinct from correction_id
      and map_answer_state is not null and map_answer_state in ('RESERVED','DONE','FAILED'))
  );
create unique index rs_trace_map_answer on private.turns(owner_id,map_answer_id) where map_answer_id is not null;

create function gateway.map_answer(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  rid uuid;
  draft_key uuid;
  d record;
  t record;
  claim uuid;
  amount integer;
  bill private.model_usage;
  metered jsonb;
  decision text:='FAILED';
  rejected jsonb:=case when step='reserve' then '{"state":"DENIED"}'::jsonb else '{"state":"FAILED"}'::jsonb end;
begin
  if actor is null or session_key is null or auth.jwt()->>'role' is distinct from 'service_role'
    or not exists (
      select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>now())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now())
    ) then perform private.fail('SESSION_EXPIRED'); end if;
  if step is null or step not in ('reserve','finish','fail') then perform private.fail('UNKNOWN_OPERATION'); end if;
  perform private.check_account(actor);
  if jsonb_typeof(args) is distinct from 'object' then return rejected; end if;
  begin
    draft_key:=(args->>'draftId')::uuid;
    rid:=(args->>'requestId')::uuid;
  exception when invalid_text_representation then return rejected; end;
  if draft_key is null or rid is null then return rejected; end if;

  -- Same lock order as the interview. No remote work while these locks are held.
  select version,stage into d from private.drafts
    where id=draft_key and owner_id=actor and kind='NEED' for update;
  if not found then return rejected; end if;
  select version,state,started_at,location_shared,correction_id,map_answer_id,map_answer_state
    into t from private.turns where owner_id=actor and request_id=rid and draft_id=draft_key for update;
  if not found then return rejected; end if;

  if step='reserve' then
    if t.map_answer_id is not null or t.state<>'SENT' or t.version<>d.version or not t.location_shared
      or d.stage in ('PUBLISHED','DELETED') or t.started_at<=clock_timestamp()-interval '90 seconds'
      or args-array['requestId','draftId','model','reserve']<>'{}'::jsonb
      or jsonb_typeof(args->'reserve') is distinct from 'number' or args->>'reserve'!~'^[1-9][0-9]{0,3}$'
      then return rejected; end if;
    amount:=(args->>'reserve')::integer;
    if amount>4096 then return rejected; end if;
    select * into bill from private.model_usage u
      where u.user_id=actor and u.request_id=coalesce(t.correction_id,rid) for update;
    if not found or bill.started_at<t.started_at or bill.metering is not null or bill.charged<>bill.reserved
      or bill.model is distinct from args->>'model' then return rejected; end if;
    if not private.can_reserve_model(actor,'interview',bill.model,amount)
      or t.started_at<=clock_timestamp()-interval '90 seconds' then return rejected; end if;

    claim:=gen_random_uuid();
    insert into private.model_usage(user_id,request_id,model,started_at,reserved,charged)
      values(actor,claim,bill.model,clock_timestamp(),amount,amount) on conflict do nothing;
    if not found then return rejected; end if;
    update private.turns set map_answer_id=claim,map_answer_state='RESERVED'
      where owner_id=actor and request_id=rid;
    return jsonb_build_object('state','RESERVED','claim',claim);
  end if;

  if t.map_answer_id is null or args->>'claim' is distinct from t.map_answer_id::text
    or args-array['requestId','draftId','claim','usage']<>'{}'::jsonb then return rejected; end if;
  if t.map_answer_state<>'RESERVED' then return jsonb_build_object('state',t.map_answer_state); end if;
  select * into bill from private.model_usage u where u.user_id=actor and u.request_id=t.map_answer_id for update;
  if not found or bill.started_at<t.started_at or bill.metering is not null or bill.charged<>bill.reserved
    then return rejected; end if;

  -- Even a late, unusable or over-budget answer incurs its own actual usage.
  -- Missing or malformed counters close the lease at the full reservation.
  metered:=private.interview_metering(args->'usage');
  if metered is not null then
    amount:=(metered->>'totalTokenCount')::integer;
    update private.model_usage set charged=amount,metering=metered where user_id=actor and request_id=t.map_answer_id;
    if step='finish' and amount<=bill.reserved and t.state='SENT' and t.version=d.version and t.location_shared
      and d.stage not in ('PUBLISHED','DELETED') and t.started_at>clock_timestamp()-interval '90 seconds'
      and exists(select from private.model_limits where singleton and enabled and model=bill.model for share)
      then decision:='DONE'; end if;
  end if;
  update private.turns set map_answer_state=decision where owner_id=actor and request_id=rid;
  return jsonb_build_object('state',decision);
end $$;
revoke all on function gateway.map_answer(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function gateway.map_answer(uuid,uuid,text,jsonb) to service_role;

create function public.uskoci_map_answer(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language sql security invoker set search_path = '' as $$
  select gateway.map_answer(actor,session_key,step,args)
$$;
revoke all on function public.uskoci_map_answer(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.uskoci_map_answer(uuid,uuid,text,jsonb) to service_role;

-- The auxiliary receipt has the same grace period and evidence holds as the
-- parent receipt and correction. The turn itself keeps its usual lifetime.
create or replace function private.prune_rs_technical(batch_size integer default 32) returns jsonb
language plpgsql set search_path='' set lock_timeout='75ms' as $$
<<run>>
declare
  since timestamptz:=now()-interval '720 hours';
  until_at timestamptz:=clock_timestamp()+interval '300 milliseconds';
  out_data jsonb:='{}'; lane text;
  seen int; done int; deferred int:=0; held int:=0; active int:=0; nonrs int:=0;
  cursor_at timestamptz; cursor_tie bigint; complete boolean; paused boolean:=false;
  r record; bill private.model_usage; attempt private.question_attempts;
  q private.push_queue; d private.push_devices; sid uuid;
  charged numeric:=0; calls int:=0; unclear numeric:=0; uncertain int:=0;
  attempt_rows int:=0; rows_here int; group_id uuid; dropped int:=0; notes int:=0;
begin
  if batch_size is null or batch_size not between 1 and 64 then return '{"ran":false}'; end if;
  -- Ne čekati prethodni prolaz ili upis odluke o izdvajanju dokaza.
  if not pg_try_advisory_xact_lock(431020,101) then return '{"ran":false,"busy":true}'; end if;
  begin
    lock table private.rs_trace_holds in share mode nowait;
  exception when lock_not_available then return '{"ran":false,"busy":true}'; end;
  -- Bez adrese, teksta i identiteta. Isti globalni prozor kao geo_allowance().
  with part as (
    select id from private.geo_calls where at<=now()-interval '24 hours'
    order by at limit batch_size for update skip locked
  ) delete from private.geo_calls g using part p where g.id=p.id;
  get diagnostics rows_here=row_count;
  -- Veliki nalog pri zatvaranju za sobom može ostaviti samo rep oznaka.
  select t.bucket into group_id from private.rs_spent_owner t where t.owner_id is null
    order by t.bucket limit 1 for update skip locked;
  if found then dropped:=private.rs_drop_spent(group_id,batch_size); end if;
  out_data:=jsonb_build_object('ran',true,'geo',rows_here,'cleared',dropped);

  foreach lane in array array['devices','receipts','limits','queue','models','questions'] loop
    seen:=0; done:=0; complete:=true;
    for r in select * from private.rs_trace_part(lane,batch_size) loop
      if clock_timestamp()>=until_at then paused:=true; complete:=false; exit; end if;
      seen:=seen+1; cursor_at:=r.moment; cursor_tie:=r.tie;
      if lane='devices' and r.action_name='live' then active:=active+1; continue; end if;
      if not pg_try_advisory_xact_lock_shared(hashtextextended(r.actor::text,477))
        then deferred:=deferred+1; continue; end if;
      if lane='models' and r.action_name='detached' then
        if exists(select from private.accounts a where a.id=r.actor)
          then deferred:=deferred+1; continue; end if;
      else
        perform from private.accounts a where a.id=r.actor and a.market='RS'
          and a.status in ('ACTIVE','SUSPENDED') for share skip locked;
        if not found then nonrs:=nonrs+1; continue; end if;
      end if;
      if exists(select from private.rs_trace_holds h where h.owner_id=r.actor and h.lane=run.lane
          and (h.target_id is null or h.target_id=r.item))
        then held:=held+1; continue; end if;

      case lane
      when 'devices' then
        -- Privremena zabrana, status isključenog naloga ili promena dozvole
        -- sami po sebi nisu dokaz da je veza istekla.
        select * into d from private.push_devices x where x.id=r.item and x.owner_id=r.actor
          and x.registered_at=r.moment and not x.assignment_blocked for update skip locked;
        if not found then deferred:=deferred+1; continue; end if;
        if d.token is not null and not pg_try_advisory_xact_lock(hashtextextended(d.token,812))
          then deferred:=deferred+1; continue; end if;
        select s.id into sid from auth.sessions s where s.id=d.session_id and s.user_id=d.owner_id
          and (s.not_after<=now() or d.token is null) for share skip locked;
        if not found then active:=active+1; continue; end if;
        delete from private.push_devices x where x.id=d.id and x.session_id=sid and x.owner_id=d.owner_id
          and x.generation=d.generation and not x.assignment_blocked;
      when 'limits' then
        perform from private.rate_buckets b where b.user_id=r.actor and b.operation=r.action_name
          and b.bucket=r.moment and b.bucket<=now()-interval '2160 hours' for update skip locked;
        if not found then deferred:=deferred+1; continue; end if;
        delete from private.rate_buckets b where b.user_id=r.actor and b.operation=r.action_name and b.bucket=r.moment;
      when 'receipts' then
        if not pg_try_advisory_xact_lock(hashtextextended(r.actor::text||r.item::text,0))
          then deferred:=deferred+1; continue; end if;
        perform from private.receipts p where p.user_id=r.actor and p.request_id=r.item
          and p.created_at=r.moment and p.created_at<=since for update skip locked;
        if not found then deferred:=deferred+1; continue; end if;
        delete from private.receipts p where p.user_id=r.actor and p.request_id=r.item;
      when 'queue' then
        select * into q from private.push_queue p where p.event_id=r.item and p.updated_at=r.moment
          and p.updated_at<=since and p.send_until<=now() and p.lease is null and p.lease_until is null
          and (p.ticket_at is null or p.ticket_at<=since)
          and p.state in ('READY','SUPPRESSED','PROVIDER_ACCEPTED','FAILED','UNCERTAIN')
          for update skip locked;
        if not found then deferred:=deferred+1; continue; end if;
        -- Ne dirati otvoren zahtev za potvrdu, čak ni kada sat kaže da je
        -- zakasnio. Njime upravlja postojeći postupak za zakasnele potvrde.
        if q.attempts not between 0 and 5 or exists(
          select from (select * from private.push_attempts a where a.event_id=r.item limit 6) a
          having count(*)<>q.attempts or bool_or(a.resolved_at is null or a.resolved_at>since
            or a.started_at>since or a.accepted_at>since or a.outcome not in
              ('PROVIDER_ACCEPTED','DEVICE_GONE','DEVICE_CHANGED','RATE_LIMIT','PAYLOAD','CREDENTIALS',
               'UNCERTAIN','NO_RECEIPT','REJECTED'))
        ) then deferred:=deferred+1; continue; end if;
        delete from private.push_attempts p where p.event_id=r.item;
        get diagnostics rows_here=row_count;
        if rows_here<>q.attempts then perform private.fail('STALE'); end if;
        attempt_rows:=attempt_rows+rows_here;
        delete from private.push_queue p where p.event_id=r.item;
        -- Ne dirati alert_events. Isto obaveštenje zadržava svoj dedupe_key.
      when 'models' then
        select * into bill from private.model_usage p where p.user_id=r.actor and p.request_id=r.item
          and p.started_at=r.moment and p.started_at<=since
          and (p.rs_detached_measured is not null)=(r.action_name is not null) for update skip locked;
        if not found then deferred:=deferred+1; continue; end if;
        -- Račun nije nužno pod izvornim ID-jem. Proveriti i korekciju, odgovor na pretragu,
        -- rezervaciju osveženja usluge, glas i obradu slike.
        if exists(select from private.dictation_attempts a where a.user_id=r.actor and a.request_id=r.item
              and (a.finished_at is null or a.finished_at>since))
          or exists(select from private.drafts b where b.owner_id=r.actor and b.service_claim?'claim'
              and b.service_claim->>'claim'=r.item::text)
          or exists(select from private.photo_reviews f where f.owner_id=r.actor and f.lease=r.item
              and (f.retry_at is null or f.retry_at>since))
          or exists(select from private.question_attempts p where p.owner_id=r.actor and p.request_id=r.item
              and p.started_at>since)
          or exists(select from private.turns t where t.owner_id=r.actor and (t.request_id=r.item or t.correction_id=r.item or t.map_answer_id=r.item or t.map_followup->>'claim'=r.item::text)
              and (t.started_at>since or t.finished_at>since))
          then deferred:=deferred+1; continue; end if;
        if exists(select from private.turns t join private.support_turn_links l
             on (l.owner_id,l.request_id)=(t.owner_id,t.request_id)
             join private.support_cases c on c.id=l.case_id
             where t.owner_id=r.actor and (t.request_id=r.item or t.correction_id=r.item or t.map_answer_id=r.item or t.map_followup->>'claim'=r.item::text)
               and (c.status<>'CLOSED' or c.target_excerpt is not null or cardinality(c.material_ids)>0))
          then held:=held+1; continue; end if;
        if bill.metering is null and bill.rs_detached_measured is not true then
          uncertain:=uncertain+1; unclear:=unclear+bill.reserved;
        else
          calls:=calls+1; charged:=charged+bill.charged;
        end if;
        delete from private.model_usage p where p.user_id=r.actor and p.request_id=r.item;
      when 'questions' then
        if not pg_try_advisory_xact_lock(hashtextextended(r.actor::text||r.item::text,64))
          then deferred:=deferred+1; continue; end if;
        -- Pitanje se ne može više završiti ni rezervisati 90 sekundi
        -- nakon početka. Zabrana ostaje i za davno prekinut pokušaj.
        select * into attempt from private.question_attempts p where p.owner_id=r.actor and p.request_id=r.item
          and p.started_at=r.moment and p.started_at<=since
          and not exists(select from private.model_usage u where u.user_id=p.owner_id
            and u.request_id=p.request_id and u.started_at>since)
          for update skip locked;
        if not found then deferred:=deferred+1; continue; end if;
        if attempt.question_id is not null and (private.rs_evidence('QUESTION',attempt.question_id)
            or private.rs_evidence('ANSWER',attempt.question_id))
          then held:=held+1; continue; end if;
        delete from private.question_attempts p where p.owner_id=r.actor and p.request_id=r.item;
      end case;
      if found then done:=done+1; else deferred:=deferred+1; end if;
    end loop;
    if complete and seen<batch_size then
      delete from private.rs_trace_walk w where w.lane=run.lane;
    elsif seen>0 then
      insert into private.rs_trace_walk values(lane,cursor_at,cursor_tie)
        on conflict on constraint rs_trace_walk_pkey do update set moment=excluded.moment,tie=excluded.tie;
    end if;
    out_data:=out_data||jsonb_build_object(lane,done,lane||'Seen',seen);
    if paused then exit; end if;
  end loop;
  if calls+uncertain>0 then
    update private.rs_trace_totals set measured_calls=measured_calls+calls,measured_tokens=measured_tokens+charged,
      unmeasured_calls=unmeasured_calls+uncertain,unmeasured_ceiling=unmeasured_ceiling+unclear;
  end if;
  select count(*) into notes from (select 1 from private.rs_trace_holds where review_at<=now() limit 65) h;
  return out_data||jsonb_build_object('paused',paused,'deferred',deferred,'held',held,'active',active,
    'omitted',nonrs,'attempts',attempt_rows,'reviewDueCapped',notes,'unmeasured',uncertain);
end $$;
revoke all on function private.prune_rs_technical(integer) from public,anon,authenticated,service_role;

notify pgrst,'reload schema';
