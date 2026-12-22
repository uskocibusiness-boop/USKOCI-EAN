-- After a verified completion and a full retention period only the review
-- itself retains its opaque pair id. Ordinary writes still require a real
-- agreement. This does not change review keys, report targets or pagination.
alter table private.reviews
  add column source_retired boolean not null default false,
  add column live_source uuid generated always as (
    case when not source_retired then agreement_id end
  ) stored;
alter table private.reviews
  drop constraint reviews_agreement_id_fkey,
  add constraint reviews_live_source_fkey foreign key (live_source) references private.agreements(id);
create index review_links on private.reviews(live_source) where live_source is not null;

create or replace function private.review_public(r private.reviews) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return not r.hidden and not private.restricted('REVIEW',r.agreement_id,r.author_id) and (r.source_retired or exists(
    select from private.agreements g where g.id=r.agreement_id and g.state='DONE' and (
      g.done_at+interval '336 hours'<=now() or exists(
        select from private.reviews other where other.agreement_id=r.agreement_id and other.author_id=r.recipient_id))));
end
$$;

-- The public profile keeps its received reviews. Only the signed-in author
-- can page through their own work on either side of a completed agreement.
create or replace function private.read_agreements(actor uuid,op text,body jsonb) returns jsonb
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
  direction text:=coalesce(body->>'direction','RECEIVED');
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
    if direction not in ('GIVEN','RECEIVED') then perform private.fail('INVALID_INPUT'); end if;
    if (direction='GIVEN' and target is distinct from actor) or actor is null or target is null
      or private.profile_restricted(target) or private.contact_restricted(actor,target)
      then perform private.fail('UNAVAILABLE'); end if;
    if direction='GIVEN' then
      -- No reciprocal review, private task data, exact location or details
      -- of a restriction. Exclude inaccessible recipients before pagination.
      return jsonb_build_object('direction','GIVEN','items',coalesce((select jsonb_agg(
          jsonb_build_object('agreementId',r.agreement_id,'recipient',private.person(r.recipient_id)-array['rating','reviews'],
            'at',r.created_at,'score',r.score,'comment',r.comment,'published',private.review_public(r))
          order by r.created_at desc,r.agreement_id desc)
        from (select x.* from private.reviews x where x.author_id=actor
          and not x.hidden and not private.restricted('REVIEW',x.agreement_id,x.author_id)
          and not private.contact_restricted(actor,x.recipient_id)
          and not private.profile_restricted(x.recipient_id)
          and (x.source_retired or exists(select from private.agreements a where a.id=x.agreement_id and a.state='DONE'
            and ((a.owner_id=actor and a.worker_id=x.recipient_id)
              or (a.worker_id=actor and a.owner_id=x.recipient_id))))
          and (prior_at is null or (x.created_at,x.agreement_id)<(prior_at,prior_id))
          order by x.created_at desc,x.agreement_id desc limit page) r),'[]'));
    end if;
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

-- The review id is not a surviving agreement.
-- Keep only the independently governed rating and the empty, non-reusable
-- draft key from the previous lifecycle. Never substitute an approximate
-- point here. A job with any remaining location row is not eligible.
create function private.rs_three_years(ended timestamptz) returns timestamptz
language sql immutable strict set search_path='' as $$
  select case when isfinite(ended) then private.rs_year_after(private.rs_year_after(private.rs_year_after(ended)))
    else 'infinity'::timestamptz end
$$;

create index rs_summary_holds on private.dispute_holds(agreement_id);
create index rs_reminder_origin on private.alert_events((data->>'agreementId')) where kind='REMINDER';
-- Terminal jobs have a cheap earliest possible threshold. Once inspected,
-- the verified end or a hold can only postpone that first examination.
alter table private.jobs add column summary_review_at timestamptz;
create index rs_summary_check on private.jobs
  ((coalesce(summary_review_at,private.rs_three_years(published_at))),id)
  where market='RS' and state in ('CANCELLED','EXPIRED','FINISHED') and cardinality(media_ids)=0;

