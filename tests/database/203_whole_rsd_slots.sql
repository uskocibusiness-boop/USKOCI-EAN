-- Run with 00_fixture.sql inside a transaction that is rolled back.
do $$
declare
  host uuid:=pg_temp.person('Autor');
  solo uuid:=pg_temp.person('Ana','RS',true);
  team uuid:=pg_temp.person('Tim','RS',true);
  other_worker uuid:=pg_temp.person('Ivan','RS',true);
  jid uuid; aid uuid; refused uuid; solo_deal uuid; team_deal uuid; v jsonb;
begin
  jid:=pg_temp.task(host,3,'{"price":{"minor":1000000,"currency":"RSD"}}');
  v:=private.read_domain(team,'tasks.get',jsonb_build_object('id',jid));
  perform pg_temp.expect(v->'slotPrices'='[333400,666700,1000000]'::jsonb
    and v->'minimumPrices'='[333300,666600,1000000]'::jsonb
    and v @> '{"currency":"RSD","amount":1000000,"basis":"TOTAL"}'
    and not (v ?| array['whole_rsd_slots','wholeRsdSlots']),
    '10,000 whole RSD, three seats, ordered cumulative bounds in minor units');

  begin
    perform pg_temp.apply_for(solo,jid,1,'{"amount":333334,"minimum":333333}');
    raise exception 'Accepted the old split on a new job';
  exception when raise_exception then if sqlerrm<>'PRICE_CHANGED' then raise; end if; end;
  refused:=pg_temp.apply_for(other_worker,jid);
  perform private.write_domain(host,'applications.decline',jsonb_build_object('id',refused,'version',1));
  begin
    perform pg_temp.apply_for(other_worker,jid);
    raise exception 'Reopened a declined application';
  exception when raise_exception then if sqlerrm<>'ALREADY_APPLIED' then raise; end if; end;
  perform pg_temp.expect((select state='DECLINED' and amount=333400 and minimum_amount=333300
      from private.applications where id=refused)
    and (select free_slots=array[1,2,3] from private.jobs where id=jid),
    'rejection keeps the original terms and takes no places');

  aid:=pg_temp.apply_for(team,jid,2);
  perform pg_temp.expect(private.read_domain(host,'applications.get',jsonb_build_object('id',aid))
    @> '{"amount":666700,"minimum":666600,"selectionAmount":666700,"selectionStatus":"ELIGIBLE"}',
    'owner can initially choose the two most expensive places');
  solo_deal:=pg_temp.pick(host,pg_temp.apply_for(solo,jid));
  perform pg_temp.expect((select amount=333400 and assigned_slots=array[1]
      from private.agreements where id=solo_deal)
    and private.read_domain(host,'applications.get',jsonb_build_object('id',aid))
      @> '{"amount":666700,"minimum":666600,"selectionAmount":666600,"selectionStatus":"ELIGIBLE"}'
    and private.read_domain(team,'applications.get',jsonb_build_object('id',aid))
      @> '{"amount":666700,"minimum":666600,"selectionAmount":666600}',
    'current selection changes for both parties, submitted bounds do not');
  begin
    perform pg_temp.pick(host,aid,'{"amount":666700}');
    raise exception 'Accepted an earlier selection price';
  exception when raise_exception then if sqlerrm<>'PRICE_CHANGED' then raise; end if; end;
  perform pg_temp.expect((select free_slots=array[2,3] from private.jobs where id=jid)
    and (select state='PENDING' from private.applications where id=aid),
    'price mismatch consumes no capacity');
  team_deal:=pg_temp.pick(host,aid);
  perform pg_temp.expect((select amount=666600 and assigned_slots=array[2,3]
      from private.agreements where id=team_deal)
    and (select state='FILLED' and cardinality(free_slots)=0 from private.jobs where id=jid)
    and (select sum(amount)=1000000 and count(*)=2 from private.agreements where job_id=jid and state='ACTIVE')
    and (select amount=666700 and minimum_amount=666600 and state='SELECTED'
      from private.applications where id=aid),
    'the two final agreements exactly cover the original total');
end $$;

do $$
declare
  host uuid:=pg_temp.person('Autor');
  early uuid:=pg_temp.person('Ana','RS',true);
  solo uuid:=pg_temp.person('Ivan','RS',true);
  team uuid:=pg_temp.person('Tim','RS',true);
  jid uuid; aid uuid; first_deal uuid; second_deal uuid; team_deal uuid;
