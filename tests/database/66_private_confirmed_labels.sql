-- Synthetic reverse-geocoding receipts, locally authenticated without
-- an external provider. Run with 00_fixture.sql in a rollback transaction.
create function pg_temp.decide_at_pin(actor uuid,agreement uuid,action text) returns void
language sql as $$
  select private.write_domain(actor,'agreements.'||action,
    jsonb_build_object('id',agreement,'version',(select version from private.agreements where id=agreement),
      'confirm',true,'detail',case when action='propose' then 'Dogovoreno otkazivanje' end))
$$;

do $$
declare
  author uuid:=pg_temp.person('Veljko');
  worker uuid:=pg_temp.person('Mara','RS',true);
  peer uuid:=pg_temp.person('Iva','RS',true);
  sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  request_key uuid:=gen_random_uuid();
  geo jsonb:='{"latitude":45.24168,"longitude":19.70634,"market":"RS","placeId":null,
    "territoryId":"rs:n:802883","city":"Futog","area":"Stari Futog"}';
  address text:='Ogledna ulica 27B';
  pin jsonb; legacy jsonb; saved jsonb; entry jsonb; result jsonb; doc jsonb; expired jsonb;
  job uuid; app uuid; app2 uuid; deal uuid; other_deal uuid;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(author,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,author,now());
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform pg_temp.expect(not has_column_privilege('authenticated','private.geo_proofs','private_label','SELECT')
    and not has_column_privilege('authenticated','private.job_points','private_label','SELECT')
    and not has_function_privilege('anon','private.job_locations(uuid,boolean)','execute'),
    'no direct use of private labels');
  begin
    perform public.uskoci_geo_step(author,sid,'RESOLVE',geo||jsonb_build_object('privateLabel',repeat('A',201)));
    raise exception 'long label accepted';
  exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  begin
    perform public.uskoci_geo_step(author,sid,'RESOLVE',geo||'{"privateLabel":{"address":"String only"}}');
    raise exception 'structured label accepted';
  exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  expired:=public.uskoci_geo_step(author,sid,'RESOLVE',geo||'{"privateLabel":"Istekao predlog"}');
  update private.geo_proofs set expires_at=now()-interval '1 second' where id=(expired->>'resolutionId')::uuid;
  saved:=public.uskoci_geo_step(author,sid,'RESOLVE',geo||jsonb_build_object('privateLabel',address));
  perform pg_temp.expect(not saved?'privateLabel' and exists(select from private.geo_proofs p
    where p.id=(saved->>'resolutionId')::uuid and p.private_label=address),'only an opaque receipt is returned');
  pin:=geo||saved||'{"confirmed":true,"privateLabel":"Podmetnuta adresa","note":"Ulaz sa leve strane","area":"Izmenjeno"}';
  legacy:=geo||'{"latitude":45.24271,"privateLabel":null}';
  legacy:=legacy||public.uskoci_geo_step(author,sid,'RESOLVE',legacy)||'{"confirmed":true,"privateLabel":"Podmetnuto"}';
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,author,'NEED','RS','READY',1,'{"title":"Krečenje","description":"Dve prazne sobe.",
      "services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}],
      "people":2,"schedule":{"kind":"FLEXIBLE"},"priceMode":"MY_PRICE","priceBasis":"TOTAL",
      "price":{"minor":100002,"currency":"RSD"},"locations":["Futog","Novi Sad"]}');
  entry:=jsonb_build_object('id',draft,'version',1,'points',jsonb_build_array(pin,legacy));
  begin
    perform private.write_domain(author,'drafts.points',jsonb_set(entry,'{points,0}',pin||expired));
    raise exception 'expired unsaved address accepted';
  exception when raise_exception then if sqlerrm<>'INVALID_LOCATION' then raise; end if; end;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',author,'session_id',sid,'role','authenticated',
    'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  result:=public.uskoci_commit('drafts.points',entry,request_key);
  perform pg_temp.expect(result=public.uskoci_commit('drafts.points',entry,request_key)
    and result->>'version'='2' and result::text not like '%Ogledna%','idempotent replay, no address in write receipt');
  doc:=private.draft_view(author,draft);
  perform pg_temp.expect(doc#>>'{points,0,privateLabel}'=address and doc#>>'{points,0,note}'='Ulaz sa leve strane'
    and doc#>>'{points,0,area}'='Stari Futog' and not (doc#>'{points,1}' ? 'privateLabel')
    and private.draft_view(worker,draft) is null and not exists(select from private.geo_proofs
      where id=(saved->>'resolutionId')::uuid),'verified address only, no mobile text or extra proof copy');

  -- An old client edits just a note. Next, only the second stop changes.
  update private.geo_proofs set expires_at=now()-interval '1 second' where owner_id=author;
  perform private.geo_purge();
  pin:=(pin-'privateLabel')||'{"note":"Bočni ulaz"}';
  perform private.write_domain(author,'drafts.points',jsonb_build_object('id',draft,'version',2,
    'points',jsonb_build_array(pin,legacy-'privateLabel')));
  update private.drafts set facts=jsonb_set(facts,'{locations,1}','"Futog"'),points='[]',version=version+1 where id=draft;
  doc:=private.draft_view(author,draft);
  perform pg_temp.expect(doc#>>'{pointHints,0,privateLabel}'=address and doc#>>'{pointHints,1}' is null,
    'unchanged stop survives the original receipt expiry');
  begin
    perform private.write_domain(author,'drafts.points',jsonb_build_object('id',draft,'version',4,
      'points',jsonb_build_array(pin||'{"latitude":45.244}',legacy-'resolutionId')));
    raise exception 'prior address transferred to new point';
  exception when raise_exception then if sqlerrm<>'INVALID_LOCATION' then raise; end if; end;
  perform private.write_domain(author,'drafts.points',jsonb_build_object('id',draft,'version',4,
    'points',jsonb_build_array(pin,legacy-'resolutionId')));
  job:=(private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',draft,'version',5))->>'id')::uuid;
  doc:=private.read_domain(author,'tasks.get',jsonb_build_object('id',job));
  perform pg_temp.expect(doc#>>'{exactPlaces,0,privateLabel}'=address and doc#>>'{exactPlaces,0,note}'='Bočni ulaz'
    and not (doc#>'{exactPlaces,1}' ? 'privateLabel'),'owner sees private address separate from note, manual pin has none');
  doc:=private.read_domain(worker,'tasks.get',jsonb_build_object('id',job));
  perform pg_temp.expect(doc#>>'{places,0,area}'='Stari Futog' and doc#>>'{places,0,city}'='Futog'
    and doc->>'exactPlaces' is null and not (doc#>'{places,0}' ?| array['privateLabel','note','resolutionId'])
    and doc::text not like '%Ogledna%' and doc::text not like '%Bočni%'
    and private.discover(worker,jsonb_build_object('ids',array[job]))::text not like '%Ogledna%','public pin and card');
  app:=pg_temp.apply_for(worker,job);
  app2:=pg_temp.apply_for(peer,job);
  perform pg_temp.expect(private.read_domain(worker,'applications.get',jsonb_build_object('id',app))::text
    not like '%Ogledna%','application is not permission to see the address');
  deal:=pg_temp.pick(author,app);
  other_deal:=pg_temp.pick(author,app2);
  doc:=private.read_domain(worker,'agreements.get',jsonb_build_object('id',deal));
  perform pg_temp.expect(doc#>>'{exactPlaces,0,privateLabel}'=address and doc#>>'{exactPlaces,0,note}'='Bočni ulaz'
    and private.read_domain(worker,'agreements.list','{}')::text not like '%Ogledna%'
    and not exists(select from private.own_records(worker) r where r.data::text like '%Ogledna%'),
    'selected worker only sees it in the active agreement detail');
  insert into private.blocks(by_user,blocked_user) values(author,worker);
  doc:=private.read_domain(worker,'agreements.get',jsonb_build_object('id',deal));
  perform pg_temp.expect(doc->>'exactPlaces' is null and doc::text not like '%Ogledna%','contact restriction masks address');
  delete from private.blocks where by_user=author and blocked_user=worker;
  perform pg_temp.decide_at_pin(worker,deal,'submit');
  perform pg_temp.decide_at_pin(author,deal,'confirm');
  doc:=private.read_domain(worker,'agreements.get',jsonb_build_object('id',deal));
  perform pg_temp.expect(doc->>'state'='DONE' and doc->>'exactPlaces' is null and doc::text not like '%Ogledna%',
    'completed agreement no longer reveals address');
  perform pg_temp.decide_at_pin(author,other_deal,'propose');
  perform pg_temp.decide_at_pin(peer,other_deal,'accept');
  doc:=private.read_domain(peer,'agreements.get',jsonb_build_object('id',other_deal));
  perform pg_temp.expect(doc->>'state'='CANCELLED' and doc->>'exactPlaces' is null and doc::text not like '%Ogledna%',
    'cancelled agreement no longer reveals address');
  perform private.write_domain(author,'drafts.remove',jsonb_build_object('id',draft,'version',6));
  perform pg_temp.expect((select points='[]' and point_hints='[]' from private.drafts where id=draft)
    and exists(select from private.own_records(author) r where r.kind='TASK_POINT' and r.data->>'privateLabel'=address),
    'removing history wipes draft locations, preserving the independently published owner record');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform public.uskoci_geo_step(author,sid,'RESOLVE',geo||'{"privateLabel":"Nepotvrđena tačka"}');
  perform set_config('request.jwt.claims',jsonb_build_object('sub',author,'session_id',sid,'role','authenticated',
    'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  perform public.uskoci_commit('account.close','{"confirm":true}',gen_random_uuid());
  perform pg_temp.expect(not exists(select from private.geo_proofs where owner_id=author)
    and not exists(select from private.job_points p where p.job_id=job),
    'account closure scrubs abandoned and published addresses outside a dispute');
end $$;
