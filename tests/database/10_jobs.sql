do $$
declare
  owner_id uuid:=pg_temp.person('Jovana');
  ana uuid:=pg_temp.person('Ana','RS',true);
  ivan uuid:=pg_temp.person('Ivan','RS',true);
  other_id uuid:=pg_temp.person('Tamara','HR');
  guest uuid:=pg_temp.person('Milan');
  job uuid:=pg_temp.task(owner_id,3);
  detail jsonb; nearby jsonb; response jsonb;
  a uuid; b uuid; g1 uuid; g2 uuid; fixed uuid; fork uuid;
begin
  detail:=private.read_domain(ana,'tasks.get',jsonb_build_object('id',job));
  perform pg_temp.expect(detail->>'exactPlaces' is null and detail::text not like '%Ulaz u dvorištu%'
    and detail::text not like '%45.25483%', 'private location cannot be read before selection');
  perform pg_temp.expect(detail->'slotPrices'='[33334,66668,100001]' and
    detail->'minimumPrices'='[33333,66667,100001]', 'rounding boundaries, including total');
  perform pg_temp.expect((private.read_domain(owner_id,'tasks.get',jsonb_build_object('id',job))
    #>>'{exactPlaces,0,note}')='Ulaz u dvorištu','owner controls precise location');
  nearby:=private.read_domain(ana,'tasks.search','{"forMe":true,"query":"Кречење","center":{"latitude":45.25,
    "longitude":19.83},"radiusKm":3,"order":"NEAR"}');
  perform pg_temp.expect(nearby->'pins' @> jsonb_build_array(jsonb_build_object('id',job)) and
    nearby->'items' @> jsonb_build_array(jsonb_build_object('id',job)), 'pin and list agree');
  perform pg_temp.expect(exists(select from private.publication_matches where job_id=job and user_id=ana),
    'new job matches at publication');
  perform pg_temp.expect(not(private.read_domain(owner_id,'work.profile',jsonb_build_object('userId',ana))?'excludedServiceIds'),
    'preferences are private');
  begin perform private.read_domain(other_id,'tasks.get',jsonb_build_object('id',job));
    raise exception 'cross-market access';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  begin perform pg_temp.apply_for(guest,job);
    raise exception 'no active work profile';
  exception when raise_exception then if sqlerrm<>'WORK_REQUIRED' then raise; end if; end;
  begin perform pg_temp.apply_for(ana,job,1,'{"amount":1}');
    raise exception 'tampered price';
  exception when raise_exception then if sqlerrm<>'PRICE_CHANGED' then raise; end if; end;
  a:=pg_temp.apply_for(ana,job,2);
  b:=pg_temp.apply_for(ivan,job);
  perform pg_temp.expect(private.read_domain(ana,'applications.mine','{}')#>>'{0,id}'=a::text,'own applications');
  perform pg_temp.expect(jsonb_array_length(private.read_domain(owner_id,'applications.list',jsonb_build_object('taskId',job)))=2,
    'owner sees candidates');
  begin perform private.read_domain(ivan,'applications.get',jsonb_build_object('id',a));
    raise exception 'exposed competitor';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  g1:=pg_temp.pick(owner_id,a);
  begin perform pg_temp.pick(owner_id,b,'{"taskVersion":1}');
    raise exception 'old capacity';
  exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
  g2:=pg_temp.pick(owner_id,b);
  perform pg_temp.expect((select sum(amount) from private.agreements where job_id=job)=100001,'accepted sum');
  perform pg_temp.expect((select state='FILLED' and not private.is_open(j) from private.jobs j where j.id=job),
    'full listing leaves public results');
  begin perform private.read_domain(guest,'tasks.get',jsonb_build_object('id',job));
    raise exception 'filled still discoverable';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  job:=pg_temp.task(owner_id,2,'{"priceBasis":"PER_PERSON"}');
  a:=pg_temp.apply_for(ana,job);
  response:=private.write_domain(ana,'applications.withdraw',jsonb_build_object('id',a,'version',1));
  b:=pg_temp.apply_for(ana,job);
  perform pg_temp.expect(b<>a and (select state='WITHDRAWN' from private.applications where id=a),
    'the applicant may submit a fresh proposal without reviving the prior one');
  perform private.write_domain(ana,'applications.withdraw',jsonb_build_object('id',b,'version',1));
  perform pg_temp.pick(owner_id,pg_temp.apply_for(ivan,job));
  perform private.write_domain(owner_id,'tasks.close',jsonb_build_object('id',job,'version',2,'confirm',true));
  perform private.write_domain(owner_id,'tasks.reopen',jsonb_build_object('id',job,'version',3,'confirm',true));
  perform pg_temp.expect((select private.is_open(j) from private.jobs j where j.id=job),'remaining position reopens');
  for i in 1..2 loop
    fixed:=pg_temp.task(owner_id,2,jsonb_build_object('schedule',jsonb_build_object('kind','FIXED_WINDOW',
      'startsAt',now()+interval '2 days','endsAt',now()+interval '2 days 2 hours'),
      'priceBasis','HOURLY','durationMinutes',120));
    if i=1 then
      perform pg_temp.pick(owner_id,pg_temp.apply_for(ana,fixed,2));
      perform pg_temp.expect((select amount=100001 from private.agreements where job_id=fixed),'hourly is not total');
    else
      begin perform pg_temp.apply_for(ana,fixed);
        raise exception 'double booking';
      exception when raise_exception then if sqlerrm<>'SCHEDULE_CONFLICT' then raise; end if; end;
    end if;
  end loop;
  fork:=(private.write_domain(ana,'work.edit','{"version":1}')->>'id')::uuid;
  perform private.write_domain(ana,'work.accept',jsonb_build_object('draftId',fork,'version',1,'profileVersion',1));
  job:=pg_temp.task(owner_id,1,'{"priceMode":"OFFERS"}');
  perform pg_temp.pick(owner_id,pg_temp.apply_for(ana,job,1,'{"amount":150000}'));
  perform pg_temp.expect((select amount=150000 from private.agreements where job_id=job),'personal offer');
end $$;
