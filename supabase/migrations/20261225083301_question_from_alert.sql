-- Both tasks.get and questions.list use this projection. Play 50 reads
-- author.name and author.avatarId unconditionally. The fixed caption carries
-- no identity or stable pseudonym. Moderation and blocks still use the private row.
create or replace function private.read_questions(actor uuid,op text,body jsonb)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
  j private.jobs;
  target_question uuid;
  before_at timestamptz := (body->>'before')::timestamptz;
begin
  if op is distinct from 'questions.list' then perform private.fail('UNKNOWN_OPERATION'); end if;
  if before_at is not null and (body->>'before') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+(Z|[+-][0-9]{2}:[0-9]{2})$'
    then perform private.fail('INVALID_INPUT'); end if;
  select * into j from private.jobs where id=(body->>'taskId')::uuid;
  if not found or not private.visible_job(actor,j) then perform private.fail('UNAVAILABLE'); end if;
  -- An alert can point beyond the first 25 questions. Filter within the existing visible list.
  if body ? 'questionId' then
    if jsonb_typeof(body->'questionId')<>'string' then perform private.fail('INVALID_INPUT'); end if;
    target_question:=(body->>'questionId')::uuid;
  end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id',q.id,'taskId',q.job_id,'mine',q.author_id=actor,
      'author','{"name":"Pitanje","avatarId":null}'::jsonb,
      'text',q.question,'at',q.created_at,'answer',case when not private.restricted('ANSWER',q.id) then q.answer end,
      'answeredAt',case when not private.restricted('ANSWER',q.id) then q.answered_at end,
      'canAnswer',j.owner_id=actor and private.is_open(j) and q.answer is null
    ) order by q.created_at desc),'[]')
    from (
      select x.* from private.task_questions x where x.job_id=j.id
        and (target_question is null or x.id=target_question)
        and x.created_at<coalesce(before_at,'infinity'::timestamptz)
        and private.question_visible(actor,x,j) order by x.created_at desc limit 25
    ) q
  );
end $$;
