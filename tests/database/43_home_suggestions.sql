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
