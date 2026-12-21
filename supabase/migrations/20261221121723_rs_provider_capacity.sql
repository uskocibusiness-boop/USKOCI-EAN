-- Enable declarations only in the Serbian trial. Do not open a market,
-- change a production policy, or convert anybody's existing declarations.
update private.markets set business_enabled=true
  where id='RS' and state='TRIAL' and not business_enabled;

-- Show only this viewer's own exact service + mode as a suggestion.
-- Recommendations can also match an ancestor, but a declaration cannot.
create or replace function private.job_detail(actor uuid,j private.jobs) returns jsonb
language plpgsql stable set search_path = '' as $$
declare result jsonb; hint private.capacity;
begin
  result:=private.job_detail_core(actor,j);
  if private.task_restricted(j.id) then
    result:=result||jsonb_build_object('description','','handoff',null,'mediaIds','[]'::jsonb,'exactPlaces',null);
  elsif actor<>j.owner_id and private.is_open(j) and result->'workActive'='true'::jsonb then
    select o.capacity into hint from private.offers o
      where o.user_id=actor and o.service_id=j.service_id and o.mode=j.mode
        and (result->'capacities')?o.capacity;
  end if;
  return result||jsonb_build_object(
    'capacityHint',hint,
    'questions',case when private.task_restricted(j.id) or not exists(
      select from private.task_questions q where q.job_id=j.id
    ) then '[]'::jsonb else private.read_questions(actor,'questions.list',jsonb_build_object('taskId',j.id)) end,
    'hasGroup',j.owner_id=actor and exists(select from private.threads t where t.id=j.id and private.can_chat(actor,t,false))
  );
end $$;

-- The normal writer owns all locks, version checks and service resolution.
-- Check its exact, still uncommitted result. A failed acknowledgement rolls
-- back the entire operation, including new services and notifications.
alter function private.write_work(uuid,text,jsonb) rename to write_work_profile;
create function private.write_work(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare result jsonb;
begin
  result:=private.write_work_profile(actor,op,body);
  if op in ('work.accept','work.resume') and exists(
    select from private.offers o where o.user_id=actor and o.capacity='BUSINESS'
  ) then
    if not exists(select from private.accounts a join private.markets m on m.id=a.market
        where a.id=actor and m.business_enabled and m.state<>'CLOSED') then
      perform private.fail('BUSINESS_UNAVAILABLE');
    end if;
    if body->'confirmCapacity' is distinct from 'true'::jsonb then perform private.fail('CAPACITY_REQUIRED'); end if;
  end if;
  return result;
end $$;

-- An application is itself a declaration for one particular job. It can
-- differ from the profile. Selection acknowledges that immutable version,
-- never the applicant's current profile. Old clients support PRIVATE only.
alter function private.write_applications(uuid,text,jsonb) rename to write_application_state;
create function private.write_applications(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare result jsonb; declared private.capacity;
begin
  if op='applications.apply' and coalesce(body->>'capacity','') not in ('PRIVATE','BUSINESS') then
    perform private.fail('CAPACITY_REQUIRED');
  end if;
  result:=private.write_application_state(actor,op,body);
  if op='applications.select' then
    select a.capacity into strict declared from private.applications a where a.id=(body->>'id')::uuid;
    if (declared='BUSINESS' or body?'capacity') and body->>'capacity' is distinct from declared then
      perform private.fail('CAPACITY_REQUIRED');
    end if;
  end if;
  return result;
end $$;
revoke all on function private.write_work(uuid,text,jsonb),private.write_work_profile(uuid,text,jsonb),
  private.write_applications(uuid,text,jsonb),private.write_application_state(uuid,text,jsonb)
  from public,anon,authenticated,service_role;
