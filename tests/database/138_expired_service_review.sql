-- Rollback contract. No provider or delivery. The service became stale while
-- the owner was reviewing the draft. Only a genuinely usable offer may reserve.
do $$
declare
  person uuid:=pg_temp.person('Autor');
  other uuid:=pg_temp.person('Posmatrač');
  sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid();
  base jsonb:=jsonb_build_object('draftId',draft,'requestId',rid,'version',1);
  plan jsonb:='{"id":null,"label":"Probna poduka u paru","modes":["ON_SITE"],
    "parentId":"a1300000-0000-4000-8000-000000000185","path":[{"kind":"SERVICE","label":"Probna poduka u paru"}]}';
  f jsonb:='{"title":"Časovi u paru","description":"Potreban je čas za dvoje početnika.",
    "locations":["Novi Sad"],"priceMode":"OFFERS","people":1}';
  pin jsonb:='[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true}]';
  current_revision bigint:=(select version from private.catalog_state where singleton);
  packet jsonb:=base||jsonb_build_object('catalogVersion',current_revision,'model','gemini-fixture','reserve',1800);
  point jsonb:=jsonb_build_object('kind','FIXED_WINDOW','startsAt',now());
  future jsonb:=jsonb_build_object('kind','FIXED_WINDOW','startsAt',now()+interval '1 day');
  flexible jsonb:=jsonb_build_object('kind','FLEXIBLE','startsAt',now()-interval '1 day');
  time_data jsonb;
  step text;
  outcome jsonb;
  claim uuid;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1800,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  f:=f||jsonb_build_object('services',jsonb_build_array(plan||jsonb_build_object('proposedAt',current_revision-1)));
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
    values(draft,person,'NEED','RS','READY',1,f||jsonb_build_object('schedule',future),pin);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  outcome:=public.uskoci_interview_step(person,sid,'service.read',packet);
  perform pg_temp.expect(outcome->>'state'='REVIEW','a future fixed point still allows review');

  -- Advance the fixture across the boundary between read and reserve without sleeping.
  foreach time_data in array array[point,point||jsonb_build_object('endsAt',now()+interval '1 hour'),
      flexible||jsonb_build_object('endsAt',now())]
  loop
    update private.drafts set facts=jsonb_set(facts,'{schedule}',time_data) where id=draft;
    perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',sid,
      'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
    begin
      set local role authenticated;
      perform public.uskoci_commit('tasks.publish',base-'requestId',rid);
      reset role;
      raise exception 'expired draft accepted';
    exception when sqlstate 'P0001' then if sqlerrm<>'TIME_EXPIRED' then raise; end if; end;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    foreach step in array array['service.reserve','service.read'] loop
      begin
        perform public.uskoci_interview_step(person,sid,step,packet);
        raise exception 'expired draft proceeded to %',step;
      exception when sqlstate 'P0001' then if sqlerrm<>'TIME_EXPIRED' then raise; end if; end;
    end loop;
    perform pg_temp.expect((select service_claim is null and stage='READY' and version=1 and points=pin
      and facts=f||jsonb_build_object('schedule',time_data) from private.drafts where id=draft)
      and not exists(select from private.model_usage where user_id=person)
      and not exists(select from private.jobs where draft_id=draft),'no claim, charge, publication or lost input');
  end loop;

  begin
    perform public.uskoci_interview_step(other,sid,'service.read',packet);
    raise exception 'another user learned the cutoff';
  exception when sqlstate 'P0001' then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  begin
    perform public.uskoci_interview_step(person,sid,'service.reserve',packet||'{"version":2}');
    raise exception 'a stale version learned the cutoff';
  exception when sqlstate 'P0001' then if sqlerrm<>'STALE' then raise; end if; end;

  -- A flexible lower bound never expires by itself. Settlement remains
  -- obligatory if the deadline passed while an authorized request ran.
  update private.drafts set facts=jsonb_set(facts,'{schedule}',flexible) where id=draft;
  outcome:=public.uskoci_interview_step(person,sid,'service.read',packet);
  perform pg_temp.expect(outcome->>'state'='REVIEW','flexible lower bound is not a deadline');
  outcome:=public.uskoci_interview_step(person,sid,'service.reserve',packet);
  perform pg_temp.expect(outcome->>'state'='RESERVED','eligible request reserved');
  claim:=(outcome->>'claim')::uuid;
  update private.drafts set facts=jsonb_set(facts,'{schedule}',point) where id=draft;
  outcome:=public.uskoci_interview_step(person,sid,'service.finish',packet||jsonb_build_object(
    'claim',claim,'state','CLARIFY','usage','{"promptTokenCount":201,"candidatesTokenCount":104,
    "thoughtsTokenCount":4,"totalTokenCount":309}'::jsonb));
  perform pg_temp.expect(outcome='{"state":"CLARIFY"}' and public.uskoci_interview_step(person,sid,'service.read',packet)=outcome
    and public.uskoci_interview_step(person,sid,'service.reserve',packet)=outcome
    and (select count(*)=1 and bool_and(charged=309 and request_id=claim) from private.model_usage where user_id=person),
    'a real receipt and metering survive expiry, replay cannot reserve again');
  perform pg_temp.expect(not exists(select from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r,'private.check_review_deadline(jsonb)','execute')
      or has_function_privilege(r,'private.guard_proposals(uuid,text,jsonb)','execute')
      or (r<>'service_role' and has_function_privilege(r,'gateway.service_review_step(uuid,uuid,text,jsonb)','execute'))),
    'no extra privileges');
end $$;
