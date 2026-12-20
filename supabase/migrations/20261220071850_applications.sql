-- Private details of a response are available only to its author and
-- the listing owner. A helper may cover multiple slots with one proposal.
alter table private.applications add column minimum_amount bigint;
update private.applications set minimum_amount=amount;
alter table private.applications alter column minimum_amount set not null;
alter table private.applications add constraint price_range check (minimum_amount between 1 and amount);
alter table private.agreements add column amount bigint;
update private.agreements g set amount=a.amount from private.applications a where a.id=g.application_id;
alter table private.agreements alter column amount set not null;
alter table private.agreements add constraint accepted_price check (amount between 1 and 4999999999950);

-- A block and a selection for the same pair take the same transaction lock.
create function private.lock_pair(a uuid,b uuid) returns void
language sql volatile strict set search_path = '' as $$
  select pg_advisory_xact_lock(hashtextextended(least(a,b)::text||greatest(a,b)::text,28))
$$;
create function private.block_barrier() returns trigger
language plpgsql set search_path = '' as $$
begin
  perform private.lock_pair(new.by_user,new.blocked_user);
  return new;
end $$;
create trigger block_barrier before insert on private.blocks for each row execute function private.block_barrier();
create function private.lock_schedule(worker uuid) returns void
language sql volatile strict set search_path = '' as $$
  select pg_advisory_xact_lock(hashtextextended(worker::text,29))
$$;
create function private.conflict(worker uuid,from_at timestamptz,to_at timestamptz) returns boolean
language sql stable set search_path = '' as $$
  select from_at is not null and to_at is not null and exists(
    select from private.agreements g where g.worker_id=worker and g.state not in ('CANCELLED','DONE')
      and g.starts_at<to_at and from_at<g.ends_at
  )
$$;

create function private.check_candidate(worker uuid,j private.jobs,as_capacity text,slots integer) returns void
language plpgsql volatile set search_path = '' as $$
declare person_market text;
begin
  if worker is null or j.owner_id=worker then perform private.fail('OWN_TASK'); end if;
  perform private.lock_pair(worker,j.owner_id);
  perform private.lock_schedule(worker);
  if not private.allowed(worker) or not private.allowed(j.owner_id) or private.is_blocked(worker,j.owner_id)
    then perform private.fail('UNAVAILABLE'); end if;
  if not private.is_open(j) or j.closes_at<=clock_timestamp() then perform private.fail('CLOSED'); end if;
  if slots is null or slots not between 1 and cardinality(j.free_slots) then perform private.fail('CAPACITY_CHANGED'); end if;
  select a.market into person_market from private.accounts a join private.work_profiles p on p.user_id=a.id
    where a.id=worker and p.active for share of p;
  if not found then perform private.fail('WORK_REQUIRED'); end if;
  if as_capacity is null or not private.route_allowed(person_market,j,as_capacity) then
    perform private.fail('CAPACITY_REQUIRED');
  end if;
  if j.time_kind='FIXED_WINDOW' and private.conflict(worker,j.starts_at,j.ends_at) then
    perform private.fail('SCHEDULE_CONFLICT');
  end if;
end $$;

-- Bounds for a shared total differ only by indivisible minor currency units.
-- An applicant sees and confirms both. On selection the owner confirms the
-- exact price of the actual occupied slots. No rounding loss is possible.
create function private.cheapest_slots(j private.jobs,n integer) returns bigint
language sql immutable set search_path = '' as $$
  select private.slot_cost(j,j.free_slots[cardinality(j.free_slots)-n+1:cardinality(j.free_slots)])
$$;
alter function private.job_detail(uuid,private.jobs) rename to job_summary;
create function private.job_detail(actor uuid,j private.jobs) returns jsonb
language sql stable set search_path = '' as $$
  select private.job_summary(actor,j)||jsonb_build_object(
    'minimumPrices',case when j.price_mode='MY_PRICE' and private.is_open(j)
      then (select jsonb_agg(private.cheapest_slots(j,n) order by n)
        from generate_series(1,cardinality(j.free_slots)) n) end,
    'calendarConflict',j.time_kind='FIXED_WINDOW' and private.conflict(actor,j.starts_at,j.ends_at))
$$;

create function private.application_view(actor uuid,a private.applications,j private.jobs,with_job boolean) returns jsonb
language plpgsql stable set search_path = '' as $$
declare g private.agreements; blocked boolean:=private.is_blocked(j.owner_id,a.worker_id);
begin
  if a.id is null or a.job_id<>j.id or actor not in (j.owner_id,a.worker_id) then
    perform private.fail('UNAVAILABLE');
  end if;
  select * into g from private.agreements x where x.application_id=a.id;
  return jsonb_build_object(
    'id',a.id,'version',a.version,'taskId',j.id,'taskVersion',j.version,'mine',actor=a.worker_id,
    'worker',case when not blocked or a.worker_id=actor then private.person(a.worker_id) end,
    'blocked',blocked,'capacity',a.capacity,'covers',a.covers,'amount',a.amount,'minimum',a.minimum_amount,
    'basis',a.basis,'currency',j.currency,'note',case when not blocked or a.worker_id=actor then a.note end,
    'state',case when a.state='PENDING' and not private.is_open(j) then 'EXPIRED' else a.state end,
    'appliedAt',a.applied_at,'updatedAt',a.updated_at,'agreementId',g.id,'agreementState',g.state,
    'selectionAmount',case
      when g.id is not null then g.amount
      when a.state='PENDING' and private.is_open(j) and a.covers<=cardinality(j.free_slots) then
        coalesce(private.slot_cost(j,j.free_slots[1:a.covers]),a.amount) end,
    'task',case when with_job and not blocked then private.job_card(actor,j) end
  );
