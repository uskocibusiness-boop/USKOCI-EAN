create function pg_temp.step(actor uuid,target uuid,action text,detail text default null)
returns jsonb language sql as $$
  select private.write_domain(actor,'agreements.'||action,
    jsonb_build_object('id',target,'version',(select version from private.agreements where id=target),
      'confirm',true,'detail',detail,'shareDetail',true))
$$;

-- Helpers in temporary schema, only synthetic state for one transaction.
create function pg_temp.remote_job(person uuid,workers int default 1) returns uuid language plpgsql as $$
declare d uuid:=gen_random_uuid(); f jsonb:='{"title":"Časovi engleskog jezika","description":"Individualna priprema za ispit.",
  "services":[{"id":"a1300000-0000-4000-8000-000000000159","label":"Časovi engleskog jezika","modes":["REMOTE"]}],
  "schedule":{"kind":"FLEXIBLE"},"priceMode":"MY_PRICE","priceBasis":"TOTAL","price":{"minor":62250,"currency":"RSD"}}';
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(d,person,'NEED','RS','READY',1,f||jsonb_build_object('people',workers));
  return (private.write_domain(person,'tasks.publish',jsonb_build_object('draftId',d,'version',1))->>'id')::uuid;
end $$;

create function pg_temp.backdate(jid uuid,instant timestamptz) returns void language plpgsql as $$
declare earliest timestamptz:=instant-interval '14 days';
begin
  update private.jobs set published_at=earliest,changed_at=instant where id=jid;
  update private.drafts set created_at=earliest-interval '1 day',updated_at=earliest
    where id=(select draft_id from private.jobs where id=jid);
  update private.applications set applied_at=earliest,updated_at=earliest+interval '1 day' where job_id=jid;
  update private.agreements set agreed_at=earliest+interval '1 day',
    submitted_at=case when state='DONE' then instant-interval '1 day' end,
    done_at=case when state='DONE' then instant end,updated_at=instant where job_id=jid;
  update private.agreement_events set created_at=instant where agreement_id in
    (select id from private.agreements where job_id=jid);
  update private.reviews set created_at=instant+interval '1 hour' where agreement_id in
    (select id from private.agreements where job_id=jid);
  update private.posts set created_at=earliest+interval '2 days' where thread_id in
    (select id from private.threads where job_id=jid);
  update private.threads set last_at=earliest+interval '2 days' where job_id=jid and last_position>0;
  update private.alert_events set created_at=instant where data->>'taskId'=jid::text;
end $$;

