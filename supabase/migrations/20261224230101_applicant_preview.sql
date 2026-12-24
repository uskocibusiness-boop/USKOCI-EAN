-- Only tasks.mine (including its home.feed rail) needs applicant previews.
-- Keep the two-argument contract for search, history and detail reads.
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
    'applied',(select a.state from private.applications a where a.job_id=j.id and a.worker_id=actor));
end $$;

revoke all on function private.job_card(uuid,private.jobs,boolean) from public,anon,authenticated,service_role;

create or replace function private.job_card(actor uuid,j private.jobs) returns jsonb
language sql stable set search_path = '' as $$
  select private.job_card($1,$2,false)
$$;

create or replace function private.read_tasks(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare j private.jobs;
begin
  if op='tasks.search' then return private.discover(actor,body); end if;
  if op='tasks.get' then
    select * into j from private.jobs where id=(body->>'id')::uuid;
    return private.job_detail(actor,j);
  end if;
  if op='tasks.mine' then
    return coalesce((select jsonb_agg(private.job_card(actor,q,true) order by q.published_at desc,q.id desc) from (
      select * from private.jobs x where x.owner_id=actor
        and (body->>'active' is null or (body->>'active')::boolean=(private.is_open(x) or exists(
          select from private.agreements g where g.job_id=x.id and g.state not in ('CANCELLED','DONE'))))
        and (body->>'before' is null or (x.published_at,x.id)<((body->>'before')::timestamptz,
            coalesce((body->>'beforeId')::uuid,'00000000-0000-0000-0000-000000000000')))
      order by x.published_at desc,x.id desc limit greatest(1,least(25,coalesce((body->>'limit')::integer,25)))
    ) q),'[]'::jsonb);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;
