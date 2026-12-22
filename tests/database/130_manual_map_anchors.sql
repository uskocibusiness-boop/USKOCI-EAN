-- The contract runner supplies 00_fixture, BEGIN and ROLLBACK.
-- No devices or provider calls. Both paths below publish the actual
-- confirmed pin, not the municipality's representative coordinates.
do $$
begin
  perform pg_temp.expect(not has_function_privilege('anon','private.rs_place_anchor(text)','EXECUTE')
    and not has_function_privilege('authenticated','private.rs_place_anchor(text)','EXECUTE')
    and not has_function_privilege('service_role','private.rs_place_anchor(text)','EXECUTE'),
    'the city index resolver is not an API');
  perform pg_temp.expect((select count(*)=92 and bool_and(m.kind='MUNICIPALITY' and m.market=p.market
    and p.name=regexp_replace(m.name,' [(]područje[)]$',''))
    from private.places p join private.territories m on m.id=p.id where p.market='RS' and p.id like 'rs:o:%'),
    'each added point names a registered municipality');
  perform pg_temp.expect((select count(*)=168 and bool_and(k.n=1 and k.anchor=private.rs_place_anchor(m.id))
    from private.territories m cross join lateral (
      select count(*) n,min(p.id) anchor from private.places p join private.territories t on t.id=p.id
        where p.market=m.market and (p.id=m.id or (t.parent_id=m.id and t.kind='PLACE'))
    ) k where m.market='RS' and m.kind='MUNICIPALITY'),
    'all municipalities have exactly one filter key');
  perform pg_temp.expect((select count(*)=4719 and count(private.rs_place_anchor(t.id))=count(*)
    and bool_and(private.rs_place_anchor(t.id)=private.rs_place_anchor(m.id))
    from private.territories t join private.territories m on m.id=t.parent_id and m.kind='MUNICIPALITY'
    where t.market='RS' and t.kind='PLACE'),'all settlements share the correct seat');
  perform pg_temp.expect(private.rs_place_anchor('gn:792680')='gn:792680'
    and private.rs_place_anchor('gn:787657')='gn:787657'
    and private.rs_place_anchor('rs:n:704865')='gn:865964'
    and private.rs_place_anchor('rs:n:728942')='rs:o:71323'
    and private.rs_place_anchor('rs:n:800767')='rs:o:80098'
    and private.rs_place_anchor('rs:o:89010')='gn:3194360'
    and private.rs_place_anchor('country:RS') is null and private.rs_place_anchor('rs:n:000000') is null,
    'major cities, distinct Palilula and Bela Crkva municipalities, no guessed scopes');
end $$;

