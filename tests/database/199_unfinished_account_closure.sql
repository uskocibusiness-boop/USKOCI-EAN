-- Only an empty local fixture inside a rollback transaction, like 32_closure.sql.
-- No external service participates. All identities below are generated here.
create function pg_temp.as_member(member_id uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member_id,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;
create function pg_temp.refuse(op text,body jsonb,code text,write_op boolean default false)
returns void language plpgsql as $$
begin
  if write_op then perform public.uskoci_commit(op,body,gen_random_uuid());
  else perform public.uskoci_read(op,body); end if;
  raise exception 'Unexpected grant for %',op;
exception when raise_exception then if sqlerrm<>code then raise; end if;
end $$;
grant execute on function pg_temp.expect(boolean,text),pg_temp.as_member(uuid,uuid),
  pg_temp.refuse(text,jsonb,text,boolean) to authenticated;

do $setup$
declare
  unfinished_id uuid:=gen_random_uuid(); completed_id uuid:=gen_random_uuid();
  first_session uuid:=gen_random_uuid(); other_session uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid(); ticket uuid; response jsonb; current_account jsonb; work jsonb;
  email_fixture text:=unfinished_id::text||'@example.invalid';
  cancel_body jsonb:='{"confirm":true,"unfinished":true,"market":"RS","language":"sr-Cyrl"}';
  activate jsonb:='{"name":"Primer","market":"RS","language":"sr-Latn","adult":true,"agreed":true,
                   "termsVersion":"trial.1","privacyVersion":"trial.1"}';