begin
  jid:=pg_temp.task(host,3,'{"price":{"minor":100000,"currency":"RSD"}}');
  first_deal:=pg_temp.pick(host,pg_temp.apply_for(early,jid));
  aid:=pg_temp.apply_for(solo,jid);
  perform private.write_domain(early,'agreements.cancel',jsonb_build_object('id',first_deal,
    'version',(select version from private.agreements where id=first_deal),'confirm',true,'detail','Promena termina'));
  perform pg_temp.expect((select free_slots=array[1,2,3] and state='OPEN' from private.jobs where id=jid)
    and private.read_domain(host,'applications.get',jsonb_build_object('id',aid))
      @> '{"minimum":33300,"amount":33300,"selectionAmount":33300,"selectionStatus":"ELIGIBLE"}',
    'returning a more expensive seat cannot change a fixed earlier quote');
  second_deal:=pg_temp.pick(host,aid);
  perform pg_temp.expect((select assigned_slots=array[2] and amount=33300 from private.agreements where id=second_deal)
    and (select free_slots=array[1,3] from private.jobs where id=jid),
    'choose the cheapest acceptable seat instead of reusing the returned one');
  team_deal:=pg_temp.pick(host,pg_temp.apply_for(team,jid,2));
  perform pg_temp.expect((select amount=66700 and assigned_slots=array[1,3] from private.agreements where id=team_deal)
    and (select state='CANCELLED' and amount=33400 and assigned_slots=array[1]
      from private.agreements where id=first_deal)
    and (select count(*)=2 and sum(amount)=100000 from private.agreements where job_id=jid and state='ACTIVE')
    and (select state='FILLED' and cardinality(free_slots)=0 from private.jobs where id=jid),
    'nonconsecutive seats conserve 1,000 RSD and the cancelled agreement still shows 334');
end $$;

do $$
declare
  host uuid:=pg_temp.person('Autor');
  solo uuid:=pg_temp.person('Ana','RS',true);
  team uuid:=pg_temp.person('Tim','RS',true);
  last_pair uuid:=pg_temp.person('Par','RS',true);
  jid uuid; pending_id uuid; aid uuid; deal uuid; j private.jobs; v jsonb;
begin
  jid:=pg_temp.task(host,5,'{"price":{"minor":1000200,"currency":"RSD"}}');
  select * into j from private.jobs where id=jid;
  perform pg_temp.expect(j.whole_rsd_slots and private.slot_cost(j,array[1,2])=400200
    and private.slot_cost(j,array[3,4])=400000,'remainder two belongs to the first two seat IDs');
  -- Only this local row value is changed, never the stored market or currency.
  j.currency:='EUR';
  perform pg_temp.expect(private.slot_cost(j,array[1])=200040,'other currencies retain the prior split');
  j.currency:='RSD'; j.market:='ME';
  perform pg_temp.expect(private.slot_cost(j,array[1])=200040,'other markets retain the prior split');

  pending_id:=pg_temp.apply_for(team,jid,2);
  perform private.write_domain(team,'applications.withdraw',jsonb_build_object('id',pending_id,'version',1));
  perform pg_temp.pick(host,pg_temp.apply_for(solo,jid));
  aid:=pg_temp.apply_for(team,jid,2);
  perform pg_temp.expect(aid<>pending_id
    and (select state='WITHDRAWN' and amount=400200 and minimum_amount=400000
      from private.applications where id=pending_id)
    and private.read_domain(host,'applications.get',jsonb_build_object('id',aid))
      @> '{"amount":400100,"minimum":400000,"selectionAmount":400100}',
    'reapplication snapshots the current range without revising the withdrawn quote');
  perform pg_temp.pick(host,aid);
  perform pg_temp.pick(host,pg_temp.apply_for(last_pair,jid,2));
  perform pg_temp.expect((select count(*)=3 and sum(amount)=1000200 and bool_and(amount%100=0)
    from private.agreements where job_id=jid and state='ACTIVE'),
    'two remainder units are exhausted once across three agreements');

  jid:=pg_temp.task(host,3,'{"price":{"minor":100,"currency":"RSD"}}');
  v:=private.read_domain(team,'tasks.get',jsonb_build_object('id',jid));
  perform pg_temp.expect(v->'slotPrices'='[34,67,100]'::jsonb
    and v->'minimumPrices'='[33,66,100]'::jsonb,'one dinar for three keeps all seats positive');
  jid:=pg_temp.task(host,3);
  v:=private.read_domain(team,'tasks.get',jsonb_build_object('id',jid));
  perform pg_temp.expect(v->'slotPrices'='[33334,66668,100001]'::jsonb
    and v->'minimumPrices'='[33333,66667,100001]'::jsonb,'explicit 1,000.01 keeps every minor unit');
  jid:=pg_temp.task(host,3,'{"priceMode":"OFFERS"}');
  deal:=pg_temp.pick(host,pg_temp.apply_for(team,jid,2,'{"amount":12345}'));
  perform pg_temp.expect((select amount=12345 and assigned_slots=array[1,2] from private.agreements where id=deal),
    'a decimal worker offer is already the team total');
  jid:=pg_temp.task(host,3,'{"priceBasis":"PER_PERSON","price":{"minor":100000,"currency":"RSD"}}');
  deal:=pg_temp.pick(host,pg_temp.apply_for(team,jid,2));
  perform pg_temp.expect((select amount=200000 from private.agreements where id=deal),'per-person multiplication');
  jid:=pg_temp.task(host,3,'{"priceBasis":"HOURLY","durationMinutes":120,"price":{"minor":100000,"currency":"RSD"}}');
  deal:=pg_temp.pick(host,pg_temp.apply_for(team,jid,2));
  perform pg_temp.expect((select amount=100000 from private.agreements where id=deal),'hourly quote unchanged');
  perform pg_temp.expect(not exists(select from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r,'private.slot_cost(private.jobs,integer[])','EXECUTE')),
    'the private helper remains inaccessible to client roles');
end $$;
