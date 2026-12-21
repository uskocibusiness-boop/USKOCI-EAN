-- No real provider requests. Every contract runs inside a rollback.
do $$
declare
  actor uuid:=pg_temp.person('Sava'); sid uuid:=gen_random_uuid();
  n timestamptz:=date_trunc('minute',clock_timestamp());
  day_bucket timestamptz:=to_timestamp(floor(extract(epoch from n)/86400)*86400);
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform pg_temp.expect(exists(select from private.markets where id='RS' and state='TRIAL'),'trial market');
  insert into private.rate_buckets(user_id,operation,bucket,hits) values(actor,'geo.day',day_bucket,100);
  perform pg_temp.expect(public.uskoci_geo_step(actor,sid,'BEGIN','{"mode":"SEARCH"}')->>'market'='RS','lookup after 100 in trial');
  perform pg_temp.expect(public.uskoci_geo_step(actor,sid,'BEGIN','{"mode":"REVERSE"}')->>'market'='RS','pin after 100 in trial');
  perform pg_temp.expect((select hits=100 from private.rate_buckets where user_id=actor and operation='geo.day' and bucket=day_bucket),'no reset or increment');
  begin
    update private.rate_buckets set hits=15 where user_id=actor and operation='geo';
    perform public.uskoci_geo_step(actor,sid,'BEGIN','{"mode":"SEARCH"}');
    raise exception 'burst protection missing';
  exception when raise_exception then if sqlerrm<>'TOO_FAST' then raise; end if; end;
  begin
    insert into private.geo_calls(at) values(clock_timestamp()+interval '1 second'),(clock_timestamp()+interval '1 second');
    perform public.uskoci_geo_step(actor,sid,'BEGIN','{"mode":"REVERSE"}');
    raise exception 'shared provider protection missing';
  exception when raise_exception then if sqlerrm<>'RATE_LIMITED' then raise; end if; end;
end $$;
