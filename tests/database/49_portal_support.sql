-- Synthetic users and browser proofs. Invoke only with 00_fixture in ROLLBACK.
create function pg_temp.portal_user(member uuid, method text default 'otp') returns uuid
language plpgsql as $$
declare sid uuid:=gen_random_uuid();
begin
  insert into auth.users(id,email_confirmed_at,email) values(member,now(),member::text||'@uskoci.test');
  insert into auth.sessions(id,user_id,created_at) values(sid,member,now());
  insert into auth.mfa_amr_claims(id,session_id,created_at,updated_at,authentication_method)
    values(gen_random_uuid(),sid,now(),now(),method);
  return sid;
end $$;
create function pg_temp.portal_session(member uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member,'session_id',sid,
    'role','authenticated','email',member::text||'@uskoci.test',
    'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;

create function pg_temp.refuse_portal(op text,body jsonb,code text,rid uuid default null) returns void
language plpgsql as $$
begin
  perform public.uskoci_rights(op,body,rid);
  raise exception 'Unexpected grant for %',op;
exception when raise_exception then if sqlerrm<>code then raise; end if;
end $$;
grant execute on function pg_temp.portal_session(uuid,uuid),pg_temp.expect(boolean,text),
  pg_temp.refuse_portal(text,jsonb,text,uuid) to authenticated;

do $$
declare
  sender uuid:=pg_temp.person('Teja'); stranger uuid:=pg_temp.person('Uros');
  helper uuid:=pg_temp.person('Mirna','BA'); a uuid:=pg_temp.portal_user(sender);
  b uuid:=pg_temp.portal_user(stranger); agent_sid uuid:=pg_temp.portal_user(helper);
  req uuid:=gen_random_uuid(); result jsonb; inbox jsonb; topic jsonb;
  own_id uuid; details jsonb; payload jsonb:='{"topic":"PRIVACY","text":"Provera ličnih podataka."}';
begin
  update private.markets set state='CLOSED' where id='RS';
  update private.accounts set status='SUSPENDED' where id=sender;
  insert into private.support_agents(user_id,scope,expires_at) values(helper,'PRIVACY',now()+interval '1 hour');
  perform pg_temp.portal_session(sender,a);
  set local role authenticated;
  perform pg_temp.refuse_portal('create',payload||'{"topic":"REPORT"}','INVALID_INPUT',req);
  perform pg_temp.refuse_portal('create',payload||'{"operator":true}','INVALID_INPUT',req);
  perform pg_temp.refuse_portal('create',payload||'{"text":" "}','INVALID_INPUT',req);
  perform pg_temp.refuse_portal('create',payload||'{"text":123456}','INVALID_INPUT',req);
  perform pg_temp.refuse_portal('create',payload||jsonb_build_object('text',repeat('A',3001)),'INVALID_INPUT',req);
  perform pg_temp.refuse_portal('create',payload||jsonb_build_object('mediaId',gen_random_uuid()),'INVALID_INPUT',req);
  result:=public.uskoci_rights('create',payload,req);
  own_id:=(result->>'id')::uuid;
  perform pg_temp.expect(result->>'number' like 'U-%' and result->>'version'='1','stable case reference');
  perform pg_temp.expect(public.uskoci_rights('create',payload,req)=result
    and public.uskoci_rights('create',payload,gen_random_uuid())=result,'lost receipt from another tab');
  perform pg_temp.refuse_portal('create',payload||'{"topic":"SERVICE"}','REQUEST_REUSED',req);
  inbox:=public.uskoci_rights('inbox','{}',null);
  perform pg_temp.expect(jsonb_array_length(inbox->'items')=1 and inbox#>>'{items,0,id}'=own_id::text
    and inbox::text not like '%Provera%','list has no correspondence');
  topic:=jsonb_build_object('caseId',own_id);
  details:=public.uskoci_rights('read',topic,null);
  perform pg_temp.expect(details#>>'{events,0,text}'=payload->>'text' and details->>'canReply'='true',
    'owner reads own case');
  perform pg_temp.refuse_portal('appeal',topic||'{"version":1,"text":"Ponovite proveru."}','UNAVAILABLE',gen_random_uuid());
  perform pg_temp.portal_session(stranger,b);
  perform pg_temp.refuse_portal('read',topic,'UNAVAILABLE');
  perform pg_temp.refuse_portal('inbox',jsonb_build_object('before',own_id),'UNAVAILABLE');
  perform pg_temp.refuse_portal('reply',topic||'{"version":1,"text":"Tuđa poruka."}','UNAVAILABLE',gen_random_uuid());
  perform pg_temp.portal_session(sender,a);
  result:=public.uskoci_rights('reply',topic||'{"version":1,"text":"Dopuna."}',gen_random_uuid());
  perform pg_temp.refuse_portal('reply',topic||'{"version":1,"text":"Zakasnela dopuna."}','STALE',gen_random_uuid());
  perform pg_temp.portal_session(helper,agent_sid);
  perform pg_temp.refuse_portal('read',topic,'UNAVAILABLE');
  perform public.uskoci_commit('support.claim',topic||'{"version":2}',gen_random_uuid());
  perform public.uskoci_commit('support.view',topic,gen_random_uuid());
  perform public.uskoci_commit('support.decide',topic||'{"version":3,"outcome":"ACCEPTED",
    "reason":"PRIVACY","text":"Pitanje je obrađeno."}',gen_random_uuid());
  perform pg_temp.portal_session(sender,a);
  details:=public.uskoci_rights('read',topic,null);
  perform pg_temp.expect(details->>'appealable'='true' and details->>'status'='DECIDED'
    and details::text like '%obrađeno%' and details::text not like '%'||helper::text||'%'
    and details::text not like '%CLAIM%' and details::text not like '%Mirna%',
    'owner sees answer without operator or claim events');
  result:=public.uskoci_rights('appeal',topic||'{"version":4,"text":"Molim drugačiju proveru."}',gen_random_uuid());
  details:=public.uskoci_rights('read',topic,null);
  perform pg_temp.expect(details->>'appealable'='false' and details->>'status'='APPEAL',
    'appeal reaches the separate review queue');
  perform pg_temp.refuse_portal('appeal',topic||'{"version":5,"text":"Dupla žalba."}','UNAVAILABLE',gen_random_uuid());
  reset role;
  perform pg_temp.expect((select count(*)=1 from private.support_cases c
    where c.owner_id=sender and c.assignee_id is null and c.status='APPEAL'),'single private case');
end $$;
