-- Account closure is atomic even when several questions have the same author,
-- job and terms. Preserve the ordinary duplicate check, including other scripts.
do $$
declare
  author uuid:=pg_temp.person('Host');
  asker uuid:=pg_temp.person('Applicant');
  sid uuid:=gen_random_uuid();
  task uuid:=pg_temp.task(author);
  rid uuid:=gen_random_uuid();
  q text;
  payload jsonb;
  decision jsonb:='{"result":{"decision":"ALLOW","reason":"OK","source":"LOCAL"}}';
  result jsonb;
  replay jsonb;
  seq integer:=0;
  hit text;
begin
  insert into auth.users(id,email_confirmed_at) values(asker,now());
  insert into auth.sessions(id,user_id,created_at) values(sid,asker,now());
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  foreach q in array array['Postoji li lift?','Da li je stan prazan?','Ima li parkinga?'] loop
    seq:=seq+1;
    payload:=jsonb_build_object('taskId',task,'requestId',gen_random_uuid(),'version',1,'text',q);
    set local role service_role;
    result:=public.uskoci_question_step(asker,sid,'begin',payload);
    if result->>'state' is distinct from 'ACQUIRED' then raise exception 'BEGIN_FAILED'; end if;
    result:=public.uskoci_question_step(asker,sid,'finish',payload||decision);
    reset role;
    perform pg_temp.expect(result->>'id' is not null,'question published');
    update private.task_questions set created_at=now()-(4-seq)*interval '2 minutes'
      where id=(result->>'id')::uuid;
    if seq=1 then
      begin
        perform public.uskoci_question_step(asker,sid,'begin',payload||jsonb_build_object(
          'requestId',gen_random_uuid(),'text','ПОСТОЈИ ЛИ ЛИФТ!'));
        raise exception 'pending question was duplicated';
      exception when raise_exception then
        if sqlerrm<>'DUPLICATE_QUESTION' then raise; end if;
      end;
    end if;
  end loop;
  -- Even a hidden but retained original still has the uniqueness constraint.
  begin
    update private.task_questions set question='Postoji li lift?',hidden=true
      where author_id=asker and question='Da li je stan prazan?';
    raise exception 'retained originals did not enforce uniqueness';
  exception when unique_violation then
    get stacked diagnostics hit=constraint_name;
    if hit is distinct from 'duplicate_question' then raise; end if;
  end;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',asker,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  result:=public.uskoci_commit('account.close','{"confirm":true}',rid);
  replay:=public.uskoci_commit('account.close','{"confirm":true}',rid);
  reset role;
  perform pg_temp.expect(result->>'status'='CLOSING','account closure with three distinct questions');
  perform pg_temp.expect(replay=result,
    'retry with the same request id does not run closure again');
  perform pg_temp.expect((select status='CLOSING' from private.accounts where id=asker)
    and (select count(*)=1 from private.account_closures where user_id=asker)
    and (select count(*)=3 and bool_and(hidden and question='…') from private.task_questions
      where author_id=asker and job_id=task),
    'only hidden placeholders remain and cleanup is queued exactly once');
end $$;
