-- Synthetic 00_fixture.sql, rollback only. The list is a summary, not a
-- transcript and not an authorization to retry or publish.
do $test$
declare
  actor uuid:=pg_temp.person('Mila'); other_user uuid:=pg_temp.person('Pera');
  draft uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid(); work_id uuid:=gen_random_uuid();
  row_data jsonb; first_page jsonb; second_page jsonb;
  read_work jsonb:='{"role":"WORKER","open":true}';
  place jsonb:='{"title":"Proba","services":[{"modes":["ON_SITE"]}],"locations":["Novi Sad"]}';
begin
  insert into private.drafts(id,owner_id,kind,market) values(draft,actor,'NEED','RS');
  insert into private.turns(owner_id,request_id,draft_id,version,state,question)
    values(actor,rid,draft,0,'SENT','Prvi pokušaj');
  perform pg_temp.expect(private.read_drafts(actor,'drafts.list','{}')#>>'{0,historyStatus}'='PENDING',
    'an outstanding first request has no known outcome');
  update private.turns set started_at=now()-interval '90 seconds' where draft_id=draft;
  perform pg_temp.expect(private.read_drafts(actor,'drafts.list','{}')#>>'{0,historyStatus}'='FAILED' and
    private.read_drafts(actor,'drafts.turn',jsonb_build_object('requestId',rid))->>'state'='FAILED',
    'expiry matches the existing receipt');
  update private.turns set state='FAILED',started_at=now() where draft_id=draft;
  row_data:=private.read_drafts(actor,'drafts.list','{}')->0;
  perform pg_temp.expect(row_data->>'historyStatus'='FAILED' and row_data->>'title'='Prvi pokušaj' and
    row_data->>'stage'='EMPTY' and private.read_drafts(other_user,'drafts.list','{}')='[]'::jsonb,
    'a failed first attempt is visible only to the owner');
  -- Equal timestamps and versions. A successful retry wins over the failure.
  rid:=gen_random_uuid();
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply)
    values(actor,rid,draft,0,'DONE','Novi pokušaj','Odgovor','GEMINI',true);
  update private.drafts set stage='ASK',version=1,missing='["pin"]',
    facts=place||jsonb_build_object('mapNext',jsonb_build_object('turnId',rid,'topic','details')) where id=draft;
  row_data:=private.read_drafts(actor,'drafts.list','{}')->0;
  perform pg_temp.expect(row_data->>'historyStatus'='POINTS' and
    row_data - array['id','role','market','stage','baseProfileVersion','title','version','updatedAt',
      'resultId','historyStatus']='{}'::jsonb, 'the summary adds just a status after a successful retry');
  update private.drafts set missing='["address"]' where id=draft;
  perform pg_temp.expect(private.read_drafts(actor,'drafts.list','{}')#>>'{0,historyStatus}' is null,
    'a missing address is not an explicit request to confirm a pin');
  update private.drafts set version=2,missing='["time"]',
    points='[{"placeId":"gn:3194360","latitude":45.25,"longitude":19.83,"confirmed":true}]' where id=draft;
  perform pg_temp.expect(private.read_drafts(actor,'drafts.list','{}')#>>'{0,historyStatus}' is null,
    'the earlier request does not imply a failed follow-up');
  update private.turns set map_followup='{"state":"FAILED"}' where draft_id=draft and request_id=rid;
  perform pg_temp.expect(private.read_drafts(actor,'drafts.list','{}')#>>'{0,historyStatus}'='NO_REPLY' and
    private.read_drafts(actor,'drafts.get',jsonb_build_object('id',draft))#>>'{turns,-1,mapFollowupFailed}'='true',
    'the follow-up failure belongs to the latest answered turn and matching points');
  update private.drafts set stage='READY',missing='[]',facts=place where id=draft;
  perform pg_temp.expect(private.read_drafts(actor,'drafts.list','{}')#>>'{0,historyStatus}'='READY',
    'a prior failed follow-up does not mask a reviewable proposal');
  insert into private.turns(owner_id,request_id,draft_id,version,state,question)
    values(actor,gen_random_uuid(),draft,2,'FAILED','Izmena');
  perform pg_temp.expect(private.read_drafts(actor,'drafts.list','{}')#>>'{0,historyStatus}'='FAILED',
    'a failed edit must not offer review of the old proposal');
  insert into private.drafts(id,owner_id,kind,market,stage,base_profile_version,facts)
    values(work_id,actor,'WORKER','RS','READY',0,'{"services":[{"modes":["ON_SITE"]}],"areas":["Novi Sad"]}');
  perform pg_temp.expect(private.read_drafts(actor,'drafts.list',read_work)#>>'{0,historyStatus}'='POINTS',
    'a radius still needs a centre');
  update private.drafts set facts=facts||'{"territoryIds":["rs:n:802883"]}' where id=work_id;
  perform pg_temp.expect(private.read_drafts(actor,'drafts.list',read_work)#>>'{0,historyStatus}'='READY',
    'a named work territory does not require a pin');
  update private.drafts set base_profile_version=1 where id=work_id;
  perform pg_temp.expect(private.read_drafts(actor,'drafts.list',read_work)#>>'{0,historyStatus}' is null,
    'an outdated profile should not advertise a ready review');
  insert into private.drafts(id,owner_id,kind,market)
    select gen_random_uuid(),actor,'NEED','RS' from generate_series(1,49);
  first_page:=private.read_drafts(actor,'drafts.list','{}');
  second_page:=private.read_drafts(actor,'drafts.list',jsonb_build_object(
    'before',first_page#>>'{-1,updatedAt}','beforeId',first_page#>>'{-1,id}'));
  perform pg_temp.expect(jsonb_array_length(first_page)=50 and jsonb_array_length(second_page)=1
    and (select count(distinct e->>'id') from jsonb_array_elements(first_page||second_page) e)=51,
    'the existing two-column cursor neither duplicates nor hides older conversations');
end $test$;
