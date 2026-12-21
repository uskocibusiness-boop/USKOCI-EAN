-- Standalone SQL contract for a disposable local database. No model call or key.
-- The fixture authorizes a simulated Gemini response only inside this rollback.
begin;
set local plpgsql.check_asserts = on;
update private.markets set state='TRIAL',terms_version='trial.1',privacy_version='trial.1'
  where id='RS' and state<>'LIVE';
update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
  user_day_tokens=9000,day_tokens=100000 where singleton;
insert into auth.users(id,email_confirmed_at,is_anonymous) values('b1111111-1111-4444-a111-111111111111',now(),false);
insert into auth.sessions(id,user_id,created_at) values('b1111111-1111-4444-b111-111111111111','b1111111-1111-4444-a111-111111111111',now());
set local role authenticated;
set local "request.jwt.claims" = '{"role":"authenticated","sub":"b1111111-1111-4444-a111-111111111111","session_id":"b1111111-1111-4444-b111-111111111111"}';
do $$
begin
  assert not has_function_privilege('public.uskoci_interview_step(uuid,uuid,text,jsonb)','EXECUTE');
  perform public.uskoci_commit('account.accept','{"name":"Mina","market":"RS","adult":true,"agreed":true,"language":"sr-Latn","termsVersion":"trial.1","privacyVersion":"trial.1"}',gen_random_uuid());
end $$;
set local role service_role;
set local "request.jwt.claims" = '{"role":"service_role"}';
do $$
declare
  actor uuid:='b1111111-1111-4444-a111-111111111111';
  sid uuid:='b1111111-1111-4444-b111-111111111111';
  payload jsonb:='{"draftId":"91111111-1111-4444-b111-111111111111","requestId":"11111111-2222-4333-8666-889977661111","text":"Krečenje zidova u Beogradu","role":"NEED","version":0}';
  simulated jsonb:='{"result":{"source":"GEMINI","usage":{"promptTokenCount":170,"candidatesTokenCount":30,"totalTokenCount":200},
    "facts":{"services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}],
      "locations":["Beograd"]},"reply":"Kada?","missing":["time"],"status":"ASK"}}';
  start_info jsonb;
  res jsonb;
begin
  start_info:=public.uskoci_interview_step(actor,sid,'begin',payload);
  assert start_info->>'state'='ACQUIRED';
  assert jsonb_array_length(start_info#>'{catalog,nodes}')>=369;
  assert public.uskoci_interview_step(actor,sid,'begin',payload)->>'state'='STARTED';
  assert not (public.uskoci_interview_step(actor,sid,'reserve',payload||'{"reserve":20,"model":"unconfigured"}')->>'allowed')::boolean;
  begin
    perform public.uskoci_interview_step(actor,sid,'begin',payload||jsonb_build_object('requestId',gen_random_uuid()));
    raise exception 'Two active turns';
  exception when sqlstate 'P0001' then assert sqlerrm='TURN_IN_PROGRESS'; end;
  begin
    perform public.uskoci_interview_step(actor,sid,'finish',payload||simulated);
    raise exception 'Unreserved reply';
  exception when sqlstate 'P0001' then assert sqlerrm='INVALID_DRAFT'; end;
  res:=public.uskoci_interview_step(actor,sid,'reserve',payload||'{"reserve":1200,"model":"gemini-fixture"}');
  assert res->'allowed'='true'::jsonb;
  assert public.uskoci_interview_step(actor,sid,'begin',payload)->>'state'='SENT';
  begin
    perform public.uskoci_interview_step(actor,sid,'finish',payload||jsonb_set(simulated,'{result,source}','"LOCAL"'));
    raise exception 'Non-provider reply';
  exception when sqlstate 'P0001' then assert sqlerrm='INVALID_DRAFT'; end;
  begin
    perform public.uskoci_interview_step(actor,sid,'finish',payload||(simulated#-'{result,usage}'));
    raise exception 'Missing usage';
  exception when sqlstate 'P0001' then assert sqlerrm='INVALID_DRAFT'; end;
  res:=public.uskoci_interview_step(actor,sid,'finish',payload||simulated);
  assert res->>'state'='DONE';
  assert res#>>'{draft,version}'='1';
  assert jsonb_array_length(res#>'{draft,turns}')=1;
  assert public.uskoci_interview_step(actor,sid,'begin',payload)=res;
  assert public.uskoci_interview_step(actor,sid,'finish',payload||simulated)=res;
end $$;
reset role;
do $$
begin
  assert (select count(*)=1 and bool_and(model='gemini-fixture' and reserved=1200
    and charged=200 and metering->>'totalTokenCount'='200')
    from private.model_usage where user_id='b1111111-1111-4444-a111-111111111111');
end $$;
set local role authenticated;
set local "request.jwt.claims" = '{"role":"authenticated","sub":"b1111111-1111-4444-a111-111111111111","session_id":"b1111111-1111-4444-b111-111111111111"}';
do $$
declare
  item jsonb:='{"id":"91111111-1111-4444-b111-111111111111","version":1}';
begin
  assert jsonb_array_length(public.uskoci_read('drafts.list'))=1;
  assert public.uskoci_read('drafts.get',item)#>>'{turns,0,reply}'='Kada?';
  begin
    perform public.uskoci_commit('drafts.points',item||'{"points":[{"placeId":"gn:792680","latitude":30,"longitude":20,"confirmed":true}]}',gen_random_uuid());
    raise exception 'Unrelated location';
  exception when sqlstate 'P0001' then assert sqlerrm='INVALID_LOCATION'; end;
  perform public.uskoci_commit('drafts.points',item||'{"points":[{"placeId":"gn:792680","latitude":44.810,"longitude":20.450,"confirmed":true}]}',gen_random_uuid());
  assert public.uskoci_read('drafts.get',item)#>>'{points,0,placeId}'='gn:792680';
  perform public.uskoci_commit('drafts.remove',item||'{"version":2}',gen_random_uuid());
  assert jsonb_array_length(public.uskoci_read('drafts.list'))=0;
end $$;
rollback;
