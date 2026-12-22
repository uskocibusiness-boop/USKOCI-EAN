-- The preliminary geographic test must never become an access rule.
-- Compare the full ordered response against the original per-row predicates.
create function pg_temp.suggestions(viewer uuid) returns jsonb language plpgsql as $$
declare
  reply jsonb:=private.read_domain(viewer,'home.feed','{}');
  wanted jsonb;
begin
  select coalesce(jsonb_agg(private.job_card(viewer,q) order by q.published_at desc,q.id desc),'[]')
    into wanted from (
      select z.* from private.jobs z where z.state='OPEN' and z.closes_at>now()
        and private.visible_job(viewer,z) and private.fits_job(viewer,z)
        and not exists(select from private.applications x where x.worker_id=viewer and x.job_id=z.id)
      order by z.published_at desc,z.id desc limit 6
    ) q;
  perform pg_temp.expect(reply->'suggestions'=wanted and jsonb_array_length(wanted)<=6
    and reply ?& array['tasks','agreements','applications'] and reply::text not like '%Ulaz u dvorištu%',
    'suggestions have the same access, fields, order, limit and public location');
  return reply->'suggestions';
end $$;

do $$
declare
  viewer uuid:=pg_temp.person('Milena','RS',true);
  host uuid:=pg_temp.person('Ognen');
  normal uuid:=pg_temp.task(host);
  faraway uuid:=pg_temp.task(host);
  remote uuid:=pg_temp.task(host);
  mine uuid:=pg_temp.task(viewer);
  remote_service uuid:=(select id from private.services where kind='SERVICE'
    and 'REMOTE'=any(modes) and not exchange order by id limit 1);
  local_service uuid:=(select service_id from private.jobs where id=normal);
  a jsonb:=jsonb_build_array(jsonb_build_object('id',normal));
  b jsonb:=jsonb_build_array(jsonb_build_object('id',faraway));
  c jsonb:=jsonb_build_array(jsonb_build_object('id',remote));
  d jsonb:=jsonb_build_array(jsonb_build_object('id',mine));
  reply jsonb;
begin
  update private.jobs set public_point=private.geo(43.32,21.89) where id=faraway;
  delete from private.job_points where job_id=remote;
  update private.jobs set mode='REMOTE',public_point=null,service_id=remote_service where id=remote;
  reply:=pg_temp.suggestions(viewer);
  perform pg_temp.expect(reply @> a and not reply @> b and not reply @> c and not reply @> d,
    'nearby, currently offered work only, excluding own tasks');
  insert into private.work_areas(user_id,position,place_id,center)
    values(viewer,2,'gn:787657',private.geo(43.32,21.89));
  insert into private.offers(user_id,mode,capacity,service_id)
    values(viewer,'REMOTE','PRIVATE',remote_service);
  reply:=pg_temp.suggestions(viewer);
  perform pg_temp.expect(reply @> a and reply @> b and reply @> c,'second work area and remote work');
  update private.work_profiles set excluded=array[local_service] where user_id=viewer;
  reply:=pg_temp.suggestions(viewer);
  perform pg_temp.expect(not reply @> a and not reply @> b and reply @> c,'service exclusion remains authoritative');
  update private.work_profiles set excluded='{}',active=false where user_id=viewer;
  perform pg_temp.expect(pg_temp.suggestions(viewer)='[]','paused profile');
  update private.work_profiles set active=true where user_id=viewer;
  perform pg_temp.apply_for(viewer,normal);
  perform pg_temp.expect(not pg_temp.suggestions(viewer) @> a,'prior application is not a suggestion');
  insert into private.blocks(by_user,blocked_user) values(host,viewer);
  reply:=pg_temp.suggestions(viewer);
  perform pg_temp.expect(not reply @> b and not reply @> c,'a block excludes every mode');
  delete from private.blocks where by_user=host and blocked_user=viewer;
  delete from private.work_areas where user_id=viewer;
  delete from private.offers where user_id=viewer and mode='ON_SITE';
  update private.work_profiles set radius_km=null where user_id=viewer;
  reply:=pg_temp.suggestions(viewer);
  perform pg_temp.expect(reply @> c and not reply @> b,'remote-only profile has no work radius');
  update private.jobs set handoff='{"required":true,"shippingCountries":["RS"]}' where id=remote;
  perform pg_temp.expect(not pg_temp.suggestions(viewer) @> c,'handoff cannot be inferred from mode');
  update private.offers set handoff='{"required":true,"shippingCountries":["RS"]}' where user_id=viewer;
  perform pg_temp.expect(pg_temp.suggestions(viewer) @> c,'matching handoff');
  update private.accounts set status='SUSPENDED' where id=host;
  perform pg_temp.expect(not pg_temp.suggestions(viewer) @> c,'publisher account must still be eligible');