begin
  if exists(select from auth.users) or exists(select from private.accounts)
    or exists(select from private.account_closures) or exists(select from private.account_exports)
    then raise exception 'An empty isolated local fixture is required'; end if;
  insert into auth.users(id,email,email_confirmed_at) values
    (unfinished_id,email_fixture,null),(completed_id,completed_id::text||'@example.invalid',now());
  insert into auth.sessions(id,user_id) values(first_session,unfinished_id),(other_session,completed_id);

  -- First possible order. Finishing setup wins. The older setup request cannot close this profile.
  perform pg_temp.as_member(completed_id,other_session);
  set local role authenticated;
  perform public.uskoci_commit('account.accept',activate,gen_random_uuid());
  perform pg_temp.refuse('account.close',cancel_body,'ACCOUNT_CHANGED',true);
  perform pg_temp.expect(public.uskoci_read('account.self')->>'ready'='true','completed profile stays active');
  reset role;
  update private.accounts set status='SUSPENDED' where id=completed_id;
  set local role authenticated;
  perform pg_temp.refuse('account.close',cancel_body,'ACCOUNT_CHANGED',true);
  reset role;

  perform pg_temp.as_member(unfinished_id,first_session);
  set local role authenticated;
  perform pg_temp.refuse('account.close',cancel_body,'SESSION_EXPIRED',true);
  reset role;
  update auth.users set email_confirmed_at=now() where id=unfinished_id and email=email_fixture;
  update private.markets set state='CLOSED' where id='RS';
  set local role authenticated;
  perform pg_temp.refuse('account.close','{"confirm":true}','ACCOUNT_REQUIRED',true);
  perform pg_temp.refuse('account.close',cancel_body-'confirm','CONFIRM_REQUIRED',true);
  perform pg_temp.refuse('account.close',cancel_body||'{"confirm":false}','CONFIRM_REQUIRED',true);
  perform pg_temp.refuse('account.close',cancel_body||jsonb_build_object('userId',completed_id),'CONFIRM_REQUIRED',true);
  perform pg_temp.refuse('account.close',cancel_body-'language','INVALID_INPUT',true);
  perform pg_temp.refuse('account.close',cancel_body||'{"language":"zz"}','INVALID_INPUT',true);
  perform pg_temp.refuse('account.close',cancel_body||'{"market":"ZZ"}','INVALID_INPUT',true);
  perform pg_temp.refuse('account.export',cancel_body,'ACCOUNT_REQUIRED',true);
  current_account:=public.uskoci_read('account.self');
  perform pg_temp.expect(current_account->>'userId'=unfinished_id::text
    and current_account @> '{"profile":null,"preferences":null,"ready":false}'::jsonb,
    'fresh account has no profile, preferences or accepted terms');

  -- Second possible order. An explicit closure wins even if the market has closed.
  response:=public.uskoci_commit('account.close',cancel_body,rid);
  ticket:=(response->>'id')::uuid;
  perform pg_temp.expect(ticket is not null and response->>'status'='CLOSING','acknowledged');
  perform pg_temp.expect(public.uskoci_commit('account.close',cancel_body,rid)=response
    and public.uskoci_commit('account.close',cancel_body,gen_random_uuid())=response
    and public.uskoci_commit('account.close','{"confirm":true}',gen_random_uuid())=response,'one closure after retry');
  current_account:=public.uskoci_read('account.self');
  perform pg_temp.expect(current_account->>'userId'=unfinished_id::text and current_account->>'ready'='false'
    and current_account#>>'{profile,status}'='CLOSING' and current_account#>>'{profile,id}'=unfinished_id::text
    and current_account->'preferences'='null'::jsonb,'read after a lost response');
  perform pg_temp.refuse('account.export','{"confirm":true}','ACCOUNT_REQUIRED',true);
  perform pg_temp.refuse('account.blocked','{}','ACCOUNT_REQUIRED');
  reset role;
  update private.markets set state='TRIAL' where id='RS';
  set local role authenticated;
  perform pg_temp.refuse('account.accept',activate,'ACCOUNT_REQUIRED',true);
  reset role;
  perform pg_temp.expect((select count(*)=1 from private.account_closures)
    and exists(select from private.accounts where id=unfinished_id and status='CLOSING'
      and display_name='Korisnik' and language='sr-Cyrl' and market='RS')
    and not exists(select from private.acceptances where user_id=unfinished_id)
    and not exists(select from private.acceptance_proofs where user_id=unfinished_id)
    and not exists(select from private.preferences where user_id=unfinished_id)
    and not exists(select from private.account_exports where user_id=unfinished_id)
    and not private.allowed(unfinished_id),'no acceptance, activation or export');
  perform pg_temp.expect(private.account_auth_ready(unfinished_id,ticket),'existing worker is eligible');
  work:=public.uskoci_maintenance('auth_work','{}');
  perform pg_temp.expect(jsonb_array_length(work)=1 and work->0->>'userId'=unfinished_id::text
    and work->0->>'requestId'<>ticket::text,'one ordinary worker reservation');
  perform pg_temp.expect(public.uskoci_maintenance('auth_ready',work->0)='true'::jsonb,'worker confirms readiness');
  perform private.account_housekeeping();
  perform pg_temp.expect(exists(select from private.account_closures where id=ticket and completed_at is null),
    'worker approval alone does not complete removal');

  -- Simulate only the Auth Admin outcome on the new local fixture, exactly as in 32_closure.sql.
  delete from auth.users where id=unfinished_id and email=email_fixture;
  perform private.account_housekeeping();
  perform pg_temp.expect(exists(select from private.account_closures where id=ticket and completed_at is not null)
    and exists(select from private.accounts where id=unfinished_id and status='REMOVED')
    and not exists(select from auth.sessions where user_id=unfinished_id)
    and exists(select from auth.users where id=completed_id)
    and exists(select from private.accounts where id=completed_id and status='SUSPENDED'),
    'only the intended fixture reaches completion');
  set local role authenticated;
  perform pg_temp.refuse('account.close',cancel_body,'SESSION_EXPIRED',true);
  reset role;
  perform pg_temp.expect((select count(*)=1 from private.account_closures where user_id=unfinished_id),
    'a finished closure stays final');
end $setup$;
