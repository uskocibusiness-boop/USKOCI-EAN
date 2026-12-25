-- Synthetic selections. A preview can never stand in for a confirmed pin.
do $$
declare
  actor uuid:=pg_temp.person('Mirjana');
  other uuid:=pg_temp.person('Sava');
  draft uuid:=gen_random_uuid();
  expired uuid:=gen_random_uuid();
  search_id uuid:=gen_random_uuid();
  correction uuid:=gen_random_uuid();
  later uuid:=gen_random_uuid();
  pin jsonb:='{"placeId":"gn:3194360","confirmed":true,"latitude":45.25,"longitude":19.84}';
  area jsonb:='[{"label":"Primer A","latitude":45.25,"longitude":19.84}]';
  choices jsonb:=area||'[{"label":"Primer B","latitude":45.26,"longitude":19.85}]'::jsonb;
  req jsonb:=jsonb_build_object('turnId',search_id,'queries',jsonb_build_array('Primer A','Primer B'),
    'suggestions',jsonb_build_array('missing','several'),'previews',jsonb_build_array(area,choices));
  saved private.drafts;
  bad jsonb;
  deadline jsonb;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,missing)
    values(draft,actor,'NEED','RS','ASK',1,
      '{"services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova",
      "modes":["ON_SITE"]}],"locations":["Novi Sad","Novi Sad"]}','["address"]');
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply)
    values(actor,search_id,draft,1,'DONE','Dve stanice','Proverite mesta.','GEMINI',true),
          (actor,correction,draft,2,'DONE','Menjam drugo mesto','Označite drugo mesto.','GEMINI',true),
          (actor,later,draft,3,'DONE','Novo odredište','Proverite odredište.','GEMINI',true);
  update private.drafts set facts=facts||jsonb_build_object('mapRequest',req),version=2
    where id=draft returning * into saved;
  deadline:=saved.facts#>'{mapRequest,expiresAt}';
  perform pg_temp.expect(deadline is not null and saved.points='[]' and
    private.draft_view(actor,draft)#>'{facts,mapRequest,previews}'=req->'previews' and
    private.draft_view(other,draft) is null and
    not exists(select from private.own_records(other) r where r.kind='DRAFT' and r.data->>'id'=draft::text),
    'only the owner can resume or export the pending route');
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(expired,actor,'NEED','RS','ASK',2,jsonb_set(saved.facts,'{mapRequest,expiresAt}','1'));
  perform pg_temp.expect(not(private.draft_view(actor,expired)->'facts'?'mapRequest') and
    exists(select from private.own_records(actor) r where r.kind='DRAFT' and r.data->>'id'=expired::text
       and not (r.data->'facts'?'mapRequest')),'expired choices leave the owner view and export before cleanup');
  perform private.geo_purge();
  perform pg_temp.expect((select not (facts?'mapRequest') from private.drafts where id=expired),
    'cleanup removes expired choices from storage');

  update private.drafts set version=3,facts=facts||jsonb_build_object('locationChange',
    jsonb_build_object('turnId',correction,'stops',jsonb_build_array(2)))
    where id=draft returning * into saved;
  perform pg_temp.expect(saved.facts#>'{mapRequest,queries}'='["Primer A",null]'::jsonb
    and saved.facts#>'{mapRequest,suggestions}'='["missing",null]'::jsonb
    and saved.facts#>'{mapRequest,previews}'=jsonb_build_array(area,null)
    and saved.facts#>'{mapRequest,expiresAt}'=deadline and saved.points='[]',
    'same-city correction removes stale choices only at the edited stop and never extends expiry');
  perform pg_temp.expect(exists(select from private.own_records(actor) r
    where r.kind='DRAFT' and r.data->>'id'=draft::text
      and r.data#>'{facts,mapRequest,previews}'=jsonb_build_array(area,null)),
    'the owner export no longer contains the replaced candidates');

  req:=req||jsonb_build_object('turnId',later,'previews',jsonb_build_array(null,choices));
  foreach bad in array array[req-'suggestions',req-'queries',req||'{"suggestions":[]}',req||'{"previews":null}',
      req||'{"previews":[null]}',req||'{"queries":["Primer A",null]}',
      req||'{"suggestions":["missing",null]}',req||'{"suggestions":["missing","unavailable"]}']
  loop
    begin
      update private.drafts set facts=(facts-'locationChange')||jsonb_build_object('mapRequest',bad),version=4
        where id=draft;
      raise exception 'accepted unpaired route choices';
    exception when raise_exception then if sqlerrm<>'INVALID_DRAFT' then raise; end if; end;
  end loop;
  update private.drafts set facts=(facts-'locationChange')||jsonb_build_object('mapRequest',req),version=4
    where id=draft returning * into saved;
  perform pg_temp.expect(saved.facts#>'{mapRequest,previews}'=jsonb_build_array(null,choices) and saved.points='[]',
    'a fresh search can provide several alternatives and omit the previous preview');
  perform private.write_domain(actor,'drafts.points',
    jsonb_build_object('id',draft,'version',4,'points',jsonb_build_array(pin,pin||'{"longitude":19.85}')));
  perform pg_temp.expect((select not (facts?'mapRequest') and jsonb_array_length(points)=2
    from private.drafts where id=draft),'confirmed pins replace the entire temporary search');
end $$;
