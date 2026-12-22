create function pg_temp.offer124(person uuid, title text)
returns uuid language plpgsql as $$
declare
  k uuid:=gen_random_uuid();
  plan jsonb:=jsonb_build_object('id',null,'label',title,'modes',array['ON_SITE'],'capacity','PRIVATE',
    'parentId','a1300000-0000-4000-8000-000000000185',
    'path',jsonb_build_array(jsonb_build_object('kind','SERVICE','label',title)),
    'proposedAt',(select version from private.catalog_state where singleton));
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
  values(k,person,'WORKER','RS','READY',1,jsonb_build_object('territoryIds',array['gn:3194360'],
    'areas',array['Novi Sad'],'services',jsonb_build_array(plan)));
  return k;
end $$;

create function pg_temp.refusal124(person uuid,sid uuid,draft_key uuid,profile_rev integer,expected text,
  draft_rev integer default 1) returns void language plpgsql as $$
declare
  cmd jsonb:=jsonb_build_object('draftId',draft_key,'version',draft_rev,'profileVersion',profile_rev,'confirmCapacity',true);
  rid uuid:=gen_random_uuid();
  original jsonb:=(select to_jsonb(d) from private.drafts d where d.id=draft_key);
  prior_profile jsonb:=(select to_jsonb(w) from private.work_profiles w where w.user_id=person);
  before_catalog bigint:=(select version from private.catalog_state where singleton);
  actual text;
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',person,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  begin
    set local role authenticated;
    perform public.uskoci_commit('work.accept',cmd,rid);
    reset role;
  exception when sqlstate 'P0001' then
    actual:=sqlerrm;
  end;
  if actual is distinct from expected then
    raise exception 'work.accept expected %, got %',expected,coalesce(actual,'success');
  end if;
  perform pg_temp.expect((select to_jsonb(d) from private.drafts d where d.id=draft_key) is not distinct from original
    and (select to_jsonb(w) from private.work_profiles w where w.user_id=person) is not distinct from prior_profile
    and (select version=before_catalog from private.catalog_state where singleton)
    and not exists(select from private.receipts r where r.user_id=person and r.request_id=rid)
    and not exists(select from private.model_usage u where u.user_id=person),
    'No draft change, profile write, new branch, receipt or model charge');
end $$;

