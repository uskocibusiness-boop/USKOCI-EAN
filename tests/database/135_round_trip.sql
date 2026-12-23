-- One private proof proposed twice in a single turn is still two choices.
-- Synthetic fixture only. The harness wraps each case in a rollback.
do $$
declare
  actor uuid:=pg_temp.person('Mirna');
  peer uuid:=pg_temp.person('Neda','RS',true);
  draft uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid();
  proof uuid:=gen_random_uuid();
  station jsonb:=jsonb_build_object('placeId','gn:3194360','latitude',45.25,'longitude',19.84,
    'resolutionId',proof,'city','Novi Sad','area',null,'privateLabel','Ogledna 17');
  middle jsonb:='{"placeId":"gn:3189595","latitude":46.1,"longitude":19.66,"confirmed":true}';
  proposal jsonb:=jsonb_build_object('turnId',rid,
    'queries',jsonb_build_array('Ogledna 17, Novi Sad',null,'Ogledna 17, Novi Sad'),
    'suggestions',jsonb_build_array(station,null,station));
  payload jsonb;
  view_data jsonb;
  job uuid;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
  select draft,actor,'NEED','RS','READY',1,
    '{"title":"Prevoz kutija","description":"Prevoz kutija i povratak vozila.",
      "locations":["Novi Sad","Subotica","Novi Sad"],"people":1,"schedule":{"kind":"FLEXIBLE"},
      "priceMode":"OFFERS"}'::jsonb || jsonb_build_object('services',
        jsonb_build_array(jsonb_build_object('id',s.id,'label',s.label,'modes',s.modes)))
    from private.services s where s.label='Prevoz robe';
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply)
    values(actor,rid,draft,1,'DONE','Ista adresa za povratak.','Proverite mesta.','GEMINI',true);
  insert into private.geo_proofs(id,owner_id,place_id,pin_hash,city,private_label)
    values(proof,actor,'gn:3194360',private.geo_fingerprint(actor,proof,45.25,19.84),'Novi Sad','Ogledna 17');
  begin
    update private.drafts set version=2,facts=facts||jsonb_build_object('mapRequest',
      jsonb_set(proposal,'{suggestions,2,longitude}','19.85')) where id=draft;
    raise exception 'a changed return location reused the departure proof';
  exception when raise_exception then if sqlerrm<>'INVALID_DRAFT' then raise; end if; end;
  update private.drafts set version=2,facts=facts||jsonb_build_object('mapRequest',proposal) where id=draft;
  view_data:=private.draft_view(actor,draft);
  perform pg_temp.expect(view_data->'points'='[]' and private.draft_view(peer,draft) is null and
    view_data#>'{facts,mapRequest,suggestions}'=proposal->'suggestions',
    'the same proposal is available at both positions but neither is confirmed');

  station:=(station-'privateLabel')||'{"confirmed":true}';
  payload:=jsonb_build_object('id',draft,'version',2,'points',jsonb_build_array(
    station||'{"note":"Početak"}',middle,station||'{"note":"Povratak"}'));
  begin
    perform private.write_domain(actor,'drafts.points',jsonb_set(payload,'{points,2,confirmed}','false'));
    raise exception 'a confirmation for the departure also confirmed the return';
  exception when raise_exception then if sqlerrm<>'INVALID_LOCATION' then raise; end if; end;
  begin
    perform private.write_domain(actor,'drafts.points',jsonb_set(payload,'{points,2,longitude}','19.85'));
    raise exception 'a different coordinate reused a receipt';
  exception when raise_exception then if sqlerrm<>'INVALID_LOCATION' then raise; end if; end;
  perform pg_temp.expect(private.draft_view(actor,draft)->'points'='[]' and
    exists(select from private.geo_proofs where id=proof),'failed confirmations consume neither position');
  perform private.write_domain(actor,'drafts.points',payload);
  view_data:=private.draft_view(actor,draft);
  perform pg_temp.expect(view_data#>>'{points,0,note}'='Početak' and view_data#>>'{points,2,note}'='Povratak'
    and view_data#>>'{points,1,placeId}'='gn:3189595'
    and view_data#>>'{points,0,privateLabel}'='Ogledna 17' and view_data#>>'{points,2,privateLabel}'='Ogledna 17'
    and not (view_data->'facts'?'mapRequest') and not exists(select from private.geo_proofs where id=proof),
    'only a fully confirmed route consumes the proof, with independent private notes');
  job:=(private.write_domain(actor,'tasks.publish',jsonb_build_object('draftId',draft,'version',3))->>'id')::uuid;
  view_data:=private.read_domain(peer,'tasks.get',jsonb_build_object('id',job));
  perform pg_temp.expect(jsonb_array_length(view_data->'places')=3 and view_data->>'exactPlaces' is null
    and view_data::text not like '%Ogledna%' and view_data::text not like '%Početak%'
    and view_data::text not like '%'||proof::text||'%', 'public order only, no private proof, address or notes');
end $$;
