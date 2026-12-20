do $$
declare
  owner_id uuid:=pg_temp.person('Vlasnik');
  viewer uuid:=pg_temp.person('Pomagač');
  tomorrow date:=(now() at time zone 'Europe/Belgrade')::date+1;
  job uuid:=pg_temp.task(owner_id,1,jsonb_build_object('schedule',jsonb_build_object(
    'kind','FLEXIBLE','startsAt',tomorrow::timestamp at time zone 'Europe/Belgrade',
    'endsAt',(tomorrow+1)::timestamp at time zone 'Europe/Belgrade')));
  filters jsonb:=jsonb_build_object('ids',array[job]);
  specific jsonb:=jsonb_build_object('fromDate',tomorrow,'toDate',tomorrow);
begin
  perform pg_temp.expect(private.discover(viewer,filters||'{"day":"TOMORROW"}')->>'total'='1','tomorrow');
  perform pg_temp.expect(private.discover(viewer,filters||'{"day":"TODAY"}')->>'total'='0','midnight is exclusive');
  perform pg_temp.expect(private.discover(viewer,filters||specific)->>'onSite'='1','date range includes same day');
  perform pg_temp.expect(private.discover(viewer,filters||'{"offersOnly":true}')->>'total'='0','collecting offers');
  filters:=filters||'{"withPrice":true,"currency":"RSD","minAmount":100001,"basis":"TOTAL"}';
  perform pg_temp.expect(private.discover(viewer,filters)->>'total'='1','price inclusive');
  perform pg_temp.expect(private.discover(viewer,filters||'{"minAmount":100002}')->>'total'='0','price below bound');
  perform pg_temp.expect(private.discover(viewer,filters||'{"currency":"EUR"}')->>'total'='0','no silent conversion');
  perform pg_temp.expect(private.discover(viewer,filters||'{"basis":"HOURLY"}')->>'total'='0','not an hourly rate');
  begin perform private.discover(viewer,filters-'currency'); raise exception 'currency missing';
    exception when raise_exception then if sqlerrm<>'INVALID_FILTER' then raise; end if; end;
end $$;
