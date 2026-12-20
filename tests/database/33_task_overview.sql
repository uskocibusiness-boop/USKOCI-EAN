do $$
declare
  author uuid:=pg_temp.person('Mina','RS',true);
  a uuid:=pg_temp.person('Vesna','RS',true);
  b uuid:=pg_temp.person('David','RS',true);
  task uuid:=pg_temp.task(author,3);
  detail jsonb:=jsonb_build_object('id',task);
  snapshot jsonb;
begin
  snapshot:=private.read_domain(a,'tasks.get',detail);
  assert snapshot->'questions'='[]'::jsonb and snapshot->'hasGroup'='false'::jsonb;
  insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at,hidden)
    select j.id,j.version,private.question_terms(j),a,'Pitanje '||n,clock_timestamp()+n*interval '1 second',n=29
    from private.jobs j cross join generate_series(1,29) n where j.id=task;
  snapshot:=private.read_domain(author,'tasks.get',detail);
  assert jsonb_array_length(snapshot->'questions')=25;
  assert snapshot->'questions'=private.read_domain(author,'questions.list',jsonb_build_object('taskId',task));
  assert snapshot#>>'{questions,0,text}'='Pitanje 28';
  perform pg_temp.pick(author,pg_temp.apply_for(a,task,2));
  assert private.read_domain(author,'tasks.get',detail)->'hasGroup'='false'::jsonb;
  perform pg_temp.pick(author,pg_temp.apply_for(b,task));
  assert private.read_domain(author,'tasks.get',detail)->'hasGroup'='true'::jsonb;
  assert private.read_domain(a,'tasks.get',detail)->'hasGroup'='false'::jsonb;
end $$;