end $$;

create function private.read_applications(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  a private.applications;
  j private.jobs;
  page integer:=greatest(1,least(25,coalesce((body->>'limit')::int,25)));
  before_at timestamptz:=(body->>'before')::timestamptz;
  before_id uuid:=coalesce((body->>'beforeId')::uuid,'00000000-0000-0000-0000-000000000000');
begin
  if op='applications.mine' then
    return coalesce((select jsonb_agg(private.application_view(actor,p,t,true) order by p.updated_at desc,p.id desc)
      from (select x.* from private.applications x join private.jobs k on k.id=x.job_id where x.worker_id=actor
        and (before_at is null or (x.updated_at,x.id)<(before_at,before_id))
        and (body->>'active' is null or (body->>'active')::boolean=(
          (x.state='PENDING' and private.is_open(k)) or exists(
            select from private.agreements h where h.application_id=x.id and h.state not in ('CANCELLED','DONE'))))
        order by x.updated_at desc,x.id desc limit page) p join private.jobs t on t.id=p.job_id),'[]');
  elsif op='applications.list' then
    select * into j from private.jobs where id=(body->>'taskId')::uuid and owner_id=actor;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    return coalesce((select jsonb_agg(private.application_view(actor,p,j,false) order by p.applied_at desc,p.id desc)
      from (select x.* from private.applications x where x.job_id=j.id
        and (before_at is null or (x.applied_at,x.id)<(before_at,before_id))
        and (not coalesce((body->>'pending')::boolean,false) or (x.state='PENDING' and private.is_open(j)))
        order by x.applied_at desc,x.id desc limit page) p),'[]');
  elsif op='applications.get' then
    select * into a from private.applications where id=(body->>'id')::uuid;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    select * into j from private.jobs where id=a.job_id;
    return private.application_view(actor,a,j,true);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create function private.expire_responses(jid uuid,max_slots integer default 0) returns void
language plpgsql set search_path = '' as $$
declare worker uuid;
begin
  for worker in update private.applications set state='EXPIRED',version=version+1,updated_at=now()
    where job_id=jid and state='PENDING' and covers>max_slots returning worker_id
  loop
    perform private.signal(worker,'tasks',jid);
  end loop;
end $$;

create function private.write_applications(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  j private.jobs;
  a private.applications;
  g private.agreements;
  n integer:=(body->>'covers')::int;
  quote bigint:=(body->>'amount')::bigint;
  minimum bigint:=(body->>'minimum')::bigint;
  qty integer;
  applying boolean:=op='applications.apply';
  aid uuid:=(body->>'id')::uuid;
  jid uuid:=case when applying then (body->>'taskId')::uuid else
    (select x.job_id from private.applications x where x.id=aid) end;
  pricing text;
  info text:=nullif(btrim(body->>'note'),'');
  changed integer;
begin
  -- Operation order: job, application, pair, worker schedule. All operations
  -- that can consume or return capacity use the same lock on the listing.
  select * into j from private.jobs where id=jid for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  if applying then
    if not private.visible_job(actor,j) then perform private.fail('UNAVAILABLE'); end if;
    if exists(select from private.applications x where x.job_id=j.id and x.worker_id=actor)
      then perform private.fail('ALREADY_APPLIED'); end if;
    if (body->>'taskVersion')::int is distinct from j.version then perform private.fail('STALE'); end if;
    perform private.throttle(actor,'apply',60,3600);
    perform private.check_candidate(actor,j,body->>'capacity',n);
    perform private.assert_public(info,'TASK');
    if j.price_mode='MY_PRICE' then
      if quote is distinct from private.slot_cost(j,j.free_slots[1:n])
        or coalesce(minimum,quote) is distinct from private.cheapest_slots(j,n)
        then perform private.fail('PRICE_CHANGED'); end if;
    elsif quote is null or quote not between 1 and 99999999999 or coalesce(minimum,quote)<>quote
      then perform private.fail('INVALID_PRICE'); end if;
    pricing:=case when j.basis='HOURLY' then 'HOURLY' else 'TOTAL' end;
    if pricing is distinct from body->>'basis' or j.currency is distinct from body->>'currency' then
      perform private.fail('PRICE_CHANGED'); end if;
    insert into private.applications(job_id,worker_id,capacity,covers,amount,minimum_amount,basis,note)
      values(j.id,actor,body->>'capacity',n,quote,coalesce(minimum,quote),pricing,info) returning * into a;
  else
    select * into a from private.applications x where x.id=aid for update;
    if not found or actor not in (j.owner_id,a.worker_id) then perform private.fail('UNAVAILABLE'); end if;
    if a.version is distinct from (body->>'version')::int then perform private.fail('STALE'); end if;
    if a.state<>'PENDING' or not private.is_open(j) then perform private.fail('CLOSED'); end if;
    if op='applications.withdraw' and actor=a.worker_id then
      update private.applications set state='WITHDRAWN',version=version+1,updated_at=now()
        where id=a.id returning * into a;
    elsif op='applications.decline' and actor=j.owner_id then
      update private.applications set state='DECLINED',version=version+1,updated_at=now()
        where id=a.id returning * into a;
    elsif op='applications.select' and actor=j.owner_id then
      if (body->>'taskVersion')::int is distinct from j.version then perform private.fail('STALE'); end if;
      if (body->'confirm') is distinct from 'true'::jsonb then perform private.fail('CONFIRM_REQUIRED'); end if;
      perform private.check_candidate(a.worker_id,j,a.capacity,a.covers);
      qty:=cardinality(j.free_slots);
      if quote is null or quote not between a.minimum_amount and a.amount or
        quote<>coalesce(private.slot_cost(j,j.free_slots[1:a.covers]),a.amount) then
        perform private.fail('PRICE_CHANGED');
      end if;
      insert into private.agreements(application_id,job_id,owner_id,worker_id,assigned_slots,amount,starts_at,ends_at)
        values(a.id,j.id,j.owner_id,a.worker_id,j.free_slots[1:a.covers],quote,
          case when j.time_kind='FIXED_WINDOW' then j.starts_at end,
          case when j.time_kind='FIXED_WINDOW' then j.ends_at end) returning * into g;
      insert into private.agreement_events(agreement_id,kind,actor) values(g.id,'SELECTED',actor);
      update private.jobs set free_slots=j.free_slots[a.covers+1:qty],
        state=case when a.covers=qty then 'FILLED' else 'OPEN' end,version=version+1,changed_at=now()
        where id=j.id returning version into changed;
      update private.applications set state='SELECTED',version=version+1,updated_at=now()
        where id=a.id returning * into a;
      perform private.expire_responses(j.id,qty-a.covers);
      perform private.signal(j.owner_id,'agreements',g.id);
      perform private.signal(a.worker_id,'agreements',g.id);
      return jsonb_build_object('id',g.id,'version',g.version,'taskVersion',changed);
    else perform private.fail('UNAVAILABLE');
    end if;
  end if;
  perform private.signal(j.owner_id,'tasks',j.id);
  perform private.signal(a.worker_id,'tasks',j.id);
  return jsonb_build_object('id',a.id,'version',a.version);
end $$;

create or replace function private.write_tasks(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare j private.jobs; target text;
begin
  if op='tasks.publish' then return jsonb_build_object('id',private.publish_job(actor,body)); end if;
  select * into j from private.jobs where owner_id=actor and id=(body->>'id')::uuid for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  if j.version is distinct from (body->>'version')::int then perform private.fail('STALE'); end if;
  if body->'confirm' is distinct from 'true'::jsonb then perform private.fail('CONFIRM_REQUIRED'); end if;
  if op='tasks.close' and private.is_open(j) and cardinality(j.free_slots)<j.people then
    target:=case when exists(select from private.agreements g where g.job_id=j.id and g.state not in ('DONE','CANCELLED'))
      then 'CLOSED' else 'FINISHED' end;
  elsif op='tasks.reopen' and j.state='CLOSED' and j.closes_at>clock_timestamp() and cardinality(j.free_slots)>0 then
    target:='OPEN';
  elsif op='tasks.cancel' and j.state in ('OPEN','CLOSED') then
    if exists(select from private.agreements g where g.job_id=j.id and g.state<>'CANCELLED')
      then perform private.fail('ACTIVE_AGREEMENTS'); end if;
    target:='CANCELLED';
  else perform private.fail('CLOSED');
  end if;
  update private.jobs set state=target,version=version+1,changed_at=now() where id=j.id;
  if target<>'OPEN' then perform private.expire_responses(j.id); end if;
  perform private.signal(actor,'tasks',j.id);
  return jsonb_build_object('id',j.id,'version',j.version+1);
end $$;

create or replace function private.read_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.read_account(actor,op,body);
    when 'media' then return private.read_media(actor,op,body);
    when 'drafts' then return private.read_drafts(actor,op,body);
    when 'work' then return private.read_work(actor,op,body);
    when 'tasks' then return private.read_tasks(actor,op,body);
    when 'applications' then return private.read_applications(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

create or replace function private.write_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.write_account(actor,op,body);
    when 'media' then return private.write_media(actor,op,body);
    when 'drafts' then return private.write_drafts(actor,op,body);
    when 'work' then return private.write_work(actor,op,body);
    when 'tasks' then return private.write_tasks(actor,op,body);
    when 'applications' then return private.write_applications(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

notify pgrst,'reload schema';
