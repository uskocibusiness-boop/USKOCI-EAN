-- A stale consent must not leak a card, a cursor, a count, or a pin.
create function pg_temp.lookup(viewer uuid, job uuid, expected int, reason text)
returns void language plpgsql as $$
declare reply jsonb; detail boolean;
begin
  select private.visible_job(viewer,j) into detail from private.jobs j where j.id=job;
  reply:=private.discover(viewer,jsonb_build_object('ids',array[job]));
  perform pg_temp.expect(detail=(expected=1) and (reply->>'total')::int=expected and
    (reply->>'onSite')::int=expected and jsonb_array_length(reply->'items')=expected and
    jsonb_array_length(reply->'pins')=expected and reply->>'next' is null
    and (expected=1 or strpos(reply::text,job::text)=0),reason);
end $$;
do $$
declare
  poster uuid:=pg_temp.person('Olga');
  visitor uuid:=pg_temp.person('Maja');
  job uuid:=pg_temp.task(poster);
begin
  perform pg_temp.lookup(visitor,job,1,'trial');
  insert into private.legal_documents(market,language,kind,version,review_id,content,notice)
    select 'RS',lang,k,'v12',gen_random_uuid(),k||lang,case when k='PRIVACY' then 'Example' end
      from unnest(array['sr-Latn','en']) lang cross join unnest(array['TERMS','PRIVACY']) k;
  update private.markets set state='LIVE',terms_version='v12',privacy_version='v12' where id='RS';
  insert into private.acceptances(user_id,market,language,terms_version,privacy_version,confirmed_adult)
    select u,'RS','sr-Latn','v12','v12',true from unnest(array[poster,visitor]) u;
  insert into private.acceptance_proofs(user_id,market,language,terms_version,privacy_version,
      terms_digest,privacy_digest,adult_confirmed,terms_accepted,privacy_notified_at)
    select u,d.market,d.language,d.terms_version,d.privacy_version,d.terms_digest,d.privacy_digest,true,true,now()
    from private.legal_pairs d cross join unnest(array[poster,visitor]) u where d.market='RS';
  perform pg_temp.lookup(visitor,job,1,'two translations do not duplicate a pin');
  delete from private.acceptance_proofs where user_id=poster and language='en';
  update private.acceptance_proofs set terms_digest=repeat('d',64) where user_id=poster;
  perform pg_temp.lookup(visitor,job,0,'invalid document evidence');
  update private.acceptance_proofs v set terms_digest=d.terms_digest from private.legal_pairs d
      where v.user_id=poster and v.market=d.market and v.language=d.language;
  perform pg_temp.lookup(visitor,job,1,'valid remaining edition');
  update private.legal_documents set withdrawn_at=now() where market='RS' and language='sr-Latn' and kind='TERMS';
  perform pg_temp.expect(private.allowed(visitor) and not private.allowed(poster),'different proof still valid');
  perform pg_temp.lookup(visitor,job,0,'withdrawn publisher translation');
  delete from private.acceptance_proofs where user_id=poster;
  perform pg_temp.lookup(visitor,job,0,'no evidence');
end $$;
