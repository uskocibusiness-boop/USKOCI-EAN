-- The application note precedes the private history. It has no post,
-- unread count or group counterpart and can never grant write access.
do $$
declare
  creator uuid:=pg_temp.person('Jana');
  worker uuid:=pg_temp.person('Sanja','RS',true);
  colleague uuid:=pg_temp.person('Lazar','RS',true);
  job uuid:=pg_temp.task(creator,2);
  app uuid:=pg_temp.apply_for(worker,job,1,'{"note":"Mogu u ponedeljak."}');
  other_app uuid:=pg_temp.apply_for(colleague,job);
  ref jsonb:=jsonb_build_object('id',app);
  intro jsonb:=jsonb_build_object('text','Mogu u ponedeljak.','at',(select applied_at from private.applications where id=app));
  line jsonb;
  recipient uuid;
  notice_count int;
begin
  select count(*) into notice_count from private.alert_events where recipient_id in (worker,creator);
  foreach recipient in array array[creator,worker] loop
    line:=private.read_domain(recipient,'messages.thread',ref);
    perform pg_temp.expect(line->'applicationNote'=intro
      and line @> '{"posts":[],"last":null,"unread":0,"readThrough":0,"kind":"APPLICATION"}'
      and (line->>'waitingForOwner')::boolean=(recipient=worker)
      and (line->>'writable')::boolean=(recipient=creator),'correct private side and untouched state');
    perform pg_temp.expect(private.read_domain(recipient,'messages.list','{}')='[]'::jsonb,'no inbox event for the note');
  end loop;
  perform pg_temp.expect(not exists(select from private.posts where thread_id=app)
    and (select count(*)=notice_count from private.alert_events where recipient_id in (worker,creator)),
    'no synthetic post or notice');
  perform pg_temp.expect(not (private.read_domain(creator,'messages.thread',jsonb_build_object('id',other_app))?'applicationNote'),
    'application without a note remains empty');
  begin
    perform private.write_domain(worker,'messages.send',ref||'{"text":"Prerano"}');
    raise exception 'the note allowed the worker to open the conversation';
  exception when raise_exception then if sqlerrm<>'CHAT_CLOSED' then raise; end if; end;
  perform private.write_domain(creator,'messages.send',ref||'{"text":"Koji termin?"}');
  line:=private.read_domain(worker,'messages.thread',ref);
  perform pg_temp.expect(line->'applicationNote'=intro and line @> '{"unread":1,"writable":true,"last":{"position":1}}'
    and jsonb_array_length(line->'posts')=1,'first message still occupies position one');
  perform pg_temp.expect(not (private.read_domain(worker,'messages.list','{}')->0?'applicationNote'),
    'inbox has no copy of the note');
  perform private.write_domain(worker,'messages.send',ref||'{"text":"Posle podne."}');
  perform pg_temp.pick(creator,app);
  perform pg_temp.pick(creator,other_app);
  line:=private.read_domain(creator,'messages.thread',ref);
  perform pg_temp.expect(line->'applicationNote'=intro and line->>'kind'='AGREEMENT' and
    jsonb_array_length(line->'posts')=2,'kept exactly once after selection');
  perform pg_temp.expect(not (private.read_domain(colleague,'messages.thread',jsonb_build_object('id',job))?'applicationNote'),
    'group receives no private note');
  insert into private.posts(thread_id,position,author_id,kind,text_body)
    select app,n,creator,'TEXT','Dalji dogovor' from generate_series(3,40) n;
  update private.threads set last_position=40,last_at=clock_timestamp() where id=app;
  line:=private.read_domain(worker,'messages.thread',ref);
  perform pg_temp.expect(jsonb_array_length(line->'posts')=40 and not (line?'applicationNote'),
    'full page retains the older messages affordance');
  line:=private.read_domain(worker,'messages.thread',ref||'{"before":1}');
  perform pg_temp.expect(line->'applicationNote'=intro and line->'posts'='[]'::jsonb,'exact boundary');
  perform private.write_domain(worker,'messages.send',ref||'{"text":"U redu."}');
  line:=private.read_domain(creator,'messages.thread',ref);
  perform pg_temp.expect(not (line?'applicationNote') and line#>>'{posts,39,position}'='2','no early note at 41');
  line:=private.read_domain(creator,'messages.thread',ref||'{"before":2}');
  perform pg_temp.expect(line->'applicationNote'=intro and jsonb_array_length(line->'posts')=1,'oldest page only');
  update private.applications set note=null where id=app;
  perform pg_temp.expect(not (private.read_domain(creator,'messages.thread',ref||'{"before":2}')?'applicationNote'),
    'retirement of the source also retires context');
end $$;
