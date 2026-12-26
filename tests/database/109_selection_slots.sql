-- The contract runner supplies 00_fixture.sql and a rollback-only transaction.
create function pg_temp.cancel_selected(worker uuid,deal uuid) returns void language sql as $$
  select private.write_domain(worker,'agreements.cancel',jsonb_build_object('id',deal,
    'version',(select version from private.agreements where id=deal),'confirm',true,'detail','Promena termina'))
$$;

create function pg_temp.reject_choice(host uuid,app uuid,props jsonb,reason text) returns void
language plpgsql as $$
begin
  perform pg_temp.pick(host,app,props);
  raise exception 'Unexpected selection';
exception when raise_exception then if sqlerrm<>reason then raise; end if;
end $$;

-- A new 1,000 RSD job uses whole dinars. The 999.99 RSD control keeps its exact shares.
-- All amounts in the contract are in minor units.
do $$
declare
  host uuid:=pg_temp.person('Autor');
  first_worker uuid:=pg_temp.person('Jovan','RS',true);
  next_worker uuid:=pg_temp.person('Ana','RS',true);
  team uuid:=pg_temp.person('Tim','RS',true);
  total bigint;
  task uuid; first_deal uuid; app uuid; second_deal uuid;
  prior jsonb; expected jsonb; lower_price bigint; first_price bigint;
begin
  foreach total in array array[100000,99999] loop
    lower_price:=case when total=100000 then 33300 else 33333 end;
    first_price:=total-2*lower_price;
    task:=pg_temp.task(host,3,jsonb_build_object('price',jsonb_build_object('minor',total,'currency','RSD')));
    first_deal:=pg_temp.pick(host,pg_temp.apply_for(first_worker,task));
    perform pg_temp.expect((select assigned_slots=array[1] and amount=first_price
      from private.agreements where id=first_deal),'first applicant takes place 1 at its exact price');
    app:=pg_temp.apply_for(next_worker,task);
    prior:=private.read_domain(host,'applications.get',jsonb_build_object('id',app));
    expected:=jsonb_build_object('id',app,'state','PENDING','selectionStatus','ELIGIBLE',
      'selectionAmount',lower_price,'amount',lower_price,'minimum',lower_price);
    perform pg_temp.expect(prior @> expected,'places 2 and 3 have the same exact price');

    perform pg_temp.cancel_selected(first_worker,first_deal);
    perform pg_temp.expect((select state='OPEN' and free_slots=array[1,2,3] from private.jobs where id=task),
      'cancellation restores the first place');
    perform pg_temp.expect(private.read_domain(host,'applications.get',jsonb_build_object('id',app)) @> expected
      and private.read_domain(next_worker,'applications.get',jsonb_build_object('id',app)) @> expected
      and private.read_domain(host,'applications.list',jsonb_build_object('taskId',task,'pending',true)) @> jsonb_build_array(expected)
      and private.read_domain(next_worker,'applications.mine','{}') @> jsonb_build_array(expected),
      'restored place 1 cannot hide matching places from either list or detail');
    perform pg_temp.reject_choice(host,app,jsonb_build_object('taskVersion',prior->'taskVersion'),'STALE');
    perform pg_temp.reject_choice(host,app,jsonb_build_object('amount',greatest(first_price,lower_price+1)),'PRICE_CHANGED');
    perform pg_temp.reject_choice(host,app,'{"confirm":false}','CONFIRM_REQUIRED');
    second_deal:=pg_temp.pick(host,app);
    perform pg_temp.expect((select amount=lower_price and assigned_slots=case total
      when 100000 then array[2] else array[1] end from private.agreements where id=second_deal),
      'the first compatible place is assigned at the confirmed price');
    perform pg_temp.expect((select free_slots=case total when 100000 then array[1,3] else array[2,3] end
      from private.jobs where id=task),'only the assigned ID is removed');
    perform pg_temp.pick(host,pg_temp.apply_for(team,task,2));
    perform pg_temp.expect((select sum(amount)=total and count(*)=2 from private.agreements
      where job_id=task and state='ACTIVE') and (select state='FILLED' and free_slots='{}' from private.jobs where id=task),
      'the other two places fill the job without a lost or duplicated minor unit');
    perform pg_temp.expect((select amount=first_price and state='CANCELLED' and assigned_slots=array[1]
      from private.agreements where id=first_deal),'the old agreement stays unchanged');
  end loop;
end $$;

-- Price availability and number of places are separate constraints. Returning
-- an appropriate place can restore an unexpired application but not a retired one.
do $$
declare
  host uuid:=pg_temp.person('Autor');
  first_worker uuid:=pg_temp.person('Ana','RS',true);
  two uuid:=pg_temp.person('Tim','RS',true);
  reserve_team uuid:=pg_temp.person('Drugi tim','RS',true);
  solo uuid:=pg_temp.person('Luka','RS',true);
  exact_high uuid:=pg_temp.person('Ivan','RS',true);
  flexible uuid:=pg_temp.person('Mina','RS',true);
  task uuid:=pg_temp.task(host,3,'{"price":{"minor":100000,"currency":"RSD"}}');
  first_deal uuid:=pg_temp.pick(host,pg_temp.apply_for(first_worker,task));
  paired uuid:=pg_temp.apply_for(two,task,2);
  reserve uuid:=pg_temp.apply_for(reserve_team,task,2);
  single_app uuid:=pg_temp.apply_for(solo,task);
  one_deal uuid; two_deal uuid; high_app uuid; range_app uuid;
