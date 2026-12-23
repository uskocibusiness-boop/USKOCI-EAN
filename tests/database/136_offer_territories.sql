-- Rollback contract with 00_fixture.sql. No provider or device is involved.
create function pg_temp.scope(ids text[]) returns jsonb language sql stable as $$
  select jsonb_build_object('territoryIds',ids,'areas',array(
    select t.name from unnest(ids) with ordinality x(id,n)
      left join private.territories t on t.id=x.id order by x.n))
$$;
create function pg_temp.skill(n int,ids text[] default null) returns jsonb language sql stable as $$
  select jsonb_build_object('id',id,'label',label,'modes',array['ON_SITE'],'capacity','PRIVATE')
    ||case when ids is null then '{}'::jsonb else pg_temp.scope(ids) end
    from private.services where id=('a1300000-0000-4000-8000-000000000'||lpad(n::text,3,'0'))::uuid
$$;
create function pg_temp.save_areas(person uuid,f jsonb) returns int language plpgsql as $$
declare d uuid:=gen_random_uuid(); previous int:=coalesce((select version from private.work_profiles where user_id=person),0);
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(d,person,'WORKER','RS','READY',1,f);
  return (private.write_domain(person,'work.accept',jsonb_build_object(
    'draftId',d,'version',1,'profileVersion',previous))->>'version')::int;
end $$;
create function pg_temp.reject_scope(person uuid,f jsonb) returns void language plpgsql as $$
begin
  perform pg_temp.save_areas(person,f);
  raise exception 'Invalid area accepted';
exception when raise_exception then
  if sqlerrm<>'LOCATION_REQUIRED' then raise; end if;
end $$;
create function pg_temp.scoped_task(person uuid,n int,city text,hold boolean default false)
returns uuid language plpgsql as $$
declare d uuid:=gen_random_uuid(); svc jsonb:=pg_temp.skill(n)-'capacity'; f jsonb; pt jsonb;
begin
  f:=jsonb_build_object('title',svc->>'label','description','Potrebna je pomoć za jedan dan.',
    'services',jsonb_build_array(svc),'people',1,'schedule','{"kind":"FLEXIBLE"}'::jsonb,
    'priceMode','MY_PRICE','priceBasis','TOTAL','price','{"minor":100000,"currency":"RSD"}'::jsonb);
  if city is null then
    f:=jsonb_set(f,'{services,0,modes}','["REMOTE"]');
  else
    f:=f||jsonb_build_object('locations',array[(select name from private.places where id=city)]);
    pt:=case when city='gn:3194360' then
      '{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true}'::jsonb
      else '{"placeId":"gn:792680","latitude":44.8176,"longitude":20.4633,"confirmed":true}'::jsonb end;
  end if;
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(d,person,'NEED','RS','READY',1,f);
  if city is not null then
    perform private.write_domain(person,'drafts.points',jsonb_build_object(
      'id',d,'version',1,'points',jsonb_build_array(pt)));
  end if;
  -- Stop after the real publication snapshot for delayed delivery tests.
  if hold then return private.publish_job(person,jsonb_build_object('draftId',d,'version',2)); end if;
  return (private.write_domain(person,'tasks.publish',jsonb_build_object(
    'draftId',d,'version',case when city is null then 1 else 2 end))->>'id')::uuid;
end $$;

do $$
declare
  author uuid:=pg_temp.person('Autor'); worker uuid:=pg_temp.person('Radnik');
  ns text:='gn:3194360'; bg text:='gn:792680'; rs text:='country:RS'; province text:='gn:784272';
  choices jsonb:=jsonb_build_array(pg_temp.skill(102,array[ns]),pg_temp.skill(140,array[bg]));
  f jsonb:=pg_temp.scope(array[ns,bg])||jsonb_build_object('services',choices,'bio','Pomažem po dogovoru.');
  sid uuid:=gen_random_uuid(); d uuid:=gen_random_uuid(); version_now int;
  packet jsonb:=jsonb_build_object('requestId',gen_random_uuid(),'draftId',d,'version',0,
    'role','WORKER','text','Fizička pomoć u Novom Sadu, a berba voća u Beogradu.');
  result jsonb; edit uuid; jobs uuid[]; expected uuid[]; listed jsonb; facts jsonb; bad jsonb; remote uuid;
  site uuid; elsewhere uuid; late uuid; dual jsonb; various jsonb; temp_job uuid;
