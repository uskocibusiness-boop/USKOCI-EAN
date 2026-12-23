-- Use 00_fixture.sql in an isolated rollback transaction. All questions,
-- sessions and usage receipts are synthetic. No provider call is made.
do $$
declare
  member_id uuid;
  sid uuid;
  draft uuid;
  rid uuid;
  original text:='Probni prolaz 17';
  marker jsonb;
  packet jsonb;
  received jsonb;
  replay jsonb;
  reserve jsonb:='{"model":"gemini-fixture","reserve":1100}';
  done jsonb:='{"source":"GEMINI","reply":"U kom gradu?","status":"ASK",
    "usage":{"totalTokenCount":85},"missing":["locations"]}';
  scenario text;
  revision int;
  allowed boolean;
  catalog_version bigint:=(select version from private.catalog_state where singleton);
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  perform pg_temp.expect(not has_function_privilege('service_role','gateway.interview_step(uuid,uuid,text,jsonb)','execute')
    and not has_function_privilege('authenticated','gateway.focused_interview_step(uuid,uuid,text,jsonb)','execute'),
    'no exposed path around history restrictions');

  foreach scenario in array array['normal','expired','stale','manual','failed','different','focus','revoked','retry_expired','long_reply'] loop
    -- Do not increase the per-person throttle or touch existing activity.
    member_id:=pg_temp.person('Sanja');
    sid:=gen_random_uuid();
    insert into auth.users(id,email_confirmed_at,is_anonymous) values(member_id,now(),false);
    insert into auth.sessions(id,user_id,created_at) values(sid,member_id,now());
    draft:=gen_random_uuid();
    rid:=gen_random_uuid();
    if scenario='long_reply' then
      done:=done||jsonb_build_object('reply',repeat('Duža poruka. ',35)||'U kom gradu?');
    end if;
    marker:=jsonb_build_object('stop',1,'start',0,'size',length(original),'length',length(original),
      'expiresAt',floor(extract(epoch from clock_timestamp())*1000)::bigint+
        case when scenario='expired' then -1 else 900000 end);
    packet:=jsonb_build_object('requestId',rid,'draftId',draft,'version',0,'role','NEED',
      'locationAllowed',true,'text',original,'catalogVersion',catalog_version);
    received:=public.uskoci_interview_step(member_id,sid,'begin',packet);
    perform pg_temp.expect(received->>'state'='ACQUIRED' and received->'history'='[]',
      'the private question starts in its own draft');
    perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',packet||reserve)->>'allowed'='true',
      'synthetic reservation');
    received:=public.uskoci_interview_step(member_id,sid,'finish',packet||jsonb_build_object('result',
      done||jsonb_build_object('facts',jsonb_build_object('services','[]'::jsonb,'pendingStreet',marker))));
    perform pg_temp.expect(received->>'state'='DONE' and received#>>'{draft,turns,0,text}'=original
      and (select map_lookup from private.turns where owner_id=member_id and request_id=rid),
      'street-only source protected immediately, with full owner history');
    revision:=1;
    if scenario='stale' then
      update private.drafts set version=version+1 where id=draft;
      revision:=2;
    end if;
    allowed:=scenario not in ('expired','manual','stale','revoked');
    packet:=packet||jsonb_build_object('requestId',gen_random_uuid(),'text','Novi Sad','version',revision,
      'locationAllowed',scenario<>'revoked');
    if scenario='manual' then packet:=packet-'locationAllowed'; end if;
    received:=public.uskoci_interview_step(member_id,sid,'begin',packet);
    perform pg_temp.expect(received->>'state'='ACQUIRED'
      and (received#>>'{history,-1,0,text}'=original)=allowed
      and (received#>'{facts,pendingStreet}' is not null)=allowed
      and (allowed or position(original in received::text)=0),
      'only an authorized continuation reaches private extraction: '||scenario);
    replay:=public.uskoci_interview_step(member_id,sid,'begin',packet);
    perform pg_temp.expect(replay->>'state'='STARTED' and not replay?'history' and not replay?'facts',
      'checking a receipt never reacquires the raw context');
    if scenario in ('failed','different','focus','revoked','retry_expired') then
      perform public.uskoci_interview_step(member_id,sid,'fail',packet);
      replay:=public.uskoci_interview_step(member_id,sid,'begin',packet);
      perform pg_temp.expect(replay->>'state'='FAILED' and not replay?'history',
        'a failed receipt remains idempotent');
      if scenario='retry_expired' then
        update private.drafts set facts=jsonb_set(facts,'{pendingStreet,expiresAt}','1000000000000') where id=draft;
      end if;
      packet:=packet||jsonb_build_object('requestId',gen_random_uuid(),'locationAllowed',true);
      if scenario='different' then packet:=packet||'{"text":"Drugi grad"}'; end if;
      if scenario='focus' then packet:=packet||'{"focus":{"field":"title"}}'; end if;
      received:=public.uskoci_interview_step(member_id,sid,'begin',packet);
      perform pg_temp.expect(received->>'state'='ACQUIRED'
        and (received#>>'{history,-1,0,text}'=original)=(scenario='failed')
        and (received#>'{facts,pendingStreet}' is not null)=(scenario='failed'),
        'only a fresh authorized retry of the same failed input can continue: '||scenario);
    end if;

    perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',packet||reserve)->>'allowed'='true',
      'reserve the follow-up once');
    received:=public.uskoci_interview_step(member_id,sid,'finish',packet||jsonb_build_object('result',
      done||'{"facts":{"services":[],"locations":["Novi Sad"]},"reply":"Proverite mesto.","missing":["pin"]}'));
    perform pg_temp.expect(received->>'state'='DONE'
      and received#>'{draft,turns}' @> jsonb_build_array(jsonb_build_object('requestId',rid,'text',original)),
      'completed follow-up does not edit the original owner transcript');
    packet:=jsonb_build_object('requestId',gen_random_uuid(),'draftId',draft,'role','NEED',
      'locationAllowed',true,'text','Naredna poruka','version',revision+1,'catalogVersion',catalog_version);
    received:=public.uskoci_interview_step(member_id,sid,'begin',packet);
    perform pg_temp.expect(received->>'state'='ACQUIRED' and position(original in received::text)=0
      and received#>'{facts,pendingStreet}' is null and jsonb_array_length(received->'history')=2,
      'no later context can recover the street even when permission is re-enabled');
    perform public.uskoci_interview_step(member_id,sid,'fail',packet);
  end loop;
end $$;