create function private.rs_summary_due(j private.jobs) returns boolean
language plpgsql stable strict set search_path='' as $$
declare ended timestamptz;
begin
  if j.market<>'RS' or j.state not in ('CANCELLED','EXPIRED','FINISHED')
      or cardinality(j.media_ids)>0 or exists(select from private.job_points p where p.job_id=j.id)
      then return false; end if;
  ended:=private.rs_job_end(j);
  if ended is null or private.rs_three_years(ended)>transaction_timestamp()
      or private.rs_collaboration_hold(j.id,null) or private.rs_evidence('TASK',j.id) then return false; end if;

  -- Only proceed once the separate transcript, unsuccessful applications,
  -- message and file queues have actually cleared their dependencies.
  if not exists(select from private.drafts d where d.id=j.draft_id and d.owner_id=j.owner_id
        and d.market=j.market and d.kind='NEED' and d.stage='DELETED' and d.points='[]' and d.point_hints='[]'
        and d.facts='{"services":[]}' and d.missing='[]' and (d.result_id is null or d.result_id=j.id)
        and d.service_claim is null and cardinality(d.public_photos)=0 and cardinality(d.attachments)=0)
      or exists(select from private.turns t where t.draft_id=j.draft_id)
      or exists(select from private.support_turn_links l join private.support_cases c on c.id=l.case_id
        where l.draft_id=j.draft_id and (c.status<>'CLOSED' or c.target_excerpt is not null or cardinality(c.material_ids)>0))
      or exists(select from private.threads t where t.job_id=j.id and
        (t.last_position>0 or exists(select from private.posts p where p.thread_id=t.id)))
      or exists(select from private.applications a where a.job_id=j.id and
        (a.state<>'SELECTED' or not exists(select from private.agreements g
          where g.application_id=a.id and g.job_id=j.id and g.worker_id=a.worker_id and g.owner_id=j.owner_id)))
      or exists(select from private.task_questions q where q.job_id=j.id and
        (private.rs_evidence('QUESTION',q.id) or private.rs_evidence('ANSWER',q.id))) then return false; end if;

  -- No publication of previously ineligible rows. A retained report,
  -- an inconsistent participant or a recent release defers the whole job.
  if exists(select from private.agreements g where g.job_id=j.id and (
      g.owner_id<>j.owner_id or not exists(select from private.applications a where a.id=g.application_id
        and a.job_id=j.id and a.state='SELECTED' and a.worker_id=g.worker_id)
      or private.rs_evidence('REVIEW',g.id)
      or exists(select from private.dispute_holds h join private.account_closures x on x.id=h.closure_id
        where h.agreement_id=g.id and (x.completed_at is null or h.released_at is null
          or private.rs_three_years(h.released_at)>transaction_timestamp()))
      or exists(select from private.reviews r where r.agreement_id=g.id and
        (g.state<>'DONE' or r.source_retired or g.done_at+interval '336 hours'>transaction_timestamp()
          or not ((r.author_id=g.owner_id and r.recipient_id=g.worker_id)
            or (r.author_id=g.worker_id and r.recipient_id=g.owner_id))))
    )) then return false; end if;
  return true;
end $$;

create function private.prune_summaries(batch_size integer default 4) returns jsonb
language plpgsql set search_path='' set lock_timeout='50ms' as $$
declare
  cap integer:=greatest(0,least(coalesce(batch_size,0),10));
  j private.jobs; ref uuid; ids uuid[]; tids uuid[]; qids uuid[];
  n integer; events integer; kept integer; jobs integer:=0; reviews integer:=0; contracts integer:=0;
  partial integer:=0; skipped integer:=0; dropped integer:=0; deferred integer:=0;
  instant timestamptz:=transaction_timestamp(); next_check timestamptz;
