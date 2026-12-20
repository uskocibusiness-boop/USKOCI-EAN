-- Per-user summary. Do not load a second stream just to discover an
-- empty thread. Reuse the same moderation and audience checks as pagination.
create or replace function private.job_detail(actor uuid,j private.jobs) returns jsonb
language plpgsql stable set search_path = '' as $$
declare result jsonb;
begin
  result:=private.job_detail_core(actor,j);
  if private.task_restricted(j.id) then
    result:=result||jsonb_build_object('description','','handoff',null,'mediaIds','[]'::jsonb,'exactPlaces',null);
  end if;
  return result||jsonb_build_object(
    'questions',case when private.task_restricted(j.id) or not exists(
      select from private.task_questions q where q.job_id=j.id
    ) then '[]'::jsonb else private.read_questions(actor,'questions.list',jsonb_build_object('taskId',j.id)) end,
    'hasGroup',j.owner_id=actor and exists(select from private.threads t where t.id=j.id and private.can_chat(actor,t,false))
  );
end $$;
