-- A withdrawal leaves the publisher's active queue before pagination.
-- Preserve the historical outcome, notification, and old descending API.
create or replace function private.read_application_state(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  a private.applications;
  j private.jobs;
  result jsonb;
  suggestion text;
  page integer:=greatest(1,least(25,coalesce((body->>'limit')::int,25)));
  before_at timestamptz:=(body->>'before')::timestamptz;
  before_id uuid:=coalesce((body->>'beforeId')::uuid,'00000000-0000-0000-0000-000000000000');
begin
  if op='applications.mine' then
    return coalesce((select jsonb_agg(private.application_view(actor,p,t,true) order by p.updated_at desc,p.id desc)
      from (select x.* from private.applications x join private.jobs k on k.id=x.job_id where x.worker_id=actor
        and (before_at is null or (x.updated_at,x.id)<(before_at,before_id))
        and (body->>'active' is null or (body->>'active')::boolean=(
          (x.state='PENDING' and private.is_open(k)) or exists(
            select from private.agreements h where h.application_id=x.id and h.state not in ('CANCELLED','DONE'))))
        order by x.updated_at desc,x.id desc limit page) p join private.jobs t on t.id=p.job_id),'[]');
  elsif op='applications.list' then
    select * into j from private.jobs where id=(body->>'taskId')::uuid and owner_id=actor;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    -- New clients opt in. Keep old cursors descending for older releases.
    if body->'firstSubmitted'='true'::jsonb then
      return coalesce((select jsonb_agg(private.application_view(actor,p,j,false) order by p.applied_at,p.id)
        from (select x.* from private.applications x where x.job_id=j.id
          and (body->'omitWithdrawn' is distinct from 'true'::jsonb or x.state<>'WITHDRAWN')
          and (before_at is null or (x.applied_at,x.id)>(before_at,before_id))
          and (not coalesce((body->>'pending')::boolean,false) or (x.state='PENDING' and private.is_open(j)))
          and not private.contact_restricted(actor,x.worker_id) and not private.closing(x.worker_id)
          order by x.applied_at,x.id limit page) p),'[]');
    end if;
    return coalesce((select jsonb_agg(private.application_view(actor,p,j,false) order by p.applied_at desc,p.id desc)
      from (select x.* from private.applications x where x.job_id=j.id
        and (before_at is null or (x.applied_at,x.id)<(before_at,before_id))
        and (not coalesce((body->>'pending')::boolean,false) or (x.state='PENDING' and private.is_open(j)))
        order by x.applied_at desc,x.id desc limit page) p),'[]');
  elsif op='applications.get' then
    select * into a from private.applications where id=(body->>'id')::uuid;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    select * into j from private.jobs where id=a.job_id;
    -- Authorize and mask the application first. Only its author may see
    -- this optional hint, never a list, the publisher or a closed case.
    result:=private.application_view(actor,a,j,true);
    if actor=a.worker_id and result @> '{"state":"PENDING","blocked":false,"task":{"restricted":false}}'
        and not private.profile_restricted(actor) and not private.profile_restricted(j.owner_id) then
      -- Coverage is about the offered service and mode, not distance or
      -- availability. An excluded branch is a deliberate choice.
      select s.label into suggestion from private.work_profiles p
        join private.services s on s.id=j.service_id and s.kind='SERVICE' and j.mode=any(s.modes)
        where p.user_id=actor and p.active
          and not exists(select from private.service_reach skip
            where skip.requested=s.id and skip.offered=any(p.excluded))
          and not exists(select from private.offers o where o.user_id=p.user_id and o.mode=j.mode
            and private.service_matches(s.id,o.service_id,j.mode,p.excluded));
      if suggestion is not null then
        result:=result||jsonb_build_object('suggestedService',suggestion);
      end if;
    end if;
    return result;
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create or replace function private.thread_fields(actor uuid,t private.threads,j private.jobs,
  agreement_id uuid,partner jsonb,latest jsonb,unseen integer,last_read integer,peer_read integer,members jsonb)
returns jsonb language plpgsql stable set search_path = '' as $$
declare hidden boolean:=private.task_restricted(j.id);
begin
  return jsonb_build_object(
    'id',t.id,'taskId',j.id,'title',case when hidden then '…' else j.title end,
    'restricted',hidden,'owner',actor=j.owner_id,
    'kind',case when t.application_id is null then 'GROUP' when agreement_id is not null then 'AGREEMENT' else 'APPLICATION' end,
    'applicationId',t.application_id,'agreementId',agreement_id,'writable',private.can_chat(actor,t,true),
    -- Empty does not imply open. Only the worker on an empty application
    -- needs this additional check. Use the existing permission for the
    -- publisher to start a conversation, without giving it to the worker.
    'waitingForOwner',case when t.application_id is not null and agreement_id is null
        and actor<>j.owner_id and t.last_position=0 and not hidden
      then private.can_chat(j.owner_id,t,true) else false end,
    'partner',partner,'last',latest,'unread',unseen,'readThrough',last_read,
    'canOpenTask',private.visible_job(actor,j),'otherReadThrough',peer_read,'members',members);
end $$;
