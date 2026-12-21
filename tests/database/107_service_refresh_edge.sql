-- A fresh Gemini decision can change the routing identity only. The user
-- does not repeat the message, re-confirm a pin or change the request ID.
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
  perform pg_temp.expect(answer='{"state":"CURRENT"}' and
    (select facts-'services'=original-'services' and facts#>'{services,0}'=choice
      and points=place and version=1 and stage='READY' from private.drafts where id=draft)
    and not exists(select from private.turns where draft_id=draft)
    and not exists(select from private.jobs where draft_id=draft),
    'only the stale service identity changed, no chat or publication');
  answer:=public.uskoci_interview_step(person,sid,'service.read',packet);
  perform pg_temp.expect(answer='{"state":"CURRENT"}' and
    (select count(*)=3 from private.model_usage where user_id=person),'lost acknowledgement needs no recheck');
  perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',sid)::text,true);
  pub:=public.uskoci_commit('tasks.publish',base-'requestId',rid);
  perform pg_temp.expect(pub=public.uskoci_commit('tasks.publish',base-'requestId',rid)
    and (select count(*)=1 and bool_and(service_id=target) from private.jobs where draft_id=draft)
    and (select version=active from private.catalog_state),
    'a retried publication uses the original request ID and creates no duplicate service');
end $$;