create function pg_temp.publish_pin(author uuid, pin jsonb, expected_town text, expected_key text)
returns uuid language plpgsql as $$
declare
  draft uuid:=gen_random_uuid();
  job uuid;
  saved jsonb;
  visible jsonb;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,author,'NEED','RS','READY',1,'{"title":"Krečenje","description":"Dve prazne sobe.",
    "services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}],
    "people":1,"schedule":{"kind":"FLEXIBLE"},"priceMode":"OFFERS","locations":["Naselje"]}');
  perform private.write_domain(author,'drafts.points',jsonb_build_object('id',draft,'version',1,
    'points',jsonb_build_array(pin)));
  saved:=private.draft_view(author,draft)#>'{points,0}';
  perform pg_temp.expect(saved->>'territoryId'=expected_town and saved->>'placeId'=pin->>'placeId'
    and saved->>'resolutionId' is not distinct from pin->>'resolutionId','original confirmed draft intact');
  job:=(private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',draft,'version',2))->>'id')::uuid;
  perform pg_temp.expect(exists(select from private.job_points j where j.job_id=job
    and j.place_id=expected_key and j.territory_id=expected_town
    and extensions.st_dwithin(j.exact_point,private.geo((pin->>'latitude')::float8,(pin->>'longitude')::float8),0.01)),
    'only the city index changes');
  visible:=private.job_locations(job)->0;
  perform pg_temp.expect(not visible ?| array['note','privateLabel','territoryId','manualTerritoryId','resolutionId']
    and visible->>'city'=saved->>'city','no private pin details in public areas');
  return job;
end $$;

do $$
declare
  author uuid:=pg_temp.person('Jelena');
  reader uuid:=pg_temp.person('Ana');
  sid uuid:=gen_random_uuid();
  area jsonb:='{"latitude":44.390,"longitude":19.492,"market":"RS","territoryId":"rs:n:720330",
    "placeId":null,"city":"Krupanj","area":"Bela Crkva"}';
  pin jsonb:='{"latitude":44.390,"longitude":19.492,"confirmed":true}';
  manual jsonb:=pin||'{"placeId":"rs:o:70661","manualTerritoryId":"rs:n:720330"}';
  proof jsonb;
  bad jsonb;
  a uuid;
  b uuid;
  c uuid;
  legacy uuid:=gen_random_uuid();
  filter jsonb;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(author,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,author,now());
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  for bad in select value from jsonb_array_elements('[
    {"placeId":"rs:o:70831"},{"manualTerritoryId":"rs:n:728098"},
    {"manualTerritoryId":"rs:o:70661"},{"latitude":45.45},{"confirmed":false}]') loop
    begin
      perform pg_temp.publish_pin(author,manual||bad,'rs:n:720330','rs:o:70661');
      raise exception 'manual neighbouring or unconfirmed point accepted';
    exception when raise_exception then if sqlerrm<>'INVALID_LOCATION' then raise; end if; end;
  end loop;
  for bad in select value from jsonb_array_elements('[
    {"placeId":"rs:o:70831"},{"placeId":"gn:3196153"},{"latitude":45.25,"longitude":19.85}]') loop
    begin
      perform public.uskoci_geo_step(author,sid,'RESOLVE',area||bad);
      raise exception 'unrelated area or far pin accepted';
    exception when raise_exception then if sqlerrm<>'GEO_UNRESOLVED' then raise; end if; end;
  end loop;
  proof:=public.uskoci_geo_step(author,sid,'RESOLVE',area);
  perform pg_temp.expect(proof->>'placeId' like 'gn:%' and
    public.uskoci_geo_step(author,sid,'RESOLVE',area||'{"placeId":"rs:o:70661"}')->>'placeId'=proof->>'placeId',
    'legacy clients always receive a GeoNames proof, including for municipality-only anchors');
  begin
    perform pg_temp.publish_pin(author,pin||proof||'{"placeId":"rs:o:70661"}','rs:n:720330','rs:o:70661');
    raise exception 'replaced receipt anchor accepted';
  exception when raise_exception then if sqlerrm<>'INVALID_LOCATION' then raise; end if; end;
  a:=pg_temp.publish_pin(author,manual,'rs:n:720330','rs:o:70661');
  b:=pg_temp.publish_pin(author,pin||proof||'{"territoryId":"rs:n:800767"}','rs:n:720330','rs:o:70661');
  perform pg_temp.expect(exists(select from private.geo_proofs g where g.id=(proof->>'resolutionId')::uuid
    and g.place_id=proof->>'placeId' and g.territory_id='rs:n:720330'),'receipt not rewritten by publication');
  filter:=jsonb_build_object('ids',array[a,b]);
  perform pg_temp.expect(private.discover(reader,filter||'{"placeId":"rs:o:70661"}')->>'total'='2'
    and private.discover(reader,filter||'{"placeId":"rs:o:80098"}')->>'total'='0'
    and private.discover(reader,filter||jsonb_build_object('placeId',proof->>'placeId'))->>'total'='0',
    'both paths use Krupanj, not another Bela Crkva or the compatibility GN index');

  -- A previously issued proof for Bukovac pointed at the closer Sremski
  -- Karlovci. It remains valid, but the new task must be found in Novi Sad.
  pin:='{"latitude":45.19,"longitude":19.89,"confirmed":true}';
  insert into private.geo_proofs(id,owner_id,place_id,territory_id,pin_hash,city,area)
    values(legacy,author,'gn:3190101','rs:n:802760',private.geo_fingerprint(author,legacy,45.19,19.89),'Novi Sad','Bukovac');
  c:=pg_temp.publish_pin(author,pin||jsonb_build_object('placeId','gn:3190101','resolutionId',legacy),
    'rs:n:802760','gn:3194360');
  proof:=public.uskoci_geo_step(author,sid,'RESOLVE','{"latitude":45.19,"longitude":19.89,"market":"RS",
    "placeId":null,"territoryId":"rs:n:802760","city":"Novi Sad","area":"Bukovac"}');
  perform pg_temp.expect(proof->>'placeId'='gn:3194360','preferred seat before a closer neighbouring city');
  a:=pg_temp.publish_pin(author,pin||proof,'rs:n:802760','gn:3194360');
  b:=pg_temp.publish_pin(author,pin||'{"placeId":"gn:3194360","manualTerritoryId":"rs:n:802760"}',
    'rs:n:802760','gn:3194360');
  filter:=jsonb_build_object('ids',array[a,b,c]);
  perform pg_temp.expect(private.discover(reader,filter||'{"placeId":"gn:3194360"}')->>'total'='3'
    and private.discover(reader,filter||'{"placeId":"gn:3190101"}')->>'total'='0',
    'same city filter for old and new receipts and a manual settlement');
end $$;
