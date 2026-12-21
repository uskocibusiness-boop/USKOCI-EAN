-- Admission is independent of the old daily test pool when explicitly
-- configured. Sessions, model identity, size and billing still apply.
do $$
declare
  person uuid:=pg_temp.person('Jelena');
  session_id uuid:=gen_random_uuid();
  speech_id uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  live jsonb:=jsonb_build_object('model','gemini-3.5-transcribe-live','seconds',120,'requestId',speech_id);
  msg jsonb:=jsonb_build_object('role','NEED','text','Časovi','draftId',draft,'version',0,'requestId',rid);
  reserve jsonb:='{"model":"gemini-fixture","reserve":35300}';
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(session_id,person,now());
  perform pg_temp.expect(not has_function_privilege('anon','private.can_reserve_model(uuid,text,text,bigint,boolean)','EXECUTE')
    and not has_function_privilege('authenticated','private.can_reserve_model(uuid,text,text,bigint,boolean)','EXECUTE')
    and not has_function_privilege('service_role','private.can_reserve_model(uuid,text,text,bigint,boolean)','EXECUTE'),
    'use only the existing authenticated feature entry points');
  begin
    update private.model_limits set day_tokens=null where singleton;
    raise exception 'A partial daily policy was accepted';
  exception when check_violation then null; end;
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=42000,
      day_tokens=220000,user_day_tokens=150000 where singleton;
  update private.photo_settings set enabled=true,model='gemini-photo' where singleton;
  insert into private.model_usage(user_id,request_id,model,reserved,charged)
    select person,gen_random_uuid(),'gemini-fixture',42000,40000 from generate_series(1,7);
  perform pg_temp.expect(not private.can_reserve_model(person,'interview','gemini-fixture',35300)
    and not private.can_reserve_model(person,'dictation','gemini-fixture',2000)
    and not private.can_reserve_model(person,'photo','gemini-photo',7000)
    and not private.can_reserve_model(person,'question','gemini-fixture',1000), 'configured budgets are respected');
  update private.model_limits set day_tokens=null,user_day_tokens=null where singleton;
  perform pg_temp.expect(private.can_reserve_model(person,'interview','gemini-fixture',35300)
    and private.can_reserve_model(person,'dictation','gemini-fixture',2000)
    and private.can_reserve_model(person,'photo','gemini-photo',7000)
    and private.can_reserve_model(person,'question','gemini-fixture',1000), 'each feature works beyond previous budgets');
  perform pg_temp.expect(not private.can_reserve_model(person,'unknown','gemini-fixture',1)
    and not private.can_reserve_model(person,'photo','wrong',7000)
    and not private.can_reserve_model(person,'dictation','wrong',1000)
    and not private.can_reserve_model(person,'dictation','gemini-fixture',null)
    and not private.can_reserve_model(person,'question','gemini-fixture',42001), 'preserve call boundaries');
  perform pg_temp.expect(public.uskoci_dictation_step(person,session_id,'reserve',live)->>'allowed'='false',
    'live speech requires explicit operator activation');
  update private.model_limits set live_dictation=true where singleton;
  perform pg_temp.expect(public.uskoci_dictation_step(person,session_id,'reserve',live)->>'allowed'='true',
    'live is admitted without a daily pool');
  begin
    perform public.uskoci_dictation_step(person,session_id,'reserve',live);
    raise exception 'Repeated live request';
  exception when raise_exception then if sqlerrm<>'REQUEST_REUSED' then raise; end if; end;
  begin
    perform public.uskoci_dictation_step(person,session_id,'reserve',live||'{"seconds":121}');
    raise exception 'Longer than supported';
  exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  perform public.uskoci_dictation_step(person,session_id,'finish',live||'{"usage":{"promptTokenCount":60,
    "candidatesTokenCount":10,"thoughtsTokenCount":0,"totalTokenCount":70}}');
  perform pg_temp.expect((select model='gemini-3.5-transcribe-live' and charged=70 and reserved=7936
    from private.model_usage where user_id=person and request_id=speech_id),'speech is metered independently');
  perform pg_temp.expect(public.uskoci_interview_step(person,session_id,'begin',msg)->>'state'='ACQUIRED',
    'authenticated conversation after prior charges');
  perform pg_temp.expect(public.uskoci_interview_step(person,session_id,'reserve',msg||reserve||'{"reserve":42001}')->>'allowed'='false'
    and public.uskoci_interview_step(person,session_id,'reserve',msg||reserve||'{"model":"gemini-alien"}')->>'allowed'='false',
    'invalid choices do not use up a request');
  perform pg_temp.expect(public.uskoci_interview_step(person,session_id,'reserve',msg||reserve)->>'allowed'='true',
    'normal requests continue regardless of earlier usage');
  perform public.uskoci_interview_step(person,session_id,'fail',msg);
  perform pg_temp.expect((select charged=35300 and metering is null from private.model_usage
    where user_id=person and request_id=rid), 'no estimated refund for an unknown provider result');
  update private.model_limits set enabled=false where singleton;
  perform pg_temp.expect(not private.can_reserve_model(person,'interview','gemini-fixture',1)
    and not private.can_reserve_model(person,'speech','gemini-3.5-transcribe-live',7936),
    'the operator switch remains authoritative');
end $$;
