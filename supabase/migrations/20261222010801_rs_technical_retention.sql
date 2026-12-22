-- RS. Internal only. No direct exposure, schedule or supplied cutoff.
-- Izvorni UUID v4 nema podatak o starosti. Brisanje jedinog traga uspeha
-- omogućilo bi ponavljanje slanja, objave ili obračuna mnogo kasnije.
-- Odvojen ključ po nalogu. Zatvaranje raskida vezu u jednom redu i kad
-- ostatak oznaka fizički ne može stati u ograničen prolaz.
create table private.rs_spent_owner (
  bucket uuid primary key default gen_random_uuid(),
  owner_id uuid unique references private.accounts(id),
  salt uuid default gen_random_uuid(),
  check ((owner_id is null)=(salt is null))
);
create table private.rs_spent (
  bucket uuid not null references private.rs_spent_owner(bucket),
  mark bytea not null check (octet_length(mark)=32),
  primary key(bucket,mark)
);
-- Na većem nalogu po zatvaranju ukloniti ostatak u ograničenim prolazima.
create index rs_spent_tail on private.rs_spent_owner(bucket) where owner_id is null;
alter table private.rs_spent_owner enable row level security;
alter table private.rs_spent enable row level security;
revoke all on private.rs_spent_owner,private.rs_spent from public,anon,authenticated,service_role;

-- Isti broj sme pripadati različitim korisnicima i različitim prostorima.
-- Nema ulaza korisničkog teksta, vrste radnje, podataka o potrošnji ni vremena.
create function private.rs_spent_guard() returns trigger
language plpgsql set search_path='' as $$
declare actor uuid; rid uuid; holder private.rs_spent_owner; trace bytea; created boolean:=false;
begin
  if tg_op='INSERT' then
    if tg_table_name='question_attempts' then actor:=new.owner_id; else actor:=new.user_id; end if;
    rid:=new.request_id;
    if current_setting('transaction_isolation') in ('read committed','read uncommitted') then
      -- In a fresh snapshot AFTER the unique index wait, any committed
      -- concurrent retirement is visible. The ordinary RPC only reads.
      if exists(select from private.rs_spent_owner o join private.rs_spent k on k.bucket=o.bucket
        where o.owner_id=actor and k.mark=extensions.digest(tg_table_name||':'||o.salt::text||':'||rid::text,'sha256'))
        then perform private.fail('REQUEST_REUSED'); end if;
      return null;
    end if;
    -- A transaction-wide snapshot might see neither retired receipt nor
    -- new mark. Probe the unique index below even for a first-time owner.
  else
    if tg_table_name='question_attempts' then actor:=old.owner_id; else actor:=old.user_id; end if;
    rid:=old.request_id;
  end if;

  perform from private.accounts a where a.id=actor and a.market='RS'
    and (tg_op='INSERT' or a.status in ('ACTIVE','SUSPENDED')) for share;
  if not found then return null; end if;
  select * into holder from private.rs_spent_owner o where o.owner_id=actor;
  if not found then
    insert into private.rs_spent_owner(owner_id) values(actor) on conflict (owner_id) do nothing;
    created:=found;
    select * into strict holder from private.rs_spent_owner o where o.owner_id=actor;
  end if;
  trace:=extensions.digest(tg_table_name||':'||holder.salt::text||':'||rid::text,'sha256');
  insert into private.rs_spent(bucket,mark) values(holder.bucket,trace) on conflict do nothing;
  if tg_op='INSERT' then
    if not found then perform private.fail('REQUEST_REUSED'); end if;
    -- Only remove a probe inserted above by this transaction.
    delete from private.rs_spent where bucket=holder.bucket and mark=trace;
    if created then delete from private.rs_spent_owner where bucket=holder.bucket; end if;
  end if;
  return null;
end $$;
-- Uklanjanje iz drugog redovnog puta (npr. pitanje napuštenog zadatka)
-- takođe mora ostaviti zabranu, u istoj transakciji.
create trigger rs_spent_receipts after insert or delete on private.receipts
  for each row execute function private.rs_spent_guard();
create trigger rs_spent_questions after insert or delete on private.question_attempts
  for each row execute function private.rs_spent_guard();
create trigger rs_spent_usage after insert or delete on private.model_usage
  for each row execute function private.rs_spent_guard();

create function private.rs_drop_spent(group_id uuid, amount integer) returns integer
language plpgsql set search_path='' as $$
declare n integer;
begin
  perform from private.rs_spent_owner o where o.bucket=group_id and o.owner_id is null
    for update skip locked;
  if not found then return 0; end if;
  with part as (
    select k.mark from private.rs_spent k where k.bucket=group_id
    order by k.mark limit least(64,greatest(0,amount)) for update skip locked
  ) delete from private.rs_spent k using part p where k.bucket=group_id and k.mark=p.mark;
  get diagnostics n=row_count;
  delete from private.rs_spent_owner o where o.bucket=group_id and o.owner_id is null
    and not exists(select from private.rs_spent k where k.bucket=o.bucket);
  return n;
