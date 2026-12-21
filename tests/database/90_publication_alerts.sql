-- Synthetic accounts only. Run with 00_fixture.sql in a rollback transaction.
create function pg_temp.publication_body(author uuid) returns jsonb language plpgsql as $$
declare draft uuid:=gen_random_uuid();
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
    values(draft,author,'NEED','RS','READY',1,
      '{"title":"Krečenje zidova","description":"Dve prazne sobe. Bela boja.",
        "services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}],
        "schedule":{"kind":"FLEXIBLE"},"priceMode":"MY_PRICE","priceBasis":"TOTAL","people":1,
        "price":{"minor":100001,"currency":"RSD"},"locations":["Novi Sad"]}',
      '[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true}]');
  return jsonb_build_object('draftId',draft,'version',1);
end $$;

do $$
declare
  author uuid:=pg_temp.person('Iva');
  worker uuid:=pg_temp.person('Ana','RS',true);
  excluded uuid:=pg_temp.person('Teo','RS',true);
  sid uuid:=gen_random_uuid(); worker_sid uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid(); submitted jsonb; saved jsonb; replay jsonb; inbox jsonb;
  first_job uuid; task_id uuid; second_job uuid; pending uuid[];
begin
  perform private.write_domain(excluded,'account.preferences','{"version":1,"tasks":false}');
  insert into auth.users(id,email_confirmed_at) values(author,now()),(worker,now());
  insert into auth.sessions(id,user_id) values(sid,author),(worker_sid,worker);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',author,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  submitted:=pg_temp.publication_body(author);
  set local role authenticated;
  saved:=public.uskoci_commit('tasks.publish',submitted,rid);
  replay:=public.uskoci_commit('tasks.publish',submitted,rid);
  reset role;
  first_job:=(saved->>'id')::uuid;
  perform pg_temp.expect(replay=saved and saved=jsonb_build_object('id',first_job)
    and (select count(*)=1 and bool_and(user_id=worker and processed_at is not null)
      from private.publication_matches where job_id=first_job),'small publication is complete without a follow-up request');
  perform pg_temp.expect((select count(*)=1 and bool_and(e.recipient_id=worker and q.reason='NO_DEVICE')
    from private.alert_events e join private.push_queue q on q.event_id=e.id
    where e.kind='TASK_MATCH' and e.data->>'taskId'=first_job::text)
    and exists(select from public.changes c where c.user_id=worker and c.topic='tasks' and c.ref=first_job),
    'one immediate alert and a task signal without push registration');
  perform set_config('request.jwt.claims',jsonb_build_object('sub',worker,'session_id',worker_sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  inbox:=public.uskoci_read('alerts.list','{}');
  reset role;
  perform pg_temp.expect(inbox#>>'{items,0,kind}'='TASK_MATCH' and inbox->>'unread'='1'
    and jsonb_array_length(inbox->'items')=1,'recipient can already read the alert before any dispatcher run');

  perform pg_temp.person('Vlada','RS',true) from generate_series(1,9);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',author,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  submitted:=pg_temp.publication_body(author);
  rid:=gen_random_uuid();
  set local role authenticated;
  saved:=public.uskoci_commit('tasks.publish',submitted,rid);
  replay:=public.uskoci_commit('tasks.publish',submitted,rid);
  reset role;
  task_id:=(saved->>'id')::uuid;
  select array_agg(x.user_id order by x.user_id) into pending from private.publication_matches x
    where x.job_id=task_id and x.processed_at is null;
  perform pg_temp.expect(saved=jsonb_build_object('id',task_id,'dispatchPending',true) and replay=saved
    and cardinality(pending)=6 and (select count(*)=4 from private.alert_events e
      where e.kind='TASK_MATCH' and e.data->>'taskId'=task_id::text),
    'exactly four immediate recipients, no second batch on receipt replay');
  second_job:=pg_temp.task(author);
  perform pg_temp.expect((select count(*)=6 from private.publication_matches where job_id=task_id and processed_at is null)
    and (select count(*)=6 from private.publication_matches where job_id=second_job and processed_at is null),
    'each new publication gets its own fast group even with older pending work');

  perform private.write_domain(pending[1],'work.pause','{"version":1}');
  perform private.write_domain(pending[2],'account.preferences','{"version":1,"tasks":false}');
  perform private.write_domain(pending[3],'account.block',jsonb_build_object('userId',author));
  perform pg_temp.apply_for(pending[4],task_id);
  perform pg_temp.expect(private.dispatch_job_matches(task_id,2)=2,'bounded continuation');
  perform pg_temp.expect((select count(*)=4 from private.publication_matches where job_id=task_id and processed_at is null)
    and (select count(*)=6 from private.publication_matches where job_id=second_job and processed_at is null),
    'continuation stays on its own task');
  perform pg_temp.expect(private.dispatch_matches(100)=10,'maintenance consumes only the remaining work');
  perform pg_temp.expect(private.dispatch_matches(100)=0 and private.dispatch_job_matches(task_id,100)=0,
    'neither consumer reprocesses a completed match');
  set local role authenticated;
  replay:=public.uskoci_commit('tasks.publish',submitted,rid);
  reset role;
  perform pg_temp.expect(replay=saved and (select count(*)=6 and count(distinct recipient_id)=6
    and not bool_or(recipient_id=any(pending[1:4])) from private.alert_events e
    where e.kind='TASK_MATCH' and e.data->>'taskId'=task_id::text),
    'pause, opt-out, block and application prevent stale alerts, replay remains inert');
  perform pg_temp.expect((select count(*)=7 and count(distinct recipient_id)=7
    and not bool_or(recipient_id=any(pending[1:3])) from private.alert_events e
    where e.kind='TASK_MATCH' and e.data->>'taskId'=second_job::text),
    'the global consumer rechecks current eligibility, including a paused profile');
end $$;
