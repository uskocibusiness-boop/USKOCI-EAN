-- A worker may submit a fresh application after withdrawing their own.
-- The original row keeps its price, declaration, note, conversation and alerts.
-- A new explicit applications.apply uses the existing commit receipt, checks,
-- independent thread and notification triggers. Discovery and matching continue
-- to consider the entire history. No job, message or alert is replayed here.

-- Install the replacement invariant before removing the original one. Keep
-- the full job/worker prefix for historical lookups and match exclusions.
create unique index applications_one_nonwithdrawn
  on private.applications(job_id,worker_id) where state<>'WITHDRAWN';
create index applications_pair_history
  on private.applications(job_id,worker_id,state,applied_at desc,id desc);
alter table private.applications drop constraint applications_job_id_worker_id_key;

create or replace function private.job_card(actor uuid,j private.jobs,with_applicants boolean) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  hidden boolean:=private.task_restricted(j.id);
  live boolean:=j.state='OPEN' and j.closes_at>now() and cardinality(j.free_slots)>0 and not hidden;
  pending_count bigint;
  first_workers uuid[];
  preview jsonb:='{}';
begin
  if actor=j.owner_id then
    pending_count:=0;
    if live then
      -- The same queue as applications.list (firstSubmitted). A team is
      -- one application. Do not sort the queue on other reads of the card.
      select count(*),
        (array_agg(a.worker_id order by a.applied_at,a.id) filter (where with_applicants))[1:3]
        into pending_count,first_workers
        from private.applications a
        where a.job_id=j.id and a.state='PENDING'
          and not private.contact_restricted(actor,a.worker_id) and not private.closing(a.worker_id);
      if first_workers is not null then
        -- Do not send names, user IDs or URLs. Keep redacted people in
        -- order. Images still require a live, authorized media.get read.
        select jsonb_build_object('pendingApplicants',jsonb_agg(jsonb_build_object(
          'initial',left(btrim(p.display_name),1),
          'avatarId',case when m.id is not null and private.media_visible(actor,m.id) then m.id end
        ) order by w.position)) into preview
        from unnest(first_workers) with ordinality w(worker_id,position)
        left join private.accounts p on p.id=w.worker_id and p.status='ACTIVE'
          and not private.profile_restricted(p.id)
        left join private.media m on m.id=p.avatar_id and m.owner_id=p.id and m.kind='AVATAR'
          and m.state='ATTACHED' and m.bytes<=131072;
      end if;
    end if;
  end if;
  return preview || jsonb_build_object(
    'id',j.id,'version',j.version,'mine',j.owner_id=actor,'owner',private.person(j.owner_id),
    'title',case when hidden then '…' else j.title end,
    'restricted',hidden,'market',j.market,'mode',j.mode,
    'places',case when hidden then '[]'::jsonb else private.job_locations(j.id) end,
    'people',j.people,'free',cardinality(j.free_slots),
    'priceMode',j.price_mode,'amount',j.price_minor,'basis',j.basis,'currency',j.currency,
    'zone',j.zone,'timeKind',j.time_kind,'startsAt',j.starts_at,'endsAt',j.ends_at,
    'durationMinutes',j.duration_minutes,'publishedAt',j.published_at,'closesAt',case when isfinite(j.closes_at) then j.closes_at end,
    'state',case when j.state='OPEN' and not live then 'EXPIRED' else j.state end,
    'pending',pending_count,
    -- A non-withdrawn outcome always wins, including a decline or an expiry.
    -- A live job with only withdrawals behaves like an unsubmitted job.
    'applied',coalesce(
      (select a.state from private.applications a
        where a.job_id=j.id and a.worker_id=actor and a.state<>'WITHDRAWN'),
      case when not live and exists(
        select from private.applications a
        where a.job_id=j.id and a.worker_id=actor and a.state='WITHDRAWN'
      ) then 'WITHDRAWN' end));
end $$;

