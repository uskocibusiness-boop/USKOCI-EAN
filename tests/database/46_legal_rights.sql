-- Rights on a restricted account or withdrawn market. Always run in a local rollback.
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

do $$
declare
  host uuid:=pg_temp.person('Ela'); member uuid:=pg_temp.person('Tina','RS',true);
  limited uuid:=pg_temp.person('Lenka'); blocked uuid:=pg_temp.person('Iris');
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  job uuid:=pg_temp.task(host);
  app uuid:=pg_temp.apply_for(member,job);
  agreement uuid:=pg_temp.pick(host,app);
  item jsonb; work jsonb; result jsonb;
begin
  insert into auth.users(id,email_confirmed_at) values(host,now()),(member,now()),(limited,now()),(blocked,now());
  insert into auth.sessions(id,user_id) values(a,host),(b,limited),(c,blocked);
  perform private.write_domain(limited,'account.block',jsonb_build_object('userId',host));
  update private.markets set state='CLOSED' where id='RS';
  perform pg_temp.as_member(host,a);
  set local role authenticated;
  perform pg_temp.expect(public.uskoci_read('account.self')->>'ready'='false','no product access after withdrawal');
  perform pg_temp.refuse('account.accept','{"market":"RS"}','MARKET_CLOSED',true);
  perform pg_temp.refuse('account.blocked','{}','ACCOUNT_REQUIRED');
  perform pg_temp.refuse('account.rename','{"name":"Test","version":1}','ACCOUNT_REQUIRED',true);
  perform pg_temp.refuse('account.close','{"confirm":true}','ACTIVE_AGREEMENTS',true);
  work:=public.uskoci_commit('account.export','{"confirm":true}',gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('account.page',work)::text like '%'||agreement::text||'%',
    'own agreement remains exportable after market withdrawal');
  perform pg_temp.as_member(limited,b);
  perform pg_temp.refuse('account.page',work,'UNAVAILABLE');
  perform pg_temp.refuse('account.export','{}','CONFIRM_REQUIRED',true);
  perform pg_temp.refuse('account.close','{"confirm":false}','CONFIRM_REQUIRED',true);
  item:=public.uskoci_commit('account.export','{"confirm":true}',gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('account.page',item)::text like '%Lenka%'
    and public.uskoci_read('account.page',item)::text not like '%Ela%','own details only after a block');
  result:=public.uskoci_commit('account.close','{"confirm":true}',gen_random_uuid());
  perform pg_temp.expect(result->>'status'='CLOSING','market withdrawal cannot force renewed terms for closure');
  perform pg_temp.refuse('account.page',item,'ACCOUNT_REQUIRED');
  perform pg_temp.refuse('account.export','{"confirm":true}','ACCOUNT_REQUIRED',true);
  reset role;

  update private.markets set state='TRIAL' where id='RS';
  update private.accounts set status='SUSPENDED' where id=blocked;
  perform pg_temp.as_member(blocked,c);
  set local role authenticated;
  perform pg_temp.refuse('tasks.get',jsonb_build_object('id',job),'ACCOUNT_REQUIRED');
  perform pg_temp.refuse('account.language','{"language":"en","version":1}','ACCOUNT_REQUIRED',true);
  item:=public.uskoci_commit('account.export','{"confirm":true}',gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('account.page',item)::text like '%Iris%',
    'suspended profile with a valid session can still request its own data');
  reset role;
  delete from auth.sessions where id=c;
  set local role authenticated;
  perform pg_temp.refuse('account.page',item,'SESSION_EXPIRED');
  perform pg_temp.refuse('account.close','{"confirm":true}','SESSION_EXPIRED',true);
  reset role;
  c:=gen_random_uuid();
  insert into auth.sessions(id,user_id) values(c,blocked);
  perform pg_temp.as_member(blocked,c);
  set local role authenticated;
  result:=public.uskoci_commit('account.close','{"confirm":true}',gen_random_uuid());
  perform pg_temp.expect(result->>'status'='CLOSING','suspension is not a waiver of a closure request');
  reset role;
end $$;
