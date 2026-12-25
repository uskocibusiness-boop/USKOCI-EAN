-- A new label invalidates the old approval. Keep the existing task facts and all pins.
do $$
declare
  person uuid:=pg_temp.person('Milan');
  outsider uuid:=pg_temp.person('Danilo');
  sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid();
  base jsonb:=jsonb_build_object('draftId',draft,'requestId',rid,'version',1);
  proposal jsonb:='{"id":null,"label":"Poduka iz latino plesa","modes":["ON_SITE"],
    "parentId":"a1300000-0000-4000-8000-000000000185","path":[{"kind":"SERVICE","label":"Poduka iz latino plesa"}]}';
  original jsonb:='{"title":"Privatni časovi plesa","description":"Nas dvoje želimo da naučimo salsu.",
    "locations":["Novi Sad"],"priceMode":"OFFERS","people":1,"schedule":{"kind":"FLEXIBLE"}}';
  place jsonb:='[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true}]';
  packet jsonb;
  answer jsonb;
  lease jsonb;
  choice jsonb;
  usage jsonb:='{"promptTokenCount":201,"candidatesTokenCount":104,"thoughtsTokenCount":4,"totalTokenCount":309}';
  target uuid;
  active bigint;
  pub jsonb;
  last_key uuid;
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','gateway.service_review_step(uuid,uuid,text,jsonb)','execute')
    and not has_function_privilege('anon','public.uskoci_interview_step(uuid,uuid,text,jsonb)','execute')
    and not has_function_privilege('service_role','private.guard_proposals(uuid,text,jsonb)','execute'),
    'only the interview worker can review an authenticated draft');
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now());
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1800,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  proposal:=proposal||jsonb_build_object('proposedAt',(select version from private.catalog_state));
  original:=original||jsonb_build_object('services',jsonb_build_array(proposal));
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
    values(draft,person,'NEED','RS','READY',1,original,place);
  answer:=public.uskoci_interview_step(person,sid,'service.read',base);
  perform pg_temp.expect(answer='{"state":"CURRENT"}','no spend for fresh catalogues');
  target:=private.resolve_service(jsonb_set(jsonb_set(proposal,'{path,0,label}','"Časovi latino plesa"'),
    '{label}','"Časovi latino plesa"'));
  select version into active from private.catalog_state;
  begin
    perform public.uskoci_interview_step(outsider,sid,'service.read',base);
    raise exception 'a foreign session could read this proposal';
  exception when sqlstate 'P0001' then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  answer:=public.uskoci_interview_step(person,sid,'service.read',base);
  perform pg_temp.expect(answer->>'state'='REVIEW' and (answer->>'catalogVersion')::bigint=active
    and answer->'pending'='[0]' and jsonb_array_length(answer#>'{catalog,nodes}')>369
    and not (answer ?| array['points','history','title','description','text','facts']),
    'only a service plan goes to the recheck with the complete current catalogue');
  packet:=base||jsonb_build_object('catalogVersion',active,'model','gemini-fixture','reserve',1800);
  answer:=public.uskoci_interview_step(person,sid,'service.read',packet);
  perform pg_temp.expect(answer->'catalog'='null'::jsonb and answer->'pending'='[0]','bind cache by exact revision');
  choice:=jsonb_build_object('id',target,'label','Časovi latino plesa','modes',proposal->'modes');
  for pos in 1..3 loop
    packet:=packet||jsonb_build_object('requestId',case when pos=3 then rid else gen_random_uuid() end);
    lease:=public.uskoci_interview_step(person,sid,'service.reserve',packet);
    perform pg_temp.expect(lease->>'state'='RESERVED','one reservation per attempt');
    last_key:=(lease->>'claim')::uuid;
    begin
      perform public.uskoci_interview_step(person,sid,'service.reserve',packet);
      raise exception 'a second parallel spend was granted';
    exception when sqlstate 'P0001' then if sqlerrm<>'TURN_IN_PROGRESS' then raise; end if; end;
    answer:=public.uskoci_interview_step(person,sid,'service.finish',packet||jsonb_build_object(
      'claim',last_key,'state',case when pos=2 then 'CLARIFY' else 'CURRENT' end,
      'usage',usage,'services',jsonb_build_array(case when pos=1 then choice||'{"modes":["REMOTE"]}' else choice end)));
    perform pg_temp.expect((select charged=309 from private.model_usage where user_id=person and request_id=last_key),
      'each confirmed model generation is metered exactly once');
    if pos<3 then
      perform pg_temp.expect(public.uskoci_interview_step(person,sid,'service.read',packet)=answer
        and public.uskoci_interview_step(person,sid,'service.reserve',packet)=answer,
        'an inconclusive response lost after commit never buys a second generation');
      perform pg_temp.expect(answer->>'state'=case when pos=1 then 'FAILED' else 'CLARIFY' end and
        (select facts=original and points=place and version=1 and stage='READY' from private.drafts where id=draft),
        'an unconfirmed identity or attempted change of mode cannot mutate the draft');
    end if;
  end loop;
  perform pg_temp.expect(answer='{"state":"STALE"}' and
    (select facts-'services'=original-'services' and facts#>'{services,0}'=choice
      and points=place and version=2 and stage='READY' from private.drafts where id=draft)
    and not exists(select from private.turns where draft_id=draft)
    and not exists(select from private.jobs where draft_id=draft),
    'a renamed proposal preserves the pin and needs a new review without a chat turn');
  begin
    perform public.uskoci_interview_step(person,sid,'service.read',packet);
    raise exception 'old review receipt accepted';
  exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
  answer:=public.uskoci_interview_step(person,sid,'service.read',packet||'{"version":2}');
  perform pg_temp.expect(answer='{"state":"CURRENT"}' and
    (select count(*)=3 from private.model_usage where user_id=person),'lost acknowledgement needs no recheck');
  perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',sid)::text,true);
  begin
    perform public.uskoci_commit('tasks.publish',base-'requestId',rid);
    raise exception 'the old approval published an unseen label';
  exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
  base:=(base-'requestId')||'{"version":2}';
  rid:=gen_random_uuid();
  pub:=public.uskoci_commit('tasks.publish',base,rid);
  perform pg_temp.expect(pub=public.uskoci_commit('tasks.publish',base,rid)
    and (select count(*)=1 and bool_and(service_id=target) from private.jobs where draft_id=draft)
    and (select version=active from private.catalog_state),
    'only the reviewed revision publishes; replay is idempotent and creates no duplicate service');
end $$;

-- Both roles. Resolving an unchanged prefix or renewing the catalogue stamp
-- does not invalidate approval. A new label or a different parent does.
do $refresh$
declare
  role_name text; scenario text; actor uuid; sid uuid; draft uuid; receipt uuid;
  op text; command jsonb; packet jsonb; answer jsonb; lease jsonb; terms jsonb;
  previous jsonb; replacement jsonb; base_facts jsonb; pins jsonb; changed boolean;
  revision bigint; cleaning uuid; transport uuid; root_parent uuid; initial integer;
  sample text:='Čišćenje izložbenih prostora';
begin
  select id into strict cleaning from private.services where label='Čišćenje stambenog prostora';
  select id,parent_id into strict transport,root_parent from private.services where label='Prevoz robe';
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1800,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  foreach role_name in array array['WORKER','NEED'] loop
    foreach scenario in array array['wrong','branch','stamp','prefix'] loop
      select version into strict revision from private.catalog_state where singleton;
      actor:=pg_temp.person('Mila'); sid:=gen_random_uuid(); draft:=gen_random_uuid(); receipt:=gen_random_uuid();
      insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
      insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
      terms:=case when role_name='WORKER' then '{"capacity":"PRIVATE"}'::jsonb else '{}'::jsonb end
        || '{"modes":["ON_SITE"]}'::jsonb;
      previous:=terms||jsonb_build_object('id',null,'label',sample,'parentId',cleaning,
        'path',jsonb_build_array(jsonb_build_object('kind','SERVICE','label',sample)),'proposedAt',revision-1);
      replacement:=previous||jsonb_build_object('proposedAt',revision);
      if scenario='wrong' then
        replacement:=terms||jsonb_build_object('id',transport,'label','Prevoz robe');
      elsif scenario='branch' then
        replacement:=replacement||jsonb_build_object('parentId',transport);
      elsif scenario='prefix' then
        previous:=previous||jsonb_build_object('parentId',root_parent,'path',
          '[{"kind":"SERVICE","label":"Prevoz robe"}]'::jsonb||(previous->'path'));
        replacement:=replacement||jsonb_build_object('parentId',transport);
      end if;
      changed:=scenario in ('wrong','branch');
      command:=jsonb_build_object('draftId',draft,'version',1);
      if role_name='WORKER' then
        op:='work.accept';
        command:=command||'{"profileVersion":0,"confirmCapacity":true}';
        base_facts:='{"territoryIds":["gn:3194360"],"areas":["Novi Sad"]}';
        pins:='[]';
      else
        op:='tasks.publish';
        base_facts:='{"title":"Čišćenje prostora","description":"Treba mi čišćenje pre otvaranja.",
          "people":1,"priceMode":"OFFERS","schedule":{"kind":"FLEXIBLE"},"locations":["Novi Sad"]}';
        pins:='[{"placeId":"gn:3194360","latitude":45.25,"longitude":19.83,"confirmed":true}]';
      end if;
      insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
        values(draft,actor,role_name,'RS','READY',1,base_facts||jsonb_build_object('services',jsonb_build_array(previous)),pins);
      perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',actor,'session_id',sid)::text,true);
      begin
        perform public.uskoci_commit(op,command,receipt);
        raise exception 'a stale proposal was accepted before review';
      exception when raise_exception then if sqlerrm<>'SERVICE_REFRESH' then raise; end if; end;
      perform set_config('request.jwt.claims','{"role":"service_role"}',true);
      packet:=jsonb_build_object('draftId',draft,'version',1,'requestId',receipt,'catalogVersion',revision,
        'model','gemini-fixture','reserve',1800);
      answer:=public.uskoci_interview_step(actor,sid,'service.read',packet);
      perform pg_temp.expect(answer->>'state'='REVIEW' and answer->'pending'='[0]',scenario||' initial review');
      lease:=public.uskoci_interview_step(actor,sid,'service.reserve',packet);
      answer:=public.uskoci_interview_step(actor,sid,'service.finish',packet||jsonb_build_object(
        'claim',lease->>'claim','state','CURRENT','services',jsonb_build_array(replacement),
        'usage','{"promptTokenCount":201,"candidatesTokenCount":104,"thoughtsTokenCount":4,"totalTokenCount":309}'::jsonb));
      initial:=case when changed then 2 else 1 end;
      perform pg_temp.expect(answer->>'state'=case when changed then 'STALE' else 'CURRENT' end
        and (select d.version=initial and d.stage='READY' and d.points=pins and d.facts-'services'=base_facts
          and d.facts#>'{services,0}'=replacement from private.drafts d where d.id=draft)
        and (select count(*)=1 and bool_and(charged=309) from private.model_usage where user_id=actor),
        role_name||' '||scenario||' approval follows reviewed content');
      perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',actor,'session_id',sid)::text,true);
      if changed then
        begin
          perform public.uskoci_commit(op,command,receipt);
          raise exception 'stale consent accepted after a catalogue edit';
        exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
        perform pg_temp.expect(not exists(select from private.jobs where draft_id=draft)
          and not exists(select from private.work_profiles where user_id=actor)
          and not exists(select from private.receipts where user_id=actor and request_id=receipt),
          role_name||' no publication until another explicit approval');
        command:=command||jsonb_build_object('version',initial);
        receipt:=gen_random_uuid();
      end if;
      if scenario='wrong' then
        perform public.uskoci_commit(op,command,receipt);
        perform pg_temp.expect((select stage='PUBLISHED' from private.drafts where id=draft)
          and (select count(*)=1 from private.model_usage where user_id=actor)
          and (case when role_name='NEED' then exists(select from private.jobs where draft_id=draft and service_id=transport)
               else exists(select from private.offers where user_id=actor and service_id=transport) end),
          role_name||' only a fresh approval publishes the new service without a second reservation');
      end if;
    end loop;
  end loop;
end $refresh$;
