-- scripts/local/contracts.py supplies 00_fixture, BEGIN and ROLLBACK.
create function pg_temp.area_profile(who uuid, selected jsonb, patch jsonb default '{}')
returns integer language plpgsql as $$
declare
  draft uuid:=gen_random_uuid();
  prior integer:=coalesce((select version from private.work_profiles where user_id=who),0);
  labels jsonb;
  plan jsonb:='{"services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova",
    "modes":["ON_SITE"],"capacity":"PRIVATE"}]}';
  reply jsonb;
begin
  select jsonb_agg(t.name order by e.n) into labels
    from jsonb_array_elements_text(selected) with ordinality e(id,n)
    left join private.territories t on t.id=e.id;
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,who,'WORKER','RS','READY',1,
      plan||jsonb_build_object('territoryIds',selected,'areas',coalesce(labels,'[]'))||patch);
  reply:=private.write_domain(who,'work.accept',jsonb_build_object('draftId',draft,'version',1,'profileVersion',prior));
  return (reply->>'version')::integer;
end $$;

create function pg_temp.refuse_territory(who uuid, selected jsonb, patch jsonb default '{}')
returns void language plpgsql as $$
begin
  perform pg_temp.area_profile(who,selected,patch);
  raise exception 'A forged or redundant area was granted';
exception when raise_exception then
  if sqlerrm<>'LOCATION_REQUIRED' then raise; end if;
end $$;

do $$
declare
  owner_id uuid:=pg_temp.person('Milja');
  worker uuid:=pg_temp.person('Filip');
  other_worker uuid:=pg_temp.person('Ana','RS',true);
  selected jsonb:='["gn:792680","gn:3194360","gn:789518","gn:786690"]';
  region jsonb:='["gn:784272"]';
  sid uuid:=gen_random_uuid();
  home jsonb;
  view_result jsonb;
  edit uuid;
  version_now integer;
  jid uuid;
  outside uuid;
  many jsonb;
