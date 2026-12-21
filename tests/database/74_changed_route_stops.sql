-- Same city, different street. All turns and coordinates are synthetic.
do $$
declare
  owner_id uuid:=pg_temp.person('Milica');
  draft uuid:=gen_random_uuid();
  edit uuid:=gen_random_uuid();
  pin_turn uuid:=gen_random_uuid();
  lookup_turn uuid:=gen_random_uuid();
  manual_turn uuid:=gen_random_uuid();
  second uuid:=gen_random_uuid();
  first_pin jsonb:='{"placeId":"gn:3194360","confirmed":true,"latitude":45.25,"longitude":19.84}';
  last_pin jsonb:=first_pin||'{"longitude":19.85}';
  revised jsonb:=first_pin||'{"longitude":19.86}';
  plan jsonb:='{"services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova",
    "modes":["ON_SITE"]}],"locations":["Novi Sad","Novi Sad"]}';
  changed jsonb:=jsonb_build_object('turnId',edit,'stops',jsonb_build_array(2));
  bad jsonb;
  saved private.drafts;
  deadline jsonb;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
    values(draft,owner_id,'NEED','RS','ASK',1,plan,jsonb_build_array(first_pin,last_pin));
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply)
    values(owner_id,edit,draft,1,'DONE','Nova ulica za drugu stanicu','Proverite odredište.','GEMINI',true);
  foreach bad in array array['{}'::jsonb,changed||'{"stops":[]}',changed||'{"stops":[0]}',
    changed||'{"stops":[3]}',changed||'{"stops":[2,2]}',changed||'{"stops":["2"]}',changed||'{"stops":[1.5]}',
    changed||'{"stops":[null]}',changed||'{"extra":true}',changed||jsonb_build_object('turnId',gen_random_uuid())]
  loop
    begin
      update private.drafts set facts=facts||jsonb_build_object('locationChange',bad),version=2 where id=draft;
      raise exception 'accepted malformed stop change';
    exception when raise_exception then if sqlerrm<>'INVALID_DRAFT' then raise; end if; end;
  end loop;
  update private.drafts set facts=facts||jsonb_build_object('locationChange',changed),version=2
    where id=draft returning * into saved;
  perform pg_temp.expect(saved.points='[]' and saved.point_hints=jsonb_build_array(first_pin,null)
    and (select places_changed and map_lookup from private.turns where request_id=edit),
    'manual correction in the same city drops only the old destination, without a provider request');
  update private.drafts set facts=(facts-'locationChange')||'{"people":1}',version=3
    where id=draft returning * into saved;
  perform pg_temp.expect(saved.point_hints=jsonb_build_array(first_pin,null),'price or count edit cannot restore the old pin');
  perform private.write_domain(owner_id,'drafts.points',
    jsonb_build_object('id',draft,'version',3,'points',jsonb_build_array(first_pin,revised)));
  select * into saved from private.drafts where id=draft;
  perform pg_temp.expect(saved.points#>>'{1,longitude}'='19.86' and saved.point_hints='[]',
    'the final route saves in order under the new version');
  begin
    update private.drafts set facts=facts||jsonb_build_object('locationChange',changed),version=5 where id=draft;
    raise exception 'a completed older turn reopened a confirmed route';
  exception when raise_exception then if sqlerrm<>'INVALID_DRAFT' then raise; end if; end;

  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,missing)
    values(second,owner_id,'NEED','RS','ASK',1,plan,'["address"]');
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply)
    values(owner_id,pin_turn,second,1,'DONE','Ne znam adresu','Označite mesto.','GEMINI',true),
      (owner_id,lookup_turn,second,2,'DONE','Dve adrese','Pogledajte mesta.','GEMINI',true),
      (owner_id,manual_turn,second,3,'DONE','Drugu označavam ručno','Pomerite pin.','GEMINI',true);
  update private.drafts set missing='["pin"]',version=2 where id=second;
  perform pg_temp.expect((select places_changed and not map_lookup from private.turns where request_id=pin_turn),
    'the transition from address to pin anchors a manual picker to the answer');
  update private.drafts set version=3,facts=facts||jsonb_build_object('mapRequest',jsonb_build_object(
    'turnId',lookup_turn,'queries',jsonb_build_array('Primer 1, Novi Sad','Primer 2, Novi Sad'),
    'suggestions',jsonb_build_array('missing','several')),
    'locationChange',jsonb_build_object('turnId',lookup_turn,'stops',jsonb_build_array(1,2)))
    where id=second returning facts#>'{mapRequest,expiresAt}' into deadline;
  update private.drafts set version=4,facts=facts||jsonb_build_object('locationChange',
      jsonb_build_object('turnId',manual_turn,'stops',jsonb_build_array(2)))
    where id=second returning * into saved;
  perform pg_temp.expect(saved.facts#>'{mapRequest,queries}'='["Primer 1, Novi Sad",null]'::jsonb
    and saved.facts#>'{mapRequest,suggestions}'='["missing",null]'::jsonb
    and saved.facts#>'{mapRequest,expiresAt}'=deadline,
    'manual change removes stale query and suggestion, never extends other stop lifetime');
  perform private.write_domain(owner_id,'drafts.points',
    jsonb_build_object('id',second,'version',4,'points',jsonb_build_array(first_pin,last_pin)));
  perform pg_temp.expect((select not (facts ?| array['mapRequest','locationChange']) and jsonb_array_length(points)=2
    from private.drafts where id=second),'acknowledgement clears temporary markers');
end $$;
