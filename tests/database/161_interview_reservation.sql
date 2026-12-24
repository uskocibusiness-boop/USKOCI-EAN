-- The operator's cap reaches only a newly admitted interview. No data from
-- the client, an old receipt or a disabled plan can raise the reservation.
do $test$
declare
  person uuid:=pg_temp.person('Proba');
  sid uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid();
  ids jsonb:=jsonb_build_object('draftId',gen_random_uuid(),'requestId',rid);
  files uuid[]:=array(select gen_random_uuid() from generate_series(1,6));
  message jsonb:=ids||jsonb_build_object('role','NEED','version',0,'text',repeat('љ',8192),'chatMediaIds',files);
  small jsonb:=jsonb_build_object('role','WORKER','version',0,'text','Stolar',
    'draftId',gen_random_uuid(),'requestId',gen_random_uuid(),'turnLimit',65536);
  reserve jsonb:='{"model":"gemini-fixture","reserve":63366}';
  repair jsonb:='{"model":"gemini-fixture","reserve":65536,"issue":"INCOMPLETE_FIELDS","usage":{"totalTokenCount":16800}}';
  answer jsonb:='{"result":{"source":"GEMINI","status":"ASK","reply":"Koje su mere sobe?",
    "facts":{"services":[]},"missing":["description"],"usage":{"totalTokenCount":16170}}}';
  receipt jsonb;
  granted jsonb;
  corrected jsonb;
  result jsonb;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now());
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    select file_id,person,'TASK_PHOTO','image/jpeg',2097152,repeat(n::text,64),'READY'
    from unnest(files) with ordinality f(file_id,n);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=42000,
    day_tokens=null,user_day_tokens=null,live_dictation=true where singleton;
  update private.photo_settings set enabled=true,model='gemini-photo' where singleton;
  receipt:=public.uskoci_interview_step(person,sid,'begin',small);
  perform pg_temp.expect(receipt->>'state'='ACQUIRED' and not receipt?'turnLimit'
    and not private.can_reserve_model(person,'interview','gemini-fixture',42001),'no client opt-in');
  update private.model_limits set max_turn_tokens=65536 where singleton;
  perform pg_temp.expect(private.can_reserve_model(person,'interview','gemini-fixture',65536)
    and not private.can_reserve_model(person,'interview','gemini-fixture',65537)
    and not private.can_reserve_model(person,'interview','other',1)
    and not private.can_reserve_model(person,'question','gemini-fixture',42001)
    and not private.can_reserve_model(person,'dictation','gemini-fixture',42001)
    and not private.can_reserve_model(person,'speech','gemini-3.5-transcribe-live',42001)
    and not private.can_reserve_model(person,'photo','gemini-photo',42001),'only interviews can grow');
  set local role service_role;
  receipt:=public.uskoci_interview_step(person,sid,'begin',message);
  reset role;
  perform pg_temp.expect(receipt @> '{"state":"ACQUIRED","turnLimit":65536}'
    and length(receipt->>'text')=8192 and jsonb_array_length(receipt->'chatFiles')=6,'long turn intact');
  update private.model_limits set max_turn_tokens=1200 where singleton;
  perform pg_temp.expect(not private.can_reserve_model(person,'interview','gemini-fixture',1201)
    and public.uskoci_interview_step(person,sid,'reserve',ids||reserve)->>'allowed'='false','operator lowered the cap');
  update private.model_limits set max_turn_tokens=65536 where singleton;
  set local role service_role;
  granted:=public.uskoci_interview_step(person,sid,'reserve',ids||reserve);
  corrected:=public.uskoci_interview_step(person,sid,'correct',ids||repair);
  result:=public.uskoci_interview_step(person,sid,'finish',ids||answer);
  receipt:=public.uskoci_interview_step(person,sid,'begin',message);
  reset role;
  perform pg_temp.expect(granted->>'allowed'='true' and corrected->>'allowed'='true','both reservations');
  perform pg_temp.expect(result->>'state'='DONE' and not result?'turnLimit','no policy in client result');
  perform pg_temp.expect(receipt->>'state'='DONE' and not receipt?'turnLimit' and
    (select count(*)=2 and sum(reserved)=63366+65536 and sum(charged)=16800+16170 and count(metering)=2
      from private.model_usage where user_id=person),'no extra bill on replay, metered amounts only');
  update private.model_limits set day_tokens=65536,user_day_tokens=65536 where singleton;
  perform pg_temp.expect(not private.can_reserve_model(person,'interview','gemini-fixture',63366),'daily cap');
  update private.model_limits set enabled=false where singleton;
  perform pg_temp.expect(not private.can_reserve_model(person,'interview','gemini-fixture',1),'disabled plan');
end $test$;
