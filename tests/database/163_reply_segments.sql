-- One turn can contain two rendered texts. Resolve both selectors exclusively
-- from the stored Gemini turn, in either report order, including old history.
create function pg_temp.segment_session(actor uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',actor,
    'session_id',sid,'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;
create function pg_temp.segment_denied(payload jsonb,code text) returns void language plpgsql as $$
begin
  perform public.uskoci_commit('support.create',payload,gen_random_uuid());
  raise exception 'Unexpected report acceptance';
exception when raise_exception then if sqlerrm<>code then raise; end if;
end $$;
grant execute on function pg_temp.segment_session(uuid,uuid),pg_temp.segment_denied(jsonb,text),
  pg_temp.expect(boolean,text) to authenticated;

do $$
declare
  actor uuid; staff uuid; sid uuid; staff_sid uuid; draft uuid; anchor uuid; ticket uuid;
  original text:='Glavni odgovor.'; extra text:='Drugo pitanje? test@example.test +381 60 123 4567';
  base jsonb; more jsonb; payload jsonb; result jsonb; ref jsonb; main_ref jsonb; more_ref jsonb;
  details jsonb; old boolean; second boolean; before_ jsonb;
begin
  perform pg_temp.expect(not exists(select from (values ('anon'),('authenticated'),('service_role')) x(r)
    where has_function_privilege(r,'private.support_selected_answer(private.turns,boolean)','EXECUTE')
      or has_table_privilege(r,'private.support_turn_links','SELECT')),'no client access to private report links');
  foreach old in array array[true,false] loop
    actor:=pg_temp.person('Ana'); staff:=pg_temp.person('Tea');
    sid:=gen_random_uuid(); staff_sid:=gen_random_uuid(); draft:=gen_random_uuid(); anchor:=gen_random_uuid();
    insert into auth.users(id,email_confirmed_at,email)
      select u,now(),u::text||'@uskoci.test' from unnest(array[actor,staff]) u;
    insert into auth.sessions(id,user_id,created_at) values(sid,actor,now()),(staff_sid,staff,now());
    insert into private.support_agents(user_id,scope,expires_at) values(staff,'SAFETY',now()+interval '1 hour');
    insert into private.drafts(id,owner_id,kind,market,stage,version) values(draft,actor,'NEED','RS','ASK',2);
    insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply)
      values(actor,anchor,draft,0,'DONE','Privatni zahtev.',original,'GEMINI',true);
    base:=jsonb_build_object('topic','SAFETY','text','Prijavljujem odgovor.','draftId',draft,'turnId',anchor);
    more:=base||'{"segment":"afterMap"}';
    set local role authenticated;
    perform pg_temp.segment_session(actor,sid);
    perform pg_temp.segment_denied(more,'UNAVAILABLE');
    perform pg_temp.segment_denied(base||'{"segment":"main"}','INVALID_INPUT');
    perform pg_temp.segment_denied(base||'{"segment":null}','INVALID_INPUT');
    perform pg_temp.segment_denied(more||'{"reply":"Forged."}','INVALID_INPUT');
    reset role;
    update private.turns set after_map_reply=extra,
      map_followup=case when old then null else '{"state":"DONE"}'::jsonb end
      where owner_id=actor and request_id=anchor;
    before_:=private.draft_view(actor,draft);
    perform pg_temp.expect(before_#>>'{turns,0,reply}'=original and before_#>>'{turns,0,afterMapReply}'=extra,
      'two visible replies in history');
    set local role authenticated;
    perform pg_temp.segment_session(staff,staff_sid);
    perform pg_temp.segment_denied(more,'UNAVAILABLE');
    perform pg_temp.segment_session(actor,sid);
    perform pg_temp.segment_denied(more||jsonb_build_object('draftId',gen_random_uuid()),'UNAVAILABLE');
    foreach second in array array[old,not old] loop
      payload:=case when second then more else base end;
      ticket:=gen_random_uuid();
      result:=public.uskoci_commit('support.create',payload,ticket);
      perform pg_temp.expect(public.uskoci_commit('support.create',payload,ticket)=result,'same support receipt');
      perform pg_temp.segment_denied(payload,'REPORT_EXISTS');
      ref:=jsonb_build_object('caseId',result->>'id');
      if second then more_ref:=ref; else main_ref:=ref; end if;
      details:=public.uskoci_read('support.get',ref);
      perform pg_temp.expect(details->>'targetKind'='ASSISTANT' and details->>'excerpt' is null
        and position(anchor::text in details::text)=0 and position(draft::text in details::text)=0,
        'no internal reference or additional text copy for the owner');
    end loop;
    perform pg_temp.segment_session(staff,staff_sid);
    foreach ref in array array[main_ref,more_ref] loop
      perform public.uskoci_commit('support.claim',ref||'{"version":1}',gen_random_uuid());
      begin
        perform public.uskoci_read('support.get',ref);
        raise exception 'unaudited access';
      exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
      perform public.uskoci_commit('support.view',ref,gen_random_uuid());
      details:=public.uskoci_read('support.get',ref);
      perform pg_temp.expect((case when ref=main_ref then details->>'excerpt'=original
        else details->>'excerpt' like 'Drugo pitanje?%' and details::text not like '%Glavni odgovor%' end)
        and details->>'canRestrict'='false' and details::text not like '%example.test%'
        and details::text not like '%123 4567%' and details::text not like '%Privatni zahtev%'
        and position(actor::text in details::text)=0,'only the selected masked answer in its own case');
    end loop;
    reset role;
    perform pg_temp.expect((select count(*)=2 from private.support_turn_links where owner_id=actor)
      and private.draft_view(actor,draft)=before_,'no extra case or transcript mutation');
    update private.turns set after_map_reply='Izmenjeno pitanje.' where owner_id=actor and request_id=anchor;
    set local role authenticated;
    details:=public.uskoci_read('support.get',more_ref);
    perform pg_temp.expect(details->>'excerpt' is null and details->>'targetChanged'='true'
      and public.uskoci_read('support.get',main_ref)->>'excerpt'=original,'independent answer digests');
    reset role;
  end loop;
end $$;
