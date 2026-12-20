-- Only the submitted coordinates are authoritative. The provider's full
-- label is never part of the database contract.
do $$
declare
  author uuid:=pg_temp.person('Zora'); sid uuid:=gen_random_uuid();
  someone uuid:=pg_temp.person('Toma'); other_sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid(); job uuid;
  geo jsonb:='{"latitude":45.24168,"longitude":19.70634,"market":"RS","placeId":null,
    "territoryId":"rs:n:802883","city":"Futog","area":"Stari Futog"}';
  saved jsonb; point jsonb; doc jsonb;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(author,now(),false),(someone,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,author,now()),(other_sid,someone,now());
  perform pg_temp.expect(not has_function_privilege('authenticated','public.uskoci_geo_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_function_privilege('anon','gateway.geo_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_table_privilege('authenticated','private.geo_proofs','SELECT'),'server proof only');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  begin
    perform public.uskoci_geo_step(author,other_sid,'BEGIN','{"mode":"REVERSE"}');
    raise exception 'session mismatch not caught';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  begin
    perform public.uskoci_geo_step(author,sid,'RESOLVE',geo||'{"label":"Privatna adresa"}');
    raise exception 'full label not rejected';
  exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  perform pg_temp.expect(public.uskoci_geo_step(author,sid,'BEGIN','{"mode":"REVERSE"}')->>'market'='RS',
    'market belongs to account');
  saved:=public.uskoci_geo_step(author,sid,'RESOLVE',geo);
  perform pg_temp.expect(saved->>'resolutionId' is not null and saved->>'placeId' is not null,
    'nearest in-market index for settlement, independent from public city');
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,author,'NEED','RS','ASK',1,'{"title":"Krečenje","description":"Dve sobe.",
    "services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}],
    "people":1,"schedule":{"kind":"FLEXIBLE"},"priceMode":"OFFERS","locations":["Detelinara"]}');
  point:=geo||saved||'{"confirmed":true,"note":"Privatni ulaz","city":"Beograd","area":"Obala","territoryId":"gn:792680"}';
  begin
    perform private.write_domain(author,'drafts.points',jsonb_build_object('id',draft,'version',1,'points',
      jsonb_build_array(point||'{"latitude":45.255}')));
    raise exception 'proof reused on a moved pin';
  exception when raise_exception then if sqlerrm<>'INVALID_LOCATION' then raise; end if; end;
  begin
    perform private.write_domain(author,'drafts.points',jsonb_build_object('id',draft,'version',1,'points',
      jsonb_build_array(point||public.uskoci_geo_step(someone,other_sid,'RESOLVE',geo))));
    raise exception 'borrowed proof accepted';
  exception when raise_exception then if sqlerrm<>'INVALID_LOCATION' then raise; end if; end;
  perform private.write_domain(author,'drafts.points',jsonb_build_object('id',draft,'version',1,'points',jsonb_build_array(point)));
  doc:=private.draft_view(author,draft);
  perform pg_temp.expect(doc#>>'{points,0,city}'='Futog' and doc#>>'{points,0,territoryId}'='rs:n:802883'
    and doc#>>'{points,0,area}'='Stari Futog','verified place wins over client and earlier text');
  update private.geo_proofs set expires_at=now()-interval '1 minute' where owner_id=author;
  perform private.geo_purge();
  perform pg_temp.expect(not exists(select from private.geo_proofs where owner_id=author),'expire staging only');
  perform private.write_domain(author,'drafts.points',jsonb_build_object('id',draft,'version',2,'points',jsonb_build_array(point)));
  update private.drafts set stage='READY' where id=draft;
  job:=(private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',draft,'version',3))->>'id')::uuid;
  doc:=private.job_locations(job);
  perform pg_temp.expect(doc#>>'{0,city}'='Futog' and doc#>>'{0,area}'='Stari Futog'
    and not(doc->0 ?| array['note','resolutionId','territoryId']) and
    private.job_locations(job,true)#>>'{0,note}'='Privatni ulaz' and
    exists(select from private.job_points j where j.job_id=job and j.territory_id='rs:n:802883'),
    'public area and private exact point follow the confirmed pin');
  insert into private.geo_calls(at) values(clock_timestamp()+interval '2 seconds'),(clock_timestamp()+interval '2 seconds');
  begin
    perform private.geo_allowance();
    raise exception 'unexpectedly exceeded global geo budget';
  exception when raise_exception then if sqlerrm<>'RATE_LIMITED' then raise; end if; end;
end $$;
