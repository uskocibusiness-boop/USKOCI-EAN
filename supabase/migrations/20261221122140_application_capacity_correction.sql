-- One application per worker and job. Correcting an honest mistake while
-- pending must not require withdrawal, a second application or a new profile.
alter function private.read_applications(uuid,text,jsonb) rename to read_application_state;
create function private.read_applications(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare result jsonb; options jsonb;
begin
  result:=private.read_application_state(actor,op,body);
  if op='applications.get' and result @> '{"mine":true,"state":"PENDING","blocked":false,"task":{"restricted":false}}' then
    select jsonb_agg(c.value order by c.n) into options
      from private.jobs j join private.accounts w on w.id=actor and w.market=j.market
      join private.work_profiles p on p.user_id=w.id and p.active
      cross join unnest(array['PRIVATE','BUSINESS']) with ordinality c(value,n)
      where j.id=(result->>'taskId')::uuid and j.market='RS' and private.is_open(j)
        and not private.profile_restricted(actor) and not private.profile_restricted(j.owner_id)
        and private.route_allowed(w.market,j,c.value);
    if options is not null then result:=result||jsonb_build_object('capacities',options); end if;
  end if;
  return result;
end $$;

alter function private.write_applications(uuid,text,jsonb) rename to write_declared_application;
create function private.write_applications(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  a private.applications;
  j private.jobs;
  aid uuid;
  chosen text;
begin
  if op<>'applications.capacity' then return private.write_declared_application(actor,op,body); end if;
  if body-array['id','version','taskVersion','capacity','confirm']<>'{}'::jsonb then
    perform private.fail('INVALID_INPUT');
  end if;
  if body->'confirm' is distinct from 'true'::jsonb then perform private.fail('CONFIRM_REQUIRED'); end if;
  chosen:=body->>'capacity';
  if chosen is null or chosen not in ('PRIVATE','BUSINESS') then perform private.fail('CAPACITY_REQUIRED'); end if;
  aid:=(body->>'id')::uuid;

  -- Same lock order as application selection. Both operations check both
  -- versions under lock, so a concurrent choice based on older terms fails.
  select q.* into j from private.jobs q join private.applications x on x.job_id=q.id
    where x.id=aid and x.worker_id=actor and q.market='RS' for update of q;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  select * into a from private.applications x
    where x.id=aid and x.worker_id=actor and x.job_id=j.id for update;
  if not found or private.profile_restricted(actor) or private.profile_restricted(j.owner_id)
    or not exists(select from private.accounts w where w.id=actor and w.market=j.market)
    then perform private.fail('UNAVAILABLE'); end if;
  if a.version is distinct from (body->>'version')::int or j.version is distinct from (body->>'taskVersion')::int
    then perform private.fail('STALE'); end if;
  if a.state<>'PENDING' then perform private.fail('CLOSED'); end if;
  perform private.check_candidate(actor,j,chosen,a.covers);
  if a.capacity<>chosen then
    perform private.throttle(actor,'apply',60,3600);
    update private.applications set capacity=chosen,version=version+1,updated_at=clock_timestamp()
      where id=a.id returning * into a;
    -- A correction changes no place in the queue and sends no new push.
    perform private.signal(j.owner_id,'tasks',j.id);
    perform private.signal(a.worker_id,'tasks',j.id);
  end if;
  return jsonb_build_object('id',a.id,'version',a.version);
end $$;
revoke all on function private.read_applications(uuid,text,jsonb),private.read_application_state(uuid,text,jsonb),
  private.write_applications(uuid,text,jsonb),private.write_declared_application(uuid,text,jsonb)
  from public,anon,authenticated,service_role;
