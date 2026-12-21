-- A peer block is reversible and does not retire applications. An account
-- suspension is a platform action. Keep the existing account closure and
-- agreement rules independent, including the owner's access to their data.
create function private.market_peer_hidden(person_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.accounts a where a.id=$1 and a.status<>'ACTIVE')
$$;

create or replace function private.person(person_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select case when private.market_peer_hidden($1) then jsonb_build_object(
    'id',null,'name',null,'avatarId',null,'rating',null,'reviews',0) else private.active_person($1) end
$$;

create or replace function private.task_restricted(job_id uuid) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return private.restricted('TASK',$1) or exists(
    select from private.jobs j join private.accounts p on p.id=j.owner_id
      where j.id=$1 and p.status<>'ACTIVE');
end $$;

-- Never derive a right to select from an open listing alone. In particular,
-- the original offer stays retired if the owner later looks for a replacement.
-- This is a snapshot. Selection still takes all locks and validates the terms.
create or replace function private.application_view(actor uuid,a private.applications,j private.jobs,with_job boolean)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
  result jsonb:=private.application_view_core(actor,a,j,with_job);
  hidden boolean:=private.market_peer_hidden(case when actor=a.worker_id then j.owner_id else a.worker_id end);
  outcome text;
begin
  if hidden then
    if actor=a.worker_id then
      result:=result||jsonb_build_object('blocked',true,'task',null);
    else
      result:=result||jsonb_build_object('blocked',true,'worker',null,'note',null);
    end if;
  end if;
  outcome:=case
    when a.state in ('SELECTED','WITHDRAWN','DECLINED') then 'ENDED'
    when result->'blocked'='true'::jsonb or private.task_restricted(j.id) then 'UNAVAILABLE'
    when j.state='CANCELLED' then 'TASK_CANCELLED'
    when j.state='FILLED' then 'FILLED'
    when j.state='EXPIRED' or (j.state in ('OPEN','CLOSED') and j.closes_at<=now()) then 'EXPIRED'
    when j.state<>'OPEN' then 'CLOSED'
    when a.covers>cardinality(j.free_slots) then 'NOT_ENOUGH_PLACES'
    when a.state<>'PENDING' then 'ENDED'
    when (result->>'selectionAmount')::bigint between a.minimum_amount and a.amount
      and private.allowed(j.owner_id) and private.allowed(a.worker_id)
      and exists(select from private.accounts w join private.work_profiles p on p.user_id=w.id
        where w.id=a.worker_id and p.active and private.route_allowed(w.market,j,a.capacity))
      and (j.time_kind<>'FIXED_WINDOW' or not private.conflict(a.worker_id,j.starts_at,j.ends_at))
      then 'ELIGIBLE'
    else 'UNAVAILABLE'
  end;
  if a.state='PENDING' and outcome<>'ELIGIBLE' then
    result:=result||jsonb_build_object('selectionAmount',null);
  end if;
  return result||jsonb_build_object('selectionStatus',outcome);
end $$;

-- The two availability notices have no actor, name, reason, or new target.
-- Permit only an affected party to read their ended application, even when
-- the underlying listing is no longer public. Closure, blocks and a separate
-- moderation measure on that listing still take precedence.
create or replace function private.alert_target_allowed(recipient uuid,kind text,data jsonb) returns boolean
language sql stable set search_path = '' as $$
  select case when $2='APPLICATION' and not ($3?'actorId') then exists(
    select from private.applications a join private.jobs j on j.id=a.job_id
      where a.id=($3->>'applicationId')::uuid and j.id=($3->>'taskId')::uuid
        and $3-array['applicationId','taskId']='{}'::jsonb and a.state='EXPIRED'
        and $1 in (j.owner_id,a.worker_id) and not private.contact_restricted(j.owner_id,a.worker_id)
        and not private.closing(a.worker_id) and not private.closing(j.owner_id)
        and not private.restricted('TASK',j.id))
    else not private.closing($1) and not private.closing(($3->>'actorId')::uuid)
      and private.active_alert_target($1,$2,$3) end
$$;

create or replace function private.assign_alert_context() returns trigger language plpgsql set search_path = '' as $$
declare prior private.alert_events;
begin
  new.cue:=new.kind;
  new.message_group:=null;
  if new.kind='MESSAGE' then
    -- Messages are committed under the parent thread lock. Never group a
    -- notification with a different account, hidden post or already read row.
    select e.* into prior from private.alert_events e
      where e.recipient_id=new.recipient_id and e.kind='MESSAGE'
        and e.data->>'threadId'=new.data->>'threadId'
        and e.created_at between new.created_at-interval '45 seconds' and new.created_at
      order by e.created_at desc,e.id desc limit 1;
    if prior.id is not null and prior.read_at is null and private.alert_visible(prior) then
      new.message_group:=prior.message_group;
    end if;
    new.message_group:=coalesce(new.message_group,gen_random_uuid());
  elsif new.kind='AGREEMENT' then
    select x.kind into new.cue from private.agreement_events x join private.agreements g on g.id=x.agreement_id
      where g.id=(new.data->>'agreementId')::uuid and new.recipient_id in (g.owner_id,g.worker_id)
      order by x.id desc limit 1;
    if new.cue is null or new.cue not in ('SUBMITTED','CONFIRMED','AUTO_CONFIRMED','PROBLEM',
      'CANCEL_PROPOSED','CANCEL_ACCEPTED','CANCELLED','CANCEL_DECLINED','CANCEL_EXPIRED','CANCEL_RETRACTED')
      then new.cue:='AGREEMENT'; end if;
  elsif new.kind='APPLICATION' then
    -- Snapshot the transition, never relabel an earlier incoming application.
    select case
      when a.state='DECLINED' and a.worker_id=new.recipient_id then 'DECLINED'
      when a.state='WITHDRAWN' and j.owner_id=new.recipient_id then 'WITHDRAWN'
      when a.state='EXPIRED' and not (new.data?'actorId') and a.worker_id=new.recipient_id then 'TASK_UNAVAILABLE'
      when a.state='EXPIRED' and not (new.data?'actorId') and j.owner_id=new.recipient_id then 'APPLICATION_UNAVAILABLE'
      when a.state='EXPIRED' and j.state='CANCELLED' and a.worker_id=new.recipient_id then 'TASK_CANCELLED'
      else 'APPLICATION' end into new.cue
    from private.applications a join private.jobs j on j.id=a.job_id
      where a.id=(new.data->>'applicationId')::uuid and j.id=(new.data->>'taskId')::uuid;
    new.cue:=coalesce(new.cue,'APPLICATION');
  elsif new.kind='QUESTION' and exists(select from private.task_questions q
      where q.id=(new.data->>'questionId')::uuid and q.author_id=new.recipient_id and q.answer is not null) then
    new.cue:='ANSWER';
  end if;
  return new;
end $$;

alter function private.alert_push_relevant(private.alert_events) rename to original_push_relevance;
create function private.alert_push_relevant(e private.alert_events) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  if e.kind='APPLICATION' and e.cue in ('TASK_UNAVAILABLE','APPLICATION_UNAVAILABLE') then
    return exists(select from private.applications a join private.jobs j on j.id=a.job_id
      where a.id=(e.data->>'applicationId')::uuid and j.id=(e.data->>'taskId')::uuid
        and a.state='EXPIRED' and j.closes_at>now()
        and ((e.cue='TASK_UNAVAILABLE' and e.recipient_id=a.worker_id and j.state='CLOSED')
          or (e.cue='APPLICATION_UNAVAILABLE' and e.recipient_id=j.owner_id and private.is_open(j))));
  end if;
  return private.original_push_relevance(e);
end $$;

-- Only a trusted account transition can reach this trigger. Use the same
-- barrier as account closure and selection. Never wait with an account row
-- locked behind an in-flight write that might itself need the account row.
create function private.suspend_market_activity() returns trigger language plpgsql set search_path = '' as $$
declare j private.jobs; offer record; peer uuid; cutoff timestamptz:=clock_timestamp();
begin
  if not pg_try_advisory_xact_lock(hashtextextended(new.id::text,477)) then
    perform private.fail('ACCOUNT_CHANGED');
  end if;
  -- Retire outstanding dispatch work as well as preventing fresh matches.
  update private.publication_matches m set processed_at=cutoff
    where m.processed_at is null and m.user_id=new.id;
  -- Lock parent jobs first, as in apply, selection and cancellation.
  for j in select q.* from private.jobs q join (
      select x.id from private.jobs x where x.owner_id=new.id and x.state='OPEN' and x.closes_at>cutoff
      union select a.job_id from private.applications a where a.worker_id=new.id and a.state='PENDING'
    ) as affected on affected.id=q.id order by q.id for update of q
  loop
    if j.owner_id=new.id then
      update private.jobs set state='CLOSED',version=version+1,changed_at=cutoff where id=j.id;
      update private.publication_matches m set processed_at=cutoff
        where m.job_id=j.id and m.processed_at is null;
    end if;
    for offer in
      update private.applications a set state='EXPIRED',version=version+1,updated_at=cutoff
        where a.job_id=j.id and a.state='PENDING' and (j.owner_id=new.id or a.worker_id=new.id)
        returning a.id,a.worker_id,a.covers
    loop
      peer:=case when j.owner_id=new.id then offer.worker_id else j.owner_id end;
      if j.state='OPEN' and j.closes_at>cutoff and cardinality(j.free_slots)>=offer.covers
        and not private.restricted('TASK',j.id) and not private.contact_restricted(new.id,peer) then
        perform private.notify(peer,'APPLICATION',jsonb_build_object('taskId',j.id,'applicationId',offer.id),
          'availability:'||offer.id);
      end if;
      perform private.signal(peer,'tasks');
    end loop;
  end loop;
  -- Refresh the remaining participant's view, without touching a contract,
  -- its clock, the outcome or the participants' reputations.
  for peer in
    select g.worker_id from private.agreements g where g.owner_id=new.id and g.state not in ('CANCELLED','DONE')
    union select g.owner_id from private.agreements g where g.worker_id=new.id and g.state not in ('CANCELLED','DONE')
    order by 1
  loop
    perform private.signal(peer,'agreements');
  end loop;
  perform private.signal(new.id,'account');
  return new;
end $$;
create trigger suspend_market_activity after update of status on private.accounts
  for each row when (old.status='ACTIVE' and new.status='SUSPENDED')
  execute function private.suspend_market_activity();

revoke all on function private.market_peer_hidden(uuid),private.suspend_market_activity(),
  private.alert_push_relevant(private.alert_events),private.original_push_relevance(private.alert_events)
  from public,anon,authenticated,service_role;
