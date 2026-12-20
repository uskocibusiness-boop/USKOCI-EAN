do $$
declare
  owner_id uuid:=pg_temp.person('Jelena');
  task uuid:=pg_temp.task(owner_id);
  worker_id uuid:=pg_temp.person('Jasmin','RS',true);
  application uuid; agreement uuid; home jsonb;
  second_task uuid;
  first_page jsonb;
begin
  home:=private.read_domain(owner_id,'home.feed','{}');
  perform pg_temp.expect(home#>>'{tasks,0,id}'=task::text and home->'agreements'='[]'::jsonb and
    home->'suggestions'='[]'::jsonb,'publisher only has appropriate rows');
  home:=private.read_domain(worker_id,'home.feed','{}');
  perform pg_temp.expect(home->'suggestions' @> jsonb_build_array(jsonb_build_object('id',task)) and
    home::text not like '%Ulaz u dvorištu%', 'new worker can find an earlier task without exact points');
  perform pg_temp.expect(not exists(select from private.publication_matches m
    where m.job_id=task and m.user_id=worker_id),'earlier listing generates no new push');
  application:=pg_temp.apply_for(worker_id,task);
  home:=private.read_domain(worker_id,'home.feed','{}');
  perform pg_temp.expect(home#>>'{applications,0,id}'=application::text and not (
    home->'suggestions' @> jsonb_build_array(jsonb_build_object('id',task))),'pending application replaces suggestion');
  agreement:=pg_temp.pick(owner_id,application);
  home:=private.read_domain(worker_id,'home.feed','{}');
  perform pg_temp.expect(home#>>'{agreements,0,id}'=agreement::text and home->'applications'='[]'::jsonb
    and home::text not like '%Ulaz u dvorištu%', 'only one row for the selected worker');
  second_task:=pg_temp.task(owner_id);
  first_page:=private.read_domain(owner_id,'tasks.mine','{"limit":1}')->0;
  perform pg_temp.expect(private.read_domain(owner_id,'tasks.mine',jsonb_build_object(
    'limit',1,'before',first_page->>'publishedAt','beforeId',first_page->>'id'))
    #>>'{0,id}'=least(task,second_task)::text,'same timestamp gets a deterministic tie break');
  perform pg_temp.expect((private.read_domain(worker_id,'drafts.list','{}')->0)?'baseProfileVersion',
    'work draft has its baseline');
end $$;