end $$;
-- At COMMIT the role may already be back to authenticated, outside the RPC.
-- Only this deferred account-status trigger may unlink the private key.
create function private.rs_close_spent() returns trigger
language plpgsql security definer set search_path='' as $$
declare group_id uuid;
begin
  if tg_relid<>'private.accounts'::regclass or tg_op<>'UPDATE' then return null; end if;
  update private.rs_spent_owner o set owner_id=null,salt=null where o.owner_id=new.id
    returning bucket into group_id;
  if found then perform private.rs_drop_spent(group_id,64); end if;
  return null;
end $$;
-- Provera identiteta poslednjeg upisa (account.close) mora prethoditi
-- uklanjanju ključa. Drugačije bi ranije potrošen ID mogao zatvoriti nalog.
create constraint trigger rs_close_spent after update of status on private.accounts
  deferrable initially deferred
  for each row when (new.status in ('CLOSING','REMOVED') and old.status is distinct from new.status)
  execute function private.rs_close_spent();
revoke all on function private.rs_spent_guard(),private.rs_drop_spent(uuid,integer),private.rs_close_spent()
  from public,anon,authenticated,service_role;

-- Ograničena šetnja indeksima umesto skeniranja
-- svih sesija ili preskakanja neograničenog broja zadržanih stavki.
create table private.rs_trace_walk (
  lane text primary key,
  moment timestamptz not null,
  tie bigint not null
);
create table private.rs_trace_holds (
  case_ref uuid not null,
  owner_id uuid not null references private.accounts,
  lane text not null check(lane in ('receipts','models','questions','limits','queue','devices')),
  target_id uuid, -- ID konkretnog zahteva/događaja/uređaja, izuzetno cela vrsta
  basis text not null check(basis in ('CLAIM','LEGAL','INCIDENT')),
  review_at timestamptz not null check(isfinite(review_at)),
  unique nulls not distinct(case_ref,owner_id,lane,target_id)
);
create index rs_trace_held on private.rs_trace_holds(owner_id,lane,target_id);
create index rs_trace_review on private.rs_trace_holds(review_at);
-- Jedan zbir za celu instalaciju od uvođenja. Bez vremena, naloga i modela.
create table private.rs_trace_totals (
  singleton boolean primary key default true check(singleton),
  measured_calls bigint not null default 0,
  measured_tokens numeric not null default 0,
  unmeasured_calls bigint not null default 0,
  unmeasured_ceiling numeric not null default 0
);
insert into private.rs_trace_totals default values;
-- Zatvaranje namerno menja oba identifikatora, zadržavajući dnevni limit.
-- Starom redu bez vlasnika ne pogađamo poreklo. Za naredna zatvaranja jedan
-- nullable podatak razlikuje ranije izmereno od nepoznatog u RS obračunu.
alter table private.model_usage add column rs_detached_measured boolean;
create function private.rs_detach_charge() returns trigger
language plpgsql set search_path='' as $$
begin
  if old.user_id<>new.user_id and old.request_id<>new.request_id
    and new.metering is null and exists(select from private.accounts a
      where a.id=old.user_id and a.market='RS' and a.status='CLOSING')
    then new.rs_detached_measured:=old.metering is not null; end if;
  return new;
end $$;
create trigger rs_detach_charge before update of user_id,request_id on private.model_usage
  for each row execute function private.rs_detach_charge();
revoke all on function private.rs_detach_charge() from public,anon,authenticated,service_role;
alter table private.rs_trace_walk enable row level security;
alter table private.rs_trace_holds enable row level security;
alter table private.rs_trace_totals enable row level security;
revoke all on private.rs_trace_walk,private.rs_trace_holds,private.rs_trace_totals
  from public,anon,authenticated,service_role;

-- Samo za nastavak šetnje. Ne koristi se za autentikaciju ili odluku o brisanju.
create function private.rs_tie(input text) returns bigint language sql immutable strict parallel safe
  set search_path='' as $$ select hashtextextended($1 collate "C",101) $$;
-- Podjednako vreme je često, naročito u brojačima sa početkom na isti minut.
create index rs_trace_rate on private.rate_buckets(bucket,private.rs_tie(user_id::text||operation));
create index rs_trace_receipt on private.receipts(created_at,private.rs_tie(user_id::text||request_id::text));
create index rs_trace_model on private.model_usage(started_at,private.rs_tie(user_id::text||request_id::text));
create index rs_trace_question on private.question_attempts(started_at,private.rs_tie(owner_id::text||request_id::text));
create index rs_trace_queue on private.push_queue(updated_at,private.rs_tie(event_id::text))
  where state in ('READY','SUPPRESSED','PROVIDER_ACCEPTED','FAILED','UNCERTAIN');
create index rs_trace_device on private.push_devices(registered_at,private.rs_tie(id::text))
  where not assignment_blocked;
create index rs_trace_correction on private.turns(owner_id,correction_id) where correction_id is not null;
create index rs_trace_claim on private.drafts(owner_id,(service_claim->>'claim')) where service_claim?'claim';
create index rs_trace_photo on private.photo_reviews(owner_id,lease) where lease is not null;

