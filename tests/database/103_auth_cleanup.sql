-- Auth reservations are scoped to the worker and expire independently of account.close.
do $test$
declare
  first_a uuid:=pg_temp.person('Primer');
  second_a uuid:=pg_temp.person('Primer');
  sid uuid:=gen_random_uuid(); sid2 uuid:=gen_random_uuid(); receipt jsonb;
  item jsonb; items jsonb; again jsonb; old_item jsonb; wait_minutes integer;
  late_file text:=gen_random_uuid()::text||'.jpg'; diff double precision;
begin
  perform pg_temp.expect(not has_function_privilege('anon','public.uskoci_maintenance(text,jsonb)','execute')
    and not has_function_privilege('authenticated','public.uskoci_maintenance(text,jsonb)','execute')
    and not has_function_privilege('authenticated','gateway.maintenance(text,jsonb)','execute')
    and not has_function_privilege('service_role','private.account_auth_ready(uuid,uuid)','execute')
    and not has_table_privilege('service_role','private.account_closures','SELECT')
    and has_function_privilege('service_role','public.uskoci_maintenance(text,jsonb)','execute'),
    'unchanged authority');
  insert into auth.users(id,email_confirmed_at) values(first_a,now()),(second_a,now());
  insert into auth.sessions(id,user_id) values(sid,first_a),(sid2,second_a);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',first_a,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  receipt:=public.uskoci_commit('account.close','{"confirm":true}',gen_random_uuid());
  reset role;
  perform pg_temp.expect(private.account_auth_ready(first_a,(receipt->>'id')::uuid),'original pair remains private');
  item:=jsonb_build_object('userId',first_a,'requestId',receipt->>'id');
  perform pg_temp.expect(public.uskoci_maintenance('auth_ready',item)='false','no service lease from closure receipt');
  items:=public.uskoci_maintenance('auth_work','{}');
  item:=items->0;
  perform pg_temp.expect(jsonb_array_length(items)=1 and item->>'userId'=first_a::text
    and item->>'requestId'<>receipt->>'id' and (item-'userId'-'requestId')='{}'
    and public.uskoci_maintenance('auth_work','{}')='[]','one bounded service reservation');
  perform pg_temp.expect(public.uskoci_maintenance('auth_ready',item||jsonb_build_object('userId',second_a))='false'
    and public.uskoci_maintenance('auth_ready',item||'{"more":true}')='false'
    and public.uskoci_maintenance('auth_ready',item||'{"requestId":"bad"}')='false'
    and public.uskoci_maintenance('auth_ready',item-'userId')='false'
    and public.uskoci_maintenance('auth_ready',item||'{"requestId":null}')='false','other identities or invalid payload');
  select extract(epoch from (auth_next_at-auth_until)) into diff from private.account_closures where user_id=first_a;
  perform pg_temp.expect(diff=30,'initial retry after 60 seconds');
  -- Nepoznat ishod preuzimanja. Prva rezervacija nije potrošena do isteka.
  update private.account_closures set auth_until=now()-interval '1 minute' where user_id=first_a;
  perform pg_temp.expect(public.uskoci_maintenance('auth_ready',item)='false','expired');
  perform pg_temp.expect(public.uskoci_maintenance('auth_work','{}')='[]','paused after expiry');
  foreach wait_minutes in array array[2,4,8,16,16,16] loop
    old_item:=item;
    -- Pomeramo samo rezervaciju u sintetičkom primeru.
    update private.account_closures set auth_until=case when auth_ticket is not null then now()-interval '1 minute' end,
      auth_next_at=now()-interval '1 second' where user_id=first_a;
    items:=public.uskoci_maintenance('auth_work','{}');
    item:=items->0;
    perform pg_temp.expect(item->>'userId'=first_a::text and item<>old_item,'new reservation same account');
    perform pg_temp.expect(public.uskoci_maintenance('auth_ready',old_item)='false','superseded ticket rejected');
    select extract(epoch from (auth_next_at-auth_until)) into diff from private.account_closures where user_id=first_a;
    perform pg_temp.expect(diff=wait_minutes*60-30,'bounded backoff');
    if wait_minutes=2 then
      begin
        insert into storage.objects(bucket_id,name,owner_id) values('uskoci-media',late_file,first_a::text);
        perform pg_temp.expect(public.uskoci_maintenance('auth_ready',item)='false','late object blocks Admin');
        perform pg_temp.expect((select auth_ticket is null from private.account_closures where user_id=first_a)
          and public.uskoci_maintenance('auth_ready',item)='false','lost eligibility consumes ticket');
        raise exception 'ROLLBACK_STORAGE_FIXTURE';
      exception when raise_exception then if sqlerrm<>'ROLLBACK_STORAGE_FIXTURE' then raise; end if; end;
    elsif wait_minutes=4 then
      -- Izostala je potvrda o preuzimanju. Drugi poziv ne sme preskočiti pauzu.
      perform pg_temp.expect(public.uskoci_maintenance('auth_work','{}')='[]','no tight reclaim');
    else
      perform pg_temp.expect(public.uskoci_maintenance('auth_ready',item)='true','eligible once');
      perform pg_temp.expect(public.uskoci_maintenance('auth_ready',item)='false','replay blocked');
    end if;
  end loop;
  perform pg_temp.expect(private.account_auth_ready(first_a,(receipt->>'id')::uuid)
    and (select auth_ticket is null and auth_round=4 from private.account_closures where user_id=first_a),
    'a consumed ticket is not proof of removal');
  -- Ni beskonačan broj prethodnih pokušaja ne menja prijemni broj ili ishod zahteva.
  set local role authenticated;
  again:=public.uskoci_commit('account.close','{"confirm":true}',gen_random_uuid());
  reset role;
  perform pg_temp.expect(again=receipt and (select count(*)=1 from private.account_closures where user_id=first_a),
    'stable closure receipt');
end $test$;

-- Ten unresponsive accounts must not block the eleventh request.
do $fair$
declare
  people uuid[]:='{}';
  actor uuid; i integer; first_batch jsonb; next_batch jsonb;
begin
  for i in 1..12 loop
    actor:=pg_temp.person('Primer');
    people:=array_append(people,actor);
    insert into auth.users(id,email_confirmed_at) values(actor,now());
    update private.accounts set status='CLOSING' where id=actor;
    insert into private.account_closures(user_id,requested_at,scrubbed_at)
      values(actor,now()-(13-i)*interval '1 minute',clock_timestamp());
  end loop;
  first_batch:=public.uskoci_maintenance('auth_work','{}');
  next_batch:=public.uskoci_maintenance('auth_work','{}');
  perform pg_temp.expect(jsonb_array_length(first_batch)=10 and jsonb_array_length(next_batch)=2
    and (select array_agg((j->>'userId')::uuid order by n)
      from jsonb_array_elements(first_batch||next_batch) with ordinality x(j,n))=people
    and public.uskoci_maintenance('auth_work','{}')='[]','later accounts advance without waiting for Admin');
end $fair$;
