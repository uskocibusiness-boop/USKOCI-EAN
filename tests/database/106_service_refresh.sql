-- Rollback only, with 00_fixture.sql. Each proposal simulates a plan already
-- issued to its own draft, before a different user confirms a similar plan.
create function pg_temp.proposed_service(title text, parent uuid default 'a1300000-0000-4000-8000-000000000185')
returns jsonb language sql stable as $$
  select jsonb_build_object('id',null,'label',title,'modes',array['ON_SITE'],'parentId',parent,
    'path',jsonb_build_array(jsonb_build_object('kind','SERVICE','label',title)),
    'proposedAt',c.version) from private.catalog_state c where c.singleton
$$;

create function pg_temp.service_draft(person uuid, role_name text, plans jsonb)
returns uuid language plpgsql as $$
declare
  draft_key uuid:=gen_random_uuid();
  contents jsonb;
begin
  if role_name='WORKER' then
    select jsonb_build_object('territoryIds',array['gn:3194360'],'areas',array['Novi Sad'],
      'services',jsonb_agg(p||'{"capacity":"PRIVATE"}'::jsonb order by n))
      into contents from jsonb_array_elements(plans) with ordinality items(p,n);
  else
    contents:=jsonb_build_object('services',plans,'title','Časovi za početnike',
      'description','Potreban je čas za dvoje početnika.','people',1,'priceMode','OFFERS',
      'schedule','{"kind":"FLEXIBLE"}'::jsonb,'locations',array['Novi Sad']);
  end if;
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft_key,person,role_name,'RS','READY',1,contents);
  if role_name='NEED' then
    perform private.write_domain(person,'drafts.points',jsonb_build_object(
      'id',draft_key,'version',1,'points',
      '[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true}]'::jsonb));
  end if;
  return draft_key;
end $$;

create function pg_temp.expect_refresh(draft_key uuid, scenario text)
returns void language plpgsql as $$
declare
  d private.drafts;
  sid uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid();
  op text; body jsonb;
  revision bigint:=(select version from private.catalog_state where singleton);
  prior_profile jsonb;
  prior_offers jsonb;
  attempt integer;