-- The four compound indexes above also cover existing time-only lookups.
drop index private.rate_buckets_age,private.receipts_age,private.usage_by_day,private.question_attempts_age;

-- Nema parametra za biranje kasnijeg trenutka čišćenja. Čak se i interni
-- kandidat ponovo proverava pod zaključavanjem pre bilo kakve izmene.
create function private.rs_trace_part(which text,n integer)
returns table(actor uuid,item uuid,action_name text,moment timestamptz,tie bigint)
language plpgsql stable set search_path='' as $$
declare
  start_at timestamptz;
  cursor_key bigint;
  cutoff timestamptz:=now()-interval '720 hours';
begin
  if n is null or n not between 1 and 64 then return; end if;
  select w.moment,w.tie into start_at,cursor_key from private.rs_trace_walk w where w.lane=which;
  start_at:=coalesce(start_at,'-infinity');
  cursor_key:=coalesce(cursor_key,0);
  case which
  when 'limits' then return query
    select b.user_id,null::uuid,b.operation,b.bucket,private.rs_tie(b.user_id::text||b.operation)
      from private.rate_buckets b where b.bucket<=now()-interval '2160 hours'
      and (b.bucket,private.rs_tie(b.user_id::text||b.operation))>(start_at,cursor_key)
      order by 4,5 limit n;
  when 'receipts' then return query
    select p.user_id,p.request_id,null::text,p.created_at,private.rs_tie(p.user_id::text||p.request_id::text)
      from private.receipts p where p.created_at<=cutoff
      and (p.created_at,private.rs_tie(p.user_id::text||p.request_id::text))>(start_at,cursor_key)
      order by 4,5 limit n;
  when 'questions' then return query
    select p.owner_id,p.request_id,null::text,p.started_at,private.rs_tie(p.owner_id::text||p.request_id::text)
      from private.question_attempts p where p.started_at<=cutoff
      and (p.started_at,private.rs_tie(p.owner_id::text||p.request_id::text))>(start_at,cursor_key)
      order by 4,5 limit n;
  when 'models' then return query
    select p.user_id,p.request_id,case when p.rs_detached_measured is not null then 'detached' end,
      p.started_at,private.rs_tie(p.user_id::text||p.request_id::text)
      from private.model_usage p where p.started_at<=cutoff
      and (p.started_at,private.rs_tie(p.user_id::text||p.request_id::text))>(start_at,cursor_key)
      order by 4,5 limit n;
  when 'queue' then return query
    select e.recipient_id,p.event_id,null::text,p.updated_at,p.ord from (
      select q.event_id,q.updated_at,private.rs_tie(q.event_id::text) as ord from private.push_queue q
       where q.updated_at<=cutoff and q.state in ('READY','SUPPRESSED','PROVIDER_ACCEPTED','FAILED','UNCERTAIN')
       and (q.updated_at,private.rs_tie(q.event_id::text))>(start_at,cursor_key)
       order by 2,3 limit n
    ) p join private.alert_events e on e.id=p.event_id order by 4,5;
  when 'devices' then return query
    select d.owner_id,d.id,case when d.disabled or s.not_after<=now() then 'check' else 'live' end,
      d.registered_at,d.ord from (
        select v.id,v.owner_id,v.session_id,v.token is null as disabled,v.registered_at,
          private.rs_tie(v.id::text) as ord from private.push_devices v where not v.assignment_blocked
          and (v.registered_at,private.rs_tie(v.id::text))>(start_at,cursor_key)
          order by 5,6 limit n
      ) d join auth.sessions s on s.id=d.session_id and s.user_id=d.owner_id order by 4,5;
  else perform private.fail('INVALID_INPUT');
  end case;
end $$;
revoke all on function private.rs_tie(text),private.rs_trace_part(text,integer)
  from public,anon,authenticated,service_role;

-- A bounded call to be invoked only from trusted maintenance.
create function private.prune_rs_technical(batch_size integer default 32) returns jsonb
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
        -- Račun nije nužno pod izvornim ID-jem. Proveriti i korekciju,
        -- rezervaciju osveženja usluge, glas i obradu slike.
        if exists(select from private.dictation_attempts a where a.user_id=r.actor and a.request_id=r.item
              and (a.finished_at is null or a.finished_at>since))
          or exists(select from private.drafts b where b.owner_id=r.actor and b.service_claim?'claim'
              and b.service_claim->>'claim'=r.item::text)
          or exists(select from private.photo_reviews f where f.owner_id=r.actor and f.lease=r.item
              and (f.retry_at is null or f.retry_at>since))
          or exists(select from private.question_attempts p where p.owner_id=r.actor and p.request_id=r.item
              and p.started_at>since)
          or exists(select from private.turns t where t.owner_id=r.actor and (t.request_id=r.item or t.correction_id=r.item)
              and (t.started_at>since or t.finished_at>since))
          then deferred:=deferred+1; continue; end if;
        if exists(select from private.turns t join private.support_turn_links l
             on (l.owner_id,l.request_id)=(t.owner_id,t.request_id)
             join private.support_cases c on c.id=l.case_id
             where t.owner_id=r.actor and (t.request_id=r.item or t.correction_id=r.item)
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