end $$;

-- The same remote lesson must appear on Home and in the unrestricted
-- personal list, regardless of whether it predates the last profile edit.
do $$
declare
  worker uuid:=pg_temp.person('Nikola','RS',true);
  author uuid:=pg_temp.person('Ana');
  draft uuid; id1 uuid; id2 uuid; id3 uuid;
  english jsonb; lesson jsonb; feed jsonb; hits jsonb;
  audience jsonb:='{"mode":"ALL","forMe":true}';
  revision_before bigint;
begin
  select jsonb_build_object('id',s.id,'label',s.label,'modes',array['REMOTE'])
    into strict english from private.services s where s.label='Časovi engleskog jezika';
  lesson:=jsonb_build_object('title','Čas engleskog','description','Potreban je jedan čas za pripremu ispita.',
    'services',jsonb_build_array(english),'people',1,'schedule','{"kind":"FLEXIBLE"}'::jsonb,
    'priceMode','MY_PRICE','priceBasis','TOTAL','price','{"minor":150000,"currency":"RSD"}'::jsonb);
  for i in 1..3 loop
    draft:=gen_random_uuid();
    insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
      values(draft,case when i=1 then worker else author end,'NEED','RS','READY',1,lesson);
    if i=1 then
      id1:=(private.write_domain(worker,'tasks.publish',jsonb_build_object('draftId',draft,'version',1))->>'id')::uuid;
    elsif i=2 then
      id2:=(private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',draft,'version',1))->>'id')::uuid;
      perform pg_temp.expect(not pg_temp.suggestions(worker) @> jsonb_build_array(jsonb_build_object('id',id2)),'unrelated profile cannot match');
      draft:=gen_random_uuid();
      insert into private.drafts(id,owner_id,kind,market,stage,version,facts,base_profile_version)
        values(draft,worker,'WORKER','RS','READY',1,jsonb_build_object('services',
          jsonb_build_array(english||'{"capacity":"PRIVATE"}'::jsonb)),1);
      perform private.write_domain(worker,'work.accept',jsonb_build_object(
        'draftId',draft,'version',1,'profileVersion',1,'confirmCapacity',true));
      feed:=private.read_domain(worker,'home.feed','{}');
      hits:=private.read_domain(worker,'tasks.search',audience);
      perform pg_temp.expect(jsonb_array_length(feed->'suggestions')=1
        and feed#>>'{suggestions,0,id}'=id2::text and feed#>>'{tasks,0,id}'=id1::text
        and hits->>'total'='1' and hits->>'onSite'='0' and hits#>>'{items,0,id}'=id2::text,
        'an existing remote lesson belongs on both personal surfaces as soon as the profile is edited');
      select revision into revision_before from public.changes where user_id=worker;
    else
      id3:=(private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',draft,'version',1))->>'id')::uuid;
      perform pg_temp.expect((select revision>revision_before and topic='tasks' from public.changes where user_id=worker)
        and pg_temp.suggestions(worker) @> jsonb_build_array(jsonb_build_object('id',id3))
        and (private.read_domain(worker,'tasks.search',audience)->>'total')='2',
        'a later publication refreshes the visible list and Home');
    end if;
  end loop;
  perform pg_temp.apply_for(worker,id2);
  perform pg_temp.expect(pg_temp.suggestions(worker)#>>'{0,id}'=id3::text
    and (private.read_domain(worker,'tasks.search',audience)->>'total')='1',
    'applying moves the job out of both suggestions');
  perform private.write_domain(worker,'work.pause','{"version":2}');
  perform pg_temp.expect(pg_temp.suggestions(worker)='[]'
    and (private.read_domain(worker,'tasks.search',audience)->>'total')='0',
    'pausing the profile removes both sets of suggestions');
end $$;
