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
  owner_id uuid:=pg_temp.person('Una'); worker uuid:=pg_temp.person('Tim','RS',true);
  limited uuid:=pg_temp.person('Dara'); guest uuid:=pg_temp.person('Marina');
  first uuid:=pg_temp.portal_user(owner_id); second uuid:=pg_temp.portal_user(limited);
  password_id uuid:=pg_temp.portal_user(guest,'password');
  job uuid:=pg_temp.task(owner_id); application uuid:=pg_temp.apply_for(worker,job);
  agreement uuid:=pg_temp.pick(owner_id,application);
  request_id uuid:=gen_random_uuid();
  result jsonb;
begin
  perform pg_temp.expect(not has_function_privilege('anon','public.uskoci_rights(text,jsonb,uuid)','EXECUTE')
    and not has_function_privilege('authenticated','private.portal_identity()','EXECUTE')
    and not has_function_privilege('service_role','gateway.uskoci_rights(text,jsonb,uuid)','EXECUTE'),
    'no anonymous, staff bypass or service key route');
  update private.markets set state='CLOSED' where id='RS';
  update private.accounts set status='SUSPENDED' where id=limited;
  perform pg_temp.portal_session(guest,password_id);
  set local role authenticated;
  perform pg_temp.refuse_portal('status','{}','SESSION_EXPIRED');
  perform pg_temp.refuse_portal('close','{"confirm":true}','SESSION_EXPIRED',request_id);
  perform pg_temp.portal_session(guest,first);
  perform pg_temp.refuse_portal('status','{}','SESSION_EXPIRED');
  perform pg_temp.portal_session(owner_id,first);
  perform pg_temp.expect(public.uskoci_rights('status','{}',null)='{"status":"AVAILABLE"}',
    'owner can still verify identity after withdrawal');
  perform pg_temp.refuse_portal('close','{}','CONFIRM_REQUIRED',request_id);
  perform pg_temp.refuse_portal('close','{"confirm":false}','CONFIRM_REQUIRED',request_id);
  perform pg_temp.refuse_portal('close',jsonb_build_object('confirm',true,'userId',limited),
    'CONFIRM_REQUIRED',request_id);
  perform pg_temp.refuse_portal('close','{"confirm":true}','ACTIVE_AGREEMENTS',request_id);
  perform pg_temp.refuse_portal('close','{"confirm":true}','INVALID_INPUT');
  perform pg_temp.refuse_portal('agent','{}','INVALID_INPUT');
  reset role;
  update auth.sessions set created_at=now()-interval '11 minutes' where id=first;
  set local role authenticated;
  perform pg_temp.refuse_portal('inbox','{}','SESSION_EXPIRED');
  reset role;
  update auth.users set email='changed-'||owner_id::text||'@uskoci.test' where id=owner_id;
  update auth.sessions set created_at=now() where id=first;
  set local role authenticated;
  perform pg_temp.refuse_portal('inbox','{}','SESSION_EXPIRED');
  perform pg_temp.portal_session(limited,second);
  perform pg_temp.expect(public.uskoci_rights('status','{}',null)->>'status'='AVAILABLE',
    'restricted account can request closure');
  result:=public.uskoci_rights('close','{"confirm":true}',request_id);
  perform pg_temp.expect(result->>'status'='CLOSING' and result->>'id' is not null,
    'existing account.close grants an explicit request only');
  perform pg_temp.expect(public.uskoci_rights('close','{"confirm":true}',request_id)=result,
    'closure replay after ambiguous response');
  perform pg_temp.expect(public.uskoci_rights('status','{}',null)->>'status'='CLOSING',
    'non-destructive status check');
  perform pg_temp.refuse_portal('inbox','{}','ACCOUNT_REQUIRED');
  reset role;
  perform pg_temp.expect((select count(*)=1 from private.account_closures where user_id=limited)
    and not exists(select from private.account_closures where user_id in (guest,owner_id)),
    'only verified owner affected');
  delete from auth.sessions where id=second;
  set local role authenticated;
  perform pg_temp.refuse_portal('status','{}','SESSION_EXPIRED');
  reset role;
end $$;
