-- Two addresses in one locality, a correction and a non-location edit.
do $$
declare
  author uuid:=pg_temp.person('Neda');
  draft uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid();
  pin jsonb:='{"placeId":"gn:3194360","confirmed":true,"latitude":45.25,"longitude":19.84}';
  pin2 jsonb:=pin||'{"longitude":19.85}'::jsonb;
  revised jsonb:=pin||'{"longitude":19.86}'::jsonb;
  request jsonb:=jsonb_build_object('turnId',rid,'queries',jsonb_build_array(null,'Ulica Proba 19, Novi Sad'));
  saved private.drafts;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
    values(draft,author,'NEED','RS','ASK',1,'{"services":[{"id":"a1300000-0000-4000-8000-000000000005",
      "label":"Krečenje zidova","modes":["ON_SITE"]}],"locations":["Novi Sad","Novi Sad"]}',jsonb_build_array(pin,pin2));
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply)
    values(author,rid,draft,1,'DONE','Ipak druga ulica','Pogledajte mesto.','GEMINI',true);
  update private.drafts set facts=facts||jsonb_build_object('mapRequest',request),version=2
    where id=draft returning * into saved;
  perform pg_temp.expect(saved.points='[]' and saved.point_hints=jsonb_build_array(pin,null),
    'only the new search needs a fresh pin even within the same city');
  perform pg_temp.expect((select places_changed from private.turns where owner_id=author and request_id=rid),
    'anchor the mini map on this user message');
  update private.drafts set facts=facts||'{"people":1}'::jsonb,version=3
    where id=draft returning * into saved;
  perform pg_temp.expect(saved.point_hints=jsonb_build_array(pin,null) and saved.facts->'mapRequest'=request,
    'unrelated answer does not revive the old pin or consume the suggestion');
  perform private.write_domain(author,'drafts.points',
    jsonb_build_object('id',draft,'version',3,'points',jsonb_build_array(pin,revised)));
  select * into saved from private.drafts where id=draft;
  perform pg_temp.expect(not (saved.facts?'mapRequest') and saved.point_hints='[]'
    and saved.points#>>'{1,longitude}'='19.86','confirmed position replaces private search');
  begin
    update private.drafts set facts=facts||jsonb_build_object('mapRequest',request),version=5 where id=draft;
    raise exception 'stale turn replaced a verified pin';
  exception when raise_exception then if sqlerrm<>'INVALID_DRAFT' then raise; end if; end;
end $$;
