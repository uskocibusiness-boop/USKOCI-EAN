-- Execute together with tests/database/00_fixture.sql inside BEGIN / ROLLBACK.
-- All identifiers, roles, grant assignments and media records are synthetic.
create function pg_temp.as_account(actor uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object(
    'role','authenticated','sub',actor,'session_id',sid)::text,true);
end $$;
create function pg_temp.denied_rpc(op text,body jsonb,expected text default 'UNAVAILABLE')
returns void language plpgsql as $$
begin
  perform public.uskoci_read(op,body);
  raise exception 'Unexpected access via %',op;
exception when raise_exception then if sqlerrm<>expected then raise; end if;
end $$;
-- Only the three temporary assertions/helpers in this test session.
grant execute on function pg_temp.expect(boolean,text),pg_temp.as_account(uuid,uuid),
  pg_temp.denied_rpc(text,jsonb,text) to authenticated;
do $$
declare
  requester uuid:=pg_temp.person('Petra'); staff uuid:=pg_temp.person('Petar'); third uuid:=pg_temp.person('Ivana');
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  photo uuid:=gen_random_uuid(); request_id uuid:=gen_random_uuid(); view_id uuid:=gen_random_uuid();
  data jsonb; ref jsonb; receipt jsonb; viewed jsonb; ticket uuid; event uuid;
begin
  insert into auth.users(id,email_confirmed_at) values(requester,now()),(staff,now()),(third,now());
  insert into auth.sessions(id,user_id) values(a,requester),(b,staff),(c,third);
  insert into private.support_agents(user_id,scope,expires_at) values(staff,'SERVICE',now()+interval '1 hour');
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    values(photo,requester,'SUPPORT_PHOTO','image/jpeg',320,repeat('3',64),'READY');
  perform pg_temp.as_account(requester,a);
  set local role authenticated;
  data:=jsonb_build_object('topic','SERVICE','mediaId',photo,'text','Pitanje o usluzi.');
  receipt:=public.uskoci_commit('support.create',data,request_id);
  ticket:=(receipt->>'id')::uuid;
  ref:=jsonb_build_object('caseId',ticket);
  perform pg_temp.expect(public.uskoci_commit('support.create',data,request_id)=receipt,'creation replay');
  perform pg_temp.expect(receipt=jsonb_build_object('id',ticket,'version',1),'receipt does not grant access');
  perform pg_temp.expect(public.uskoci_read('support.inbox')#>>'{items,0,id}'=ticket::text,'personal inbox');
  perform pg_temp.denied_rpc('support.queue','{}');
  data:=jsonb_build_object('mediaId',photo);
  perform pg_temp.expect(public.uskoci_read('media.get',data)->>'state'='ATTACHED','attached media');
  perform pg_temp.as_account(third,c);
  perform pg_temp.denied_rpc('support.get',ref);
  perform pg_temp.denied_rpc('media.get',data);
  perform pg_temp.as_account(staff,b);
  perform pg_temp.denied_rpc('media.get',data);
  perform public.uskoci_commit('support.claim',ref||'{"version":1}',gen_random_uuid());
  perform pg_temp.denied_rpc('media.get',data);
  viewed:=public.uskoci_commit('support.view',ref,view_id);
  perform pg_temp.expect(public.uskoci_read('support.get',ref)->>'mine'='false','assigned details');
  perform pg_temp.expect(public.uskoci_read('media.get',data)->>'id'=photo::text,'assigned media after view');
  perform public.uskoci_commit('support.reply',ref||'{"version":2,"text":"Primili smo pitanje."}',gen_random_uuid());
  perform pg_temp.denied_rpc('media.get',data);
  perform pg_temp.expect(public.uskoci_commit('support.view',ref,view_id)=viewed,'old view receipt unchanged');
  perform pg_temp.denied_rpc('support.get',ref);
  perform public.uskoci_commit('support.view',ref,gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('media.get',data)->>'id'=photo::text,'fresh observation');
  reset role;
  update private.support_agents set revoked_at=now() where user_id=staff;
  select e.id into event from private.alert_events e where e.kind='SUPPORT' and e.data=ref and e.recipient_id=requester;
  perform pg_temp.expect(event is not null and private.alert_target_allowed(requester,'SUPPORT',ref)
    and not private.alert_target_allowed(staff,'SUPPORT',ref),'only requester can follow notification');
  set local role authenticated;
  perform pg_temp.denied_rpc('support.get',ref);
  perform pg_temp.denied_rpc('media.get',data);
  perform pg_temp.as_account(requester,a);
  perform pg_temp.expect(public.uskoci_read('support.get',ref)#>>'{events,2,text}'='Primili smo pitanje.','requester reply');
  reset role;
  delete from auth.sessions where id=a and user_id=requester;
  set local role authenticated;
  perform pg_temp.denied_rpc('support.get',ref,'SESSION_EXPIRED');
  perform pg_temp.denied_rpc('media.get',data,'SESSION_EXPIRED');
  reset role;
end $$;
