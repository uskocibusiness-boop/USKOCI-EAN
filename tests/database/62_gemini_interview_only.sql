-- Synthetic Gemini attestations only. Run with 00_fixture.sql in the local
-- contract transaction. No key, external call, account or real content.
create function pg_temp.interview_refuse(member_id uuid,sid uuid,action text,packet jsonb,expected text)
returns void language plpgsql as $$
begin
  perform public.uskoci_interview_step(member_id,sid,action,packet);
  raise exception 'Unexpected interview acceptance for %',action;
exception when raise_exception then if sqlerrm<>expected then raise; end if;
end $$;

do $$
declare
  member_id uuid:=pg_temp.person('Una');
  worker uuid:=pg_temp.person('Luka');
  sid uuid:=gen_random_uuid(); other_sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid(); profile uuid:=gen_random_uuid();
  first_file uuid:=gen_random_uuid(); second_file uuid:=gen_random_uuid();
  legacy uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid();
  previous jsonb:=jsonb_build_object('requestId',legacy,'draftId',draft,'version',0,'role','NEED','text','Prethodna poruka');
  packet jsonb:=jsonb_build_object('requestId',rid,'draftId',draft,'version',2,'role','NEED','text','Proverite slike.');
  reservation jsonb:='{"model":"gemini-fixture","reserve":1200}';
  simulated jsonb:='{"source":"GEMINI","reply":"Koju fotografiju želite uz zadatak?","status":"ASK",
    "facts":{"services":[{"modes":["ON_SITE"]}],"locations":["Novi Sad"]},"missing":["photos"],
    "usage":{"totalTokenCount":325,"promptTokenCount":211,"candidatesTokenCount":108,"thoughtsTokenCount":6,
      "external":"do not retain"}}';
  supplied jsonb:=jsonb_build_object('result',simulated);
  bad jsonb;
  receipt jsonb;
  metered integer;
  mode text;