create or replace function private.job_summary(actor uuid,j private.jobs) returns jsonb
language plpgsql stable set search_path = '' as $$
declare card jsonb;
begin
  if j.id is null or not private.visible_job(actor,j) then perform private.fail('UNAVAILABLE'); end if;
  card:=private.job_card(actor,j);
  return card||jsonb_build_object(
    'description',j.description,'mediaIds',j.media_ids,'handoff',j.handoff,
    'service',(select jsonb_build_object('id',id,'label',label) from private.services where id=j.service_id),
    'exactPlaces',case when actor=j.owner_id then private.job_locations(j.id,true) end,
    'slotPrices',case when j.price_mode='MY_PRICE' and private.is_open(j)
      then (select jsonb_agg(private.slot_cost(j,j.free_slots[1:n]) order by n)
        from generate_series(1,cardinality(j.free_slots)) n) end,
    'capacities',(select coalesce(jsonb_agg(c),'[]') from private.accounts a
      cross join unnest(array['PRIVATE','BUSINESS']) c where a.id=actor and private.route_allowed(a.market,j,c)),
    'workActive',exists(select from private.work_profiles p where p.user_id=actor and p.active),
    'agreementId',(select g.id from private.agreements g where g.job_id=j.id and g.worker_id=actor),
    'agreementCount',case when j.owner_id=actor then (select count(*) from private.agreements g where g.job_id=j.id) end,
    -- Preserve the legacy client contract. A null applied status has no
    -- current application ID. History links still resolve the original ID.
    'applicationId',(select a.id from private.applications a
      where a.job_id=j.id and a.worker_id=actor and a.state=(card->>'applied')
      order by a.applied_at desc,a.id desc limit 1)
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
    -- The existing job lock serializes this check with selection, withdrawal
    -- and closure. A previous agreement remains final even after cancellation.
    if exists(select from private.applications x
               where x.job_id=j.id and x.worker_id=actor and x.state<>'WITHDRAWN')
      or exists(select from private.agreements prior
                where prior.job_id=j.id and prior.worker_id=actor)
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
      values(j.id,actor,body->>'capacity',n,quote,coalesce(minimum,quote),pricing,info)
      on conflict (job_id,worker_id) where state<>'WITHDRAWN' do nothing
      returning * into a;
    if not found then perform private.fail('ALREADY_APPLIED'); end if;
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

create or replace function private.rs_thread_due(t private.threads,j private.jobs) returns boolean
language plpgsql stable strict set search_path='' as $$
declare a private.applications; ended timestamptz; cutoff timestamptz:=transaction_timestamp()-interval '720 hours';
begin
  if j.market<>'RS' or t.job_id<>j.id then return false; end if;
  if t.application_id is null then
    ended:=private.rs_job_end(j);
  else
    select * into a from private.applications where id=t.application_id and job_id=j.id;
    if not found then return false; end if;
    if a.state in ('WITHDRAWN','DECLINED','EXPIRED') then
      return a.applied_at<=cutoff and (a.state='EXPIRED' or a.updated_at<=cutoff)
        and coalesce(t.last_at<=cutoff,t.last_position=0) and private.rs_unselected_due(j)
        -- A direct reference is always protected. Only a withdrawn attempt
        -- can have a different, verified selection for the same pair.
        and not exists(
          select from private.agreements g
          where g.application_id=a.id
            or (g.job_id=j.id and g.worker_id=a.worker_id and (
              a.state<>'WITHDRAWN' or g.owner_id is distinct from j.owner_id
              or not exists(
                select from private.applications chosen
                where chosen.id=g.application_id and chosen.id<>a.id
                  and chosen.job_id=j.id and chosen.worker_id=a.worker_id
                  and chosen.state='SELECTED'
              )
            ))
        );
    end if;
    if a.state<>'SELECTED' then return false; end if;
    select private.rs_agreement_end(g) into ended from private.agreements g
      where g.application_id=a.id and g.job_id=j.id and g.worker_id=a.worker_id and g.owner_id=j.owner_id;
  end if;
  return t.last_position>0 and ended is not null and t.last_at is not null and t.last_at<=ended
    and private.rs_year_after(ended)<=transaction_timestamp();
end $$;

-- The alert_push_relevant wrapper delegates this cue to the original helper.
create or replace function private.original_push_relevance(e private.alert_events) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  if e.kind='APPLICATION' and e.cue in ('WITHDRAWN','TASK_CANCELLED') then
    -- Cancellation itself is the reason to notify this applicant. It must
    -- not make a stale match, offer or earlier application deliverable.
    return exists(select from private.applications a join private.jobs j on j.id=a.job_id
      where a.id=(e.data->>'applicationId')::uuid and j.id=(e.data->>'taskId')::uuid
        and ((e.cue='WITHDRAWN' and a.state='WITHDRAWN' and e.recipient_id=j.owner_id
          and a.worker_id=(e.data->>'actorId')::uuid and private.is_open(j)
          -- A live replacement supersedes only the delayed withdrawal push.
          and not exists(select from private.applications replacement
            where replacement.job_id=a.job_id and replacement.worker_id=a.worker_id
              and replacement.id<>a.id and replacement.state in ('PENDING','SELECTED')))
        or (e.cue='TASK_CANCELLED' and j.state='CANCELLED' and a.state='EXPIRED'
          and e.recipient_id=a.worker_id and j.owner_id=(e.data->>'actorId')::uuid)));
  elsif e.kind in ('APPLICATION','OFFER') then
    return exists(select from private.applications a join private.jobs j on j.id=a.job_id
      where a.id=(e.data->>'applicationId')::uuid and j.id=(e.data->>'taskId')::uuid
        and j.state not in ('CANCELLED','FINISHED') and j.closes_at>now()
        and ((a.state='PENDING' and e.recipient_id=j.owner_id and private.is_open(j))
          or (a.state='DECLINED' and e.recipient_id=a.worker_id)));
  elsif e.kind='SELECTION' then
    return exists(select from private.agreements g join private.jobs j on j.id=g.job_id
      where g.id=(e.data->>'agreementId')::uuid and e.recipient_id=g.worker_id and g.state='ACTIVE'
        and j.state not in ('CANCELLED','FINISHED'));
  elsif e.kind='TASK_MATCH' then
    return exists(select from private.jobs j where j.id=(e.data->>'taskId')::uuid and private.is_open(j)
      and (j.time_kind<>'FIXED_WINDOW' or not private.conflict(e.recipient_id,j.starts_at,j.ends_at)));
  end if;
  return true;
end $$;
