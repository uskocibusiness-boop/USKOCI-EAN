-- An application accepts a range for its own number of places. Cancellation
-- may return a more expensive place ahead of the places that still fit.
-- Free IDs are sorted at publication and on return. TOTAL pays base+1 for
-- the first remainder IDs and base for all others. Sliding a fixed-size
-- window therefore loses zero or one minor unit per step, visiting every
-- feasible sum from the highest to the lowest, even with gaps in the IDs.
-- Most requests still take the first window. There are at most 50.
create function private.selection_slots(j private.jobs,a private.applications)
returns table(slot_ids integer[],amount bigint)
language plpgsql immutable strict rows 1 set search_path = '' as $$
begin
  if j.id<>a.job_id or a.covers>cardinality(j.free_slots) then return; end if;
  for pos in 1..(cardinality(j.free_slots)-a.covers+1) loop
    slot_ids:=j.free_slots[pos:pos+a.covers-1];
    amount:=case when j.price_mode='OFFERS' then a.amount else private.slot_cost(j,slot_ids) end;
    if amount between a.minimum_amount and a.amount then
      return next;
      return;
    end if;
    exit when amount<a.minimum_amount or j.basis is distinct from 'TOTAL';
  end loop;
end $$;
revoke all on function private.selection_slots(private.jobs,private.applications)
  from public,anon,authenticated,service_role;

create or replace function private.application_view_core(actor uuid,a private.applications,j private.jobs,with_job boolean) returns jsonb
language plpgsql stable set search_path = '' as $$
declare g private.agreements; blocked boolean:=private.contact_restricted(j.owner_id,a.worker_id);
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
      when a.state='PENDING' and private.is_open(j) then
        (select p.amount from private.selection_slots(j,a) p) end,
    'task',case when with_job and not blocked then private.job_card(actor,j) end
  );
end $$;

create or replace function private.write_application_state(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  j private.jobs;
  a private.applications;
  g private.agreements;
  n integer:=(body->>'covers')::int;
  quote bigint:=(body->>'amount')::bigint;
  minimum bigint:=(body->>'minimum')::bigint;
  qty integer;
  chosen integer[];
  chosen_price bigint;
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
      select p.slot_ids,p.amount into chosen,chosen_price from private.selection_slots(j,a) p;
      if not found or quote is distinct from chosen_price then
        perform private.fail('PRICE_CHANGED');
      end if;
      insert into private.agreements(application_id,job_id,owner_id,worker_id,assigned_slots,amount,starts_at,ends_at)
        values(a.id,j.id,j.owner_id,a.worker_id,chosen,quote,
          case when j.time_kind='FIXED_WINDOW' then j.starts_at end,
          case when j.time_kind='FIXED_WINDOW' then j.ends_at end) returning * into g;
      insert into private.agreement_events(agreement_id,kind,actor) values(g.id,'SELECTED',actor);
      update private.jobs set free_slots=array(
          select s.id from unnest(j.free_slots) s(id) where not (s.id=any(chosen)) order by s.id),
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