do $conflict$
declare
  a uuid:=pg_temp.person('Lana','RS',true);
  b uuid:=pg_temp.person('Ivan','RS',true);
  c uuid:=pg_temp.person('Jana');
  sa uuid:=gen_random_uuid();
  sb uuid:=gen_random_uuid();
  old_a uuid:=pg_temp.offer124(a,'Časovi valcera');
  old_b uuid:=pg_temp.offer124(b,'Časovi valcera');
  stable_a uuid:=(private.write_domain(a,'work.edit','{"version":1}')->>'id')::uuid;
  other_a uuid:=(private.write_domain(a,'work.edit','{"version":1}')->>'id')::uuid;
  revision bigint:=(select version from private.catalog_state where singleton);
  fresh_a uuid;
  first_c uuid;
  received jsonb;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(a,now(),false),(b,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sa,a,now()),(sb,b,now());
  perform pg_temp.expect((select base_profile_version=1 and not private.unresolved_service(facts#>'{services,0}',revision)
    from private.drafts where id=old_a),'Initial proposal is well formed and current');

  -- Another editor commits the original service. The unpublished proposal stays at version 1.
  perform private.write_domain(a,'work.accept',jsonb_build_object('draftId',other_a,'version',1,
    'profileVersion',1,'confirmCapacity',true));
  perform pg_temp.expect((select version=2 and active from private.work_profiles where user_id=a)
    and (select version=revision from private.catalog_state where singleton),'Only the profile changed');
  -- Same valid proposal, older catalogue after another service was created.
  perform private.resolve_service(jsonb_build_object('id',null,'label','Časovi salse','modes',array['ON_SITE'],
    'parentId','a1300000-0000-4000-8000-000000000185',
    'path','[{"kind":"SERVICE","label":"Časovi salse"}]'::jsonb,'proposedAt',revision));
  select version into strict revision from private.catalog_state where singleton;
  perform pg_temp.expect((select private.unresolved_service(facts#>'{services,0}',revision)
    from private.drafts where id=old_a),'Catalogue refresh would now be needed');

  -- A changed work profile supersedes an obsolete catalogue proposal.
  perform pg_temp.refusal124(a,sa,old_a,1,'PROFILE_CHANGED');
  perform pg_temp.refusal124(a,sa,old_a,2,'PROFILE_CHANGED');
  perform pg_temp.refusal124(a,sa,old_a,1,'STALE',2);
  perform pg_temp.refusal124(a,sa,stable_a,1,'STALE');
  perform pg_temp.refusal124(b,sb,old_a,1,'UNAVAILABLE');
  perform pg_temp.refusal124(b,sb,gen_random_uuid(),1,'UNAVAILABLE');
  perform pg_temp.refusal124(a,sb,old_a,1,'SESSION_EXPIRED');
  perform pg_temp.refusal124(b,sb,old_b,0,'STALE');
  perform pg_temp.refusal124(b,sb,old_b,1,'SERVICE_REFRESH');

  -- Even a fresh proposal is obsolete after a second device pauses the profile.
  fresh_a:=pg_temp.offer124(a,'Časovi valcera');
  perform private.write_domain(a,'work.pause','{"version":2}');
  perform pg_temp.refusal124(a,sa,fresh_a,2,'PROFILE_CHANGED');
  perform pg_temp.expect((select version=3 and not active from private.work_profiles where user_id=a)
    and (select count(*)=1 and bool_and(service_id='a1300000-0000-4000-8000-000000000005')
         from private.offers where user_id=a),'Pause and existing offer are preserved');

  -- First legitimate activation has no prior profile and a stored base of zero.
  first_c:=pg_temp.offer124(c,'Časovi valcera');
  received:=private.write_domain(c,'work.accept',jsonb_build_object('draftId',first_c,'version',1,
    'profileVersion',0,'confirmCapacity',true));
  perform pg_temp.expect((received->>'version')::integer=1
    and exists(select from private.drafts where id=first_c and stage='PUBLISHED')
    and (select version=revision+1 from private.catalog_state where singleton),
    'A real first confirmation creates a single new branch');
end $conflict$;

do $later$
declare
  member_id uuid:=pg_temp.person('Vera','RS',true);
  sid uuid:=gen_random_uuid();
  draft_key uuid:=pg_temp.offer124(member_id,'Časovi fokstrota');
  req uuid:=gen_random_uuid();
  claim_key uuid:=gen_random_uuid();
  current_rev bigint:=(select version from private.catalog_state where singleton);
  packet jsonb:=jsonb_build_object('draftId',draft_key,'version',1,'requestId',req,
    'catalogVersion',current_rev,'model','gemini-fixture','reserve',1800);
  phase text;
  outcome jsonb;
  original jsonb;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(member_id,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,member_id,now());
  update private.drafts set facts=jsonb_set(facts,'{services,0,proposedAt}',to_jsonb(current_rev-1))
    where id=draft_key returning facts into original;
  perform pg_temp.refusal124(member_id,sid,draft_key,1,'SERVICE_REFRESH');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  outcome:=public.uskoci_interview_step(member_id,sid,'service.read',packet);
  perform pg_temp.expect(outcome->>'state'='REVIEW' and outcome->'pending'='[0]'::jsonb,
    'The service review is legitimate while the profile is current');

  -- A pause between work.accept and service.read or between read and reserve.
  perform private.write_domain(member_id,'work.pause','{"version":1}');
  foreach phase in array array['service.read','service.reserve'] loop
    begin
      perform public.uskoci_interview_step(member_id,sid,phase,packet);
      raise exception 'Obsolete approval advanced to %',phase;
    exception when sqlstate 'P0001' then if sqlerrm<>'PROFILE_CHANGED' then raise; end if; end;
  end loop;
  perform pg_temp.expect(not exists(select from private.model_usage where user_id=member_id)
    and exists(select from private.drafts where id=draft_key and facts=original and service_claim is null),
    'Neither a reservation nor a modification after the pause');

  -- Simulate only the stored state of a reservation already in flight at the
  -- time of the pause. Settlement must still be possible without a new call.
  insert into private.model_usage(user_id,request_id,model,reserved,charged)
    values(member_id,claim_key,'gemini-fixture',1800,1800);
  update private.drafts set service_claim=jsonb_build_object('requestId',req,'version',1,
    'claim',claim_key,'catalogVersion',current_rev) where id=draft_key;
  outcome:=public.uskoci_interview_step(member_id,sid,'service.finish',
    packet||jsonb_build_object('claim',claim_key,'state','FAILED'));
  perform pg_temp.expect(outcome->>'state'='FAILED' and exists(select from private.drafts where id=draft_key
    and facts=original and stage='READY' and service_claim->>'state'='FAILED' and not (service_claim?'claim'))
    and exists(select from private.work_profiles where user_id=member_id and version=2 and not active),
    'A past reservation can settle, preserving both the draft and the paused profile');
end $later$;
