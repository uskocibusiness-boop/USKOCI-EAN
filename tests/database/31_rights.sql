-- Run via scripts/local/contracts.py with 00_fixture.sql and BEGIN / ROLLBACK.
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
  owner_a uuid:=pg_temp.person('Lena');
  worker_a uuid:=pg_temp.person('Mina','RS',true);
  second_person uuid:=pg_temp.person('Vid','RS',true);
  first_job uuid:=pg_temp.task(owner_a,2);
  applicant uuid:=pg_temp.apply_for(worker_a,first_job);
  first_g uuid:=pg_temp.pick(owner_a,applicant);
  second_g uuid:=pg_temp.pick(owner_a,pg_temp.apply_for(second_person,first_job));
  aa uuid:=gen_random_uuid(); ab uuid:=gen_random_uuid(); ba uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid(); item jsonb; next_item jsonb; page jsonb; records jsonb:='[]';
  cursor_at integer:=0; page_count integer:=0; text_data text;
begin
  insert into auth.users(id,email,email_confirmed_at) values
    (worker_a,worker_a||'@owned.invalid',now()),(owner_a,owner_a||'@excluded.invalid',now());
  insert into auth.sessions(id,user_id) values(aa,worker_a),(ab,worker_a),(ba,owner_a);
  perform private.write_domain(owner_a,'messages.send',jsonb_build_object('id',applicant,'text','Private peer post'));
  perform private.write_domain(worker_a,'messages.send',jsonb_build_object('id',applicant,'text','My own post'));
  update private.agreement_events set detail='Private peer event' where agreement_id=first_g and actor=owner_a;
  update private.agreement_events set detail='Foreign private contract' where agreement_id=second_g;
  insert into private.schedule_entries(user_id,agreement_id,local_date,zone,note) values
    (worker_a,first_g,current_date,'Europe/Belgrade','My schedule note'),
    (owner_a,first_g,current_date,'Europe/Belgrade','Private peer schedule');
  insert into private.alert_events(recipient_id,kind,data,dedupe_key)
    select worker_a,'ACCOUNT','{}','local-only:'||i from generate_series(1,105) i;
  perform private.write_domain(worker_a,'account.block',jsonb_build_object('userId',owner_a));
  perform pg_temp.expect(not has_function_privilege('authenticated','private.own_records(uuid)','EXECUTE')
    and not has_table_privilege('authenticated','private.account_export_rows','SELECT')
    and not has_table_privilege('anon','private.account_exports','SELECT')
    and not has_function_privilege('service_role','private.account_housekeeping(integer)','EXECUTE')
    and not has_function_privilege('authenticated','private.account_auth_ready(uuid,uuid)','EXECUTE'),
    'maintenance tables and functions are not RPCs');
  perform pg_temp.as_member(worker_a,aa);
  set local role authenticated;
  perform pg_temp.refuse('account.export','{}','CONFIRM_REQUIRED',true);
  perform pg_temp.refuse('account.export','{"confirm":"true"}','CONFIRM_REQUIRED',true);
  perform pg_temp.refuse('account.export',jsonb_build_object('confirm',true,'userId',owner_a),'CONFIRM_REQUIRED',true);
  item:=public.uskoci_commit('account.export','{"confirm":true}',rid);
  perform pg_temp.expect(item-'id'='{}' and item?'id'
    and public.uskoci_commit('account.export','{"confirm":true}',rid)=item,'minimal replayable receipt');
  perform pg_temp.refuse('account.page',item||'{"cursor":-1}','INVALID_INPUT');
  perform pg_temp.refuse('account.page',item||'{"cursor":"0"}','INVALID_INPUT');
  perform pg_temp.refuse('account.page',item||'{"cursor":0.4}','INVALID_INPUT');
  perform pg_temp.refuse('account.page',item||jsonb_build_object('userId',owner_a),'INVALID_INPUT');
  perform pg_temp.as_member(worker_a,ab);
  perform pg_temp.refuse('account.page',item,'UNAVAILABLE');
  perform pg_temp.as_member(owner_a,ba);
  perform pg_temp.refuse('account.page',item,'UNAVAILABLE');
  perform pg_temp.as_member(worker_a,aa);
  reset role;
  update private.accounts set display_name='Novo ime' where id=worker_a;
  update private.accounts set status='SUSPENDED' where id=owner_a;
  set local role authenticated;
  page:=public.uskoci_read('account.blocked');
  perform pg_temp.expect(page#>>'{0,id}'=owner_a::text and page#>'{0,name}'='null','restricted blocked users unnamed');
  loop
    page:=public.uskoci_read('account.page',case when cursor_at=0 then item
      else item||jsonb_build_object('cursor',cursor_at) end);
    records:=records||(page->'rows');
    page_count:=page_count+1;
    perform pg_temp.expect(jsonb_array_length(page->'rows')<=50 and page_count<10,'bounded page');
    exit when page->'next'='null';
    perform pg_temp.expect((page->>'next')::int=cursor_at+50,'ordered cursor');
    cursor_at:=(page->>'next')::int;
  end loop;
  text_data:=records::text;
  perform pg_temp.expect(page_count>=3 and text_data like '%Mina%' and text_data not like '%Novo ime%'
    and text_data like '%My own post%' and text_data like '%My schedule note%' and text_data like '%@owned.invalid%'
    and text_data like '%'||first_g::text||'%' and text_data like '%WORK_PROFILE%','personal snapshot retained');
  perform pg_temp.expect(text_data not like '%Private peer%' and text_data not like '%Foreign private%'
    and text_data not like '%@excluded.invalid%' and text_data not like '%Ulaz u dvorištu%'
    and text_data not like '%'||second_g::text||'%' and text_data not like '%'||owner_a::text||'%'
    and text_data not like '%'||aa::text||'%' and text_data not like '%local-only:%','no private data from peers or session');
  next_item:=public.uskoci_commit('account.export','{"confirm":true}',gen_random_uuid());
  perform pg_temp.refuse('account.page',item,'UNAVAILABLE');
  perform pg_temp.expect(public.uskoci_read('account.page',next_item)::text like '%Novo ime%','new snapshot');
  reset role;
  update private.account_exports set expires_at=now()-interval '1 second' where id=(next_item->>'id')::uuid;
  set local role authenticated;
  perform pg_temp.refuse('account.page',next_item,'UNAVAILABLE');
  reset role;
  perform private.account_housekeeping();
  perform pg_temp.expect(not exists(select from private.account_export_rows where export_id=(next_item->>'id')::uuid),
    'expiry removes materialized rows');
  set local role authenticated;
  item:=public.uskoci_commit('account.export','{"confirm":true}',gen_random_uuid());
  reset role;
  delete from auth.sessions where user_id=worker_a and id=aa;
  perform pg_temp.expect(not exists(select from private.account_exports where id=(item->>'id')::uuid),
    'signout removes materialization');
  set local role authenticated;
  perform pg_temp.refuse('account.page',item,'SESSION_EXPIRED');
  reset role;
end $$;
