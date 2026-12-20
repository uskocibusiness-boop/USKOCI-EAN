-- Only reviewed, already public-facing text belongs here. No operator
-- address, draft, password, email recipient list or approval file in source.
-- Insert editions under a database owner role. A new publication gets a new
-- version. Withdrawing a language never overwrites the historical evidence.
create table private.legal_documents (
  market text not null references private.markets,
  language private.ui_language not null,
  kind text not null check(kind in ('TERMS','PRIVACY')),
  version text not null check(version ~ '^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$' and version<>'trial.1'),
  content text not null check(char_length(btrim(content)) between 1 and 100000),
  notice text check(char_length(btrim(notice)) between 1 and 640),
  review_id uuid not null,
  recorded_at timestamptz not null default clock_timestamp(),
  withdrawn_at timestamptz,
  digest text generated always as (encode(extensions.digest(
    coalesce(notice,'')||chr(31)||content,'sha256'),'hex')) stored,
  primary key(market,language,kind,version),
  check((kind='PRIVACY')=(notice is not null)),
  check(content not like '%'||chr(31)||'%' and coalesce(notice,'') not like '%'||chr(31)||'%'),
  check(withdrawn_at is null or withdrawn_at>=recorded_at)
);
alter table private.legal_documents enable row level security;
revoke all on private.legal_documents from public,anon,authenticated,service_role;

create function private.guard_legal_document() returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op='UPDATE' and old.withdrawn_at is null and new.withdrawn_at is not null
    and (old.market,old.language,old.kind,old.version,old.content,old.notice,old.review_id,old.recorded_at)
      is not distinct from
        (new.market,new.language,new.kind,new.version,new.content,new.notice,new.review_id,new.recorded_at)
    then new.withdrawn_at:=clock_timestamp(); return new; end if;
  perform private.fail('DOCUMENT_IMMUTABLE');
end $$;
create trigger legal_document_history before update or delete on private.legal_documents
  for each row execute function private.guard_legal_document();

-- A compact pair of fingerprints can be checked on regular reads without
-- loading legal text into account.self, list results or app bundles.
create view private.legal_pairs with (security_invoker=true) as
  select t.market,t.language,t.version terms_version,p.version privacy_version,
         t.digest terms_digest,p.digest privacy_digest
    from private.legal_documents t join private.legal_documents p
      on p.market=t.market and p.language=t.language and p.kind='PRIVACY'
    where t.kind='TERMS' and t.withdrawn_at is null and p.withdrawn_at is null;
revoke all on private.legal_pairs from public,anon,authenticated,service_role;

-- Do not backfill a notice for an earlier acceptance or the local trial.
-- A later translated edition can be acknowledged without losing the first.
create table private.acceptance_proofs (
  user_id uuid not null,
  market text not null,
  language private.ui_language not null,
  terms_version text not null,
  privacy_version text not null,
  terms_digest text not null check(terms_digest ~ '^[a-f0-9]{64}$'),
  privacy_digest text not null check(privacy_digest ~ '^[a-f0-9]{64}$'),
  adult_confirmed boolean not null check(adult_confirmed),
  terms_accepted boolean not null check(terms_accepted),
  privacy_notified_at timestamptz not null,
  recorded_at timestamptz not null default clock_timestamp(),
  primary key(user_id,market,terms_version,privacy_version,language),
  foreign key(user_id,market,terms_version,privacy_version)
    references private.acceptances(user_id,market,terms_version,privacy_version) on delete cascade
);
alter table private.acceptance_proofs enable row level security;
revoke all on private.acceptance_proofs from public,anon,authenticated,service_role;

create or replace function gateway.markets() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'currency',m.currency,'zone',m.zone,
      'state',m.state,'businessEnabled',m.business_enabled,'termsVersion',m.terms_version,
      'privacyVersion',m.privacy_version) || case when m.state='LIVE'
        then jsonb_build_object('documentLanguages',docs.languages) else '{}'::jsonb end
      order by m.id),'[]'::jsonb)
    from private.markets m
    left join lateral (select jsonb_agg(d.language order by d.language) languages
      from private.legal_pairs d where d.market=m.id
        and d.terms_version=m.terms_version and d.privacy_version=m.privacy_version) docs on true
    where m.state='TRIAL' or (m.state='LIVE' and docs.languages is not null)
$$;

create function private.document_text(country text,locale text,terms text,privacy text) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object('market',t.market,'language',t.language,
    'termsVersion',t.version,'privacyVersion',p.version,'termsHash',t.digest,'privacyHash',p.digest,
    'terms',t.content,'privacy',p.content,'notice',p.notice)
    from private.legal_documents t join private.legal_documents p
      on p.market=t.market and p.language=t.language and p.kind='PRIVACY'
    where t.kind='TERMS' and t.market=$1 and t.language=$2 and t.version=$3 and p.version=$4
      and t.withdrawn_at is null and p.withdrawn_at is null
