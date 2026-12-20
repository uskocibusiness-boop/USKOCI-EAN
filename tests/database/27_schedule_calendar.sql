-- Both roles on the same civil day. A note never increments the other
-- participant's counters and a blocked profile stays out of summaries.
do $$
declare
  person uuid:=pg_temp.person('Teodora','RS',true);
  worker uuid:=pg_temp.person('Petar','RS',true);
  publisher uuid:=pg_temp.person('Tijana');
  target date:=(now() at time zone 'Europe/Belgrade')::date+8;
  window_info jsonb:=jsonb_build_object('schedule',jsonb_build_object(
    'kind','FIXED_WINDOW','startsAt',(target+time '16:00') at time zone 'Europe/Belgrade',
    'endsAt',(target+time '17:00') at time zone 'Europe/Belgrade'));
  hosted uuid:=pg_temp.pick(person,pg_temp.apply_for(worker,pg_temp.task(person,1,window_info)));
  work uuid:=pg_temp.pick(publisher,pg_temp.apply_for(person,pg_temp.task(publisher)));
  details jsonb:=jsonb_build_object('agreementId',hosted);
  day jsonb:=jsonb_build_object('date',target);
  result jsonb;
begin
  perform private.write_domain(person,'schedule.save',day||jsonb_build_object(
    'agreementId',work,'agreementVersion',1,'version',0,'note','Samo kod mene'));
  result:=private.read_domain(person,'schedule.days',day)->'days'->target::text;
  perform pg_temp.expect(result='{"fixed":1,"personal":1,"worker":1,"owner":1}',
    'one hosted and one working commitment on the same day');
  perform pg_temp.expect(private.read_domain(publisher,'schedule.days',day)->'days'='{}',
    'the private date adds no indicator for the other side');
  result:=private.read_domain(person,'schedule.get',details);
  perform pg_temp.expect(result->>'placeId'='gn:3194360' and result->>'placeName'='Novi Sad'
    and result->>'amount'='100001' and result->>'basis'='TOTAL' and result->>'currency'='RSD'
    and result->>'covers'='1' and result->>'person'='Petar'
    and not (result ?| array['latitude','longitude','exactPlaces','places'])
    and result::text not like '%Ulaz u dvorištu%', 'summary has only public area and agreed amount');
  insert into private.blocks(by_user,blocked_user) values(person,worker);
  result:=private.read_domain(worker,'schedule.get',details);
  perform pg_temp.expect(result->>'restricted'='true' and result->>'person' is null
    and result->>'avatarId' is null and result->>'placeName' is null and result->>'placeId' is null
    and result->>'title'='…', 'summary respects agreement restrictions');
end $$;
