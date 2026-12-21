-- Run through scripts/local/contracts.py with fixture 00 inside its rollback.
-- Synthetic Edge begin/reserve/finish with simulated Gemini metering, using the same plans as the pure TS
-- and concurrency tests. No model, live account, email or network required.
create function pg_temp.ready_interview(member_id uuid, kind text, words text, facts jsonb)
returns uuid language plpgsql as $$
declare
  sid uuid := gen_random_uuid();
  draft uuid := gen_random_uuid();
  rid uuid := gen_random_uuid();
  packet jsonb := jsonb_build_object('requestId',rid,'draftId',draft,'version',0,'role',kind,'text',words);
  result jsonb := jsonb_build_object('status','READY','missing','[]'::jsonb,'source','GEMINI',
    'usage','{"promptTokenCount":201,"candidatesTokenCount":104,"thoughtsTokenCount":4,"totalTokenCount":309}'::jsonb,
    'reply','Proverite podatke.','facts',facts);
  receipt jsonb;
  points jsonb := '[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true}]';
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(member_id,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,member_id,now());
  receipt:=public.uskoci_interview_step(member_id,sid,'begin',packet);
  perform pg_temp.expect(receipt->>'state'='ACQUIRED' and receipt->>'role'=kind
    and receipt->>'text'=words and receipt->>'currency'='RSD' and receipt->'history'='[]'::jsonb
    and jsonb_array_length(receipt#>'{catalog,nodes}')>300,'authenticated interview opens with the current catalogue');
  receipt:=public.uskoci_interview_step(member_id,sid,'reserve',packet||'{"model":"gemini-fixture","reserve":1800}');
  perform pg_temp.expect(receipt->'allowed'='true'::jsonb,'one metered Gemini reservation is required');
  receipt:=public.uskoci_interview_step(member_id,sid,'finish',packet||jsonb_build_object('result',result));
  perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,stage}'='READY'
    and receipt#>>'{draft,version}'='1' and receipt#>'{draft,facts,services}'=facts->'services',
    'completed interview retains the unresolved service proposals');
  receipt:=public.uskoci_interview_step(member_id,sid,'begin',packet);
  perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,version}'='1'
    and jsonb_array_length(receipt#>'{draft,turns}')=1 and (
      select count(*)=1 and bool_and(reserved=1800 and charged=309 and metering=result->'usage')
        from private.model_usage where user_id=member_id and request_id=rid
    ),'an exact retry does not spend, append or increment the draft');
  if kind='WORKER' then
    points:=points||'[{"placeId":"gn:792680","latitude":44.8176,"longitude":20.4633,"confirmed":true}]'::jsonb;
  end if;
  perform private.write_domain(member_id,'drafts.points',jsonb_build_object('id',draft,'version',1,'points',points));
  return draft;
end $$;

do $$
declare
  owner_id uuid;
  worker uuid;
  job_draft uuid;
  work_draft uuid;
  title text;
  plan jsonb;
  profile jsonb;
  job jsonb;
  profile_first boolean;
  prior bigint;
  job_id uuid;
  actual private.jobs;
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1800,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  foreach profile_first in array array[true,false] loop
    owner_id:=pg_temp.person('Mina');
    worker:=pg_temp.person('Marko');
    title:=case when profile_first then 'Popravka dronova' else 'Popravka mikroskopa' end;
    plan:=jsonb_build_object('id',null,'label',title,'modes','["ON_SITE"]'::jsonb,
      'proposedAt',(select version from private.catalog_state where singleton),
      'parentId','a1300000-0000-4000-8000-000000000188',
      'path',jsonb_build_array(jsonb_build_object('kind','SERVICE','label',title)));
    select count(*) into prior from private.service_names where name_key=private.service_key(title);
    job_draft:=pg_temp.ready_interview(owner_id,'NEED',title||' u Novom Sadu, fleksibilno, 5000 RSD.',
      jsonb_build_object('services',jsonb_build_array(plan),'title',title,'description',title,'people',1,
      'priceMode','MY_PRICE','priceBasis','TOTAL','price','{"minor":500000,"currency":"RSD"}'::jsonb,
      'schedule','{"kind":"FLEXIBLE"}'::jsonb,'locations','["Novi Sad"]'::jsonb));
    work_draft:=pg_temp.ready_interview(worker,'WORKER',
      title||' u Novom Sadu i Beogradu do 25 km i izrada veb sajtova na daljinu, privatno.',
      jsonb_build_object('services',jsonb_build_array(plan||'{"capacity":"PRIVATE"}'::jsonb,
        '{"id":"a1300000-0000-4000-8000-000000000200","label":"Izrada veb-sajtova","modes":["REMOTE"],"capacity":"PRIVATE"}'::jsonb),
        'radiusKm',25,'areas','["Novi Sad","Beograd"]'::jsonb));
    perform pg_temp.expect((select count(*) from private.service_names where name_key=private.service_key(title))=prior,
      'a proposal alone never changes the shared catalogue');
    profile:=jsonb_build_object('draftId',work_draft,'version',2,'profileVersion',0);
    job:=jsonb_build_object('draftId',job_draft,'version',2);
    if profile_first then perform private.write_domain(worker,'work.accept',profile); end if;
    job_id:=(private.write_domain(owner_id,'tasks.publish',job)->>'id')::uuid;
    if not profile_first then perform private.write_domain(worker,'work.accept',profile); end if;
    select * into strict actual from private.jobs j where j.id=job_id;
    perform pg_temp.expect((select count(*) from private.service_names where name_key=private.service_key(title))=1
      and exists(select from private.offers o where o.user_id=worker and o.service_id=actual.service_id and o.mode='ON_SITE')
      and exists(select from private.offers o where o.user_id=worker and o.service_id='a1300000-0000-4000-8000-000000000200' and o.mode='REMOTE')
      and (select count(*) from private.work_areas a where a.user_id=worker)=2
      and private.fits_job(worker,actual),'same stable service and match in either acceptance order, without losing the second offer or city');
    if profile_first then
      perform pg_temp.expect(exists(select from private.publication_matches m where m.job_id=actual.id and m.user_id=worker),
        'an existing matching provider is eligible for publication alerts');
    end if;
  end loop;
end $$;