begin
  <<batch>>
  for ref in select x.id from private.jobs x where x.market='RS'
      and x.state in ('CANCELLED','EXPIRED','FINISHED')
      and cardinality(x.media_ids)=0
      and coalesce(x.summary_review_at,private.rs_three_years(x.published_at))<=instant
      order by coalesce(x.summary_review_at,private.rs_three_years(x.published_at)),x.id limit cap
  loop
    begin
      select * into j from private.jobs where id=ref for update nowait;
      if not found or j.market<>'RS' or j.state not in ('CANCELLED','EXPIRED','FINISHED')
          or coalesce(j.summary_review_at,private.rs_three_years(j.published_at))>instant then continue; end if;
      -- Apply LIMIT before checking child tables. Do not rescan the oldest
      -- holds on every empty run, or let them starve the next eligible job.
      if not private.rs_summary_due(j) then
        select case when count(*)=0 then 'infinity'::timestamptz else
          greatest(instant+interval '1 hour',private.rs_three_years(private.rs_job_end(j)),
            private.rs_three_years(max(h.released_at))) end
          into next_check from private.agreements g
            left join private.dispute_holds h on h.agreement_id=g.id where g.job_id=ref;
        update private.jobs set summary_review_at=next_check where id=ref;
        deferred:=deferred+1;
        continue;
      end if;
      ids:=array(select g.id from private.agreements g where g.job_id=ref order by g.id for update nowait);
      perform 1 from private.applications a where a.job_id=ref order by a.id for update nowait;
      perform 1 from private.reviews r where r.agreement_id=any(ids) for update nowait;
      perform 1 from private.dispute_holds h where h.agreement_id=any(ids) for update nowait;
      tids:=array(select k.id from private.threads k where k.job_id=ref order by k.id for update nowait);
      perform 1 from private.drafts d where d.id=j.draft_id for update nowait;
      if not private.rs_summary_due(j) then continue; end if;

      -- Bound potentially large fan-out first. All agreement event histories
      -- stay intact through the last page, including cancellation evidence.
      delete from private.alert_events e where e.id in (
        select a.id from private.alert_events a where a.data?'taskId' and a.data->>'taskId'=ref::text limit 128);
      delete from private.alert_events e where e.id in (
        select a.id from private.alert_events a where a.kind='REMINDER'
          and a.data->>'agreementId'=any(ids::text[]) limit 64);
      delete from private.publication_matches m where m.job_id=ref and m.user_id in (
        select x.user_id from private.publication_matches x where x.job_id=ref limit 256);
      qids:=array(select q.id from private.task_questions q where q.job_id=ref limit 32 for update nowait);
      delete from private.question_attempts v where v.question_id=any(qids);
      delete from private.task_questions q where q.id=any(qids);
      if exists(select from private.alert_events a where a.data?'taskId' and a.data->>'taskId'=ref::text)
          or exists(select from private.alert_events a where a.kind='REMINDER'
            and a.data->>'agreementId'=any(ids::text[]))
          or exists(select from private.publication_matches m where m.job_id=ref)
          or exists(select from private.task_questions q where q.job_id=ref) then
        partial:=partial+1;
        continue;
      end if;

      delete from private.open_chats c where c.thread_id=any(tids);
      delete from private.read_positions r where r.thread_id=any(tids);
      delete from private.threads t where t.id=any(tids);
      delete from private.dispute_holds h where h.agreement_id=any(ids)
        and private.rs_three_years(h.released_at)<=transaction_timestamp();
      get diagnostics n=row_count;
      update private.reviews r set source_retired=true where r.live_source=any(ids);
      get diagnostics kept=row_count;
      delete from private.agreement_events e where e.agreement_id=any(ids);
      get diagnostics events=row_count;
      -- Schedule entries with this agreement have ON DELETE CASCADE.
      delete from private.agreements g where g.job_id=ref;
      delete from private.applications a where a.job_id=ref;
      delete from private.jobs x where x.id=ref;
      update private.drafts set result_id=null where id=j.draft_id and result_id=ref;
      jobs:=jobs+1; contracts:=contracts+cardinality(ids); reviews:=reviews+kept; dropped:=dropped+n;
      exit batch when events>128 or cardinality(ids)>50;
    exception when lock_not_available or deadlock_detected then skipped:=skipped+1;
    end;
  end loop;
  return jsonb_build_object('jobs',jobs,'agreements',contracts,'reviews',reviews,
    'releasedLinks',dropped,'partial',partial,'skipped',skipped,'deferred',deferred);
end $$;
revoke all on function private.rs_three_years(timestamptz),private.rs_summary_due(private.jobs),
  private.prune_summaries(integer) from public,anon,authenticated,service_role;
