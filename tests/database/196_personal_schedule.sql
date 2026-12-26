-- Synthetic trial data. 00_fixture.sql supplies the transaction and helpers.
-- A place may occur anywhere on a route. Only the public starting point is
-- used in a circle or viewport, even if a later stop is inside that area.
do $$
declare
  author uuid:=pg_temp.person('Autor');
  reader uuid:=pg_temp.person('Čitalac','RS',true);
  route_id uuid:=pg_temp.task(author);
  scope jsonb:=jsonb_build_object('ids',array[route_id]);
  city jsonb:='{"placeId":"gn:792680"}';
  near_end jsonb:='{"center":{"latitude":44.80401,"longitude":20.46513},"radiusKm":10}';
  near_start jsonb:='{"center":{"latitude":45.25167,"longitude":19.83694},"radiusKm":10}';
  viewport jsonb:='{"bounds":{"west":20.4,"east":20.5,"south":44.75,"north":44.85}}';
  result jsonb;
begin
  insert into private.job_points(job_id,position,place_id,exact_point,note)
    select route_id,2,id,private.geo(latitude,longitude),'Drugi privatni prilaz'
      from private.places where id='gn:792680';
  result:=private.read_domain(reader,'tasks.search',scope||city);
  perform pg_temp.expect(result->>'total'='1' and result#>>'{pins,0,id}'=route_id::text
    and result::text not like '%Drugi privatni prilaz%' and result::text not like '%Ulaz u dvorištu%'
    and result::text not like '%44.80401%' and result::text not like '%45.25483%',
    'public city finds a later stop without returning its precise coordinates or notes');
  perform pg_temp.expect(private.discover(reader,scope||near_end)->>'total'='0'
    and private.discover(reader,scope||viewport)->>'total'='0'
    and private.discover(reader,scope||near_start)->>'total'='1'
    and private.discover(reader,scope||near_start||'{"radiusKm":25}')->>'total'='1',
    'radius and viewport use the public start, widening a fixed circle preserves existing hits');
end $$;

do $$
declare
  author uuid:=pg_temp.person('Naručilac');
  worker uuid:=pg_temp.person('Izvršilac','RS',true);
  available uuid:=pg_temp.person('Slobodan','RS',true);
  t timestamptz:=date_trunc('hour',now()+interval '3 days');
  windowed jsonb:=jsonb_build_object('kind','FIXED_WINDOW','startsAt',t,'endsAt',t+interval '1 hour');
  appointment uuid:=pg_temp.task(author,1,jsonb_build_object('schedule',windowed));
  booking uuid:=pg_temp.pick(author,pg_temp.apply_for(worker,appointment));
  exact_id uuid:=pg_temp.task(author,1,jsonb_build_object('schedule',windowed-'endsAt'));
  overlap_id uuid:=pg_temp.task(author,1,jsonb_build_object('schedule',windowed||
    jsonb_build_object('startsAt',t-interval '30 min','endsAt',t+interval '30 min')));
  adjacent_id uuid:=pg_temp.task(author,1,jsonb_build_object('schedule',jsonb_build_object(
    'kind','FIXED_WINDOW','startsAt',t+interval '1 hour')));
  flexible_id uuid:=pg_temp.task(author,1,jsonb_build_object('schedule',jsonb_build_object(
    'kind','FLEXIBLE','startsAt',t)));
  search jsonb:=jsonb_build_object('ids',array[exact_id,overlap_id,adjacent_id,flexible_id]);
  personal jsonb:=search||'{"forMe":true}';
  hit jsonb:=jsonb_build_array(jsonb_build_object('id',exact_id));
  overlap_hit jsonb:=jsonb_build_array(jsonb_build_object('id',overlap_id));
  eligible jsonb:=jsonb_build_array(jsonb_build_object('id',adjacent_id),jsonb_build_object('id',flexible_id));
  page jsonb;
  cards jsonb;
  withdrawn uuid;
begin
  page:=private.read_domain(worker,'tasks.search',personal);
  perform pg_temp.expect(page->>'total'='2' and page->>'onSite'='2' and page->'next'='null'
    and page->'items' @> eligible and page->'pins' @> eligible
    and jsonb_array_length(page->'items')=2 and jsonb_array_length(page->'pins')=2,
    'exclude fixed collisions before personal counts, cards and pins, keeping flexible and adjacent work');
  cards:=private.read_domain(worker,'home.feed','{"byTask":true}')->'suggestions';
  perform pg_temp.expect(cards @> eligible and not cards @> hit and not cards @> overlap_hit,
    'home suggestions agree with personal search');
  perform pg_temp.expect(private.discover(available,personal)->>'total'='4'
    and private.discover(worker,search)->>'total'='4'
    and private.read_domain(worker,'tasks.get',jsonb_build_object('id',exact_id))->>'id'=exact_id::text,
    'only the busy person loses those recommendations, general discovery and manual detail remain available');
  perform pg_temp.expect(not exists(select from private.alert_events where recipient_id=worker
    and kind='TASK_MATCH' and data->>'taskId' in (exact_id::text,overlap_id::text)),
    'no automatic alert while this person is busy');
  begin
    perform pg_temp.apply_for(worker,exact_id);
    raise exception 'conflicting manual application was accepted';
  exception when raise_exception then if sqlerrm<>'SCHEDULE_CONFLICT' then raise; end if; end;

  perform private.write_domain(worker,'agreements.submit',jsonb_build_object('id',booking,'version',1,'confirm',true));
  perform private.write_domain(author,'agreements.confirm',jsonb_build_object('id',booking,'version',2,'confirm',true));
  perform pg_temp.expect(private.discover(worker,personal)->>'total'='4'
    and private.read_domain(worker,'home.feed','{}')->'suggestions' @> hit,
    'a released appointment restores recommendations on the next read');
  withdrawn:=pg_temp.apply_for(worker,exact_id);
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',withdrawn,'version',1));
  perform pg_temp.expect(private.discover(worker,personal)->>'total'='4'
    and not private.read_domain(worker,'home.feed','{}')->'suggestions' @> hit
    and private.discover(worker,search)->'items' @> hit,
    'a withdrawal stays out of home suggestions but allows a fresh manual search in either audience');
  perform pg_temp.expect(pg_temp.apply_for(worker,exact_id)<>withdrawn,
    'a new explicit application still works after withdrawal on an open job');
end $$;
