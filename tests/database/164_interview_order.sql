-- One transaction gives every turn the same started_at. UUIDs deliberately
-- run backwards. Neither the UI nor the writer may revive a stale proposal.
do $test$
declare
  actor uuid; sid uuid; draft uuid; role_name text; op text; auth_claims jsonb;
  first_id uuid:='00000000-0000-4000-8000-000000000003';
  failed_id uuid:='00000000-0000-4000-8000-000000000002';
  final_id uuid:='00000000-0000-4000-8000-000000000001';
  ids jsonb; body jsonb; facts jsonb; answer jsonb; packet jsonb; receipt jsonb; turns jsonb;
  reserve jsonb:='{"model":"gemini-fixture","reserve":1200}';
  edit text:='Samo radnim danima.';
begin
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    day_tokens=null,user_day_tokens=null where singleton;
  foreach role_name in array array['NEED','WORKER'] loop
    actor:=pg_temp.person('Mina'); sid:=gen_random_uuid(); draft:=gen_random_uuid();
    insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
    insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
    auth_claims:=jsonb_build_object('role','authenticated','sub',actor,
      'session_id',sid,'exp',extract(epoch from now()+interval '1 hour')::bigint);
    body:=jsonb_build_object('draftId',draft,'version',1);
    if role_name='NEED' then
      op:='tasks.publish';
      facts:='{"services":[{"id":"a1300000-0000-4000-8000-000000000159","label":"Časovi engleskog jezika",
        "modes":["REMOTE"]}],"people":1,"title":"Časovi engleskog","description":"Vežbanje razgovora na engleskom.",
        "schedule":{"kind":"FLEXIBLE"},"priceMode":"OFFERS"}';
    else
      op:='work.accept';
      body:=body||'{"profileVersion":0,"confirmCapacity":true}';
      facts:='{"services":[{"id":"a1300000-0000-4000-8000-000000000159","label":"Časovi engleskog jezika",
        "modes":["REMOTE"],"capacity":"PRIVATE"}]}';
    end if;
    answer:=jsonb_build_object('facts',facts)||'{"source":"GEMINI","status":"READY","reply":"Spremno.",
      "missing":[],"usage":{"totalTokenCount":80}}';
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    ids:=jsonb_build_object('draftId',draft,'requestId',first_id);
    packet:=jsonb_build_object('role',role_name,'text','Časovi','version',0,'locationAllowed',role_name='NEED');
    perform public.uskoci_interview_step(actor,sid,'begin',ids||packet);
    perform public.uskoci_interview_step(actor,sid,'reserve',ids||reserve);
    perform public.uskoci_interview_step(actor,sid,'finish',ids||jsonb_build_object('result',answer));
    ids:=ids||jsonb_build_object('requestId',failed_id);
    packet:=packet||jsonb_build_object('version',1,'text',edit);
    perform public.uskoci_interview_step(actor,sid,'begin',ids||packet);
    perform public.uskoci_interview_step(actor,sid,'reserve',ids||reserve);
    receipt:=public.uskoci_interview_step(actor,sid,'fail',ids||'{"includeDraft":true,"mayClarify":true,"usage":{"totalTokenCount":74}}');
    perform set_config('request.jwt.claims',auth_claims::text,true);
    set local role authenticated;
    turns:=public.uskoci_read('drafts.get',jsonb_build_object('id',draft))->'turns';
    begin
      perform public.uskoci_commit(op,body,gen_random_uuid());
      raise exception 'A failed edit did not prevent %',op;
    exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
    reset role;
    perform pg_temp.expect(receipt#>'{draft,turns}'=turns and turns#>'{0,version}'='0'::jsonb
      and turns#>'{1,version}'='1'::jsonb and not ((turns->1)?'focus'),
      'an unfocused failure retains its submitted revision on receipt and reload');
    perform pg_temp.expect(turns#>>'{0,requestId}'=first_id::text and turns#>>'{-1,state}'='FAILED',
      'failed edit is newer than the proposal');
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    ids:=ids||jsonb_build_object('requestId',final_id);
    if role_name='WORKER' then packet:=packet||'{"text":"I subotom."}'; end if;
    receipt:=public.uskoci_interview_step(actor,sid,'begin',ids||packet);
    perform pg_temp.expect((receipt->>'unappliedText') is not distinct from
      case when role_name='WORKER' then edit end,'only a different message needs the failed edit');
    perform public.uskoci_interview_step(actor,sid,'reserve',ids||reserve);
    receipt:=public.uskoci_interview_step(actor,sid,'finish',ids||jsonb_build_object('includeDraft',true,'result',answer));
    perform set_config('request.jwt.claims',auth_claims::text,true);
    set local role authenticated;
    turns:=public.uskoci_read('drafts.get',jsonb_build_object('id',draft))->'turns';
    perform public.uskoci_commit(op,body||'{"version":2}',gen_random_uuid());
    reset role;
    perform pg_temp.expect(receipt#>'{draft,turns}'=turns and receipt#>'{draft,version}'='2'::jsonb
      and turns#>'{0,version}'='0'::jsonb and turns#>'{1,version}'='1'::jsonb
      and turns#>'{2,version}'='1'::jsonb and not ((turns->2)?'focus'),
      'both attempts refer to revision one after success advances the draft to two');
    perform pg_temp.expect(jsonb_array_length(turns)=3 and turns#>>'{0,requestId}'=first_id::text
      and turns#>>'{1,requestId}'=failed_id::text and turns#>>'{2,requestId}'=final_id::text
      and turns#>>'{2,state}'='DONE' and (turns#>>'{2,repeatOf}') is not distinct from
        case when role_name='NEED' then failed_id::text end,'accepted retry follows the failed attempt');
  end loop;
end $test$;

-- Read the latest 60 in logical order while preserving the conversation
-- title from the first ever question. The UUID sequence goes backwards.
do $test$
declare
  actor uuid:=pg_temp.person('Tanja');
  draft uuid:=gen_random_uuid();
  turns jsonb;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version)
    values(draft,actor,'NEED','RS','ASK',61);
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply)
    select actor,('00000000-0000-4000-8000-'||lpad((61-i)::text,12,'0'))::uuid,draft,i,'DONE',
      'Pitanje '||i,'Odgovor '||i,'GEMINI',true from generate_series(60,0,-1) i;
  turns:=private.read_drafts(actor,'drafts.get',jsonb_build_object('id',draft))->'turns';
  perform pg_temp.expect(jsonb_array_length(turns)=60 and turns#>>'{0,text}'='Pitanje 1'
    and turns#>>'{-1,text}'='Pitanje 60' and
    private.read_drafts(actor,'drafts.list','{}')#>>'{0,title}'='Pitanje 0','revision boundary and original title');
end $test$;
