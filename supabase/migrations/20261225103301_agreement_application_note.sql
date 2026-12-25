-- Group matching owner agreements before pagination on the main list only.
-- The cursor remains the latest matching update plus the returned card id.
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
  agreement_rows jsonb;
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
    -- A task tab always returns individual, actionable agreements, including history.
    -- Only the main list opts into one card per owned task in the selected result.
    if jid is null and body->'byTask'='true'::jsonb then
      return (with scope as materialized (
        select x.id,x.job_id,x.updated_at,x.owner_id=actor as mine,
          case when x.owner_id=actor then x.job_id else x.id end as card_id,
          case when period_filter is not null then (
            select ((case when x.state in ('DONE','CANCELLED') then private.rs_agreement_end(x)
              else x.agreed_at end) at time zone d.zone)::date from private.jobs d where d.id=x.job_id
          ) end as local_day
        from private.agreements x
        where actor in (x.owner_id,x.worker_id)
          and (x.state not in ('DONE','CANCELLED'))=current_only
          and (state_filter is null or x.state=state_filter)
          and (role_filter is null or (role_filter='OWNER' and actor=x.owner_id) or (role_filter='WORKER' and actor=x.worker_id))
          and (term='' or exists(select from private.jobs y where y.id=x.job_id and (
            -- The owner keeps their own title. A worker only matches the title visible in agreement_view.
            (not private.task_restricted(y.id) and (x.owner_id=actor or
              (not private.contact_restricted(x.owner_id,x.worker_id) and private.allowed(x.owner_id)))
              and strpos(lower(y.title),lower(term))>0)
            or (not private.contact_restricted(x.owner_id,x.worker_id)
              and private.allowed(case when x.worker_id=actor then x.owner_id else x.worker_id end)
              and strpos(lower(private.person(case when x.worker_id=actor then x.owner_id else x.worker_id end)->>'name'),lower(term))>0)
          )))
      ), hits as not materialized (
        select * from scope r where period_filter is null or period_filter @> r.local_day
      ), cards as materialized (
        -- A card, its range, its counts and its cursor all refer to the same filtered agreements.
        select h.card_id,h.job_id,h.mine,max(h.updated_at) as stamp,
          min(h.local_day) as first_day,max(h.local_day) as last_day
        from hits h group by h.card_id,h.job_id,h.mine
        having prior_at is null or (max(h.updated_at),h.card_id)<(prior_at,prior_id)
        order by max(h.updated_at) desc,h.card_id desc limit page
      ), members as (
        select a.job_id,a.id,a.worker_id,a.state,a.cancel_by,a.cancel_until,a.done_at,
          cardinality(a.assigned_slots) as covers,
          row_number() over (partition by a.job_id order by a.agreed_at,a.id) as pos
        from cards c join hits h on c.mine and h.mine and h.job_id=c.job_id
          join private.agreements a on a.id=h.id and a.owner_id=actor
      ), summaries as (
        select m.job_id,count(*) as n,sum(m.covers) as covers,
          bool_or(m.state='PROBLEM') as problem,bool_or(m.state='AWAITING') as waiting,
          max(m.cancel_until) filter (where m.state='CANCEL_PENDING' and m.cancel_by<>actor
            and m.cancel_until>now()) as reply_until,
          max(m.done_at+interval '336 hours') filter (where m.state='DONE' and m.done_at+interval '336 hours'>now()
            and not private.contact_restricted(actor,m.worker_id) and private.allowed(m.worker_id)
            and not exists(select from private.reviews r where r.agreement_id=m.id and r.author_id=actor)) as review_until,
          jsonb_agg(jsonb_build_object('initial',left(btrim(p.display_name),1),
            'avatarId',case when f.id is not null and private.media_visible(actor,f.id) then f.id end)
            order by m.pos) filter (where m.pos<=3) as people
        from members m
          left join private.accounts p on m.pos<=3 and p.id=m.worker_id and p.status='ACTIVE'
            and not private.contact_restricted(actor,p.id) and private.allowed(p.id) and not private.profile_restricted(p.id)
          left join private.media f on f.id=p.avatar_id and f.owner_id=p.id and f.kind='AVATAR'
            and f.state='ATTACHED' and f.bytes<=131072
        group by m.job_id
      )
      select coalesce(jsonb_agg(case when c.mine then jsonb_build_object(
          'id',c.card_id,'taskId',c.job_id,'owner',true,'updatedAt',c.stamp,'task',private.job_card(actor,z),
          'ownerSummary',jsonb_build_object('count',s.n,'covers',s.covers,'people',s.people,
            'problem',s.problem,
            'waiting',s.waiting,'actionUntil',s.reply_until,'reviewUntil',s.review_until)
            || case when period_filter is not null then jsonb_build_object('matchedDates',
              jsonb_build_object('fromDate',c.first_day,'toDate',c.last_day)) else '{}'::jsonb end)
        else private.agreement_view(actor,single,z) end order by c.stamp desc,c.card_id desc),'[]'::jsonb)
      from cards c join private.jobs z on z.id=c.job_id
        left join summaries s on c.mine and s.job_id=c.job_id
        left join private.agreements single on not c.mine and single.id=c.card_id);
    end if;
    agreement_rows:=coalesce((select jsonb_agg(private.agreement_view(actor,p,z) order by p.updated_at desc,p.id desc)
      from (select x.* from private.agreements x where actor in (x.owner_id,x.worker_id)
        and case when jid is not null then x.job_id=jid else (x.state not in ('DONE','CANCELLED'))=current_only end
        and (state_filter is null or x.state=state_filter)
        and (role_filter is null or (role_filter='OWNER' and actor=x.owner_id) or (role_filter='WORKER' and actor=x.worker_id))
        and (prior_at is null or (x.updated_at,x.id)<(prior_at,prior_id))
        and (period_filter is null or exists (
          select from private.jobs d where d.id=x.job_id
            and period_filter @> ((case when x.state in ('DONE','CANCELLED') then private.rs_agreement_end(x)
              else x.agreed_at end) at time zone d.zone)::date))
        and (term='' or exists(select from private.jobs y where y.id=x.job_id and (
          -- The owner keeps their own title. A worker only matches the title visible in agreement_view.
          (not private.task_restricted(y.id) and (x.owner_id=actor or
            (not private.contact_restricted(x.owner_id,x.worker_id) and private.allowed(x.owner_id)))
            and strpos(lower(y.title),lower(term))>0)
          or (not private.contact_restricted(x.owner_id,x.worker_id)
            and private.allowed(case when x.worker_id=actor then x.owner_id else x.worker_id end)
            and strpos(lower(private.person(case when x.worker_id=actor then x.owner_id else x.worker_id end)->>'name'),lower(term))>0)
        )))
        order by x.updated_at desc,x.id desc limit page) p join private.jobs z on z.id=p.job_id),'[]');
    if jid is null or body->'withApplicationNote' is distinct from 'true'::jsonb then
      return agreement_rows;
    end if;
    -- Only this task's owner can reach here. Use the selected page and its
    -- visible counterpart: agreement_view checks contact and availability,
    -- and person.id is absent for a hidden peer. Never copy a retired note.
    return (select coalesce(jsonb_agg(case when nullif(btrim(a.note),'') is null then r.card
        else r.card||jsonb_build_object('applicationNote',a.note) end order by r.pos),'[]'::jsonb)
      from jsonb_array_elements(agreement_rows) with ordinality r(card,pos)
      left join private.applications a on r.card @> '{"owner":true,"restricted":false}'::jsonb
        and a.id=(r.card->>'applicationId')::uuid and a.job_id=jid and a.state='SELECTED'
        and a.worker_id=(r.card#>>'{person,id}')::uuid);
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
