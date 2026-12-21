-- Keep the existing APPLICATION route, preference and per-device privacy.
-- Older clients open the same authorised application even for an unknown cue.
create or replace function private.application_alert() returns trigger
language plpgsql set search_path = '' as $$
declare j private.jobs; g private.agreements; who uuid; sender uuid; event text;
begin
  select * into j from private.jobs where id=new.job_id;
  if new.state='PENDING' then
    event:=case when j.price_mode='OFFERS' then 'OFFER' else 'APPLICATION' end;
    sender:=new.worker_id;
    who:=j.owner_id;
  elsif new.state='SELECTED' then
    select * into g from private.agreements where application_id=new.id;
    perform private.notify(new.worker_id,'SELECTION',jsonb_build_object('actorId',j.owner_id,
      'taskId',j.id,'agreementId',g.id),'selection:'||g.id);
    return new;
  elsif new.state='DECLINED' then
    event:='APPLICATION';
    who:=new.worker_id;
    sender:=j.owner_id;
  elsif tg_op='UPDATE' and old.state='PENDING' and new.state in ('WITHDRAWN','EXPIRED') then
    -- Only a still actionable application. Closing an account, moderation,
    -- a filled search and ordinary expiry are not a user's cancellation.
    if j.closes_at<=now() or cardinality(j.free_slots)<old.covers
      or not private.allowed(j.owner_id) or not private.allowed(new.worker_id)
      or private.contact_restricted(j.owner_id,new.worker_id) or private.task_restricted(j.id)
      then return new; end if;
    event:='APPLICATION';
    if new.state='WITHDRAWN' and private.is_open(j) then
      who:=j.owner_id;
      sender:=new.worker_id;
    elsif new.state='EXPIRED' and j.state='CANCELLED' then
      -- tasks.cancel updates the job before expiring pending applications.
      -- Selected applicants receive agreement events instead.
      who:=new.worker_id;
      sender:=j.owner_id;
    else return new;
    end if;
  else return new;
  end if;
  perform private.notify(who,event,jsonb_build_object('taskId',new.job_id,'applicationId',new.id,
    'actorId',sender),'application:'||new.id||':'||new.state);
  return new;
end $$;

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

create or replace function private.alert_push_relevant(e private.alert_events) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  if e.kind='APPLICATION' and e.cue in ('WITHDRAWN','TASK_CANCELLED') then
    -- Cancellation itself is the reason to notify this applicant. It must
    -- not make a stale match, offer or earlier application deliverable.
    return exists(select from private.applications a join private.jobs j on j.id=a.job_id
      where a.id=(e.data->>'applicationId')::uuid and j.id=(e.data->>'taskId')::uuid
        and ((e.cue='WITHDRAWN' and a.state='WITHDRAWN' and e.recipient_id=j.owner_id
          and a.worker_id=(e.data->>'actorId')::uuid and private.is_open(j))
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
