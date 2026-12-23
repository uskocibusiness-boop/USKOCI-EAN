-- The provider answers an aside. The preceding decision is authoritative
-- for an unchanged draft, never for a changed one or a safety decision.
do $test$
declare
  actor uuid:=pg_temp.person('Vera');
  sid uuid:=gen_random_uuid();
  draft uuid;
  request_id uuid;
  msg jsonb;
  receipt jsonb;
  reserve jsonb:='{"model":"gemini-fixture","reserve":1100}';
  answer jsonb:='{"source":"GEMINI","status":"ASK","missing":[],
    "reply":"Autor može da Vam piše iz prijave.","usage":{"totalTokenCount":72}}';
  prev jsonb;
  sent jsonb;
  which text;
  phase text;
  kind text;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  foreach which in array array['NEED','WORKER','waiting','changed','blocked','redirect','question']
  loop
    kind:=case when which='WORKER' then 'WORKER' else 'NEED' end;
    phase:=case when which='waiting' then 'ASK' else 'READY' end;
    draft:=gen_random_uuid();
    request_id:=gen_random_uuid();
    prev:=jsonb_build_object('services',jsonb_build_array(jsonb_build_object('id',gen_random_uuid())));
    if kind='NEED' then prev:=prev||'{"intent":"REQUEST","people":1}'::jsonb; end if;
    insert into private.drafts(id,owner_id,kind,market,stage,version,facts,missing)
      values(draft,actor,kind,'RS',phase,1,prev,case when phase='ASK' then '["payment"]'::jsonb else '[]'::jsonb end);
    msg:=jsonb_build_object('draftId',draft,'requestId',request_id,'version',1,'role',kind,'text','Ko može da mi piše?');
    perform public.uskoci_interview_step(actor,sid,'begin',msg);
    perform public.uskoci_interview_step(actor,sid,'reserve',msg||reserve);
    sent:=answer||jsonb_build_object('facts',prev||jsonb_build_object('intent','TALK'));
    case which
      when 'NEED' then sent:=jsonb_set(sent,'{facts,showPointsAt}',to_jsonb(request_id));
      when 'changed' then sent:=jsonb_set(sent,'{facts,people}','2');
      when 'blocked' then sent:=jsonb_set(sent,'{status}','"BLOCK"');
      when 'redirect' then sent:=jsonb_set(sent,'{facts,intent}','"OFFER"');
      when 'question' then sent:=jsonb_set(sent,'{missing}','["time"]');
      else null;
    end case;
    receipt:=public.uskoci_interview_step(actor,sid,'finish',msg||jsonb_build_object('result',sent));
    perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,version}'='2','settled aside '||which);
    if which in ('NEED','WORKER','waiting') then
      perform pg_temp.expect((select stage=phase and facts-'showPointsAt'=prev
        and missing=case when phase='ASK' then '["payment"]'::jsonb else '[]'::jsonb end
        and (which<>'NEED' or facts->>'showPointsAt'=request_id::text)
        from private.drafts where id=draft),'retained draft '||which);
    else
      perform pg_temp.expect(receipt#>>'{draft,stage}'=sent->>'status','changed or restricted '||which);
    end if;
  end loop;
end $test$;
