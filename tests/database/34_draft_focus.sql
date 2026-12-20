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
  sid uuid:=gen_random_uuid();
  other_sid uuid:=gen_random_uuid();
  packet jsonb:=jsonb_build_object('requestId',request,'draftId',job,'version',62,
    'role','NEED','text','Niš','focus',place_focus);
  receipt jsonb;
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(author,now(),false),(other_user,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,author,now()),(other_sid,other_user,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1500,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points,point_hints,attachments)
  values(job,author,'NEED','RS','READY',62,
    '{"services":[{"modes":["ON_SITE"]}],"locations":["Novi Sad","Beograd"]}',
    '[{"confirmed":true,"placeId":"gn:3194360"}]','[null,{"confirmed":true,"placeId":"gn:792680"}]',array[photo]);
  -- Older turns did not record a field or any index.
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,started_at)
    select author,gen_random_uuid(),job,n,'DONE','Poruka '||n,'Odgovor '||n,now()-(100-n)*interval '1 minute'
    from generate_series(0,61) n;
  receipt:=public.uskoci_interview_step(author,sid,'begin',packet);
  perform pg_temp.expect(receipt->>'state'='ACQUIRED' and receipt->'focus'=place_focus
    and receipt->'confirmedPlaces'='1'::jsonb,'confirmed pins exclude retained hints');
  receipt:=public.uskoci_interview_step(author,sid,'reserve',packet||'{"model":"gemini-fixture","reserve":1500}');
  perform pg_temp.expect(receipt->'allowed'='true'::jsonb,'reserve a focused correction');
  doc:=private.read_domain(author,'drafts.get',jsonb_build_object('id',job));
  perform pg_temp.expect(doc->>'role'='NEED' and doc#>>'{mediaIds,0}'=photo::text
    and doc#>>'{facts,locations,1}'='Beograd' and doc#>>'{points,0,placeId}'='gn:3194360'
    and doc#>>'{pointHints,1,placeId}'='gn:792680','focused history preserves the complete draft');
  perform pg_temp.expect(jsonb_array_length(doc->'turns')=60 and doc#>>'{turns,0,text}'='Poruka 3'
    and doc#>'{turns,58,reply}'='null'::jsonb
    and exists (select 1 from private.turns t where t.draft_id=job and t.version=61 and t.answer='Odgovor 61') and not ((doc#>'{turns,58}')?'focus')
    and not ((doc#>'{turns,58}')?'version'),'bounded history hides unverified replies while preserving the legacy record');
  last_turn:=doc#>'{turns,-1}';
  perform pg_temp.expect(last_turn->>'requestId'=request::text and last_turn->>'state'='SENT'
    and last_turn->'focus'=place_focus and last_turn->>'version'='62' and last_turn->'reply'='null'::jsonb,
    'exact request, field, index and revision are returned together');
  perform pg_temp.expect(private.draft_view(other_user,job) is null,'no history for a different account');
  update private.turns set started_at=now()-interval '91 seconds' where owner_id=author and request_id=request;
  doc:=private.draft_view(author,job);
  perform pg_temp.expect(doc#>>'{turns,-1,state}'='FAILED' and doc#>'{turns,-1,focus}'=place_focus,
    'a timeout retains the target of the interrupted correction');
  -- Restore the test clock and submit a synthetic Gemini receipt through the worker RPC.
  update private.turns set started_at=now() where owner_id=author and request_id=request;
  receipt:=public.uskoci_interview_step(author,sid,'finish',packet||'{"result":{"source":"GEMINI",
    "usage":{"totalTokenCount":313},"status":"READY","missing":[],"reply":"Proverite podatke.",
    "facts":{"services":[{"modes":["ON_SITE"]}],"locations":["Novi Sad","Niš"]}}}');
  perform pg_temp.expect(receipt->>'state'='DONE','the simulated provider receipt closes the correction');
  doc:=private.draft_view(author,job);
  perform pg_temp.expect(doc->>'version'='63' and doc#>>'{turns,-1,version}'='62'
    and doc#>>'{turns,-1,state}'='DONE','the submission keeps its original revision');

  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(profile,other_user,'WORKER','RS','ASK',2,'{"services":[{"modes":["REMOTE"]}]}');
  receipt:=public.uskoci_interview_step(other_user,other_sid,'begin',jsonb_build_object(
    'requestId',request,'draftId',profile,'version',2,'role','WORKER','text','Privatno','focus',service_focus));
  perform pg_temp.expect(receipt->>'state'='ACQUIRED','an account-specific request can be acquired');
  doc:=private.read_domain(other_user,'drafts.get',jsonb_build_object('id',profile));
  perform pg_temp.expect(doc->>'baseProfileVersion'='0' and doc#>>'{turns,0,state}'='STARTED'
    and doc#>'{turns,0,focus}'=service_focus and doc#>>'{turns,0,text}'='Privatno',
    'worker service index zero survives and reused request IDs are account-specific');
  update private.drafts set stage='DELETED' where id=profile;
  perform pg_temp.expect(private.draft_view(other_user,profile) is null,'no history after deletion');
end $$;
