-- The owner and the joining/leaving worker already receive their own
-- agreement signals. Refresh the other active workers too: hasGroup, the
-- member list and writability can change without a single new message.
-- No names, other people's IDs, content, alerts or push notifications.
create function private.refresh_group_members(changed private.agreements) returns void
language plpgsql set search_path = '' as $$
declare peers uuid[]; member record;
begin
  select array_agg(g.worker_id) into peers
    from private.agreements g
    where g.job_id=changed.job_id and g.id<>changed.id and g.state not in ('DONE','CANCELLED')
      and private.allowed(g.worker_id) and not private.contact_restricted(g.owner_id,g.worker_id);
  if peers is null then return; end if;

  -- The job lock serializes membership changes and chat writes on this job.
  -- For overlapping groups lock existing revision rows in a common order,
  -- including the two direct participants whose own signals follow.
  perform 1 from public.changes c
    where c.user_id=any(peers||array[changed.owner_id,changed.worker_id])
    order by c.user_id for no key update;
  for member in select g.worker_id,g.id from private.agreements g
      where g.job_id=changed.job_id and g.worker_id=any(peers)
      order by g.worker_id loop
    perform private.signal(member.worker_id,'agreements',member.id);
  end loop;
end $$;
revoke all on function private.refresh_group_members(private.agreements)
  from public,anon,authenticated,service_role;

create or replace function private.open_contact() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_table_name='applications' then
    insert into private.threads(id,job_id,application_id) values(new.id,new.job_id,new.id);
  elsif tg_table_name='agreements' then
    insert into private.threads(id,job_id) values(new.job_id,new.job_id) on conflict do nothing;
    if new.state not in ('DONE','CANCELLED') then
      perform private.refresh_group_members(new);
    end if;
  end if;
  return new;
end $$;

