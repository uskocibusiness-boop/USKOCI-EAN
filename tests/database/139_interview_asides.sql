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

-- A street without a city may be used only by the immediate continuation.
-- Losing that permission is not a change of task, even after a fresh opt-in.
do $street$
declare
  actor uuid;
  sid uuid;
  draft uuid;
  allowed boolean;
  street text:='Probni prolaz 17';
  prev jsonb:='{"intent":"REQUEST","services":[],"people":1}';
  topics jsonb:='["places","time","payment"]';
  marker jsonb;
  msg jsonb;
  receipt jsonb;
  reserve jsonb:='{"model":"gemini-fixture","reserve":1100}';
  answer jsonb:='{"source":"GEMINI","status":"ASK","usage":{"totalTokenCount":72}}';
begin
  foreach allowed in array array[true,false] loop
    actor:=pg_temp.person('Sanja');
    sid:=gen_random_uuid();
    draft:=gen_random_uuid();
    insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
    insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
    marker:=jsonb_build_object('stop',1,'start',0,'size',length(street),'length',length(street),
      'expiresAt',floor(extract(epoch from clock_timestamp())*1000)::bigint+900000);
    msg:=jsonb_build_object('draftId',draft,'requestId',gen_random_uuid(),'version',0,
      'role','NEED','text',street,'locationAllowed',true);
    perform public.uskoci_interview_step(actor,sid,'begin',msg);
    perform public.uskoci_interview_step(actor,sid,'reserve',msg||reserve);
    perform public.uskoci_interview_step(actor,sid,'finish',msg||jsonb_build_object('result',
      answer||jsonb_build_object('reply','U kom gradu?','missing',topics,
        'facts',prev||jsonb_build_object('pendingStreet',marker))));
    msg:=msg||jsonb_build_object('requestId',gen_random_uuid(),'version',1,
      'text','Kako ide prijava','locationAllowed',allowed);
    receipt:=public.uskoci_interview_step(actor,sid,'begin',msg);
    perform pg_temp.expect((receipt#>'{facts,pendingStreet}' is not null)=allowed
      and (receipt#>>'{history,-1,0,text}'=street)=allowed,'immediate street permission only');
    perform public.uskoci_interview_step(actor,sid,'reserve',msg||reserve);
    receipt:=public.uskoci_interview_step(actor,sid,'finish',msg||jsonb_build_object('result',
      answer||jsonb_build_object('reply','Možete dobiti ponude.','missing','[]'::jsonb,
        'facts',prev||'{"intent":"TALK"}'::jsonb)));
    perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,stage}'='ASK'
      and receipt#>'{draft,missing}'=topics and (select facts=prev from private.drafts where id=draft)
      and private.read_domain(actor,'home.feed','{}')#>>'{resume,id}'=draft::text,
      'street aside retains task and open questions without the marker');
    msg:=msg||jsonb_build_object('requestId',gen_random_uuid(),'version',2,
      'text','Novi Sad','locationAllowed',true);
    receipt:=public.uskoci_interview_step(actor,sid,'begin',msg);
    perform pg_temp.expect(receipt->'facts'=prev and receipt#>>'{history,0,0,text}'=''
      and receipt#>>'{history,0,1,privateMap}'='true' and receipt#>>'{history,1,0,text}'='Kako ide prijava'
      and position(street in receipt::text)=0,'no stale street after an intervening question');
  end loop;
end $street$;
