-- A private suggestion on tasks.get only. No profile write, extra client
-- read, new preference record or field on discovery cards. The declaration
-- sent with the application remains the only one binding that application.
create or replace function private.job_detail(actor uuid,j private.jobs) returns jsonb
language plpgsql stable set search_path = '' as $$
declare result jsonb; hint private.capacity; restricted boolean;
begin
  result:=private.job_detail_core(actor,j);
  restricted:=private.task_restricted(j.id);
  if restricted then
    result:=result||jsonb_build_object('description','','handoff',null,'mediaIds','[]'::jsonb,'exactPlaces',null);
  elsif actor<>j.owner_id and private.is_open(j) and result->'workActive'='true'::jsonb then
    select o.capacity into hint from private.offers o
      where o.user_id=actor and o.service_id=j.service_id and o.mode=j.mode;
    if hint is null and j.market='RS' and result->>'applicationId' is null then
      -- Existing worker index, exact immutable service and mode. A later
      -- owner action can change updated_at, never the order of submissions.
      select a.capacity into hint
        from private.applications a join private.jobs old_job on old_job.id=a.job_id
        where a.worker_id=actor and a.state<>'WITHDRAWN' and old_job.market=j.market
          and old_job.service_id=j.service_id and old_job.mode=j.mode
        order by a.applied_at desc,a.id desc limit 1;
    end if;
    -- If the preferred declaration is not available, do not substitute an
    -- older declaration or assume this person is acting privately.
    if hint is not null and not coalesce((result->'capacities')?hint,false) then hint:=null; end if;
  end if;
  return result||jsonb_build_object(
    'capacityHint',hint,
    'questions',case when restricted or not exists(
      select from private.task_questions q where q.job_id=j.id
    ) then '[]'::jsonb else private.read_questions(actor,'questions.list',jsonb_build_object('taskId',j.id)) end,
    'hasGroup',j.owner_id=actor and exists(select from private.threads t where t.id=j.id and private.can_chat(actor,t,false))
  );
end $$;
