-- The common local runner encloses this case and the fixture in a rollback.
do $$
declare
  author uuid:=pg_temp.person('Mina');
  other_user uuid:=pg_temp.person('Jovan');
  job uuid:=gen_random_uuid();
  profile uuid:=gen_random_uuid();
  photo uuid:=gen_random_uuid();
  request uuid:=gen_random_uuid();
  place_focus jsonb:='{"field":"places","placeIndex":1}';
  service_focus jsonb:='{"field":"capacity","serviceIndex":0}';
  doc jsonb;
  last_turn jsonb;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points,point_hints,attachments)
  values(job,author,'NEED','RS','READY',62,
    '{"services":[{"modes":["ON_SITE"]}],"locations":["Novi Sad","Beograd"]}',
    '[{"confirmed":true,"placeId":"gn:3194360"}]','[null,{"confirmed":true,"placeId":"gn:792680"}]',array[photo]);
  -- Older turns did not record a field or any index.
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,started_at)
    select author,gen_random_uuid(),job,n,'DONE','Poruka '||n,'Odgovor '||n,now()-(100-n)*interval '1 minute'
    from generate_series(0,61) n;
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,edit_focus)
    values(author,request,job,62,'SENT','Niš',place_focus);
  doc:=private.read_domain(author,'drafts.get',jsonb_build_object('id',job));
  perform pg_temp.expect(doc->>'role'='NEED' and doc#>>'{mediaIds,0}'=photo::text
    and doc#>>'{facts,locations,1}'='Beograd' and doc#>>'{points,0,placeId}'='gn:3194360'
    and doc#>>'{pointHints,1,placeId}'='gn:792680','focused history preserves the complete draft');
  perform pg_temp.expect(jsonb_array_length(doc->'turns')=60 and doc#>>'{turns,0,text}'='Poruka 3'
    and doc#>>'{turns,58,reply}'='Odgovor 61' and not ((doc#>'{turns,58}')?'focus')
    and not ((doc#>'{turns,58}')?'version'),'bounded history and unchanged legacy turns');
  last_turn:=doc#>'{turns,-1}';
  perform pg_temp.expect(last_turn->>'requestId'=request::text and last_turn->>'state'='SENT'
    and last_turn->'focus'=place_focus and last_turn->>'version'='62' and last_turn->'reply'='null'::jsonb,
    'exact request, field, index and revision are returned together');
  perform pg_temp.expect(private.draft_view(other_user,job) is null,'no history for a different account');
  update private.turns set started_at=now()-interval '91 seconds' where owner_id=author and request_id=request;
  doc:=private.draft_view(author,job);
  perform pg_temp.expect(doc#>>'{turns,-1,state}'='FAILED' and doc#>'{turns,-1,focus}'=place_focus,
    'a timeout retains the target of the interrupted correction');
  update private.turns set state='DONE',answer='Proverite podatke.' where owner_id=author and request_id=request;
  update private.drafts set version=63 where id=job;
  doc:=private.draft_view(author,job);
  perform pg_temp.expect(doc->>'version'='63' and doc#>>'{turns,-1,version}'='62'
    and doc#>>'{turns,-1,state}'='DONE','the submission keeps its original revision');

  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(profile,other_user,'WORKER','RS','ASK',2,'{"services":[{"modes":["REMOTE"]}]}');
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,edit_focus)
    values(other_user,request,profile,2,'STARTED','Privatno',service_focus);
  doc:=private.read_domain(other_user,'drafts.get',jsonb_build_object('id',profile));
  perform pg_temp.expect(doc->>'baseProfileVersion'='0' and doc#>>'{turns,0,state}'='STARTED'
    and doc#>'{turns,0,focus}'=service_focus and doc#>>'{turns,0,text}'='Privatno',
    'worker service index zero survives and reused request IDs are account-specific');
  update private.drafts set stage='DELETED' where id=profile;
  perform pg_temp.expect(private.draft_view(other_user,profile) is null,'no history after deletion');
end $$;