create function pg_temp.identity_for(person uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',person,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;

create function pg_temp.no_history(op text,ref uuid) returns boolean language plpgsql as $$
begin
  perform public.uskoci_read(op,jsonb_build_object('id',ref)); return false;
exception when raise_exception then
  if sqlerrm<>'UNAVAILABLE' then raise; end if;
  return true;
end $$;

create function pg_temp.refused(op text,body jsonb,rid uuid) returns boolean language plpgsql as $$
begin
  perform public.uskoci_commit(op,body,rid); return false;
exception when raise_exception then
  if sqlerrm not in ('UNAVAILABLE','REQUEST_REUSED','NOT_ALLOWED') then raise; end if;
  return true;
end $$;
grant execute on function pg_temp.expect(boolean,text),pg_temp.identity_for(uuid,uuid),
  pg_temp.no_history(text,uuid),pg_temp.refused(text,jsonb,uuid) to authenticated;

-- Between two simulated lifecycle transitions in one frozen transaction
-- explicitly re-arm just this synthetic job. No caller clock in the product.
create function pg_temp.next_summary_pass(jid uuid) returns jsonb language plpgsql as $$
begin
  update private.jobs set summary_review_at=null where id=jid;
  return private.prune_summaries();
end $$;

savepoint scenario;
create function pg_temp.closed_summary() returns jsonb language plpgsql as $$
declare
  a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Predavač','RS',true);
  c uuid:=pg_temp.person('Saradnik','RS',true); visitor uuid:=pg_temp.person('Posetilac');
  sa uuid:=gen_random_uuid(); sb uuid:=gen_random_uuid(); sv uuid:=gen_random_uuid();
  x uuid:=pg_temp.remote_job(a,2); appb uuid:=pg_temp.apply_for(b,x,1,'{"note":"Dostupan popodne."}');
  appc uuid:=pg_temp.apply_for(c,x); p uuid:=pg_temp.pick(a,appb); q uuid:=pg_temp.pick(a,appc);
  req uuid:=gen_random_uuid(); req2 uuid:=gen_random_uuid(); reason uuid;
  done jsonb; rate jsonb; out1 jsonb; out2 jsonb;
  before_given jsonb; before_received jsonb; before_people jsonb; after_people jsonb;
  given jsonb:=jsonb_build_object('id',a,'direction','GIVEN');
  received jsonb:=jsonb_build_object('id',b);
  cutoff timestamptz:=now()-interval '3 years'; r jsonb; op text; person uuid;
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','private.prune_summaries(integer)','execute')
    and not has_function_privilege('service_role','private.prune_summaries(integer)','execute')
    and not has_function_privilege('anon','private.prune_summaries(integer)','execute'),'no public deletion');
  perform pg_temp.expect(private.rs_three_years('2024-02-29 22:01+00')='2027-03-01 22:01+00','UTC leap boundary');
  perform pg_temp.expect(private.rs_three_years('-infinity')>now() and private.rs_three_years('infinity')>now(),
    'ignore ambiguous non-finite boundaries');
  insert into auth.users(id,email,email_confirmed_at)
    select u,u::text||'@uskoci.test',now() from unnest(array[a,b,visitor]) u;
  insert into auth.sessions(id,user_id) values(sa,a),(sb,b),(sv,visitor);
  perform private.write_domain(b,'messages.send',jsonb_build_object('id',appb,'text','Samo za privatnu probu.'));
  perform private.write_domain(c,'messages.send',jsonb_build_object('id',x,'text','Za članove grupe.'));
  insert into private.schedule_entries(user_id,agreement_id,local_date,zone,note)
    values(b,p,(cutoff at time zone 'UTC')::date,'Europe/Belgrade','Privatna beleška.');
  insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at)
    select x,1,private.question_terms(j),b,'Da li je potreban udžbenik?',cutoff-interval '1 day'
    from private.jobs j where j.id=x;
  perform pg_temp.step(b,p,'submit','Završeno po planu.');
  done:=jsonb_build_object('id',p,'version',2,'confirm',true);
  rate:=jsonb_build_object('id',p,'version',3,'confirm',true,'score',5,'detail','Pažljiva priprema.');
  set local role authenticated;
  perform pg_temp.identity_for(a,sa);
  out1:=public.uskoci_commit('agreements.confirm',done,req);
  out2:=public.uskoci_commit('agreements.review',rate,req2);
  perform pg_temp.expect(out1->>'state'='DONE' and out2->>'reviewed'='true'
    and out1=public.uskoci_commit('agreements.confirm',done,req)
    and out2=public.uskoci_commit('agreements.review',rate,req2),'original receipts');
  perform pg_temp.identity_for(b,sb);
  perform public.uskoci_commit('agreements.review',
    jsonb_build_object('id',p,'version',3,'confirm',true,'score',4,'detail','Po dogovoru.'),gen_random_uuid());
  reset role;
  perform pg_temp.step(c,q,'submit');
  perform pg_temp.step(a,q,'confirm');
  perform private.write_domain(a,'agreements.review',jsonb_build_object('id',q,'version',3,
    'score',3,'detail','Dobar rad.','confirm',true));
  perform pg_temp.backdate(x,cutoff+interval '1 microsecond');
  update private.receipts set created_at=cutoff+interval '1 hour' where user_id in (a,b);
  perform pg_temp.expect(private.prune_summaries()->>'deferred'='1','pending earlier queues');
  perform private.prune_conversations();
  perform pg_temp.expect(pg_temp.next_summary_pass(x)->>'deferred'='1' and
    exists(select from private.task_questions where job_id=x),'one microsecond before');
  update private.agreements set done_at=cutoff where job_id=x;

  set local role authenticated;
  perform pg_temp.identity_for(a,sa);
  before_given:=public.uskoci_read('agreements.reviews',given);
  before_received:=public.uskoci_read('agreements.reviews',received);
  perform pg_temp.expect(jsonb_array_length(before_given->'items')=2 and
    jsonb_array_length(before_received->'items')=1 and
    public.uskoci_read('agreements.get',jsonb_build_object('id',p))->>'state'='DONE','history before');
  reset role;
  before_people:=jsonb_build_array(private.active_person(a),private.active_person(b),private.active_person(c));
  perform pg_temp.expect(before_people#>>'{0,reviews}'='1' and before_people#>>'{1,reviews}'='1'
    and before_people#>>'{2,reviews}'='1','live ratings');
  perform pg_temp.expect(private.prune_summaries(0)->>'jobs'='0','no-op');
  r:=pg_temp.next_summary_pass(x);
  perform pg_temp.expect(r @> '{"jobs":1,"agreements":2,"reviews":3,"partial":0,"skipped":0}'
    and not exists(select from private.jobs where id=x)
    and not exists(select from private.applications where job_id=x)
    and not exists(select from private.agreements where job_id=x)
    and not exists(select from private.agreement_events where agreement_id in (p,q))
    and not exists(select from private.schedule_entries where agreement_id in (p,q))
    and not exists(select from private.task_questions where job_id=x)
    and not exists(select from private.threads where job_id=x)
    and not exists(select from private.alert_events where data->>'taskId'=x::text or data->>'agreementId' in (p::text,q::text))
    and (select count(*)=3 and bool_and(source_retired and live_source is null and private.review_public(t))
       from private.reviews t where agreement_id in (p,q)),'only detached ratings');
  perform pg_temp.expect(private.prune_summaries()='{"jobs":0,"agreements":0,"reviews":0,"releasedLinks":0,
    "partial":0,"skipped":0,"deferred":0}'::jsonb,'repeat');
  after_people:=jsonb_build_array(private.active_person(a),private.active_person(b),private.active_person(c));
  perform pg_temp.expect(before_people=after_people,'unchanged counts and averages');
  foreach person in array array[a,b,c] loop
    perform pg_temp.expect(not exists(select from private.own_records(person) o where o.kind in
      ('AGREEMENT','AGREEMENT_EVENT','APPLICATION','TASK','QUESTION','MESSAGE','SCHEDULE'))
      and (select count(*) from private.own_records(person) o where o.kind='REVIEW'
        and o.data->>'agreementId' in (p::text,q::text) and o.data->>'published'='true')
        =case person when a then 2 when b then 1 else 0 end,'new export only of own ratings');
  end loop;
  -- After a source is retired, accepting a new rating without its own
  -- real parent must still fail at the database constraint.
  begin
    insert into private.reviews(agreement_id,author_id,recipient_id,score) values(p,visitor,b,5);
    raise exception 'unexpected unattached insert';
  exception when foreign_key_violation then null;
  end;
  perform private.prune_rs_technical(64);
  perform pg_temp.expect(not exists(select from private.receipts where request_id in (req,req2)),
    'aged operation result removed');
  set local role authenticated;
  perform pg_temp.identity_for(a,sa);
  perform pg_temp.expect(public.uskoci_read('agreements.reviews',given)=before_given
    and public.uskoci_read('agreements.reviews',received)=before_received,'unchanged public review shapes');
  perform pg_temp.expect(pg_temp.no_history('agreements.get',p) and pg_temp.no_history('agreements.get',q)
    and pg_temp.no_history('tasks.get',x) and pg_temp.no_history('applications.get',appb)
    and pg_temp.no_history('messages.thread',appb) and pg_temp.no_history('messages.thread',x)
    and public.uskoci_read('agreements.list','{"active":false}')='[]'::jsonb,'owner old links');
  perform pg_temp.expect(pg_temp.refused('agreements.confirm',done,req)
    and pg_temp.refused('agreements.review',rate,req2),'spent receipts after expiry');
  perform pg_temp.expect(pg_temp.refused('agreements.review',rate,gen_random_uuid()),'no new review');
  perform pg_temp.identity_for(visitor,sv);
  perform pg_temp.expect(pg_temp.no_history('agreements.get',p) and pg_temp.no_history('tasks.get',x)
    and pg_temp.no_history('applications.get',appb),'review id is not access');
  perform pg_temp.identity_for(b,sb);
  perform pg_temp.expect(pg_temp.no_history('agreements.get',p) and pg_temp.no_history('tasks.get',x)
    and pg_temp.no_history('messages.thread',appb)
    and public.uskoci_read('agreements.earnings','{"active":false}')->'items'='[]'::jsonb,'worker old links');
  perform pg_temp.expect(pg_temp.refused('support.create',jsonb_build_object('topic','REPORT','agreementId',p,
    'text','Provera prethodne saradnje.'),gen_random_uuid()),'cannot reconstruct agreement through support');
  r:=public.uskoci_commit('support.create',jsonb_build_object('topic','REPORT','reviewId',p,
    'authorId',a,'text','Molim proverite ovu ocenu.'),gen_random_uuid());
  reset role;
  perform pg_temp.expect(exists(select from private.support_cases z where z.owner_id=b and z.author_id=a
    and z.target_kind='REVIEW' and z.target_id=p and z.target_excerpt='5/5 Pažljiva priprema.'
    and private.support_current(z)) and not exists(select from private.agreements where id=p),'single review dispute');
  update private.reviews set hidden=true where agreement_id=p and author_id=a;
  perform pg_temp.expect((private.active_person(b)->>'reviews')::int=0
    and private.active_person(a)->>'reviews'='1' and private.active_person(c)->>'reviews'='1'
    and private.read_domain(a,'agreements.reviews',received)->'items'='[]'::jsonb,'single hiding is isolated');
  return jsonb_build_object('agreements',2,'ratings',3,'unchangedPublicLists',true,
    'preservedAverages',true,'supportChallenge',true,'foreignKey',true,'reportsDoNotRestoreHistory',true,
    'oldLinksDenied',true);
end $$;
select pg_temp.closed_summary();
rollback to savepoint scenario;
release savepoint scenario;

savepoint scenario;
create function pg_temp.released_summary() returns jsonb language plpgsql as $$
declare
  a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Prvi','RS',true);
  c uuid:=pg_temp.person('Drugi','RS',true);
  x uuid:=pg_temp.remote_job(a); p uuid:=pg_temp.pick(a,pg_temp.apply_for(b,x));
  at_site uuid:=pg_temp.task(a); site_ag uuid:=pg_temp.pick(a,pg_temp.apply_for(c,at_site));
  still_open uuid:=pg_temp.remote_job(a,2); first_done uuid:=pg_temp.pick(a,pg_temp.apply_for(b,still_open));
  second_active uuid:=pg_temp.pick(a,pg_temp.apply_for(c,still_open));
  at_cutoff timestamptz:=now()-interval '3 years'; old timestamptz:=now()-interval '5 years';
  clos uuid; ticket uuid; question uuid; r jsonb; count_pages int:=0; file_rows int;
begin
  perform pg_temp.step(b,p,'submit');
  perform pg_temp.step(a,p,'confirm');
  perform private.write_domain(a,'agreements.review',jsonb_build_object('id',p,'version',3,
    'score',5,'detail','Jasno objašnjenje.','confirm',true));
  update private.reviews set hidden=true where agreement_id=p;
  perform pg_temp.step(c,site_ag,'submit');
  perform pg_temp.step(a,site_ag,'confirm');
  perform pg_temp.step(b,first_done,'submit');
  perform pg_temp.step(a,first_done,'confirm');
  perform pg_temp.backdate(x,old);
  perform pg_temp.backdate(at_site,old);
  perform pg_temp.backdate(still_open,old);
  select count(*) into file_rows from private.job_points where job_id=at_site;
  perform pg_temp.expect(file_rows>0 and pg_temp.next_summary_pass(x)->>'jobs'='0','transcript queue must run first');
  perform private.prune_conversations();
  perform pg_temp.expect((select not private.rs_summary_due(j) from private.jobs j where id=at_site)
    and (select private.rs_summary_due(j) from private.jobs j where id=x)
    and (select not private.rs_summary_due(j) from private.jobs j where id=still_open),'pin and unfinished job stay');
  insert into private.account_closures(user_id,requested_at,scrubbed_at,completed_at)
    values(b,old,old+interval '1 day',old+interval '2 days') returning id into clos;
  insert into private.dispute_holds(closure_id,agreement_id,placed_at) values(clos,p,old);
  perform pg_temp.expect(pg_temp.next_summary_pass(x)->>'jobs'='0','active hold');
  update private.dispute_holds set released_at=at_cutoff+interval '1 microsecond',release_reference=gen_random_uuid()
    where closure_id=clos;
  perform pg_temp.expect(pg_temp.next_summary_pass(x)->>'jobs'='0','three years from release not elapsed');
  update private.dispute_holds set released_at=at_cutoff where closure_id=clos;
  insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id)
    values(a,'REPORT','AGREEMENT',p,b) returning id into ticket;
  perform pg_temp.expect(pg_temp.next_summary_pass(x)->>'jobs'='0','open report');
  update private.support_cases set status='CLOSED',target_excerpt='Privremeno izdvojen prikaz.' where id=ticket;
  perform pg_temp.expect(pg_temp.next_summary_pass(x)->>'jobs'='0','still holds evidence');
  update private.support_cases set target_excerpt=null where id=ticket;
  insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at)
    select j.id,1,private.question_terms(j),b,'Kontrolno pitanje '||i||'?',old-i*interval '1 second'
    from private.jobs j cross join generate_series(1,70) i where j.id=x;
  select id into question from private.task_questions where job_id=x limit 1;
  insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id)
    values(a,'REPORT','QUESTION',question,b);
  perform pg_temp.expect(pg_temp.next_summary_pass(x)->>'jobs'='0','reported question');
  update private.support_cases set status='CLOSED' where target_id=question;
  insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id)
    values(b,'REPORT','REVIEW',p,a);
  perform pg_temp.expect(pg_temp.next_summary_pass(x)->>'jobs'='0','unresolved challenge');
  update private.support_cases set status='CLOSED' where target_kind='REVIEW' and target_id=p;
  insert into private.alert_events(recipient_id,kind,data,dedupe_key,created_at)
    select a,'TASK_MATCH',jsonb_build_object('taskId',x),'proba:'||i,old from generate_series(1,270) i;
  insert into private.alert_events(recipient_id,kind,data,dedupe_key,created_at)
    values(b,'REMINDER',jsonb_build_object('agreementId',p),'proba:podsetnik',old);
  update private.jobs set summary_review_at=null where id=x;
  for i in 1..3 loop
    r:=private.prune_summaries(1);
    count_pages:=count_pages+1;
    if i<3 then
      perform pg_temp.expect(r->>'partial'='1' and r->>'jobs'='0'
        and exists(select from private.dispute_holds where agreement_id=p)
        and exists(select from private.agreement_events where agreement_id=p)
        and exists(select from private.reviews where live_source=p and hidden),'intact evidence through early pages');
    end if;
  end loop;
  perform pg_temp.expect(r @> '{"jobs":1,"agreements":1,"releasedLinks":1,"reviews":1,"partial":0}'
    and exists(select from private.account_closures where id=clos)
    and not exists(select from private.dispute_holds where agreement_id=p)
    and exists(select from private.support_cases where id=ticket and status='CLOSED')
    and not exists(select from private.alert_events where data->>'taskId'=x::text or data->>'agreementId'=p::text)
    and not exists(select from private.task_questions where job_id=x)
    and exists(select from private.reviews v where v.agreement_id=p and source_retired and not private.review_public(v))
    and (select count(*)=file_rows from private.job_points where job_id=at_site)
    and exists(select from private.agreements where id=site_ag)
    and (select count(*)=2 from private.agreements where job_id=still_open),'release only the old link');
  return jsonb_build_object('oneMicrosecondEarly',true,'releaseAfterThreeYears',true,'supportPreserved',true,
    'questions',70,'pages',count_pages,'hiddenRatingRemainsHidden',true,'locationSkipped',true,'activeGroupSkipped',true);
