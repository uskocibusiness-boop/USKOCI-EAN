-- Optional local calendar dates on the existing list only. The cursor remains updated_at and id.
-- Compare creation for an open agreement and a verified end for a closed one.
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
  state_filter text:=body->>'state';
  period_filter daterange;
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
    if body ? 'fromDate' or body ? 'toDate' then
      if coalesce(body->>'fromDate','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
         or coalesce(body->>'toDate','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
        perform private.fail('INVALID_INPUT');
      end if;
      begin
        period_filter:=daterange((body->>'fromDate')::date,(body->>'toDate')::date,'[]');
      exception when data_exception then perform private.fail('INVALID_INPUT'); end;
    end if;
    return coalesce((select jsonb_agg(private.agreement_view(actor,p,z) order by p.updated_at desc,p.id desc)
      from (select x.* from private.agreements x where actor in (x.owner_id,x.worker_id)
        and case when jid is not null then x.job_id=jid else (x.state not in ('DONE','CANCELLED'))=current_only end
        and (state_filter is null or x.state=state_filter)
        and (role_filter is null or (role_filter='OWNER' and actor=x.owner_id) or (role_filter='WORKER' and actor=x.worker_id))
        and (prior_at is null or (x.updated_at,x.id)<(prior_at,prior_id))
        and (period_filter is null or exists (
          select from private.jobs d where d.id=x.job_id
            and period_filter @> ((case when x.state in ('DONE','CANCELLED') then private.rs_agreement_end(x)
              else x.agreed_at end) at time zone d.zone)::date))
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
revoke all on function private.read_agreements(uuid,text,jsonb) from public,anon,authenticated,service_role;