begin
  perform pg_temp.expect(not has_function_privilege('anon','public.uskoci_interview_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_function_privilege('authenticated','public.uskoci_interview_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_function_privilege('authenticated','gateway.focused_interview_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_function_privilege('service_role','gateway.interview_step(uuid,uuid,text,jsonb)','EXECUTE')
    and has_function_privilege('service_role','public.uskoci_interview_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_table_privilege('service_role','private.turns','UPDATE')
    and not has_table_privilege('authenticated','private.model_usage','INSERT'),
    'only the focused, service-only interview path is available');
  perform pg_temp.expect(private.interview_metering('{"promptTokenCount":172,"cachedContentTokenCount":168,"candidatesTokenCount":30,"totalTokenCount":202}') ->> 'cachedContentTokenCount'='168'
     and private.interview_metering('{"promptTokenCount":40,"cachedContentTokenCount":45,"totalTokenCount":80}') is null,
     'cached input is counted exactly once within prompt tokens');
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(member_id,now(),false),(worker,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,member_id,now()),(other_sid,worker,now());
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
    values(draft,member_id,'NEED','RS','ASK',1,simulated->'facts',
      '[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true,"note":"private stop"}]');
  -- A real historical format, not a way for a new reply to complete.
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,started_at)
    values(member_id,legacy,draft,0,'DONE',previous->>'text','Stari odgovor','LOCAL',now()-interval '10 minutes');
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state) values
    (first_file,member_id,'TASK_PHOTO','image/jpeg',210,repeat('1',64),'READY'),
    (second_file,member_id,'TASK_PHOTO','image/jpeg',210,repeat('2',64),'READY');
  perform private.write_domain(member_id,'drafts.photos',jsonb_build_object('id',draft,'version',1,
    'mediaIds',array[first_file,second_file],'publicMediaIds',array[second_file]));
  perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
  perform pg_temp.interview_refuse(member_id,sid,'begin',packet,'SESSION_EXPIRED');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform pg_temp.interview_refuse(member_id,other_sid,'begin',packet,'SESSION_EXPIRED');
  perform pg_temp.interview_refuse(member_id,sid,'begin',packet||'{"text":"  "}','INVALID_INPUT');
  receipt:=public.uskoci_interview_step(member_id,sid,'begin',previous);
  perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,turns,0,reply}' is null
    and exists(select from private.turns where owner_id=member_id and request_id=legacy and answer='Stari odgovor')
    and not exists(select from private.model_usage where user_id=member_id),'historical replay is read-only');
  packet:=packet||jsonb_build_object('catalogVersion',(select version from private.catalog_state where singleton));
  receipt:=public.uskoci_interview_step(member_id,sid,'begin',packet);
  perform pg_temp.expect(receipt->>'state'='ACQUIRED' and receipt->'photoCount'='0'::jsonb
    and receipt->'selectedPhotoCount'='0'::jsonb and receipt->'confirmedPlaces'='1'::jsonb
    and receipt->'chatFiles'='[]'::jsonb and not receipt ?| array['photoSubjects','points','pointHints','attachments','mediaIds','publicMediaIds','photoStates']
    and strpos(receipt::text,first_file::text)=0 and strpos(receipt::text,second_file::text)=0
    and receipt::text not like '%45.25483%' and receipt::text not like '%private stop%',
    'locked revision excludes publication photos and exposes only the confirmed pin count');
  perform pg_temp.interview_refuse(member_id,sid,'begin',packet||'{"role":"WORKER"}','REQUEST_REUSED');
  perform pg_temp.interview_refuse(member_id,sid,'begin',packet||'{"text":"Promena"}','REQUEST_REUSED');
  perform pg_temp.interview_refuse(member_id,sid,'finish',packet||supplied,'INVALID_DRAFT');
  update private.model_limits set enabled=false,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',packet||reservation)->>'allowed'='false',
    'no fallback with model disabled');
  update private.model_limits set enabled=true,model='test-only' where singleton;
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',
    packet||reservation||'{"model":"test-only"}')->>'allowed'='false','invalid model name even when configured');
  update private.model_limits set model='gemini-fixture' where singleton;
  foreach bad in array array['{"model":"gemini-other"}'::jsonb,'{"reserve":0}','{"reserve":"12"}',
    '{"reserve":2.5}','{"reserve":1201}','{"reserve":2147483648}'] loop
    perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',packet||reservation||bad)->>'allowed'='false',
      'malformed, unapproved or over-budget reservation denied');
  end loop;
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',packet||reservation)->>'allowed'='true',
    'configured Gemini model reserved once');
  perform pg_temp.interview_refuse(member_id,sid,'reserve',packet||reservation,'REQUEST_REUSED');
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'begin',packet)->>'state'='SENT',
    'a retry while the model is working cannot acquire another call');
  perform pg_temp.interview_refuse(member_id,other_sid,'finish',packet||supplied,'SESSION_EXPIRED');
  perform pg_temp.interview_refuse(worker,other_sid,'finish',packet||supplied,'UNAVAILABLE');
  perform pg_temp.interview_refuse(member_id,sid,'finish',packet||supplied||jsonb_build_object('draftId',profile),'UNAVAILABLE');
  begin
    delete from private.model_usage where user_id=member_id and request_id=rid;
    perform pg_temp.interview_refuse(member_id,sid,'finish',packet||supplied,'INVALID_DRAFT');
    raise sqlstate 'PT062'; -- Restore the deleted reservation for the remaining assertions.
  exception when sqlstate 'PT062' then null; end;
  foreach bad in array array[simulated-'source',simulated||'{"source":"LOCAL"}',simulated||'{"source":null}',
    simulated||'{"model":"gemini-other"}',simulated-'usage',simulated||'{"usage":null}',
    simulated||'{"usage":{"totalTokenCount":"325"}}',simulated||'{"usage":{"totalTokenCount":0}}',
    simulated||'{"usage":{"totalTokenCount":-5}}',simulated||'{"usage":{"totalTokenCount":1.5}}',
    simulated||'{"usage":{"totalTokenCount":2147483648}}',simulated||'{"usage":{"promptTokenCount":2,"totalTokenCount":1}}',
    simulated||'{"missing":{}}',simulated||'{"missing":[{}]}',simulated||'{"facts":{"services":[null]}}',
    simulated||'{"facts":{}}',simulated||'{"reply":false}',simulated||'{"reply":"  "}',simulated||'{"status":"DONE"}'] loop
    perform pg_temp.interview_refuse(member_id,sid,'finish',packet||jsonb_build_object('result',bad),'INVALID_DRAFT');
  end loop;
  perform pg_temp.expect((select version=2 from private.drafts where id=draft)
    and (select state='SENT' and answer is null and method is null from private.turns where owner_id=member_id and request_id=rid)
    and (select charged=1200 and metering is null from private.model_usage where user_id=member_id and request_id=rid),
    'invalid replies never create content or settle an uncertain charge');
  receipt:=public.uskoci_interview_step(member_id,sid,'finish',packet||supplied);
  perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,stage}'='ASK'
    and receipt#>>'{draft,version}'='3' and receipt#>>'{draft,points,0,note}'='private stop'
    and receipt#>>'{draft,turns,1,reply}'=simulated->>'reply'
    and (select method='GEMINI' from private.turns where owner_id=member_id and request_id=rid),
    'only the actual Gemini reply is saved and unchanged pin data is preserved');
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'finish',packet||supplied)=receipt
    and public.uskoci_interview_step(member_id,sid,'begin',packet)=receipt
    and (select charged=325 and reserved=1200 and metering=(simulated->'usage')-'external'
      from private.model_usage where user_id=member_id and request_id=rid),
    'one settled receipt survives replays and strips extra provider fields');

  -- Repeat the same protocol for independent WORKER turns, including
  -- failures before a call, after an uncertain call and after a billed 200.
  foreach mode in array array['NO_CALL','UNKNOWN','MALFORMED','REJECTED','OVER_LIMIT','REVOKED','BLOCK','REVIEW'] loop
    rid:=gen_random_uuid();
    profile:=gen_random_uuid();
    packet:=jsonb_build_object('requestId',rid,'draftId',profile,'version',0,'role','WORKER','text','Moje usluge');
    receipt:=public.uskoci_interview_step(worker,other_sid,'begin',packet);
    perform pg_temp.expect(receipt->>'state'='ACQUIRED' and receipt->'photoCount'='0'::jsonb
      and receipt->'selectedPhotoCount'='0'::jsonb and receipt->'confirmedPlaces'='0'::jsonb,
      'worker acquires an empty private context');
    if mode='NO_CALL' then
      receipt:=public.uskoci_interview_step(worker,other_sid,'fail',packet||'{"usage":{"totalTokenCount":22}}');
      perform pg_temp.expect(receipt->>'state'='FAILED' and not exists(
        select from private.model_usage where user_id=worker and request_id=rid),'an unsent failure has no bill');
      continue;
    end if;
    perform pg_temp.expect(public.uskoci_interview_step(worker,other_sid,'reserve',packet||reservation)->>'allowed'='true',
      'a worker requires its own provider reservation');
    if mode in ('UNKNOWN','MALFORMED','REJECTED') then
      bad:=case mode when 'UNKNOWN' then '{}'::jsonb when 'MALFORMED' then '{"usage":{"totalTokenCount":0}}'::jsonb
        else '{"usage":{"totalTokenCount":71}}'::jsonb end;
      receipt:=public.uskoci_interview_step(worker,other_sid,'fail',packet||bad);
      metered:=case when mode='REJECTED' then 71 else 1200 end;
    else
      if mode='REVOKED' then update private.model_limits set model='gemini-other' where singleton; end if;
      metered:=case when mode='OVER_LIMIT' then 1201 else 85 end;
      bad:=jsonb_build_object('source','GEMINI','reply','Odgovor na probnu poruku.',
        'status',case when mode='BLOCK' then 'BLOCK' else 'REVIEW' end,
        'usage',jsonb_build_object('totalTokenCount',metered),'missing','[]'::jsonb,'facts','{"services":[]}'::jsonb);
      receipt:=public.uskoci_interview_step(worker,other_sid,'finish',packet||jsonb_build_object('result',bad));
      if mode='REVOKED' then update private.model_limits set model='gemini-fixture' where singleton; end if;
    end if;
    if mode in ('BLOCK','REVIEW') then
      perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,stage}'=mode
        and receipt#>>'{draft,turns,0,reply}'=bad->>'reply','moderation still requires a real, metered provider reply');
    else
      perform pg_temp.expect(receipt->>'state'='FAILED'
        and (select version=0 and stage='EMPTY' from private.drafts where id=profile)
        and (select answer is null and method is null from private.turns where owner_id=worker and request_id=rid),
        'no generated or fallback answer for a rejected or unverified turn');
      perform pg_temp.expect(public.uskoci_interview_step(worker,other_sid,'fail',
        packet||'{"usage":{"totalTokenCount":1}}')=receipt,'a retry cannot rewrite the first bill');
      perform pg_temp.interview_refuse(worker,other_sid,'finish',packet||supplied,'STALE');
    end if;
    perform pg_temp.expect((select charged=metered and reserved=1200
      and (metering is null)=(mode in ('UNKNOWN','MALFORMED')) from private.model_usage
      where user_id=worker and request_id=rid),'known costs settle once, unknown outcomes retain the entire reservation');
  end loop;
end $$;
