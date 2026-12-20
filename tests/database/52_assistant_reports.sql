-- Synthetic identities in the local rollback harness, with 00_fixture.sql.
create function pg_temp.reply_session(member uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;
create function pg_temp.reply_refusal(op text,payload jsonb,expected text) returns void language plpgsql as $$
begin
  if op='support.get' then perform public.uskoci_read(op,payload);
  else perform public.uskoci_commit(op,payload,gen_random_uuid()); end if;
  raise exception 'Unexpected permission for %',op;
exception when raise_exception then if sqlerrm<>expected then raise; end if;
end $$;
grant execute on function pg_temp.reply_session(uuid,uuid),pg_temp.reply_refusal(text,jsonb,text),
  pg_temp.expect(boolean,text) to authenticated;

do $$
declare
  sender uuid:=pg_temp.person('Vera');
  stranger uuid:=pg_temp.person('Uros');
  helper uuid:=pg_temp.person('Tea');
  sa uuid:=gen_random_uuid(); sb uuid:=gen_random_uuid(); sh uuid:=gen_random_uuid();
  other_session uuid:=gen_random_uuid();
  own_draft uuid:=gen_random_uuid(); another uuid:=gen_random_uuid(); foreign_draft uuid:=gen_random_uuid();
  chosen uuid:=gen_random_uuid(); local_reply uuid:=gen_random_uuid(); pending uuid:=gen_random_uuid();
  failed uuid:=gen_random_uuid(); blank uuid:=gen_random_uuid(); mismatched uuid:=gen_random_uuid();
  foreign_reply uuid:=gen_random_uuid(); req uuid:=gen_random_uuid();
  note text:='Prijavljujem odgovor.';
  original text:='Selected answer user@example.test +386 12 345 678. '||repeat('a',710)||'HiddenTail';
  report jsonb:=jsonb_build_object('draftId',own_draft,'turnId',chosen,'topic','SAFETY','text',note);
  item jsonb; local_item jsonb; details jsonb; result jsonb; payload jsonb; queue jsonb; ref uuid;
begin
  perform pg_temp.expect(not has_table_privilege('authenticated','private.support_turn_links','SELECT')
    and not has_table_privilege('anon','private.support_turn_links','SELECT')
    and not has_table_privilege('service_role','private.support_turn_links','SELECT')
    and not has_function_privilege('authenticated','private.read_support_before_turns(uuid,text,jsonb)','EXECUTE'),
    'no direct table or helper access');
  insert into auth.users(id,email_confirmed_at,email)
    select u,now(),u::text||'@uskoci.test' from unnest(array[sender,stranger,helper]) u;
  insert into auth.sessions(id,user_id,created_at) values
    (sa,sender,now()),(sb,stranger,now()),(sh,helper,now()),(other_session,helper,now());
  insert into private.support_agents(user_id,scope,expires_at) values(helper,'SAFETY',now()+interval '1 hour');
  insert into private.drafts(id,owner_id,kind,market,stage,version) values
    (own_draft,sender,'NEED','RS','ASK',5),(another,sender,'NEED','RS','ASK',1),
    (foreign_draft,stranger,'WORKER','RS','ASK',1);
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method) values
    (sender,chosen,own_draft,0,'DONE','Never share this question',original,'GEMINI'),
    (sender,local_reply,own_draft,1,'DONE','Another prompt','Another answer','LOCAL'),
    (sender,pending,own_draft,2,'STARTED','In progress',null,null),
    (sender,failed,own_draft,3,'FAILED','Failure','Untrusted','GEMINI'),
    (sender,blank,own_draft,4,'DONE','No reply',E'  \n','LOCAL'),
    (stranger,foreign_reply,foreign_draft,0,'DONE','Not ours','Other person','GEMINI'),
    -- Even a mismatched legacy record must never satisfy the ownership check.
    (sender,mismatched,foreign_draft,1,'DONE','Not ours either','No access','GEMINI');

  set local role authenticated;
  perform pg_temp.reply_session(stranger,sb);
  perform pg_temp.reply_refusal('support.create',report,'UNAVAILABLE');
  perform pg_temp.reply_session(sender,sa);
  perform pg_temp.reply_refusal('support.create',report||jsonb_build_object('draftId',another),'UNAVAILABLE');
  perform pg_temp.reply_refusal('support.create',report||jsonb_build_object(
    'draftId',foreign_draft,'turnId',foreign_reply),'UNAVAILABLE');
  perform pg_temp.reply_refusal('support.create',report||jsonb_build_object(
    'draftId',foreign_draft,'turnId',mismatched),'UNAVAILABLE');
  foreach ref in array array[pending,failed,blank,gen_random_uuid()] loop
    perform pg_temp.reply_refusal('support.create',report||jsonb_build_object('turnId',ref),'UNAVAILABLE');
  end loop;
  foreach payload in array array[report-'draftId',report-'turnId',report||'{"turnId":"bad"}',
    report||'{"topic":"REPORT"}',report||'{"text":8}',report||'{"text":" "}',report||'{"answer":"injected"}',
    report||jsonb_build_object('mediaId',chosen),report||jsonb_build_object('personId',stranger)] loop
    perform pg_temp.reply_refusal('support.create',payload,'INVALID_INPUT');
  end loop;
  result:=public.uskoci_commit('support.create',report,req);
  item:=jsonb_build_object('caseId',result->>'id');
  perform pg_temp.expect(public.uskoci_commit('support.create',report,req)=result,'one receipt on network retry');
  perform pg_temp.reply_refusal('support.create',report,'REPORT_EXISTS');
  perform pg_temp.reply_refusal('support.reply',item||report,'INVALID_INPUT');
  details:=public.uskoci_read('support.get',item);
  perform pg_temp.expect(details->>'targetKind'='ASSISTANT' and details->>'topic'='SAFETY'
    and details#>>'{events,0,text}'=note and details->>'excerpt' is null
    and position(chosen::text in details::text)=0 and position(own_draft::text in details::text)=0,
    'owner receives only the case, not a second copy of the draft');
  result:=public.uskoci_commit('support.create',report||jsonb_build_object('turnId',local_reply),gen_random_uuid());
  local_item:=jsonb_build_object('caseId',result->>'id');
  perform pg_temp.expect(public.uskoci_read('support.get',local_item)->>'targetKind'='ASSISTANT',
    'local assistant replies also have a report path');

  perform pg_temp.reply_session(stranger,sb);
  perform pg_temp.reply_refusal('support.get',item,'UNAVAILABLE');
  perform pg_temp.reply_session(helper,sh);
  queue:=public.uskoci_read('support.queue','{}');
  perform pg_temp.expect(queue::text not like '%Selected answer%' and queue::text not like '%Another prompt%'
    and queue::text not like '%Prijavljujem%' and position(chosen::text in queue::text)=0,
    'no excerpt, report body, or turn identifier in queue');
  perform pg_temp.reply_refusal('support.get',item,'UNAVAILABLE');
  perform public.uskoci_commit('support.claim',item||'{"version":1}',gen_random_uuid());
  perform pg_temp.reply_refusal('support.get',item,'UNAVAILABLE');
  perform public.uskoci_commit('support.view',item,gen_random_uuid());
  details:=public.uskoci_read('support.get',item);
  perform pg_temp.expect(details->>'excerpt' like 'Selected answer%' and length(details->>'excerpt')=600
    and details::text not like '%example.test%' and details::text not like '%345 678%'
    and details::text not like '%HiddenTail%' and details::text not like '%Never share%'
    and details::text not like '%Another answer%' and details::text not like '%Another prompt%'
    and position(sender::text in details::text)=0 and position(own_draft::text in details::text)=0
    and position(chosen::text in details::text)=0 and details->>'canRestrict'='false',
    'assigned reviewer sees only a bounded, contact-filtered excerpt');
  perform pg_temp.reply_session(helper,other_session);
  perform pg_temp.reply_refusal('support.get',item,'UNAVAILABLE');
  perform pg_temp.reply_session(helper,sh);
  perform pg_temp.reply_refusal('support.decide',item||'{"version":2,"outcome":"ACCEPTED",
    "reason":"RULE_BREACH","basis":"ABUSE","confirmed":true,"text":"Ne sme biti ograničenja."}','INVALID_INPUT');

  reset role;
  perform pg_temp.expect((select count(*) from private.support_turn_links l where l.owner_id=sender)=2
    and exists(select from private.support_cases c where c.id=(item->>'caseId')::uuid
      and c.author_id is null and c.target_id is null and c.target_excerpt is null),
    'no duplicate case or second answer, no moderation target');
  update private.turns set answer='Replaced' where owner_id=sender and request_id=chosen;
  set local role authenticated;
  details:=public.uskoci_read('support.get',item);
  perform pg_temp.expect(details->>'excerpt' is null and details->>'targetChanged'='true',
    'edited source does not reveal another response');
  reset role;
  update private.turns set answer=original where owner_id=sender and request_id=chosen;
  set local role authenticated;
  perform public.uskoci_commit('support.decide',item||'{"version":2,"outcome":"ACCEPTED",
    "reason":"RESOLVED","text":"Odgovor je proveren."}',gen_random_uuid());
  perform public.uskoci_commit('support.view',item,gen_random_uuid());
  details:=public.uskoci_read('support.get',item);
  perform pg_temp.expect(details->>'status'='DECIDED' and details->>'excerpt' is null,
    'decision ends access to the original answer');
  perform public.uskoci_commit('support.claim',local_item||'{"version":1}',gen_random_uuid());
  perform public.uskoci_commit('support.view',local_item,gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('support.get',local_item)->>'excerpt'='Another answer',
    'matching local answer only');
  reset role;
  update private.drafts set stage='DELETED' where id=own_draft;
  set local role authenticated;
  perform pg_temp.expect(public.uskoci_read('support.get',local_item)->>'excerpt' is null,
    'deleted draft no longer exposes any reply');
  reset role;
  delete from private.turns where owner_id=sender and request_id=local_reply;
  perform pg_temp.expect(not exists(select from private.support_turn_links where case_id=(local_item->>'caseId')::uuid)
    and not exists(select from private.support_measures where subject_id=sender),
    'source deletion removes the private link and no action is taken against the author');
  update private.support_agents set revoked_at=clock_timestamp() where user_id=helper and scope='SAFETY';
  set local role authenticated;
  perform pg_temp.reply_refusal('support.get',local_item,'UNAVAILABLE');
  reset role;
end $$;