begin
  perform pg_temp.expect((select count(*) from private.territories where kind='COUNTRY')=7
    and not exists(select from private.territories where market not in ('RS','BA','SI','HR','MK','ME','AL'))
    and (select count(*) from private.territory_members where territory_id='gn:784272')=520,
    'only the registered markets, with seven districts, 45 municipal units and 467 localities in Vojvodina');
  perform pg_temp.expect(not exists(select from private.territory_members m
    join private.territories t on t.id=m.territory_id join private.territories u on u.id=m.member_id
    where t.market<>u.market),'the hierarchy never crosses markets');
  perform pg_temp.refuse_territory(worker,'[]');
  perform pg_temp.refuse_territory(worker,'["country:HR"]');
  perform pg_temp.refuse_territory(worker,'["country:XK"]');
  perform pg_temp.refuse_territory(worker,'["unknown"]');
  perform pg_temp.refuse_territory(worker,'["gn:3194360","gn:3194360"]');
  perform pg_temp.refuse_territory(worker,'["gn:784272","gn:789518"]');
  perform pg_temp.refuse_territory(worker,region,'{"areas":["Celo tržište"]}');
  perform pg_temp.refuse_territory(worker,region,'{"radiusKm":50}');

  version_now:=pg_temp.area_profile(worker,region);
  view_result:=private.read_domain(worker,'work.profile','{}');
  perform pg_temp.expect(view_result->'territoryIds'=region and view_result#>>'{territories,0,name}'='Vojvodina'
    and view_result->'areas'='[]' and view_result->>'radiusKm' is null
    and not view_result::text like '%latitude%',
    'the owner sees named work areas without radius pins');
  view_result:=private.read_domain(owner_id,'work.profile',jsonb_build_object('userId',worker));
  perform pg_temp.expect(view_result='{"active":true,"bio":null,"services":[],"areas":[]}'::jsonb,
    'no public service, territory, exception or exact centre');
  perform pg_temp.expect((private.read_domain(worker,'work.person','{}')#>'{work,territoryIds}')=region,
    'the person page includes the same work territory');
  jid:=pg_temp.task(owner_id);
  perform pg_temp.expect(private.covers_place(worker,jid,'RS') and not private.covers_place(worker,jid,'HR')
    and exists(select from private.publication_matches m where m.job_id=jid and m.user_id=worker),
    'a new matching publication targets an active province profile without a radius');
  perform private.dispatch_matches(500);
  perform pg_temp.expect(exists(select from private.alert_events e where e.recipient_id=worker
    and e.kind='TASK_MATCH' and e.data->>'taskId'=jid::text),'the matching alert was delivered once');
  home:=private.read_domain(worker,'home.feed','{}');
  perform pg_temp.expect(home->'suggestions' @> jsonb_build_array(jsonb_build_object('id',jid)),
    'a territory profile participates in the optimized feed');

  outside:=pg_temp.task(owner_id);
  update private.job_points set territory_id='gn:786690' where job_id=outside and position=1;
  perform pg_temp.expect(not private.covers_place(worker,outside,'RS')
    and not (select private.fits_job(worker,j) from private.jobs j where j.id=outside),
    'the verified territory overrides the approximate city for recommendations');
  perform pg_temp.expect(pg_temp.apply_for(worker,outside) is not null,
    'an eligible person may still apply to a job outside their recommendations');

  edit:=(private.write_domain(worker,'work.edit',jsonb_build_object('version',version_now))->>'id')::uuid;
  perform pg_temp.expect((select d.facts->'territoryIds'=region and d.facts->'areas'='["Vojvodina"]'
    and d.points='[]' and d.point_hints='[]' and not d.facts?'radiusKm' from private.drafts d where id=edit),
    'editing a named coverage profile does not invent a pin or a radius');
  version_now:=pg_temp.area_profile(worker,selected);
  perform pg_temp.expect(private.covers_place(worker,jid,'RS') and private.covers_place(worker,outside,'RS')
    and (private.read_domain(worker,'work.profile','{}')->'territoryIds')=selected,
    'a list of four places round trips in selection order');
  begin
    perform private.write_domain(worker,'work.accept',jsonb_build_object('draftId',edit,'version',1,'profileVersion',version_now));
    raise exception 'stale profile was accepted';
  exception when raise_exception then if sqlerrm<>'PROFILE_CHANGED' then raise; end if; end;
  perform pg_temp.expect((private.read_domain(worker,'work.profile','{}')->'territoryIds')=selected,
    'stale acceptance cannot roll back the user selection');

  update private.job_points set territory_id='rs:n:802883' where job_id=jid and position=1;
  perform pg_temp.expect(not private.covers_place(worker,jid,'RS'),'Futog is distinct from the Novi Sad settlement');
  perform pg_temp.area_profile(worker,'["rs:o:89010"]');
  perform pg_temp.expect(private.covers_place(worker,jid,'RS'),'the Novi Sad administrative area includes Futog');
  perform pg_temp.area_profile(worker,'["country:RS"]');
  perform pg_temp.expect(private.covers_place(worker,jid,'RS') and private.covers_place(worker,outside,'RS'),
    'the same registered country covers both municipalities');
  select jsonb_agg(t.id order by t.id) into many from private.territories t where t.parent_id='rs:o:89010';
  perform pg_temp.expect(jsonb_array_length(many)>12,'the selected set is longer than a route');
  perform pg_temp.area_profile(other_worker,many);
  perform pg_temp.expect(not exists(select from private.work_areas a where a.user_id=other_worker)
    and (private.read_domain(other_worker,'work.profile','{}')->'territoryIds')=many,
    'a set of territories replaces old radius pins and is independent of route length');

  insert into auth.users(id,email_confirmed_at) values(other_worker,now());
  insert into auth.sessions(id,user_id) values(sid,other_worker);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',other_worker,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  perform pg_temp.expect((select count(*) from private.own_records(other_worker) r
    where r.kind='WORK_TERRITORY')=jsonb_array_length(many),'export includes all owned territories');
  perform private.close_account(other_worker,'{"confirm":true}');
  perform pg_temp.expect(not exists(select from private.work_territories w where w.user_id=other_worker)
    and not exists(select from private.drafts d where d.owner_id=other_worker and d.facts?'territoryIds'),
    'closing an account removes preferences and sensitive draft facts');
end $$;