end $$;
select pg_temp.released_summary();
rollback to savepoint scenario;
release savepoint scenario;

savepoint scenario;
create function pg_temp.whole_terminal_job() returns jsonb language plpgsql as $$
declare
  a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Prvi','RS',true);
  c uuid:=pg_temp.person('Drugi','RS',true);
  j uuid:=pg_temp.remote_job(a,2); p uuid:=pg_temp.pick(a,pg_temp.apply_for(b,j));
  q uuid:=pg_temp.pick(a,pg_temp.apply_for(c,j));
  cutoff timestamptz:=now()-interval '3 years';
  old timestamptz:=now()-interval '5 years'; r jsonb;
begin
  perform pg_temp.step(b,p,'submit');
  perform pg_temp.step(a,p,'confirm');
  perform pg_temp.step(a,q,'propose','Promena plana.');
  perform pg_temp.step(c,q,'accept');
  perform pg_temp.backdate(j,old);
  perform private.prune_conversations();
  perform pg_temp.expect((select state='CLOSED' from private.jobs where id=j)
    and pg_temp.next_summary_pass(j)->>'jobs'='0','old but still reopenable');
  update private.jobs set ends_at=now()-interval '1 day' where id=j;
  perform private.advance_work();
  update private.agreement_events set created_at=cutoff+interval '1 microsecond'
    where agreement_id=q and kind='CANCEL_ACCEPTED';
  perform private.prune_conversations();
  perform pg_temp.expect((select private.rs_job_end(x)=cutoff+interval '1 microsecond' from private.jobs x where id=j)
    and pg_temp.next_summary_pass(j)->>'jobs'='0','last event newer than earlier completion');
  update private.agreement_events set created_at=cutoff where agreement_id=q and kind='CANCEL_ACCEPTED';
  perform pg_temp.expect((select private.rs_summary_due(x) from private.jobs x where id=j),'eligible');
  -- A synthetically inconsistent old FK target must never become a public review.
  insert into private.reviews(agreement_id,author_id,recipient_id,score) values(q,a,c,5);
  perform pg_temp.expect(pg_temp.next_summary_pass(j)->>'jobs'='0'
    and not exists(select from private.reviews v where v.agreement_id=q and private.review_public(v)),
    'cancelled item does not validate a rating');
  delete from private.reviews where agreement_id=q;
  insert into private.reviews(agreement_id,author_id,recipient_id,score) values(p,a,c,5);
  perform pg_temp.expect(pg_temp.next_summary_pass(j)->>'jobs'='0'
    and exists(select from private.reviews v where v.agreement_id=p and not v.source_retired),'wrong pair');
  delete from private.reviews where agreement_id=p;
  r:=pg_temp.next_summary_pass(j);
  perform pg_temp.expect(r @> '{"jobs":1,"agreements":2,"reviews":0}'
    and not exists(select from private.agreement_events where agreement_id in (p,q))
    and not exists(select from private.jobs where id=j),'no duplicate terminal state');
  return '{"reopenableJobExcluded":true,"lastEventUsed":true,"invalidRatingsNotDetached":2,"noReviewsRequired":true}'::jsonb;