$$;

create function gateway.documents(market text,language text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select private.document_text(m.id,$2,m.terms_version,m.privacy_version)
    from private.markets m where m.id=$1 and m.state='LIVE'
$$;
create function public.uskoci_documents(market text,language text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select gateway.documents($1,$2)
$$;
revoke all on function gateway.documents(text,text),public.uskoci_documents(text,text)
  from public,anon,authenticated,service_role;
grant execute on function gateway.documents(text,text),public.uskoci_documents(text,text) to anon,authenticated;

create or replace function private.allowed(actor uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(
    select from private.accounts a join private.markets m on m.id=a.market
    join private.acceptances c on c.user_id=a.id and c.market=m.id
      and c.terms_version=m.terms_version and c.privacy_version=m.privacy_version
    where a.id=$1 and a.status='ACTIVE' and (m.state='TRIAL' or (m.state='LIVE' and exists(
      select from private.acceptance_proofs v join private.legal_pairs d
        on d.market=v.market and d.language=v.language and d.terms_version=v.terms_version
        and d.privacy_version=v.privacy_version and d.terms_digest=v.terms_digest and d.privacy_digest=v.privacy_digest
      where v.user_id=a.id and v.market=m.id and v.terms_version=m.terms_version
        and v.privacy_version=m.privacy_version
    )))
  )
$$;

-- Hold the market and both document rows until the receipt is committed.
-- Recheck before returning any cached acceptance from an old code challenge.
create function private.verify_acceptance(body jsonb) returns private.legal_pairs
language plpgsql set search_path = '' as $$
declare m private.markets; pair private.legal_pairs;
begin
  select * into m from private.markets where id=body->>'market' for share;
  if not found or m.state='CLOSED' then perform private.fail('MARKET_CLOSED'); end if;
  if body->'adult' is distinct from 'true'::jsonb or body->'agreed' is distinct from 'true'::jsonb
    or body->>'termsVersion' is distinct from m.terms_version or body->>'privacyVersion' is distinct from m.privacy_version
    or body->>'language' is null then perform private.fail('CONSENT_REQUIRED'); end if;
  if m.state='TRIAL' then return null; end if;
  select d.* into pair from private.legal_pairs d
    where d.market=m.id and d.language=body->>'language'
      and d.terms_version=m.terms_version and d.privacy_version=m.privacy_version for share;
  if not found or body->'privacySeen' is distinct from 'true'::jsonb
    or body->>'termsHash' is distinct from pair.terms_digest or body->>'privacyHash' is distinct from pair.privacy_digest
    then perform private.fail('CONSENT_REQUIRED'); end if;
  return pair;
end $$;

-- Personal copies and a closure request require a live owner session,
-- independently of accepting a new commercial edition or market availability.
create function private.require_rights(actor uuid) returns void
language plpgsql stable set search_path = '' as $$
begin
  if actor is distinct from private.uid() then perform private.fail('SESSION_EXPIRED'); end if;
  perform private.account_guard(actor);
  if not exists(select from private.accounts a where a.id=actor and a.status in ('ACTIVE','SUSPENDED'))
    then perform private.fail('ACCOUNT_REQUIRED'); end if;
end $$;

create function private.acceptance_history(actor uuid) returns setof jsonb
language sql stable set search_path = '' as $$
  select jsonb_strip_nulls(jsonb_build_object(
    'market',a.market,'language',coalesce(v.language,a.language),
    'termsVersion',a.terms_version,'privacyVersion',a.privacy_version,
    'agreedAt',coalesce(v.recorded_at,a.agreed_at),'confirmedAdult',a.confirmed_adult,
    'termsAccepted',v.terms_accepted,'privacyNotifiedAt',v.privacy_notified_at,
    'termsHash',v.terms_digest,'privacyHash',v.privacy_digest))
    from private.acceptances a left join private.acceptance_proofs v
      on v.user_id=a.user_id and v.market=a.market and v.terms_version=a.terms_version
        and v.privacy_version=a.privacy_version
    where a.user_id=$1 order by coalesce(v.recorded_at,a.agreed_at) desc
$$;
alter function private.own_records(uuid) rename to records_before_documents;
create function private.own_records(actor uuid) returns table(kind text,data jsonb)
language sql stable set search_path = '' as $$
  select r.kind,r.data from private.records_before_documents($1) r where r.kind<>'ACCEPTANCE'
  union all
  select 'ACCEPTANCE',x.entry from private.acceptance_history($1) x(entry)
$$;

create or replace function private.read_account(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare item jsonb;
begin
  if op<>'account.self' and private.closing(actor) then perform private.fail('ACCOUNT_REQUIRED'); end if;
  if op='account.page' then
    perform private.require_rights(actor);
    return private.export_page(actor,body);
  elsif op='account.acceptances' then
    return coalesce((select jsonb_agg(v.entry) from private.acceptance_history(actor) v(entry)),'[]'::jsonb);
  elsif op='account.documents' then
    perform private.require_rights(actor);
    if body-'termsVersion'-'privacyVersion'-'language'-'market'<>'{}'::jsonb then perform private.fail('INVALID_INPUT'); end if;
    select private.document_text(v.market,v.language,v.terms_version,v.privacy_version) into item
      from private.acceptance_proofs v where v.user_id=actor and v.market=body->>'market'
        and v.language=body->>'language' and v.terms_version=body->>'termsVersion'
        and v.privacy_version=body->>'privacyVersion';
    if item is null then perform private.fail('UNAVAILABLE'); end if;
    return item;
  elsif op='account.blocked' then
    return coalesce((select jsonb_agg(jsonb_build_object('id',b.blocked_user,
      'name',case when not private.profile_restricted(b.blocked_user) then a.display_name end,
      'since',b.created_at) order by b.created_at desc,b.blocked_user)
      from private.blocks b join private.accounts a on a.id=b.blocked_user
      where b.by_user=actor),'[]'::jsonb);
  end if;
  return private.account_read_core(actor,op,body);
end $$;

create or replace function private.write_account(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare pair private.legal_pairs; result jsonb; instant timestamptz;
begin
  if op='account.close' then return private.close_account(actor,body); end if;
  if private.closing(actor) then perform private.fail('ACCOUNT_REQUIRED'); end if;
  if op='account.export' then
    perform private.require_rights(actor);
    return private.start_export(actor,body);
  elsif op='account.accept' then
    pair:=private.verify_acceptance(body);
    result:=private.account_write_core(actor,op,body);
    if pair.market is not null then
      instant:=clock_timestamp();
      insert into private.acceptance_proofs(user_id,market,language,terms_version,privacy_version,
        terms_digest,privacy_digest,adult_confirmed,terms_accepted,privacy_notified_at,recorded_at)
        values(actor,pair.market,pair.language,pair.terms_version,pair.privacy_version,
          pair.terms_digest,pair.privacy_digest,true,true,instant,instant) on conflict do nothing;
      if not private.allowed(actor) then perform private.fail('CONSENT_REQUIRED'); end if;
    end if;
    return result;
  end if;
  return private.account_write_core(actor,op,body);
end $$;

-- Only the initial authorization changes here. Keep the transition under
-- the same exclusion lock, including active-work checks and dispute holds.
create or replace function private.close_account(person_id uuid,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare item uuid; peer uuid; account_status text;
begin
  if body is distinct from '{"confirm":true}'::jsonb then perform private.fail('CONFIRM_REQUIRED'); end if;
  if private.uid() is distinct from person_id then perform private.fail('SESSION_EXPIRED'); end if;
  perform pg_advisory_xact_lock(hashtextextended(person_id::text,477));
  select a.status into account_status from private.accounts a where a.id=person_id for update;
  if account_status='CLOSING' then
    select c.id into strict item from private.account_closures c where c.user_id=person_id;
    return jsonb_build_object('id',item,'status','CLOSING');
  end if;
  perform private.require_rights(person_id);
  if private.active_work(person_id) then perform private.fail('ACTIVE_AGREEMENTS'); end if;
  insert into private.account_closures(user_id) values(person_id) returning id into item;
  insert into private.dispute_holds(closure_id,agreement_id)
    select item,g.id from private.agreements g where person_id in (g.owner_id,g.worker_id) and g.problem_at is not null;
  update private.accounts set status='CLOSING',display_name='Korisnik',avatar_id=null,
    version=version+1,changed_at=clock_timestamp() where id=person_id;
  update private.support_agents set revoked_at=clock_timestamp() where user_id=person_id and revoked_at is null;
  delete from private.account_exports where user_id=person_id;
  delete from private.schedule_entries where user_id=person_id;
  delete from private.preferences where user_id=person_id;
  delete from private.open_chats where user_id=person_id;
  delete from private.read_positions where user_id=person_id;
  delete from private.alert_events where recipient_id=person_id;
  delete from private.push_devices where owner_id=person_id;
  delete from private.receipts where user_id=person_id;
  delete from private.rate_buckets where user_id=person_id;
  delete from private.publication_matches p where p.user_id=person_id or exists(
    select from private.jobs j where j.id=p.job_id and j.owner_id=person_id);
  delete from private.work_areas where user_id=person_id;
  delete from private.offers where user_id=person_id;
  delete from private.work_profiles where user_id=person_id;
  delete from private.question_attempts where owner_id=person_id;
  delete from private.turns where owner_id=person_id;
  delete from private.dictation_attempts where user_id=person_id;
  -- Keep aggregate cost control intact without a reusable user or request id.
  update private.model_usage set user_id=gen_random_uuid(),request_id=gen_random_uuid(),metering=null
    where user_id=person_id;
  update private.drafts d set stage='DELETED',facts='{"services":[]}',missing='[]',points='[]',point_hints='[]',
    attachments='{}',updated_at=clock_timestamp(),version=d.version+1 where d.owner_id=person_id;
  update private.jobs j set state=case when exists(select from private.agreements g
      where g.job_id=j.id and g.state='DONE') then 'FINISHED' else 'CANCELLED' end,
    free_slots='{}',changed_at=clock_timestamp(),version=j.version+1 where j.owner_id=person_id;
  update private.applications a set state=case when a.worker_id=person_id then 'WITHDRAWN' else 'EXPIRED' end,
    updated_at=clock_timestamp(),version=a.version+1
    where a.state='PENDING' and (a.worker_id=person_id or exists(
      select from private.jobs j where j.id=a.job_id and j.owner_id=person_id));
  update private.posts p set hidden=true where p.author_id=person_id and not p.hidden;
  update private.reviews r set hidden=true where r.author_id=person_id and not r.hidden;
  update private.task_questions q set hidden=true where not q.hidden and
    (q.author_id=person_id or exists(select from private.jobs j where j.id=q.job_id and j.owner_id=person_id));
  perform private.scrub_account(person_id);

  -- Only related, active accounts receive a generic invalidation. No report
  -- participant, case id, new address, closure id or reason is disclosed.
  for peer in
    select a.worker_id from private.applications a join private.jobs j on j.id=a.job_id where j.owner_id=person_id
    union select j.owner_id from private.applications a join private.jobs j on j.id=a.job_id where a.worker_id=person_id
    union select q.author_id from private.task_questions q join private.jobs j on j.id=q.job_id where j.owner_id=person_id
    union select j.owner_id from private.task_questions q join private.jobs j on j.id=q.job_id where q.author_id=person_id
    union select b.by_user from private.blocks b where b.blocked_user=person_id order by 1
  loop
    if private.allowed(peer) then perform private.signal(peer,'account'); end if;
  end loop;
  perform private.signal(person_id,'account');
  return jsonb_build_object('id',item,'status','CLOSING');
end $$;

create or replace function gateway.uskoci_read(op text, body jsonb) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare actor uuid := private.uid();
begin
  if op is null or length(op)>64 or jsonb_typeof(body) is distinct from 'object' or octet_length(body::text)>32768
    then perform private.fail('INVALID_INPUT'); end if;
  if op not in ('account.self','account.sessions','account.acceptances','account.documents','account.page') then
    perform private.check_account(actor);
  end if;
  return private.read_domain(actor,op,body);
exception when data_exception then perform private.fail('INVALID_INPUT');
end $$;

create or replace function gateway.uskoci_commit(op text,body jsonb,request_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  actor uuid:=private.uid();
  rid uuid:=request_id;
  digest bytea;
  saved private.receipts;
  answer jsonb;
begin
  if op is null or length(op)>64 or rid is null or jsonb_typeof(body) is distinct from 'object'
    or octet_length(body::text)>65536 then perform private.fail('INVALID_INPUT'); end if;
  if op='account.close' then
    perform pg_advisory_xact_lock(hashtextextended(actor::text,477));
    if private.closing(actor) then return private.close_account(actor,body); end if;
  elsif op='account.accept' then
    perform private.account_guard(actor);
    if private.closing(actor) then perform private.fail('ACCOUNT_REQUIRED'); end if;
    if exists(select from private.accounts a where a.id=actor and a.status<>'ACTIVE')
      then perform private.fail('ACCOUNT_CHANGED'); end if;
    perform private.verify_acceptance(body);
  end if;
  if op in ('account.export','account.close') then perform private.require_rights(actor);
  elsif op<>'account.accept' then perform private.check_account(actor); end if;
  digest:=extensions.digest(body::text,'sha256');
  perform pg_advisory_xact_lock(hashtextextended(actor::text||rid::text,0));
  select * into saved from private.receipts r where r.user_id=actor and r.request_id=rid;
  if found then
    if saved.operation<>op or saved.fingerprint<>digest then perform private.fail('REQUEST_REUSED'); end if;
    return saved.result;
  end if;
  perform private.throttle(actor,'writes',90,60);
  answer:=private.write_domain(actor,op,body);
  insert into private.receipts(user_id,request_id,operation,fingerprint,result) values(actor,rid,op,digest,answer);
  return answer;
exception when data_exception or not_null_violation or check_violation then
  perform private.fail('INVALID_INPUT');
end $$;

notify pgrst,'reload schema';
