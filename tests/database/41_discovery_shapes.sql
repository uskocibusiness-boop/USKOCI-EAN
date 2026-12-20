-- Both location branches, exact viewport edges, pagination and route direction.
do $$
declare
  host uuid:=pg_temp.person('Uroš');
  viewer uuid:=pg_temp.person('Aleksandra','RS',true);
  foreign_viewer uuid:=pg_temp.person('Božo','HR');
  onsite uuid:=pg_temp.task(host);
  remote uuid:=pg_temp.task(host);
  service uuid:=(select service_id from private.jobs where id=onsite);
  remote_service uuid:=(select id from private.services where kind='SERVICE' and 'REMOTE'=any(modes)
    and not exchange order by id limit 1);
  -- Use binary-exact coordinates for an exact-edge test. Rounded JSON for
  -- a projected grid point may differ by a fraction of a nanometre.
  point jsonb:='{"latitude":45.25,"longitude":19.828125}';
  pair jsonb:=jsonb_build_object('mode','ALL','ids',array[onsite,remote,onsite]);
  only_site jsonb:=jsonb_build_object('mode','ON_SITE','ids',array[onsite]);
  nearby jsonb:=jsonb_build_object('order','NEAR','center',point,'radiusKm',1);
  boundary jsonb:=jsonb_build_object('bounds',jsonb_build_object(
    'west',point->'longitude','south',point->'latitude','north',46,'east',20));
  elsewhere jsonb:='{"bounds":{"west":20,"south":43,"east":21,"north":44}}';
  reply jsonb;
  next_page jsonb;
  arg jsonb;
begin
  update private.jobs set public_point=private.geo(45.25,19.828125) where id=onsite;
  delete from private.job_points where job_id=remote;
  update private.jobs set mode='REMOTE',public_point=null,service_id=remote_service where id=remote;
  insert into private.job_points(job_id,position,place_id,exact_point)
    select job_id,2,place_id,exact_point from private.job_points where job_id=onsite and position=1;
  reply:=private.discover(viewer,pair||boundary||nearby||'{"limit":1}');
  perform pg_temp.expect(reply->>'total'='2' and reply->>'onSite'='1'
    and reply#>>'{items,0,id}'=onsite::text and reply#>>'{items,0,meters}'='0'
    and reply#>>'{pins,0,id}'=onsite::text and reply#>'{pins,0,latitude}'=point->'latitude'
    and reply#>'{pins,0,longitude}'=point->'longitude'
    and reply::text not like '%45.25483%' and reply::text not like '%Ulaz u dvorištu%',
    'point on southwest edge is visible, using the public grid only');
  next_page:=private.discover(viewer,pair||boundary||nearby||jsonb_build_object(
    'cursor',reply->'next','asOf',reply->'asOf','limit',1));
  perform pg_temp.expect(next_page->>'total'='2' and next_page->'pins'='null'
    and next_page->'next'='null' and next_page#>>'{items,0,id}'=remote::text
    and next_page#>'{items,0,meters}'='null','remote item on second page with no repeated pins');
  foreach arg in array array[elsewhere,'{"placeId":"gn:792680"}'::jsonb,
    '{"center":{"latitude":43.9,"longitude":20.8},"radiusKm":3}'::jsonb] loop
    reply:=private.discover(viewer,pair||arg);
    perform pg_temp.expect(reply->>'total'='1' and reply->'pins'='[]' and reply#>>'{items,0,id}'=remote::text,
      'a city, radius or viewport excludes the on-site point only');
  end loop;
  reply:=private.discover(viewer,pair||'{"mode":"REMOTE"}');
  perform pg_temp.expect(reply->>'total'='1' and reply->'pins'='null'
    and reply#>>'{items,0,id}'=remote::text,'remote mode has no map');
  reply:=private.discover(viewer,only_site||'{"placeId":"gn:3194360","forMe":true,"query":"Кречење","map":false}');
  perform pg_temp.expect(reply->>'total'='1' and reply->'pins'='null','same city twice, one matched card');
  perform pg_temp.expect(private.discover(viewer,pair||'{"mine":true}')->>'total'='0'
    and private.discover(host,pair||'{"mine":true}')->>'total'='2','own listings filter is personal');

  perform pg_temp.expect(private.discover(foreign_viewer,pair)->>'total'='0','no implicit cross-border work');
  insert into private.market_routes(worker_market,job_market,mode,capacity,service_id)
    values('RS','HR','ON_SITE','PRIVATE',service),('HR','RS','REMOTE','PRIVATE',service);
  perform pg_temp.expect(private.discover(foreign_viewer,pair)->>'total'='0',
    'the opposite direction or a different service and mode does not qualify');
  insert into private.market_routes(worker_market,job_market,mode,capacity,service_id)
    values('HR','RS','ON_SITE','BUSINESS',service);
  perform pg_temp.expect(private.discover(foreign_viewer,pair)->>'total'='1','enabled business route');
  update private.markets set business_enabled=false where id='HR';
  perform pg_temp.expect(private.discover(foreign_viewer,pair)->>'total'='0','business unavailable in origin');
  update private.markets set business_enabled=true where id='HR';
  update private.markets set business_enabled=false where id='RS';
  perform pg_temp.expect(private.discover(foreign_viewer,pair)->>'total'='0','business unavailable at destination');
  insert into private.market_routes(worker_market,job_market,mode,capacity,service_id)
    values('HR','RS','ON_SITE','PRIVATE',service);
  perform pg_temp.expect(private.discover(foreign_viewer,pair)->>'total'='1','private route unaffected');
  update private.accounts set market='BA' where id=host;
  perform pg_temp.expect(private.discover(viewer,pair)->>'total'='0','new account market needs its own consent');
  insert into private.acceptances(user_id,market,language,terms_version,privacy_version,confirmed_adult)
    values(host,'BA','bs','trial.1','trial.1',true);
  perform pg_temp.expect(private.discover(viewer,pair)->>'total'='2'
    and private.discover(foreign_viewer,pair)->>'total'='1','routes still use the market of the job');
  update private.markets set state='CLOSED' where id='BA';
  perform pg_temp.expect(private.discover(viewer,pair)->>'total'='0','publisher market closed');
  update private.markets set state='TRIAL' where id='BA';
  update private.markets set state='CLOSED' where id='RS';
  perform pg_temp.expect(private.discover(viewer,pair)->>'total'='0'
    and private.discover(foreign_viewer,pair)->>'total'='0','closed job market excludes local and foreign viewers');
end $$;
