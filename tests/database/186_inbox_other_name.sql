-- Isključivo lokalni test u okviru transakcije iz 00_fixture.sql sa završnim ROLLBACK.
-- Kao u probama 94, 115 i 155 svi učesnici i sesije pripadaju ovom uzorku.
create function pg_temp.inbox186(viewer uuid, sid uuid)
returns jsonb language plpgsql as $$
declare
  page jsonb;
begin
  perform set_config('request.jwt.claims',jsonb_build_object(
    'sub',viewer,'session_id',sid,'role','authenticated',
    'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  page:=public.uskoci_read('alerts.list','{"limit":50}');
  reset role;
  perform pg_temp.expect(auth.uid()=viewer and jsonb_typeof(page->'items')='array',
    'spisak pripada izabranom probnom učesniku');

  -- Polje pripada samo redu u aplikaciji. Isti primalac proverava i prikaze za uređaj.
  perform pg_temp.expect(not exists(
    select from private.alert_events e
    cross join (values ('SUMMARY'),('TASK'),('PLACE'),('INBOX')) as p(mode)
    where e.recipient_id=viewer and (
      private.alert_summary(e,p.mode)?'otherName'
      or private.alert_summary(e,p.mode)::text ~ '(Sanja|Miloš|Zora|Tamara)')),
    'nijedan sažetak ne sadrži ime druge strane');
  perform pg_temp.expect(not exists(
    select from jsonb_array_elements(page->'items') x(item) where (x.item->'summary')?'otherName'),
    'nema imena u ugnežđenom sažetku');
  return page->'items';
end $$;

-- Izbor reda preko identiteta događaja važi i kada se redosled obaveštenja promeni.
create function pg_temp.row186(items jsonb, event_kind text, event_cue text, object_key text, ref uuid)
returns jsonb language plpgsql as $$
declare entry jsonb;
begin
  select x.item into strict entry
    from jsonb_array_elements(items) x(item)
    join private.alert_events e on e.id=(x.item->>'id')::uuid
   where e.recipient_id=auth.uid() and e.kind=event_kind and e.cue=event_cue
     and e.data->>object_key=ref::text;
  perform pg_temp.expect(entry->>'kind'=event_kind and entry#>>'{summary,cue}'=event_cue,
    'isti događaj i oznaka u odgovoru');
  return entry;
end $$;

create function pg_temp.action186(who uuid, deal uuid, action_name text)
returns void language sql as $$
  select private.write_domain(who,'agreements.'||action_name,jsonb_build_object(
    'id',deal,'version',(select g.version from private.agreements g where g.id=deal),
    'confirm',true,'score',5))
$$;

do $test$
declare
  host uuid:=pg_temp.person('Sanja');
  first_worker uuid:=pg_temp.person('Miloš','RS',true);
  second_worker uuid:=pg_temp.person('Zora','RS',true);
  unavailable uuid:=pg_temp.person('Tamara','RS',true);
  hs uuid:=gen_random_uuid();
  ws uuid:=gen_random_uuid();
  job uuid:=pg_temp.task(host,2);
  qid uuid; first_app uuid; second_app uuid; first_deal uuid; second_deal uuid;
  other_job uuid; hidden_app uuid; hidden_job_app uuid;
  items jsonb; entry jsonb; peer text;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous)
    values(host,now(),false),(first_worker,now(),false);
  insert into auth.sessions(id,user_id,created_at)
    values(hs,host,now()),(ws,first_worker,now());

  -- Kao u 122_agreement_history pripremamo pitanje bez poziva modelu.
  -- Ista osoba ima vidljivo ime u svojoj prijavi i skriveno autorstvo pitanja.
  insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at)
    select j.id,j.version,private.question_terms(j),first_worker,'Da li ima lifta?',now()
      from private.jobs j where j.id=job returning id into strict qid;
  perform private.notify(host,'QUESTION',jsonb_build_object('taskId',job,'questionId',qid,
    'actorId',first_worker),'question:'||qid);
  first_app:=pg_temp.apply_for(first_worker,job);
  second_app:=pg_temp.apply_for(second_worker,job);
  items:=pg_temp.inbox186(host,hs);
  entry:=pg_temp.row186(items,'QUESTION','QUESTION','questionId',qid);
  perform pg_temp.expect(not (entry?'otherName') and position('Miloš' in entry::text)=0
    and position(first_worker::text in entry::text)=0,'pitanje ostaje anonimno i za vlasnika');
  peer:=private.read_domain(host,'applications.get',jsonb_build_object('id',first_app))#>>'{worker,name}';
  perform pg_temp.expect(peer='Miloš' and
    pg_temp.row186(items,'APPLICATION','APPLICATION','applicationId',first_app)->>'otherName'=peer,
    'prva prijava prikazuje isto ime kao njen detalj');
  peer:=private.read_domain(host,'applications.get',jsonb_build_object('id',second_app))#>>'{worker,name}';
  perform pg_temp.expect(peer='Zora' and
    pg_temp.row186(items,'APPLICATION','APPLICATION','applicationId',second_app)->>'otherName'=peer,
    'druga prijava istog zadatka prikazuje drugu osobu');

  first_deal:=pg_temp.pick(host,first_app);
  second_deal:=pg_temp.pick(host,second_app);
  -- The same task has a private thread and a group. Only the first has a counterpart.
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',first_app,'text','Kada stižete?'));
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',job,'text','Vidimo se sutra.'));
  items:=pg_temp.inbox186(first_worker,ws);
  perform pg_temp.expect((select count(*)=2 and count(*) filter (where t.application_id=first_app
      and x.item->>'otherName'='Sanja')=1 and count(*) filter (where t.application_id is null
      and not (x.item?'otherName'))=1
    from jsonb_array_elements(items) x(item)
      join private.alert_events e on e.id=(x.item->>'id')::uuid
      join private.threads t on t.id=(e.data->>'threadId')::uuid
    where e.kind='MESSAGE' and t.job_id=job),'samo privatna nit ima jednoznačnu drugu stranu');
  perform private.notify(first_worker,'REMINDER',jsonb_build_object(
    'agreementId',first_deal,'expiresAt',now()+interval '1 hour'),'reminder:'||first_deal);
  items:=pg_temp.inbox186(first_worker,ws);
  entry:=pg_temp.row186(items,'REMINDER','REMINDER','agreementId',first_deal);
  perform pg_temp.expect(entry->>'otherName'='Sanja','podsetnik upućuje na isti dogovor');
  perform pg_temp.action186(first_worker,first_deal,'submit');
  perform pg_temp.action186(second_worker,second_deal,'submit');
  items:=pg_temp.inbox186(host,hs);
  peer:=private.read_domain(host,'agreements.get',jsonb_build_object('id',first_deal))#>>'{person,name}';
  perform pg_temp.expect(peer='Miloš' and
    pg_temp.row186(items,'AGREEMENT','SUBMITTED','agreementId',first_deal)->>'otherName'=peer,
    'prva predaja odgovara prvom dogovoru');
  peer:=private.read_domain(host,'agreements.get',jsonb_build_object('id',second_deal))#>>'{person,name}';
  perform pg_temp.expect(peer='Zora' and
    pg_temp.row186(items,'AGREEMENT','SUBMITTED','agreementId',second_deal)->>'otherName'=peer,
    'druga predaja odgovara drugom dogovoru na istom zadatku');

  perform pg_temp.action186(host,first_deal,'confirm');
  perform pg_temp.action186(first_worker,first_deal,'review');
  perform pg_temp.expect(not exists(select from private.alert_events e where e.kind='REVIEW'
    and e.data->>'agreementId'=first_deal::text),'jedna još skrivena ocena ne proizvodi obaveštenje');
  perform pg_temp.action186(host,first_deal,'review');
  -- Obe strane dobijaju REVIEW za isti dogovor, bez zaključka ko je poslednji ocenio.
  items:=pg_temp.inbox186(host,hs);
  perform pg_temp.expect(pg_temp.row186(items,'REVIEW','REVIEW','agreementId',first_deal)->>'otherName'='Miloš',
    'naručilac vidi drugu stranu, i kada je sam ostavio poslednju ocenu');
  items:=pg_temp.inbox186(first_worker,ws);
  perform pg_temp.expect(pg_temp.row186(items,'REVIEW','REVIEW','agreementId',first_deal)->>'otherName'='Sanja',
    'izvršilac vidi drugu stranu istog dogovora');

  -- Dva različita neutralna ishoda iz istog probnog prelaza kao u 94_application_outcomes.
  other_job:=pg_temp.task(host);
  hidden_app:=pg_temp.apply_for(unavailable,other_job);
  hidden_job_app:=pg_temp.apply_for(first_worker,pg_temp.task(unavailable));
  update private.accounts set status='SUSPENDED' where id=unavailable;
  items:=pg_temp.inbox186(host,hs);
  entry:=pg_temp.row186(items,'APPLICATION','APPLICATION_UNAVAILABLE','applicationId',hidden_app);
  perform pg_temp.expect(not (entry?'otherName') and position('Tamara' in entry::text)=0,
    'nedostupna prijava nema ime');
  items:=pg_temp.inbox186(first_worker,ws);
  entry:=pg_temp.row186(items,'APPLICATION','TASK_UNAVAILABLE','applicationId',hidden_job_app);
  perform pg_temp.expect(not (entry?'otherName') and position('Tamara' in entry::text)=0,
    'nedostupan zadatak nema ime');
  perform set_config('request.jwt.claims','{}',true);
end $test$;