create or replace function private.transition_agreement(actor uuid,action text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  target uuid:=(body->>'id')::uuid;
  jid uuid; g private.agreements; j private.jobs;
  detail text:=nullif(btrim(regexp_replace(body->>'detail','[[:space:]]+',' ','g')),'');
  peer uuid; owner boolean; connected boolean;
  event text; instant timestamptz; score integer;
  runner boolean:=actor is null;
  event_data jsonb; recipient uuid;
begin
  select x.job_id into jid from private.agreements x where x.id=target and (runner or actor in (x.owner_id,x.worker_id));
  if not found then perform private.fail('UNAVAILABLE'); end if;
  select * into j from private.jobs where id=jid for update;
  select * into g from private.agreements where id=target for update;
  perform private.lock_pair(g.owner_id,g.worker_id);
  perform private.lock_schedule(g.worker_id);
  instant:=clock_timestamp();
  if not runner then
    if (body->>'version')::integer is distinct from g.version then perform private.fail('STALE'); end if;
    if (body->'confirm') is distinct from 'true'::jsonb then perform private.fail('CONFIRM_REQUIRED'); end if;
    if length(detail)>1500 then perform private.fail('INVALID_DETAIL'); end if;
    perform private.throttle(actor,'agreement',100,3600);
    owner:=actor=g.owner_id;
    peer:=case when owner then g.worker_id else g.owner_id end;
    connected:=private.allowed(peer) and not private.contact_restricted(g.owner_id,g.worker_id);
  elsif action<>'tick' then perform private.fail('UNAVAILABLE');
  end if;
  if runner then
    if g.state='AWAITING' and g.problem_at is null and g.due_at<=instant then
      g.state:='DONE'; g.done_at:=instant; g.auto_done:=true; g.due_at:=null;
      event:='AUTO_CONFIRMED';
    elsif g.state='CANCEL_PENDING' and g.cancel_until<=instant then
      g.state:=g.prior_state;
      event:='CANCEL_EXPIRED';
    else return jsonb_build_object('id',g.id,'changed',false);
    end if;
  elsif action='review' then
    if g.state<>'DONE' or g.done_at+interval '336 hours'<=instant or not connected then
      perform private.fail('REVIEW_CLOSED'); end if;
    score:=(body->>'score')::integer;
    if score is null or score not between 1 and 5 or length(detail)>800 then perform private.fail('INVALID_REVIEW'); end if;
    perform private.assert_public(detail,'RATING');
    insert into private.reviews(agreement_id,author_id,recipient_id,score,comment)
      values(g.id,actor,peer,score,detail) on conflict do nothing;
    if not found then perform private.fail('ALREADY_REVIEWED'); end if;
    -- No hint as to whether the other side has rated until publication.
    perform private.signal(actor,'agreements',g.id);
    if exists(select from private.reviews r where r.agreement_id=g.id and private.review_public(r)) then
      foreach recipient in array array[g.owner_id,g.worker_id] loop
        perform private.notify(recipient,'REVIEW',jsonb_build_object('agreementId',g.id,'taskId',g.job_id),'reviews:'||g.id);
      end loop;
      perform private.signal(peer,'agreements',g.id);
    end if;
    return jsonb_build_object('id',g.id,'version',g.version,'reviewed',true);
  elsif g.state in ('DONE','CANCELLED') then perform private.fail('CLOSED');
  elsif action='submit' and not owner and g.state in ('ACTIVE','PROBLEM') then
    g.state:='AWAITING'; g.submitted_at:=instant;
    g.due_at:=case when g.problem_at is null then greatest(instant,g.starts_at,j.starts_at)+interval '48 hours' end;
    event:='SUBMITTED';
  elsif action='confirm' and owner and g.state='AWAITING' then
    g.state:='DONE'; g.done_at:=instant; g.due_at:=null;
    event:='CONFIRMED';
  elsif action='object' and (g.state='ACTIVE' or (g.state='AWAITING' and owner)) then
    if detail is null then perform private.fail('DETAIL_REQUIRED'); end if;
    g.state:='PROBLEM'; g.problem_at:=coalesce(g.problem_at,instant); g.due_at:=null;
    event:='PROBLEM';
  elsif action='propose' and g.state in ('ACTIVE','PROBLEM') and connected then
    g.prior_state:=g.state; g.state:='CANCEL_PENDING'; g.cancel_at:=instant;
    g.cancel_by:=actor; g.cancel_until:=instant+interval '48 hours';
    event:='CANCEL_PROPOSED';
  elsif g.state='CANCEL_PENDING' and g.cancel_until>instant and
      ((action='retract' and actor=g.cancel_by) or (action in ('accept','decline') and actor<>g.cancel_by)) then
    if action='accept' and not connected then perform private.fail('UNAVAILABLE'); end if;
    g.state:=case when action='accept' then 'CANCELLED' else g.prior_state end;
    event:=case action when 'accept' then 'CANCEL_ACCEPTED' when 'decline' then 'CANCEL_DECLINED' else 'CANCEL_RETRACTED' end;
  elsif action='cancel' and (g.state<>'AWAITING' or not owner) then
    if detail is null then perform private.fail('DETAIL_REQUIRED'); end if;
    g.state:='CANCELLED'; g.due_at:=null;
    event:='CANCELLED';
  else perform private.fail('UNAVAILABLE');
  end if;
  if g.state<>'CANCEL_PENDING' then
    g.cancel_by:=null; g.cancel_at:=null; g.cancel_until:=null; g.prior_state:=null;
  end if;
  if action not in ('submit','object','cancel','propose') then detail:=null; end if;
  update private.agreements set version=g.version+1,state=g.state,submitted_at=g.submitted_at,due_at=g.due_at,
    problem_at=g.problem_at,done_at=g.done_at,auto_done=g.auto_done,prior_state=g.prior_state,cancel_by=g.cancel_by,
    cancel_at=g.cancel_at,cancel_until=g.cancel_until,updated_at=instant where id=g.id returning * into g;
  insert into private.agreement_events(agreement_id,kind,actor,detail,created_at,private_detail)
    values(g.id,event,actor,detail,instant,not coalesce(connected,false)
      or (detail is not null and (body->'shareDetail') is distinct from 'true'::jsonb));
  if g.state in ('CANCELLED','DONE') then
    perform private.settle_job(j,g);
    perform private.refresh_group_members(g);
  end if;
  event_data:=jsonb_build_object('agreementId',g.id,'taskId',g.job_id);
  if not runner then event_data:=event_data||jsonb_build_object('actorId',actor); end if;
  foreach recipient in array array[g.owner_id,g.worker_id] loop
    if runner or (recipient=peer and connected) then
      perform private.notify(recipient,'AGREEMENT',event_data,'agreement:'||g.id||':'||g.version);
    end if;
    perform private.signal(recipient,'agreements',g.id);
  end loop;
  return jsonb_build_object('id',g.id,'version',g.version,'state',g.state,'changed',true);
end $$;
