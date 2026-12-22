create function pg_temp.step(actor uuid,target uuid,action text,detail text default null)
returns jsonb language sql as $$
  select private.write_domain(actor,'agreements.'||action,
    jsonb_build_object('id',target,'version',(select version from private.agreements where id=target),
      'confirm',true,'detail',detail,'shareDetail',true))
$$;

create function pg_temp.closed_chat(actor uuid,ref uuid) returns boolean language plpgsql as $$
begin
  perform private.write_domain(actor,'messages.send',jsonb_build_object('id',ref,'text','Nova poruka.'));
  return false;
exception when raise_exception then
  if sqlerrm not in ('CHAT_CLOSED','UNAVAILABLE') then raise; end if;
  return true;
end $$;

set local track_functions='pl';
create function pg_temp.unavailable(actor uuid,ref uuid) returns boolean language plpgsql as $$
begin
  perform private.read_domain(actor,'messages.thread',jsonb_build_object('id',ref));
  return false;
exception when raise_exception then
  if sqlerrm<>'UNAVAILABLE' then raise; end if;
  return true;
end $$;

create function pg_temp.calls() returns bigint language sql volatile as $$
  select coalesce((select calls from pg_stat_xact_user_functions where
    funcid='private.rs_thread_due(private.threads,private.jobs)'::regprocedure),0)
$$;

create function pg_temp.check_read_window() returns jsonb language plpgsql as $$
declare
  a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Prvi','RS',true);
  c uuid:=pg_temp.person('Drugi','RS',true); d uuid:=pg_temp.person('Treći','RS',true);
  x uuid:=pg_temp.task(a,2); appb uuid:=pg_temp.apply_for(b,x); appc uuid:=pg_temp.apply_for(c,x);
  appd uuid:=pg_temp.apply_for(d,x); ag1 uuid; ag2 uuid;
  voice uuid:=gen_random_uuid(); photo uuid:=gen_random_uuid();
  old timestamptz:=now()-interval '500 days'; boundary timestamptz:=now()-interval '1 year';
  ct bigint; r jsonb; v jsonb; i int;
