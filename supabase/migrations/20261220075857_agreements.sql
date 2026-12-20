-- A worker submits only their share. The first objection is permanent
-- evidence that the two participants must explicitly resolve this agreement.
create function private.contact_restricted(owner_id uuid, worker_id uuid)
returns boolean language sql stable set search_path = '' as $$
  select private.is_blocked(owner_id,worker_id)
$$;
create function private.profile_restricted(person_id uuid)
returns boolean language sql stable set search_path = '' as $$
  select not private.allowed(person_id)
$$;
alter table private.agreement_events add column private_detail boolean not null default false;
alter table private.agreements add constraint completion_clock check (
  (due_at is null or (state='AWAITING' and submitted_at is not null and due_at>=submitted_at))
  and (state<>'AWAITING' or submitted_at is not null)
  and (state<>'PROBLEM' or problem_at is not null)
  and (not auto_done or (state='DONE' and submitted_at is not null))
  and (state='CANCEL_PENDING')=(prior_state is not null)
  and (state='CANCEL_PENDING')=(cancel_by is not null)
);
create index agreements_by_job on private.agreements(job_id,updated_at desc,id desc);
create index open_review_window on private.agreements(done_at,id) where state='DONE';

create function private.agreement_view(actor uuid,g private.agreements,j private.jobs,details boolean default false)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
  owner boolean:=actor=g.owner_id;
  person_id uuid:=case when owner then g.worker_id else g.owner_id end;
  a private.applications;
  restricted boolean:=private.contact_restricted(g.owner_id,g.worker_id) or not private.allowed(person_id);
  task jsonb;
  item jsonb;
  reviewed boolean;
begin
  if g.id is null or j.id is distinct from g.job_id or actor not in (g.owner_id,g.worker_id)
    then perform private.fail('UNAVAILABLE'); end if;
  task:=private.job_card(actor,j);
  if restricted and not owner then
    task:=task||jsonb_build_object('owner',jsonb_build_object('id',null,'name',null,'avatarId',null,
      'rating',null,'reviews',0),'title','…','places','[]'::jsonb,'restricted',true);
  end if;
  select * into a from private.applications where id=g.application_id;
  reviewed:=g.state='DONE' and exists(select from private.reviews r where r.agreement_id=g.id and r.author_id=actor);
  item:=jsonb_build_object('id',g.id,'version',g.version,'taskId',g.job_id,'applicationId',g.application_id,
    'person',case when not restricted then private.person(person_id) end,
    'owner',owner,'state',g.state,'updatedAt',g.updated_at,'agreedAt',g.agreed_at,
    'restricted',restricted,'covers',a.covers,'capacity',a.capacity,'amount',g.amount,'basis',a.basis,
    'currency',j.currency,'task',task,'submittedAt',g.submitted_at,'dueAt',g.due_at,'problemAt',g.problem_at,
    'doneAt',g.done_at,'autoDone',g.auto_done,'cancelByMe',g.cancel_by=actor,'cancelUntil',g.cancel_until,
    'reviewed',reviewed,'reviewUntil',g.done_at+interval '336 hours',
    'mayReview',coalesce(g.state='DONE' and g.done_at+interval '336 hours'>now() and not reviewed and not restricted,false));
  if not details then return item; end if;
  return item||jsonb_build_object(
    'description',case when not coalesce((task->>'restricted')::boolean,false) then j.description end,
    'mediaIds',case when not restricted and not coalesce((task->>'restricted')::boolean,false) then j.media_ids else '{}'::uuid[] end,
    'exactPlaces',case when j.mode='ON_SITE' and not restricted and g.state not in ('DONE','CANCELLED')
      and not coalesce((task->>'restricted')::boolean,false) then private.job_locations(g.job_id,true) end,
    'hasGroup',not restricted and exists(select from private.threads t where t.id=j.id and private.can_chat(actor,t,false)),
    'canMessage',not restricted and exists(select from private.threads t where t.id=a.id and private.can_chat(actor,t,true)),
    'events',(select coalesce(jsonb_agg(jsonb_build_object('kind',e.kind,'mine',e.actor=agreement_view.actor,'at',e.created_at,
      'detail',case when e.actor=agreement_view.actor or (not restricted and not e.private_detail) then e.detail end) order by e.id),'[]')
      from (select * from private.agreement_events x where x.agreement_id=g.id order by x.id desc limit 50) e),
    'reviews',(select coalesce(jsonb_agg(jsonb_build_object('mine',r.author_id=actor,'score',r.score,'comment',r.comment,
      'published',private.review_public(r),'at',r.created_at) order by r.created_at),'[]')
      from private.reviews r where r.agreement_id=g.id and (r.author_id=actor or (not restricted and private.review_public(r)))))
  ;