begin
  perform pg_temp.cancel_selected(first_worker,first_deal);
  perform pg_temp.expect(private.read_domain(host,'applications.get',jsonb_build_object('id',paired))
    @> '{"selectionAmount":66600,"selectionStatus":"ELIGIBLE"}','a team can take places 2 and 3');
  one_deal:=pg_temp.pick(host,single_app);
  perform pg_temp.expect(private.read_domain(host,'applications.get',jsonb_build_object('id',paired))
    @> '{"selectionAmount":null,"selectionStatus":"UNAVAILABLE","state":"PENDING","minimum":66600,"amount":66600}',
    'two free places but no pair within the accepted price');
  perform pg_temp.reject_choice(host,paired,'{"amount":66600}','PRICE_CHANGED');
  perform pg_temp.reject_choice(host,paired,'{"amount":66700}','PRICE_CHANGED');
  perform pg_temp.expect((select free_slots=array[1,3] from private.jobs where id=task)
    and not exists(select from private.agreements where application_id=paired),'failed choices reserve nothing');

  perform pg_temp.cancel_selected(solo,one_deal);
  two_deal:=pg_temp.pick(host,paired);
  perform pg_temp.expect((select amount=66600 and assigned_slots=array[2,3]
    from private.agreements where id=two_deal) and (select free_slots=array[1] from private.jobs where id=task),
    'an exact two-place choice leaves the expensive place free');
  perform pg_temp.expect(private.read_domain(host,'applications.get',jsonb_build_object('id',reserve))
    @> '{"selectionAmount":null,"selectionStatus":"NOT_ENOUGH_PLACES","state":"EXPIRED"}',
    'a second team really no longer fits');
  perform pg_temp.reject_choice(host,reserve,'{"amount":66600}','CLOSED');

  high_app:=pg_temp.apply_for(exact_high,task);
  perform pg_temp.cancel_selected(two,two_deal);
  range_app:=pg_temp.apply_for(flexible,task);
  perform pg_temp.expect(private.read_domain(host,'applications.get',jsonb_build_object('id',range_app))
    @> '{"amount":33400,"minimum":33300,"selectionAmount":33400,"selectionStatus":"ELIGIBLE"}',
    'a new applicant accepts both bounds but the owner sees a single exact price');
  perform pg_temp.reject_choice(host,range_app,'{"amount":33300}','PRICE_CHANGED');
  perform pg_temp.pick(host,range_app);
  perform pg_temp.expect(private.read_domain(host,'applications.get',jsonb_build_object('id',high_app))
    @> '{"selectionAmount":null,"selectionStatus":"UNAVAILABLE","minimum":33400,"amount":33400}',
    'a lower price is not implied consent');
  perform pg_temp.reject_choice(host,high_app,'{"amount":33300}','PRICE_CHANGED');
  perform pg_temp.reject_choice(host,high_app,'{"amount":33400}','PRICE_CHANGED');
  perform pg_temp.reject_choice(host,reserve,'{"amount":66600}','CLOSED');
end $$;

-- Maximal IDs and prices, minimum total and the three other payment routes.
do $$
declare
  host uuid:=pg_temp.person('Autor');
  team uuid:=pg_temp.person('Tim','RS',true);
  solo uuid:=pg_temp.person('Ana','RS',true);
  task uuid; first_deal uuid; app uuid; deal uuid;
begin
  task:=pg_temp.task(host,50,'{"price":{"minor":99999999999,"currency":"RSD"}}');
  first_deal:=pg_temp.pick(host,pg_temp.apply_for(team,task,49));
  app:=pg_temp.apply_for(solo,task);
  perform pg_temp.cancel_selected(team,first_deal);
  deal:=pg_temp.pick(host,app);
  perform pg_temp.expect((select amount=1999999999 and assigned_slots=array[50] from private.agreements where id=deal)
    and (select free_slots=array(select generate_series(1,49)) from private.jobs where id=task),
    'even the last of 50 places is considered without overflowing');
  task:=pg_temp.task(host,50,'{"price":{"minor":50,"currency":"RSD"}}');
  deal:=pg_temp.pick(host,pg_temp.apply_for(team,task,50));
  perform pg_temp.expect((select amount=50 and cardinality(assigned_slots)=50 from private.agreements where id=deal),
    'one minor unit per place');
  task:=pg_temp.task(host,50,'{"priceBasis":"PER_PERSON","price":{"minor":99999999999,"currency":"RSD"}}');
  deal:=pg_temp.pick(host,pg_temp.apply_for(team,task,50));
  perform pg_temp.expect((select amount=4999999999950 from private.agreements where id=deal),
    'price per person is still multiplied by the number of people');
  task:=pg_temp.task(host,3,'{"priceBasis":"HOURLY","durationMinutes":120}');
  deal:=pg_temp.pick(host,pg_temp.apply_for(team,task,2));
  perform pg_temp.expect((select amount=100001 and assigned_slots=array[1,2] from private.agreements where id=deal),
    'hourly rate is not a total');
  task:=pg_temp.task(host,3,'{"priceMode":"OFFERS"}');
  deal:=pg_temp.pick(host,pg_temp.apply_for(team,task,2,'{"amount":250000}'));
  perform pg_temp.expect((select amount=250000 and assigned_slots=array[1,2] from private.agreements where id=deal),
    'the worker offer is fixed for all covered places');
  perform pg_temp.expect(not exists(select from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r,'private.selection_slots(private.jobs,private.applications)','EXECUTE')),
    'the helper is not callable through a client role');
end $$;