begin
  perform pg_temp.expect((select relrowsecurity from pg_class where oid='private.offer_territories'::regclass)
    and not exists(select from unnest(array['anon','authenticated','service_role']) role_name
      where has_table_privilege(role_name,'private.offer_territories','select,insert,update,delete')
        or has_function_privilege(role_name,'private.offer_scope(uuid,uuid)','execute')),
    'offer geography has no direct client or service grant');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1800,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(worker,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,worker,now());
  perform public.uskoci_interview_step(worker,sid,'begin',packet);
  perform public.uskoci_interview_step(worker,sid,'reserve',packet||'{"model":"gemini-fixture","reserve":1800}');
  result:=public.uskoci_interview_step(worker,sid,'finish',packet||jsonb_build_object('result',jsonb_build_object(
    'status','READY','missing','[]'::jsonb,'source','GEMINI','reply','Proverite radni profil.',
    'usage','{"promptTokenCount":201,"candidatesTokenCount":104,"thoughtsTokenCount":4,"totalTokenCount":309}'::jsonb,
    'facts',f)));
  perform pg_temp.expect(result#>'{draft,facts}'=f and private.active_interview_facts(f)=f
    and private.read_domain(worker,'drafts.get',jsonb_build_object('id',d))->'facts'=f,
    'begin, reserve, finish and reopening retain per-service geography');
  version_now:=(private.write_domain(worker,'work.accept',
    jsonb_build_object('draftId',d,'version',1,'profileVersion',0))->>'version')::int;

  -- The two scopes are disjoint. Neither equals the compact profile union.
  jobs:=array[pg_temp.scoped_task(author,103,ns),pg_temp.scoped_task(author,103,bg),
              pg_temp.scoped_task(author,140,ns),pg_temp.scoped_task(author,140,bg)];
  expected:=array[jobs[1],jobs[4]];
  perform pg_temp.expect((select count(*)=2 and bool_and(id=any(expected)) from private.jobs j
    where j.id=any(jobs) and private.fits_job(worker,j)),
    'a service can only use its own locations, including for its descendants');
  perform pg_temp.expect((select count(*)=2 and bool_and(job_id=any(expected)) from private.publication_matches
    where user_id=worker and job_id=any(jobs)), 'only the matching offers enter the queue');
  listed:=private.discover(worker,jsonb_build_object('ids',jobs,'forMe',true));
  perform pg_temp.expect(listed->>'total'='2' and jsonb_array_length(listed->'pins')=2
    and (select bool_and((x->>'id')::uuid=any(expected)) from jsonb_array_elements(listed->'pins') x)
    and (select count(*)=2 and bool_and((x->>'id')::uuid=any(expected))
      from jsonb_array_elements(private.read_domain(worker,'home.feed','{}')->'suggestions') x)
    and private.discover(worker,jsonb_build_object('ids',jobs))->>'total'='4',
    'for me, home and pins use the same offer; unrestricted discovery still shows all');
  perform private.dispatch_matches(20);
  perform private.dispatch_matches(20);
  perform pg_temp.expect((select count(*)=2 and bool_and((data->>'taskId')::uuid=any(expected))
    from private.alert_events where recipient_id=worker and kind='TASK_MATCH'),
    'one inbox entry per matching task');
  perform pg_temp.expect(pg_temp.apply_for(worker,jobs[2]) is not null,
    'an explicit application outside recommendations remains possible');

  result:=private.read_domain(worker,'work.person','{}')->'work';
  perform pg_temp.expect(result->'territoryIds'=f->'territoryIds' and result->'services' @> choices
    and not result::text like '%latitude%',
    'the owner can see each named scope paired with its service');
  result:=private.read_domain(author,'work.person',jsonb_build_object('userId',worker))->'work';
  perform pg_temp.expect(result='{"active":true,"bio":"Pomažem po dogovoru.","services":[],"areas":[]}'::jsonb
    and private.read_domain(author,'work.profile',jsonb_build_object('userId',worker))=result,
    'another person can read the bio but no services, capacities, places or exceptions');
  insert into private.blocks(by_user,blocked_user) values(worker,author);
  begin
    perform private.read_domain(author,'work.person',jsonb_build_object('userId',worker));
    raise exception 'a blocked viewer received the person record';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  begin
    perform private.read_domain(author,'work.profile',jsonb_build_object('userId',worker));
    raise exception 'a blocked viewer received the public bio';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  delete from private.blocks where by_user=worker and blocked_user=author;
  edit:=(private.write_domain(worker,'work.edit',jsonb_build_object('version',version_now))->>'id')::uuid;
  facts:=private.read_domain(worker,'drafts.get',jsonb_build_object('id',edit))->'facts';
  perform pg_temp.expect(facts->'services' @> choices and facts->'areas'=f->'areas',
    'editing includes both the ordered labels and IDs');
  version_now:=(private.write_domain(worker,'work.accept',jsonb_build_object(
    'draftId',edit,'version',1,'profileVersion',version_now))->>'version')::int;
  perform pg_temp.expect(private.read_domain(worker,'work.profile','{}')->'services' @> choices,
    'an older acceptance body cannot erase the offer scopes');
  edit:=(private.write_domain(worker,'work.edit',jsonb_build_object('version',version_now))->>'id')::uuid;

  -- Explicit narrowing under a compact parent is valid. Remote work never inherits a geographic fence.
  dual:=pg_temp.skill(185,array[ns])||'{"modes":["ON_SITE","REMOTE"]}'::jsonb;
  various:=jsonb_build_array(pg_temp.skill(102,array[province]),pg_temp.skill(103,array[rs]),dual);
  version_now:=pg_temp.save_areas(worker,pg_temp.scope(array[rs])||jsonb_build_object('services',various));
  result:=private.read_domain(worker,'work.profile','{}');
  perform pg_temp.expect(result->'services' @> various and result->'territoryIds'=jsonb_build_array(rs),
    'the country subsumes a province and town in the summary only');
  begin
    perform private.write_domain(worker,'work.accept',jsonb_build_object(
      'draftId',edit,'version',1,'profileVersion',version_now));
    raise exception 'an older split profile replaced the current areas';
  exception when raise_exception then if sqlerrm<>'PROFILE_CHANGED' then raise; end if; end;
  site:=pg_temp.scoped_task(author,104,ns,true);
  elsewhere:=pg_temp.scoped_task(author,104,bg);
  remote:=pg_temp.scoped_task(author,185,null);
  temp_job:=pg_temp.scoped_task(author,185,bg);
  late:=pg_temp.scoped_task(author,103,ns,true);
  perform pg_temp.expect((select count(*)=2 from private.publication_matches
    where job_id in (site,late) and user_id=worker and processed_at is null)
    and not exists(select from private.alert_events where recipient_id=worker
      and kind='TASK_MATCH' and (data->>'taskId')::uuid in (site,late)),
    'both task matches are still queued before the profile change');
  perform pg_temp.expect((select count(*)=3 and bool_and(job_id in (site,remote,late))
    from private.publication_matches where user_id=worker and job_id in (site,elsewhere,remote,temp_job,late))
    and private.discover(worker,jsonb_build_object('ids',array[site,elsewhere,remote,temp_job,late],
      'mode','ALL','forMe',true))->>'total'='3', 'overlap does not duplicate, and remote ignores the on-site area');

  -- Validate the compact union and names against the authoritative market, not the displayed text.
  for bad in select x from (values
    (jsonb_set(f,'{services,0,areas}','["Pogrešno"]')),
    (f||pg_temp.scope(array[ns])),
    (f||pg_temp.scope(array[rs])),
    (jsonb_set(f,'{services,0}',pg_temp.skill(102,array['country:HR']))),
    (jsonb_set(f,'{services,0}',pg_temp.skill(102,array[ns,ns]))),
    (jsonb_set(f,'{services,0}',pg_temp.skill(102,array[province,ns]))),
    (f#-'{services,0,areas}'),
    (f#-'{services,0,territoryIds}'),
    (jsonb_set(f,'{services,0,territoryIds}','null')),
    (jsonb_set(f,'{services,0}',dual||'{"modes":["REMOTE"]}')),
    ((f-'territoryIds')||'{"radiusKm":20}'::jsonb)
  ) cases(x) loop
    perform pg_temp.reject_scope(worker,bad);
  end loop;
  perform pg_temp.expect(private.read_domain(worker,'work.profile','{}')=result,
    'invalid replacements leave all live offers untouched');

  -- A pending delivery must check the new profile. Omitted or empty restrictions inherit the union.
  choices:=jsonb_build_array(pg_temp.skill(102,array[bg]),pg_temp.skill(140,'{}'),pg_temp.skill(143));
  version_now:=pg_temp.save_areas(worker,pg_temp.scope(array[ns,bg])||jsonb_build_object('services',choices));
  result:=private.read_domain(worker,'work.profile','{}');
  perform pg_temp.expect(result->'services' @> jsonb_build_array(
    pg_temp.skill(102,array[bg]),pg_temp.skill(140,array[ns,bg]),pg_temp.skill(143,array[ns,bg])),
    'inheritance is made explicit when editing a split profile');
  perform private.dispatch_matches(20);
  perform pg_temp.expect((select count(*)=2 from private.publication_matches
    where job_id in (site,late) and user_id=worker and processed_at is not null)
    and not exists(select from private.alert_events where recipient_id=worker
    and kind='TASK_MATCH' and (data->>'taskId')::uuid in (site,late)),
    'a subsequent area change prevents deferred delivery outside the new scope');
  perform pg_temp.expect((select count(*)=1 from private.own_records(worker) r where r.kind='WORK_OFFER'
    and r.data->>'serviceId'=choices#>>'{0,id}' and r.data->'territoryIds'=jsonb_build_array(bg)),
    'the export keeps the service-specific scope with its own offer');

  perform private.write_domain(worker,'work.pause',jsonb_build_object('version',version_now));
  perform pg_temp.expect(private.read_domain(author,'work.profile',jsonb_build_object('userId',worker)) is null
    and private.read_domain(author,'work.person',jsonb_build_object('userId',worker))->'work'='null'
    and private.read_domain(worker,'work.profile','{}')->'services'=result->'services',
    'a paused profile remains private and keeps its named scopes for the owner');
  perform private.write_domain(worker,'work.resume',jsonb_build_object('version',version_now+1));
  choices:=jsonb_build_array(pg_temp.skill(102,array[bg,ns]),pg_temp.skill(140,array[rs]),
    pg_temp.skill(159)||'{"modes":["REMOTE"]}'::jsonb);
  version_now:=pg_temp.save_areas(worker,pg_temp.scope(array[rs])||jsonb_build_object('services',choices));
  result:=private.read_domain(worker,'work.profile','{}');
  perform pg_temp.expect((select row_value=choices->0 from jsonb_array_elements(result->'services') row_value
      where row_value->>'id'=choices#>>'{0,id}')
    and (select row_value=choices->2 from jsonb_array_elements(result->'services') row_value
      where row_value->>'id'=choices#>>'{2,id}'),
    'ordered regional IDs and labels round-trip without any fields on a remote-only row');

  -- Remove the other on-site offer. The remaining assignment now coincides
  -- with the union, but does not authorize using these cities for a new trade.
  choices:=jsonb_build_array(choices->0,choices->2);
  version_now:=pg_temp.save_areas(worker,pg_temp.scope(array[bg,ns])||jsonb_build_object('services',choices));
  edit:=(private.write_domain(worker,'work.edit',jsonb_build_object('version',version_now))->>'id')::uuid;
  facts:=private.read_domain(worker,'drafts.get',jsonb_build_object('id',edit))->'facts';
  perform pg_temp.expect(facts->'services' @> choices and facts->'territoryIds'=jsonb_build_array(bg,ns)
    and (select row_value=choices->1 from jsonb_array_elements(facts->'services') row_value
      where row_value->>'id'=choices#>>'{1,id}')
    and not exists(select from private.offer_territories where user_id=worker),
    'the sole on-site offer keeps its assigned cities on edit without copying the union');
  version_now:=(private.write_domain(worker,'work.accept',jsonb_build_object(
    'draftId',edit,'version',1,'profileVersion',version_now))->>'version')::int;
  perform pg_temp.expect(private.read_domain(worker,'work.profile','{}')->'services' @> choices,
    'no-change confirmation preserves the individual assignment');
  choices:=jsonb_build_array(pg_temp.skill(102,array[ns]),pg_temp.skill(140,array[ns]));
  version_now:=pg_temp.save_areas(worker,pg_temp.scope(array[ns])||jsonb_build_object('services',choices));
  edit:=(private.write_domain(worker,'work.edit',jsonb_build_object('version',version_now))->>'id')::uuid;
  facts:=private.read_domain(worker,'drafts.get',jsonb_build_object('id',edit))->'facts';
  perform pg_temp.expect(facts->'services' @> choices
    and (select count(*)=1 from private.work_territories where user_id=worker)
    and not exists(select from private.offer_territories where user_id=worker),
    'equal individual areas stay assigned and use one stored territory');

  version_now:=pg_temp.save_areas(worker,pg_temp.scope(array[rs])||
    jsonb_build_object('services',jsonb_build_array(pg_temp.skill(102))));
  result:=private.read_domain(worker,'work.profile','{}');
  perform pg_temp.expect(not (result#>'{services,0}')?'territoryIds' and not (result#>'{services,0}')?'areas'
    and not exists(select from private.offer_territories where user_id=worker)
    and (select private.fits_job(worker,j) from private.jobs j where j.id=elsewhere),
    'explicitly returning to a common scope preserves the old shape and restores broad coverage');
  edit:=(private.write_domain(worker,'work.edit',jsonb_build_object('version',version_now))->>'id')::uuid;
  facts:=private.read_domain(worker,'drafts.get',jsonb_build_object('id',edit))->'facts';
  perform pg_temp.expect(facts->'territoryIds'=jsonb_build_array(rs)
    and not ((facts#>'{services,0}') ?| array['territoryIds','areas']),
    'a deliberate shared area remains shared on the next edit');
end $$;