begin
  select * into strict d from private.drafts where id=draft_key;
  select to_jsonb(p) into prior_profile from private.work_profiles p where p.user_id=d.owner_id;
  select jsonb_agg(to_jsonb(o) order by o.service_id,o.mode) into prior_offers
    from private.offers o where o.user_id=d.owner_id;
  op:=case when d.kind='NEED' then 'tasks.publish' else 'work.accept' end;
  body:=jsonb_build_object('draftId',d.id,'version',d.version);
  if d.kind='WORKER' then
    body:=body||jsonb_build_object('profileVersion',coalesce((prior_profile->>'version')::int,0),'confirmCapacity',true);
  end if;
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(d.owner_id,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,d.owner_id,now());
  perform set_config('request.jwt.claims',jsonb_build_object('sub',d.owner_id,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);

  -- A domain failure must be preserved by the public gateway. Retry the exact
  -- same command to detect an accidentally consumed or cached request ID.
  for attempt in 1..3 loop
    begin
      if attempt=1 then
        perform private.write_domain(d.owner_id,op,body);
      else
        set local role authenticated;
        perform public.uskoci_commit(op,body,rid);
        reset role;
      end if;
      raise exception 'Stale service accepted in %',scenario;
    exception when sqlstate 'P0001' then
      if sqlerrm<>'SERVICE_REFRESH' then raise; end if;
    end;
    perform pg_temp.expect((select version=revision from private.catalog_state where singleton)
      and exists(select from private.drafts x where x.id=d.id and x.stage='READY' and to_jsonb(x)=to_jsonb(d))
      and not exists(select from private.jobs j where j.draft_id=d.id)
      and not exists(select from private.receipts r where r.user_id=d.owner_id and r.request_id=rid)
      and not exists(select from private.model_usage m where m.user_id=d.owner_id)
      and (select to_jsonb(p) from private.work_profiles p where p.user_id=d.owner_id) is not distinct from prior_profile
      and (select jsonb_agg(to_jsonb(o) order by o.service_id,o.mode)
        from private.offers o where o.user_id=d.owner_id) is not distinct from prior_offers,
      scenario||' preserves the draft, current work, catalogue and request ID');
  end loop;
end $$;

do $refresh$
declare
  publisher uuid:=pg_temp.person('Lana');
  matching uuid:=pg_temp.person('Ivan');
  older uuid:=pg_temp.person('Ana');
  combined uuid:=pg_temp.person('Marko');
  second_owner uuid:=pg_temp.person('Vera');
  existing uuid:=pg_temp.person('Maja');
  dance_group uuid:='a1300000-0000-4000-8000-000000000181';
  stable jsonb:='{"id":"a1300000-0000-4000-8000-000000000174","label":"Časovi klavira","modes":["ON_SITE"]}';
  winner jsonb:=pg_temp.proposed_service('Časovi latino plesa');
  same_name jsonb:=pg_temp.proposed_service('Часови латино плеса');
  matching_profile uuid; older_profile uuid; stable_profile uuid;
  conflict uuid; synonym uuid; legacy uuid; first_job uuid; second_job uuid;
  profile_draft uuid; pending_task uuid; candidate uuid; saved_id uuid;
  initial_version bigint:=(select version from private.catalog_state where singleton);
  second_version bigint;
begin
  -- These profiles all predate the first publication. One person already has
  -- an active, unrelated profile which a rejected edit must not replace.
  matching_profile:=pg_temp.service_draft(matching,'WORKER',jsonb_build_array(same_name));
  older_profile:=pg_temp.service_draft(older,'WORKER',jsonb_build_array(same_name-'proposedAt'));
  stable_profile:=pg_temp.service_draft(existing,'WORKER',jsonb_build_array(stable));
  synonym:=pg_temp.service_draft(pg_temp.person('Dara','RS',true),'WORKER',
    jsonb_build_array(stable,pg_temp.proposed_service('Poduka iz latino plesa')));
  conflict:=pg_temp.service_draft(pg_temp.person('Mina'),'WORKER',
    jsonb_build_array(pg_temp.proposed_service('Časovi latino plesa',dance_group)));
  first_job:=pg_temp.task(publisher,1,jsonb_build_object('services',jsonb_build_array(winner)));
  select service_id into strict saved_id from private.jobs where id=first_job;
  perform pg_temp.expect((select version=initial_version+1 from private.catalog_state where singleton),
    'first publication creates exactly one service');

  perform pg_temp.expect_refresh(synonym,'stale worker synonym');
  perform pg_temp.expect_refresh(conflict,'same worker label under a different parent');
  perform private.write_domain(matching,'work.accept',jsonb_build_object(
    'draftId',matching_profile,'version',1,'profileVersion',0,'confirmCapacity',true));
  perform private.write_domain(older,'work.accept',jsonb_build_object(
    'draftId',older_profile,'version',1,'profileVersion',0,'confirmCapacity',true));
  perform private.write_domain(existing,'work.accept',jsonb_build_object(
    'draftId',stable_profile,'version',1,'profileVersion',0,'confirmCapacity',true));
  perform pg_temp.expect((select count(*)=2 and bool_and(service_id=saved_id)
      from private.offers where user_id in (matching,older))
    and exists(select from private.offers where user_id=existing and service_id=(stable->>'id')::uuid)
    and (select version=initial_version+1 from private.catalog_state where singleton),
    'same normalized path with or without a revision and a stable service ID reuse existing nodes');

  -- An unversioned draft cannot introduce an unknown service even with no
  -- intervening catalogue write. A fresh conflict must not silently reparent.
  legacy:=pg_temp.service_draft(pg_temp.person('Vuk'),'NEED',
    jsonb_build_array(pg_temp.proposed_service('Časovi fokstrota')-'proposedAt'));
  perform pg_temp.expect_refresh(legacy,'legacy unknown service');
  conflict:=pg_temp.service_draft(pg_temp.person('Una'),'NEED',
    jsonb_build_array(pg_temp.proposed_service('Časovi latino plesa',dance_group)));
  perform pg_temp.expect_refresh(conflict,'same task label under a different parent');

  -- Reverse the order. Both new items must be checked against the catalogue
  -- at the start of this acceptance, before the first one changes its version.
  select version into second_version from private.catalog_state where singleton;
  pending_task:=pg_temp.service_draft(second_owner,'NEED',jsonb_build_array(pg_temp.proposed_service('Часови салсе')));
  synonym:=pg_temp.service_draft(pg_temp.person('Teo'),'NEED',jsonb_build_array(pg_temp.proposed_service('Poduka iz salse')));
  profile_draft:=pg_temp.service_draft(combined,'WORKER',jsonb_build_array(
    pg_temp.proposed_service('Časovi salse'),stable,pg_temp.proposed_service('Časovi valcera')));
  perform private.write_domain(combined,'work.accept',jsonb_build_object(
    'draftId',profile_draft,'version',1,'profileVersion',0,'confirmCapacity',true));
  select service_id into strict candidate from private.service_names where name_key=private.service_key('Časovi salse');
  perform pg_temp.expect((select count(*)=3 from private.offers where user_id=combined)
    and (select version=second_version+2 from private.catalog_state where singleton),
    'two current proposals and a stable ID can be accepted together');

  perform pg_temp.expect_refresh(synonym,'stale task synonym');
  second_job:=(private.write_domain(second_owner,'tasks.publish',jsonb_build_object(
    'draftId',pending_task,'version',2))->>'id')::uuid;
  perform pg_temp.expect((select service_id=candidate from private.jobs where id=second_job)
    and (select count(*)=1 from private.publication_matches where job_id=second_job and user_id=combined)
    and (select version=second_version+2 from private.catalog_state where singleton)
    and not exists(select from private.service_names where name_key in (private.service_key('Poduka iz latino plesa'),
      private.service_key('Časovi fokstrota'),private.service_key('Poduka iz salse'))),
    'the task reuses the worker service, exactly one match, no unreviewed synonym or legacy branch');
end $refresh$;
