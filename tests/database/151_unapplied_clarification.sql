-- Local synthetic fixtures. An unsuccessful ordinary edit is at most a
-- private reminder on the next different input at the identical revision.
do $test$
declare
  actor uuid:=pg_temp.person('Dunja');
  sid uuid:=gen_random_uuid();
  draft uuid; old_id uuid; next_id uuid;
  mode text; role_name text; edit text;
  packet jsonb; ids jsonb; next_packet jsonb; receipt jsonb; failure jsonb;
  answer jsonb:='{"source":"GEMINI","status":"ASK","reply":"Kada vam odgovara termin?",
    "facts":{"services":[]},"missing":["time"],"usage":{"totalTokenCount":80}}';
  reserve jsonb:='{"model":"gemini-fixture","reserve":1100}';
  usage_info jsonb:='{"usage":{"totalTokenCount":74}}';
  expect_context boolean;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=null,day_tokens=null where singleton;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform pg_temp.expect(not has_function_privilege('authenticated',
    'gateway.interview_clarification(uuid,uuid,text,jsonb)','execute')
    and not has_function_privilege('anon','gateway.interview_clarification(uuid,uuid,text,jsonb)','execute')
    and not has_column_privilege('authenticated','private.turns','may_clarify','select'),
    'only the service can attest an ordinary field rejection');
  foreach mode in array array['need','worker','corrected','unmarked','unknown','unbilled','retry','same',
       'focus','new-focus','proof','map','span','photo','revoked','denied','blocked','review','later',
       'obsolete','one-hour','yesterday','map-answer','deleted','replay','blocked-on-open','long'] loop
    draft:=gen_random_uuid();old_id:=gen_random_uuid();next_id:=gen_random_uuid();
    role_name:=case when mode='worker' then 'WORKER' else 'NEED' end;
    edit:=case when role_name='WORKER' then 'Radim i u dva susedna mesta.' else 'Neka ipak bude sat i po.' end;
    insert into private.drafts(id,owner_id,kind,market,stage,version,facts,missing)
      values(draft,actor,role_name,'RS','ASK',1,
        case when mode='proof' then '{"services":[],"partialRoute":["Novi Sad",null]}'::jsonb else '{"services":[]}'::jsonb end,
        case when mode='proof' then '["locations"]'::jsonb else '[]'::jsonb end);
    insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,
        provider_reply,started_at,finished_at) values(actor,gen_random_uuid(),draft,0,'DONE',
        'Početak.','Šta želite da dopunite?','GEMINI',true,now()-interval '2 days',now()-interval '2 days');
    ids:=jsonb_build_object('draftId',draft,'requestId',old_id);
    packet:=ids||jsonb_build_object('version',1,'role',role_name,'text',edit,
      'locationAllowed',role_name='NEED' and mode<>'denied');
    if mode='focus' then packet:=packet||'{"focus":{"field":"time"}}'; end if;
    receipt:=public.uskoci_interview_step(actor,sid,'begin',packet);
    perform pg_temp.expect(receipt->>'state'='ACQUIRED' and not (receipt?'unappliedText'),'first claim '||mode);
    if mode<>'unbilled' then
      perform pg_temp.expect(public.uskoci_interview_step(actor,sid,'reserve',ids||reserve)->>'allowed'='true','reserve');
    end if;
    if mode='corrected' then
      perform pg_temp.expect(public.uskoci_interview_step(actor,sid,'correct',ids||reserve||usage_info||
        '{"issue":"INCOMPLETE_FIELDS"}')->>'allowed'='true','corrected edit');
    elsif mode='map-answer' then
      perform pg_temp.expect(public.uskoci_map_answer(actor,sid,'reserve',ids||reserve)->>'state'='RESERVED','map answer');
    elsif mode='map' then
      update private.turns set map_lookup=true where request_id=old_id;
    elsif mode='span' then
      update private.turns set map_spans='[[0,1]]' where request_id=old_id;
    elsif mode='photo' then
      update private.turns set chat_media_digest=extensions.digest('fixture','sha256') where request_id=old_id;
    elsif mode in ('blocked','review') then
      update private.drafts set stage=case mode when 'review' then 'REVIEW' else 'BLOCK' end where id=draft;
    end if;
    failure:=ids||'{"includeDraft":true}'::jsonb;
    if mode<>'unknown' then failure:=failure||usage_info; end if;
    if mode not in ('unmarked','replay') then failure:=failure||'{"mayClarify":true}'; end if;
    receipt:=public.uskoci_interview_step(actor,sid,'fail',failure);
    perform pg_temp.expect(receipt->>'state'='FAILED' and not(receipt?'unappliedText')
      and receipt#>>'{draft,version}'='1' and not(receipt#>'{draft,turns,-1}'?'mayClarify'),'failed receipt '||mode);
    if mode='replay' then
      perform public.uskoci_interview_step(actor,sid,'fail',failure||'{"mayClarify":true}');
    elsif mode='later' then
      insert into private.turns(owner_id,request_id,draft_id,version,state,question,started_at,finished_at)
        values(actor,gen_random_uuid(),draft,1,'FAILED','Novija poruka.',now(),now());
      update private.turns set started_at=now()-interval '1 millisecond' where request_id=old_id;
    elsif mode='blocked-on-open' then
      update private.drafts set stage='BLOCK' where id=draft;
    elsif mode='obsolete' then
      update private.drafts set version=2 where id=draft;
    elsif mode in ('one-hour','yesterday') then
      update private.turns set started_at=now()-case when mode='yesterday' then interval '1 day' else interval '1 hour' end,
        finished_at=now()-case when mode='yesterday' then interval '1 day' else interval '1 hour' end
      where request_id=old_id;
    elsif mode in ('blocked','review') then
      update private.drafts set stage='ASK' where id=draft;
    elsif mode='deleted' then
      delete from private.turns where draft_id=draft;
    end if;
    next_packet:=(packet-'focus')||jsonb_build_object('version',case when mode='obsolete' then 2 else 1 end,
      'requestId',next_id,'text',case mode when 'retry' then edit when 'same' then '   '||upper(edit) when 'long' then repeat('a',8192)
        else 'Da li je to sačuvano?' end, 'locationAllowed',role_name='NEED' and mode<>'revoked',
        'unappliedText','Klijent ne određuje istoriju.');
    if mode='new-focus' then next_packet:=next_packet||'{"focus":{"field":"time"}}'; end if;
    receipt:=public.uskoci_interview_step(actor,sid,'begin',next_packet);
    expect_context:=mode in ('need','worker','corrected','one-hour','yesterday','long');
    perform pg_temp.expect(receipt->>'state'='ACQUIRED' and
      (receipt->>'unappliedText') is not distinct from (case when expect_context then edit end),
      'eligible predecessor '||mode);
    perform pg_temp.expect((receipt->>'unappliedAt') is not distinct from
      (case when expect_context then (select to_char(started_at at time zone (receipt->>'timeZone'),
        'YYYY-MM-DD"T"HH24:MI') from private.turns where request_id=old_id) end),
      'original local time only with the private hint '||mode);
    perform pg_temp.expect(not((receipt->'facts')?'unappliedText')
      and position(edit in (receipt->'history')::text)=0 and position(edit in (receipt->'facts')::text)=0
      and jsonb_array_length(receipt->'history')=case when mode='deleted' then 0 else 1 end,
      'no mutation of the prior conversation or facts '||mode);
    perform pg_temp.expect(not(public.uskoci_interview_step(actor,sid,'begin',next_packet)?'unappliedText'),
      'no extra context on idempotency replay '||mode);
    if mode='need' then
      ids:=jsonb_build_object('draftId',draft,'requestId',next_id);
      perform public.uskoci_interview_step(actor,sid,'reserve',ids||reserve);
      receipt:=public.uskoci_interview_step(actor,sid,'finish',ids||jsonb_build_object('includeDraft',true,'result',answer));
      perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,version}'='2'
        and receipt#>'{draft,facts}'='{"services":[]}'::jsonb,'only the next accepted decision is saved');
    end if;
  end loop;
end $test$;