begin
  perform private.write_domain(a,'messages.send',jsonb_build_object('id',appd,'text','Kontakt za probu.'));
  perform private.write_domain(a,'messages.send',jsonb_build_object('id',appb,'text','Početak razgovora.'));
  ag1:=pg_temp.pick(a,appb);
  ag2:=pg_temp.pick(a,appc);
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state,duration_ms) values
    (voice,b,'MESSAGE_VOICE','audio/mp4',1024,repeat('0',64),'READY',1000),
    (photo,c,'MESSAGE_PHOTO','image/jpeg',1024,repeat('1',64),'READY',null);
  perform private.write_domain(b,'messages.send',jsonb_build_object('id',appb,'kind','MESSAGE_VOICE','mediaId',voice));
  perform private.write_domain(c,'messages.send',jsonb_build_object('id',x,'kind','MESSAGE_PHOTO','mediaId',photo));
  perform pg_temp.expect((select not private.can_chat(null,t,false) and not private.can_chat(a,t,null)
    from private.threads t where id=appb),'a missing actor or operation is never a reader');
  ct:=pg_temp.calls();
  for i in 1..3 loop
    perform private.read_domain(a,'messages.list',jsonb_build_object('taskId',x));
    perform private.read_domain(a,'messages.thread',jsonb_build_object('id',appb));
    perform private.read_domain(c,'messages.thread',jsonb_build_object('id',x));
    perform pg_temp.expect(private.media_visible(b,voice) and private.media_visible(a,photo),'fresh files');
  end loop;
  perform pg_temp.expect(pg_temp.calls()=ct,'no new query for ordinary reads');
  perform pg_temp.expect(pg_temp.unavailable(d,x) and pg_temp.unavailable(d,appb),'other participant refused');
  update private.applications set applied_at=old-interval '1 day',updated_at=old where job_id=x;
  update private.agreements set agreed_at=old where job_id=x;
  update private.threads set last_at=old+interval '1 day' where job_id=x and last_position>0;
  update private.posts set created_at=old+interval '1 day' where thread_id in (appb,x,appd);
  perform pg_temp.expect(not pg_temp.unavailable(a,appb) and not pg_temp.unavailable(b,x)
    and not pg_temp.unavailable(d,appd),'old messages, still active');
  perform pg_temp.expect(pg_temp.calls()>ct,'observer measures an actual due check');
  perform pg_temp.step(b,ag1,'submit');
  perform pg_temp.step(a,ag1,'confirm');
  update private.agreements set submitted_at=old+interval '5 days',done_at=boundary+interval '1 microsecond'
    where id=ag1;
  perform pg_temp.expect(not pg_temp.unavailable(a,appb) and private.media_visible(b,voice),'before private boundary');
  update private.agreements set done_at=boundary where id=ag1;
  perform pg_temp.expect(pg_temp.unavailable(a,appb) and pg_temp.unavailable(b,appb)
    and not private.media_visible(a,voice) and not private.media_visible(b,voice)
    and private.media_visible(a,photo) and not pg_temp.unavailable(a,x)
    and exists(select from private.posts where media_id=voice and not hidden),'individual cutoff, others still active');
  perform pg_temp.step(c,ag2,'submit');
  perform pg_temp.step(a,ag2,'confirm');
  update private.agreements set submitted_at=old+interval '6 days',done_at=now()-interval '720 hours' where id=ag2;
  update private.jobs set changed_at=now()-interval '720 hours'+interval '1 microsecond' where id=x;
  perform pg_temp.expect(not pg_temp.unavailable(a,appd),'not yet 30 days');
  update private.jobs set changed_at=now()-interval '720 hours' where id=x;
  perform pg_temp.expect(pg_temp.unavailable(a,appd) and pg_temp.unavailable(d,appd)
    and exists(select from private.posts where thread_id=appd and not hidden),'unselected before physical deletion');
  update private.agreements set done_at=boundary+interval '1 microsecond' where id=ag2;
  perform pg_temp.expect(not pg_temp.unavailable(a,x) and private.media_visible(c,photo),'before group boundary');
  insert into private.posts(thread_id,position,author_id,kind,text_body,created_at)
    select x,i1,a,'TEXT','Pogledajte.',old+interval '1 day' from generate_series(2,131) as i1;
  update private.threads set last_position=131 where id=x;
  update private.agreements set done_at=boundary where id=ag2;
  perform pg_temp.expect(not private.media_visible(a,photo) and not private.media_visible(c,photo)
    and exists(select from private.posts where media_id=photo and not hidden),'hidden before sweep');
  for i in 1..3 loop
    perform pg_temp.expect(pg_temp.unavailable(a,x) and pg_temp.unavailable(c,x)
      and private.read_domain(a,'messages.list',jsonb_build_object('taskId',x))='[]'::jsonb
      and private.read_domain(a,'messages.list',jsonb_build_object('taskId',x,'query','Pogledajte'))='[]'::jsonb
      and exists(select from private.posts where thread_id=x and not hidden),'not even between pages');
    r:=private.prune_conversations();
    perform pg_temp.expect((select count(*) from private.posts where thread_id=x)
      =greatest(0,131-64*i),'bounded group sweep');
  end loop;
  v:=private.read_domain(a,'messages.thread',jsonb_build_object('id',appb));
  perform pg_temp.expect(v->'posts'='[]'::jsonb and pg_temp.closed_chat(a,appb)
    and pg_temp.unavailable(a,x) and pg_temp.unavailable(a,appd),'empty private history and closed group');
  return '{"activeDueCalls":0,"oldButActive":true,"unselected30":true,"individualYear":true,
    "groupYear":true,"unreadablePagesRemaining":[131,67,3],"mediaDeniedBeforeSweep":2,
    "emptyClosedPrivateHistory":true}'::jsonb;
end $$;
select pg_temp.check_read_window();