end $$;

create function private.read_agreements(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  g private.agreements;
  j private.jobs;
  target uuid:=(body->>'id')::uuid;
  jid uuid:=(body->>'taskId')::uuid;
  prior_at timestamptz:=(body->>'before')::timestamptz;
  prior_id uuid:=(body->>'beforeId')::uuid;
  current_only boolean:=coalesce((body->>'active')::boolean,true);
  page integer:=greatest(1,least(25,coalesce((body->>'limit')::int,25)));
  term text:=left(trim(coalesce(body->>'query','')),100);
  role_filter text:=body->>'role';
begin
  if op='agreements.get' then
    select * into g from private.agreements where id=target and actor in (owner_id,worker_id);
    if not found then perform private.fail('UNAVAILABLE'); end if;
    select * into j from private.jobs where id=g.job_id;
    return private.agreement_view(actor,g,j,true);
  elsif op='agreements.list' then
    if jid is not null and not exists(select from private.jobs z where z.id=jid and z.owner_id=actor)
      then perform private.fail('UNAVAILABLE'); end if;
    return coalesce((select jsonb_agg(private.agreement_view(actor,p,z) order by p.updated_at desc,p.id desc)
      from (select x.* from private.agreements x where actor in (x.owner_id,x.worker_id)
        and case when jid is not null then x.job_id=jid else (x.state not in ('DONE','CANCELLED'))=current_only end
        and (role_filter is null or (role_filter='OWNER' and actor=x.owner_id) or (role_filter='WORKER' and actor=x.worker_id))
        and (prior_at is null or (x.updated_at,x.id)<(prior_at,prior_id))
        and (term='' or exists(select from private.jobs y where y.id=x.job_id and
          (((x.owner_id=actor or not private.contact_restricted(x.owner_id,x.worker_id)) and strpos(lower(private.job_card(actor,y)->>'title'),lower(term))>0)
           or (not private.contact_restricted(x.owner_id,x.worker_id)
             and strpos(lower(private.person(case when x.worker_id=actor then x.owner_id else x.worker_id end)->>'name'),lower(term))>0))))
        order by x.updated_at desc,x.id desc limit page) p join private.jobs z on z.id=p.job_id),'[]');
  elsif op='agreements.earnings' then
    return (with works as materialized (
        select x.id,x.agreed_at,x.done_at,x.job_id,x.amount,b.basis,b.covers,z.currency,
          case when current_only then x.agreed_at else x.done_at end sorted
        from private.agreements x join private.applications b on b.id=x.application_id
          join private.jobs z on z.id=x.job_id
        where x.worker_id=actor and case when current_only then x.state not in ('DONE','CANCELLED') else x.state='DONE' end),
      lines as (select * from works w where prior_at is null or (w.sorted,w.id)<(prior_at,prior_id)
        order by sorted desc,id desc limit page),
      sums as (select currency,count(*) n,count(*) filter(where basis='HOURLY') rates,
        coalesce(sum(amount) filter(where basis='TOTAL'),0) minor from works group by currency)
      select jsonb_build_object('items',coalesce((select jsonb_agg(jsonb_build_object(
          'id',l.id,'title',case when private.contact_restricted(actor,z.owner_id) then '…' else private.job_card(actor,z)->>'title' end,'createdAt',l.agreed_at,'doneAt',l.done_at,
          'currency',l.currency,'amount',l.amount,'basis',l.basis,'covers',l.covers) order by l.sorted desc,l.id desc)
          from lines l join private.jobs z on z.id=l.job_id),'[]'),
        'totals',coalesce((select jsonb_agg(jsonb_build_object('currency',v.currency,'minor',v.minor,
          'count',v.n,'hourlyCount',v.rates) order by v.currency) from sums v),'[]')));
  elsif op='agreements.reviews' then
    if target is null or not private.allowed(target) or private.profile_restricted(target) or private.contact_restricted(actor,target) then perform private.fail('UNAVAILABLE'); end if;
    return jsonb_build_object('person',private.person(target),'items',coalesce((select jsonb_agg(
        jsonb_build_object('agreementId',r.agreement_id,'author',private.person(r.author_id),
          'at',r.created_at,'score',r.score,'comment',r.comment) order by r.created_at desc,r.agreement_id desc)
      from (select x.* from private.reviews x where x.recipient_id=target and private.review_public(x)
        and not private.contact_restricted(actor,x.author_id)
        and (prior_at is null or (x.created_at,x.agreement_id)<(prior_at,prior_id))
        order by x.created_at desc,x.agreement_id desc limit page) r),'[]'));
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

-- Synchronize public capacity without changing a different worker's share.
-- A completely filled listing never silently reopens after cancellation.
create function private.settle_job(j private.jobs,g private.agreements) returns void
language plpgsql set search_path = '' as $$
declare slots integer[]:=j.free_slots; target text:=j.state;
begin
  if g.state='CANCELLED' then
    select array_agg(n order by n) into slots from unnest(slots||g.assigned_slots) n;
    if target='FILLED' then target:='CLOSED'; end if;
  end if;
  if target='OPEN' and j.closes_at<=clock_timestamp() then
    target:='CLOSED';
    perform private.expire_responses(j.id);
  end if;
  if target in ('FILLED','CLOSED')
    and not exists(select from private.agreements x where x.job_id=j.id and x.state not in ('CANCELLED','DONE'))
    and (cardinality(slots)=0 or j.closes_at<=clock_timestamp() or (g.state='DONE' and j.state='CLOSED'))
  then
    target:=case when exists(select from private.agreements x where x.job_id=j.id and x.state='DONE')
      then 'FINISHED' else 'CANCELLED' end;
  end if;
  if (j.free_slots,j.state) is distinct from (slots,target) then
    update private.jobs set state=target,free_slots=slots,version=version+1,changed_at=now() where id=j.id;
  end if;
end $$;

-- Time-driven and participant-driven transitions take the same locks in
-- publication order. Neither path may discard an objection or change a peer.
create function private.transition_agreement(actor uuid,action text,body jsonb) returns jsonb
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
    g.due_at:=case when g.problem_at is null then greatest(instant,g.starts_at)+interval '48 hours' end;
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
    values(g.id,event,actor,detail,instant,not coalesce(connected,false));
  if g.state in ('CANCELLED','DONE') then
    perform private.settle_job(j,g);
    -- Group membership or write permissions may have changed for others.
    for recipient in select x.worker_id from private.agreements x where x.job_id=g.job_id and x.id<>g.id
        and x.state not in ('DONE','CANCELLED') order by x.worker_id loop
      perform private.signal(recipient,'messages',g.job_id);
    end loop;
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

create function private.write_agreements(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
begin
  if actor is null or op not in ('agreements.submit','agreements.confirm','agreements.object','agreements.propose',
    'agreements.accept','agreements.decline','agreements.retract','agreements.cancel','agreements.review')
    then perform private.fail('UNKNOWN_OPERATION'); end if;
  return private.transition_agreement(actor,split_part(op,'.',2),body);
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
    when 'alerts' then return private.read_alerts(actor,op,body);
    when 'messages' then return private.read_messages(actor,op,body);
    when 'support' then return private.read_support(actor,op,body);
    when 'agreements' then return private.read_agreements(actor,op,body);
    when 'questions' then return private.read_questions(actor,op,body);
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
    when 'alerts' then return private.write_alerts(actor,op,body);
    when 'messages' then return private.write_messages(actor,op,body);
    when 'support' then return private.write_support(actor,op,body);
    when 'agreements' then return private.write_agreements(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

notify pgrst,'reload schema';
