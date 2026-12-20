-- Only synthetic people and editions, inside the transaction in contracts.py.
-- An eligible publisher can be shown after a successful work match precisely
-- because every allowed offer capacity also authorizes access to the listing.
create function pg_temp.check_offer(viewer uuid, job uuid, offered boolean, reason text)
returns void language plpgsql as $$
declare
  actual jsonb:=private.read_domain(viewer,'home.feed','{}')->'suggestions';
  previous jsonb;
begin
  select coalesce(jsonb_agg(private.job_card(viewer,q) order by q.published_at desc,q.id desc),'[]')
    into previous from (
      select z.* from private.jobs z where z.state='OPEN' and z.closes_at>now()
        and private.visible_job(viewer,z) and private.fits_job(viewer,z)
        and not exists(select from private.applications x where x.worker_id=viewer and x.job_id=z.id)
      order by z.published_at desc,z.id desc limit 6
    ) q;
  perform pg_temp.expect(actual=previous
    and (actual @> jsonb_build_array(jsonb_build_object('id',job)))=offered
    and actual::text not like '%Ulaz u dvorištu%',reason);
end $$;

do $$
declare
  host uuid:=pg_temp.person('Vera');
  viewer uuid:=pg_temp.person('Branko','RS',true);
  job uuid:=pg_temp.task(host);
  service uuid:=(select service_id from private.jobs where id=job);
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','private.read_home(uuid,text,jsonb)','execute')
    and not has_function_privilege('anon','private.read_home(uuid,text,jsonb)','execute'),
    'no extra grants for recommendations');
  perform pg_temp.check_offer(viewer,job,true,'local private offer');
  update private.accounts set market='HR' where id=viewer;
  insert into private.acceptances(user_id,market,language,terms_version,privacy_version,confirmed_adult)
    values(viewer,'HR','hr','trial.1','trial.1',true);
  insert into private.market_routes(worker_market,job_market,mode,capacity,service_id)
    values('RS','HR','ON_SITE','PRIVATE',service),('HR','RS','REMOTE','PRIVATE',service);
  perform pg_temp.check_offer(viewer,job,false,'opposite route and different mode');
  insert into private.market_routes(worker_market,job_market,mode,capacity,service_id)
    values('HR','RS','ON_SITE','BUSINESS',service);
  perform pg_temp.expect((select private.visible_job(viewer,j) from private.jobs j where id=job),
    'task visible to a business');
  perform pg_temp.check_offer(viewer,job,false,'visibility alone cannot substitute for a matching offer');
  update private.offers set capacity='BUSINESS' where user_id=viewer;
  perform pg_temp.check_offer(viewer,job,true,'matching business across the border');
  update private.markets set business_enabled=false where id='HR';
  perform pg_temp.check_offer(viewer,job,false,'business unavailable at origin');
  update private.markets set business_enabled=true where id='HR';
  update private.markets set business_enabled=false where id='RS';
  perform pg_temp.check_offer(viewer,job,false,'business unavailable at destination');
  insert into private.market_routes(worker_market,job_market,mode,capacity,service_id)
    values('HR','RS','ON_SITE','PRIVATE',service);
  update private.offers set capacity='PRIVATE' where user_id=viewer;
  perform pg_temp.check_offer(viewer,job,true,'independent private route');
  insert into private.blocks(by_user,blocked_user) values(viewer,host);
  perform pg_temp.check_offer(viewer,job,false,'viewer block');
  delete from private.blocks where by_user=viewer and blocked_user=host;

  -- Live visibility requires a proof for the publisher's current document pair.
  -- Nothing in the preselection may replace that check with a status flag.
  update private.markets set state='LIVE',terms_version='home-1',privacy_version='home-1' where id='RS';
  insert into private.legal_documents(market,language,kind,version,review_id,content,notice)
    values('RS','sr-Latn','TERMS','home-1',gen_random_uuid(),'Primer uslova',null),
      ('RS','sr-Latn','PRIVACY','home-1',gen_random_uuid(),'Primer privatnosti','Primer obaveštenja');
  insert into private.acceptances(user_id,market,language,terms_version,privacy_version,confirmed_adult)
    values(host,'RS','sr-Latn','home-1','home-1',true);
  perform pg_temp.expect((select private.fits_job(viewer,j) from private.jobs j where id=job),
    'the skill and the route still match');
  perform pg_temp.check_offer(viewer,job,false,'consent row with missing proof');
  insert into private.acceptance_proofs(user_id,market,language,terms_version,privacy_version,
    terms_digest,privacy_digest,adult_confirmed,terms_accepted,privacy_notified_at)
    select host,d.market,d.language,d.terms_version,d.privacy_version,d.terms_digest,d.privacy_digest,true,true,now()
      from private.legal_pairs d where d.market='RS' and d.language='sr-Latn'
        and d.terms_version='home-1' and d.privacy_version='home-1';
  perform pg_temp.check_offer(viewer,job,true,'verified proof and current edition');
  update private.legal_documents set withdrawn_at=clock_timestamp()
    where market='RS' and language='sr-Latn' and kind='PRIVACY' and version='home-1';
  perform pg_temp.check_offer(viewer,job,false,'withdrawal removes recommendation immediately');
  update private.markets set state='TRIAL',terms_version='trial.1',privacy_version='trial.1' where id='RS';
  perform pg_temp.check_offer(viewer,job,true,'eligible on the original trial contract');
  update private.accounts set status='CLOSING' where id=host;
  perform pg_temp.check_offer(viewer,job,false,'closing account');
end $$;