end $$;
select pg_temp.whole_terminal_job();
rollback to savepoint scenario;
release savepoint scenario;

savepoint scenario;
-- The location queue owns exact points. Do not skip it for an older job.
create function pg_temp.integrated() returns jsonb language plpgsql as $$
declare
  a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Izvršilac','RS',true);
  c uuid:=pg_temp.person('Još jedan','RS',true);
  x uuid:=pg_temp.task(a); p uuid:=pg_temp.pick(a,pg_temp.apply_for(b,x));
  z uuid:=pg_temp.task(a); q uuid:=pg_temp.pick(a,pg_temp.apply_for(c,z));
  cutoff timestamptz:=now()-interval '3 years'; r jsonb; before int;
begin
  perform pg_temp.step(b,p,'submit');
  perform pg_temp.step(a,p,'confirm');
  perform pg_temp.step(c,q,'submit');
  perform pg_temp.step(a,q,'confirm');
  perform private.write_domain(a,'agreements.review',jsonb_build_object('id',p,'version',3,
    'score',4,'detail','Urađeno na vreme.','confirm',true));
  perform pg_temp.backdate(x,cutoff);
  perform pg_temp.backdate(z,cutoff+interval '1 microsecond');
  perform private.prune_conversations();
  perform pg_temp.expect(private.prune_summaries()->>'jobs'='0' and
    (select count(*)=2 from private.jobs where id in (x,z)),'must wait for 104');
  perform private.prune_locations(40);
  perform pg_temp.expect(not exists(select from private.job_points where job_id=x)
    and exists(select from private.job_points where job_id=z and exact_point is null and archived_point is not null)
    and (select private.rs_summary_due(j) from private.jobs j where id=x),'104 stops at correct cutoff');
  r:=pg_temp.next_summary_pass(x);
  perform pg_temp.expect(r @> '{"jobs":1,"agreements":1,"reviews":1}'
    and not exists(select from private.jobs where id=x)
    and exists(select from private.agreements where id=q)
    and exists(select from private.reviews y where y.agreement_id=p and private.review_public(y))
    and (private.active_person(b)->>'rating')::numeric=4,'public ratings on old site job');
  return '{"waitedForLocationQueue":true,"omittedRecentJob":true,"ratingPreserved":true}'::jsonb;
end $$;
select pg_temp.integrated();
rollback to savepoint scenario;
release savepoint scenario;
