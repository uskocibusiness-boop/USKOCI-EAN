-- Run from scripts/local/contracts.py in a rollback-only transaction.
do $$
begin
  if exists(select from private.markets where state='LIVE') then raise exception 'Local trial only'; end if;
  update private.markets set state='TRIAL',terms_version='trial.1',privacy_version='trial.1',business_enabled=true;
end $$;
create function pg_temp.expect(truth boolean, reason text) returns void language plpgsql as $$
begin
  if truth is distinct from true then raise exception 'Contract failed: %',reason; end if;
end $$;
create function pg_temp.person(label text,code text default 'RS',worker boolean default false)
returns uuid language plpgsql as $$
declare v uuid:=gen_random_uuid(); draft uuid:=gen_random_uuid();
begin
  insert into private.accounts(id,display_name,market,language) values(v,label,code,'sr-Latn');
  insert into private.acceptances(user_id,market,language,terms_version,privacy_version,confirmed_adult)
    values(v,code,'sr-Latn','trial.1','trial.1',true);
  insert into private.preferences(user_id,tasks) values(v,true);
  if worker then
    insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
      values(draft,v,'WORKER',code,'READY',1,
        '{"services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"],
          "capacity":"PRIVATE"}],"radiusKm":10,"bio":"Radim uredno i koristim svoju opremu."}',
        '[{"placeId":"gn:3194360","latitude":45.25,"longitude":19.83,"confirmed":true}]');
    perform private.write_domain(v,'work.accept',jsonb_build_object('draftId',draft,'version',1,'profileVersion',0));
  end if;
  return v;
end $$;
create function pg_temp.task(author uuid,qty int default 1,props jsonb default '{}')
returns uuid language plpgsql as $$
declare draft uuid:=gen_random_uuid(); f jsonb; result jsonb;
begin
  f:='{"title":"Krečenje zidova","description":"Dve prazne sobe. Bela boja.",
    "services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}],
    "schedule":{"kind":"FLEXIBLE"},"priceMode":"MY_PRICE","priceBasis":"TOTAL",
    "price":{"minor":100001,"currency":"RSD"},"locations":["Novi Sad"]}';
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,author,'NEED','RS','READY',1,f||jsonb_build_object('people',qty)||props);
  perform private.write_domain(author,'drafts.points',jsonb_build_object('id',draft,'version',1,'points',
    '[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true,"note":"Ulaz u dvorištu"}]'::jsonb));
  result:=private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',draft,'version',2));
  return (result->>'id')::uuid;
end $$;
create function pg_temp.apply_for(worker uuid,task uuid,qty int default 1,props jsonb default '{}')
returns uuid language plpgsql as $$
declare view jsonb:=private.read_domain(worker,'tasks.get',jsonb_build_object('id',task)); result jsonb;
begin
  result:=private.write_domain(worker,'applications.apply',jsonb_build_object(
    'taskId',task,'taskVersion',view->'version','covers',qty,'currency',view->'currency','capacity','PRIVATE',
    'amount',view->'slotPrices'->(qty-1),'minimum',view->'minimumPrices'->(qty-1),
    'basis',case when view->>'basis'='HOURLY' then 'HOURLY' else 'TOTAL' end)||props);
  return (result->>'id')::uuid;
end $$;
create function pg_temp.pick(author uuid,app_id uuid,props jsonb default '{}')
returns uuid language plpgsql as $$
declare view jsonb:=private.read_domain(author,'applications.get',jsonb_build_object('id',app_id)); result jsonb;
begin
  result:=private.write_domain(author,'applications.select',jsonb_build_object(
    'id',app_id,'taskVersion',view->'taskVersion','version',view->'version','amount',view->'selectionAmount',
    'confirm',true)||props);
  return (result->>'id')::uuid;
end $$;
