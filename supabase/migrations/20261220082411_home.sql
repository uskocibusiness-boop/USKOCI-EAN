create or replace function private.read_drafts(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare v jsonb;
begin
  if op='drafts.get' then
    v:=private.draft_view(actor,(body->>'id')::uuid);
    if v is null then perform private.fail('UNAVAILABLE'); end if;
    return v;
  elsif op='drafts.list' then
    return coalesce((
      select jsonb_agg(jsonb_build_object('id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,
        'baseProfileVersion',d.base_profile_version,'title',coalesce(d.facts->>'title',d.facts#>>'{services,0,label}',
          (select left(t.question,100) from private.turns t where t.draft_id=d.id order by started_at limit 1)),
        'version',d.version,'updatedAt',d.updated_at,'resultId',d.result_id) order by d.updated_at desc,d.id desc)
      from (select * from private.drafts where owner_id=actor and stage<>'DELETED'
        and (body->>'role' is null or kind=body->>'role')
        and (not coalesce((body->>'open')::boolean,false) or stage<>'PUBLISHED')
        and (body->>'before' is null or (updated_at,id)<((body->>'before')::timestamptz,
            coalesce((body->>'beforeId')::uuid,'00000000-0000-0000-0000-000000000000')))
        order by updated_at desc,id desc limit 50) d
    ),'[]'::jsonb);
  elsif op='drafts.turn' then
    select jsonb_build_object('id',t.draft_id,'state',case when t.state in ('STARTED','SENT')
      and t.started_at<=now()-interval '90 seconds' then 'FAILED' else t.state end)
      into v from private.turns t where t.owner_id=actor and t.request_id=(body->>'requestId')::uuid;
    return coalesce(v,'{"state":"UNKNOWN"}'::jsonb);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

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
    return coalesce((select jsonb_agg(private.job_card(actor,q) order by q.published_at desc,q.id desc) from (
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

-- The four home rows are one consistent snapshot. Only outstanding
-- applications belong in the last row. A selected one is already an agreement.
create index jobs_recent on private.jobs(published_at desc,id desc) where state='OPEN';
create function private.read_home(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  suggestions jsonb:='[]'; requests jsonb;
  recently jsonb:='{"active":true,"limit":6}';
begin
  if op<>'home.feed' then perform private.fail('UNKNOWN_OPERATION'); end if;
  if exists(select from private.work_profiles p where p.user_id=actor and p.active) then
    select coalesce(jsonb_agg(private.job_card(actor,q) order by q.published_at desc,q.id desc),'[]') into suggestions
      from (
        select z.* from private.jobs z where z.state='OPEN' and z.closes_at>now()
          and private.visible_job(actor,z) and private.fits_job(actor,z)
          and not exists(select from private.applications x where x.worker_id=actor and x.job_id=z.id)
        order by z.published_at desc,z.id desc limit 6
      ) q;
  end if;
  select coalesce(jsonb_agg(private.application_view(actor,p,t,true) order by p.updated_at desc,p.id desc),'[]')
    into requests from (
      select x.* from private.applications x join private.jobs k on k.id=x.job_id
        where x.worker_id=actor and x.state='PENDING' and private.is_open(k)
          and not private.contact_restricted(x.worker_id,k.owner_id)
        order by x.updated_at desc,x.id desc limit 6
    ) p join private.jobs t on t.id=p.job_id;
  return jsonb_build_object(
    'agreements',private.read_agreements(actor,'agreements.list',recently),
    'suggestions',suggestions,
    'tasks',private.read_tasks(actor,'tasks.mine',recently),
    'applications',requests);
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
    when 'home' then return private.read_home(actor,op,body);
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
