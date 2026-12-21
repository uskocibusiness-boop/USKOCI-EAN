-- 00_fixture.sql and rollback only. Synthetic Gemini receipts, no provider.
do $$
declare
  member_id uuid:=pg_temp.person('Jana');
  stranger uuid:=pg_temp.person('Luka');
  sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  ids uuid[]:=array[gen_random_uuid(),gen_random_uuid(),gen_random_uuid()];
  questions text[]:=array['Kada Vam odgovara početak?', 'Da li je prvi nacrt dobar?', 'Koliki je budžet?'];
  packet jsonb;
  received jsonb;
  view_data jsonb;
  plan jsonb:='{"services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova",
    "modes":["ON_SITE"]}],"locations":["Novi Sad","Novi Sad"]}';
  pin jsonb:='{"placeId":"gn:3194360","confirmed":true,"latitude":45.25,"longitude":19.84}';
  reserve jsonb:='{"model":"gemini-fixture","reserve":1100}';
  done jsonb:='{"source":"GEMINI","reply":"Proverite mesta.","status":"ASK",
    "usage":{"totalTokenCount":85},"missing":["pin"]}';
  revision int:=0;
  catalog_version bigint:=(select version from private.catalog_state where singleton);
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(member_id,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,member_id,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  perform pg_temp.expect(not has_function_privilege('authenticated','private.keep_map_question()','execute')
    and not has_function_privilege('authenticated','private.own_records(uuid)','execute')
    and not has_column_privilege('authenticated','private.turns','after_map_reply','select'),
    'the transcript is private');
  for i in 1..3 loop
    packet:=jsonb_build_object('requestId',ids[i],'draftId',draft,'version',revision,'role','NEED',
      'text','Potez '||i,'catalogVersion',catalog_version);
    received:=public.uskoci_interview_step(member_id,sid,'begin',packet);
    perform pg_temp.expect(received->>'state'='ACQUIRED'
      and position(questions[1] in (received->'history')::text)=0
      and position('Prva probna tačka' in received::text)=0,
      'only the active facts can inform the next answer, never the historical question or a removed query');
    perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',packet||reserve)->>'allowed'='true',
      'one synthetic reservation per text turn');
    received:=public.uskoci_interview_step(member_id,sid,'finish',packet||jsonb_build_object('result',
      done||jsonb_build_object('facts',plan||jsonb_build_object('afterMap',
        jsonb_build_object('turnId',ids[i],'reply',questions[i]))||
        case when i=1 then jsonb_build_object('mapRequest',jsonb_build_object(
          'turnId',ids[i],'queries',jsonb_build_array('Prva probna tačka','Druga probna tačka')))
        else jsonb_build_object('locationChange',jsonb_build_object('turnId',ids[i],'stops',jsonb_build_array(2))) end)));
    revision:=revision+1;
    view_data:=private.read_domain(member_id,'drafts.get',jsonb_build_object('id',draft));
    perform pg_temp.expect(received->>'state'='DONE' and view_data=received->'draft'
      and view_data->'points'='[]' and position(questions[i] in (view_data->'turns')::text)=0
      and (select after_map_reply is null from private.turns where owner_id=member_id and request_id=ids[i]),
      'reopening an incomplete route never promotes a pending question to history');
    if i=1 then
      begin
        perform private.write_domain(member_id,'drafts.points',
          jsonb_build_object('id',draft,'version',revision,'points',jsonb_build_array(pin)));
        raise exception 'partial route accepted';
      exception when raise_exception then if sqlerrm<>'LOCATION_REQUIRED' then raise; end if; end;
      perform pg_temp.expect((select after_map_reply is null from private.turns
        where owner_id=member_id and request_id=ids[i]),'a failed save cannot confirm a question');
    else
      perform pg_temp.expect((select count(*)=1 from jsonb_array_elements(view_data->'turns') item
        where item->>'requestId'=ids[1]::text and item->>'afterMapReply'=questions[1])
        and view_data#>'{pointHints,1}'='null' and not (view_data->'facts'?'mapRequest'),
        'the first question stays next to its original turn but the old second stop does not return');
      if i=2 then continue; end if;
    end if;
    perform private.write_domain(member_id,'drafts.points',jsonb_build_object('id',draft,'version',revision,
      'points',jsonb_build_array(pin,pin||jsonb_build_object('longitude',19.85+i*0.01))));
    revision:=revision+1;
    view_data:=private.read_domain(member_id,'drafts.get',jsonb_build_object('id',draft));
    perform pg_temp.expect(view_data#>>'{facts,afterMap,reply}'=questions[i]
      and position(questions[i] in (view_data->'turns')::text)=0
      and (select after_map_reply=questions[i] and answer=done->>'reply' from private.turns
        where owner_id=member_id and request_id=ids[i]),
      'the active question has a single display source and a confirmed private turn');
    received:=public.uskoci_interview_step(member_id,sid,'begin',packet);
    perform pg_temp.expect(received->>'state'='DONE' and received->'draft'=view_data and not received?'history',
      'an idempotent receipt cannot start another turn');
  end loop;
  perform pg_temp.expect(position(questions[2] in view_data::text)=0
    and (select count(*)=2 from private.turns where draft_id=draft and after_map_reply is not null)
    and (select count(*)=3 from private.model_usage where user_id=member_id)
    and (select count(*)=1 from private.own_records(member_id) e
      where e.kind='INTERVIEW_FOLLOWUP' and e.data->>'reply'=questions[1])
    and not exists(select from private.own_records(stranger) e where e.data::text like '%'||questions[1]||'%')
    and private.draft_view(stranger,draft) is null,
    'only actually confirmed questions survive, without a second charge or access by another person');
  perform private.write_domain(member_id,'drafts.remove',jsonb_build_object('id',draft,'version',revision));
  perform pg_temp.expect(private.draft_view(member_id,draft) is null
    and not exists(select from private.turns where draft_id=draft)
    and not exists(select from private.own_records(member_id) e where e.kind='INTERVIEW_FOLLOWUP'),
    'the transcript, questions and private projection disappear together');
end $$;
