create function pg_temp.mask_thread(kind text,target uuid,subject uuid,peer uuid default null)
returns uuid language plpgsql as $$
declare
  staff uuid:=pg_temp.person('Kontrola');
  case_id uuid:=gen_random_uuid();
  event_id uuid:=gen_random_uuid();
  decision uuid:=gen_random_uuid();
begin
  insert into private.support_cases(id,owner_id,topic,target_kind,target_id,author_id,status)
    values(case_id,staff,'PRIVACY',kind,target,subject,'DECIDED');
  insert into private.support_events(id,case_id,version,actor_id,role,kind)
    values(event_id,case_id,1,staff,'AGENT','DECIDE');
  insert into private.support_decisions(id,case_id,event_id,operator_id,outcome,reason,explanation)
    values(decision,case_id,event_id,staff,'ACCEPTED','PRIVACY','Provera skrivanja zapisa');
  insert into private.support_measures(source_decision_id,subject_id,target_kind,target_id,basis,other_id)
    values(decision,subject,kind,target,'PRIVACY',peer);
  return decision;
end $$;

create temporary table uzorak101 (autor uuid, radnik uuid, drugi uuid, stranac uuid,
  zadatak uuid, zavrsen uuid, automatski uuid, prekinut uuid, zaseban uuid);
create function pg_temp.lista101(ko uuid) returns jsonb language plpgsql as $$
declare rezultat jsonb; sid uuid;
begin
  select id into strict sid from auth.sessions where user_id=ko;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',ko,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  rezultat:=public.uskoci_read('alerts.list','{"limit":50}');
  reset role;
  return rezultat;
end $$;
create function pg_temp.red101(ko uuid, dogovor uuid, vrsta text) returns jsonb language plpgsql as $$
declare lista jsonb:=pg_temp.lista101(ko);
begin
  return (select stavka from jsonb_array_elements(lista->'items') stavka join private.alert_events e
     on e.id=(stavka->>'id')::uuid where e.recipient_id=ko and e.cue=vrsta
     and e.data->>'agreementId'=dogovor::text limit 1);
end $$;
create function pg_temp.radnja101(ko uuid, predmet uuid, radnja text) returns void language sql as $$
  select private.write_domain(ko,'agreements.'||radnja,jsonb_build_object(
    'id',predmet,'version',(select version from private.agreements where id=predmet),
    'confirm',true,'score',5,'detail',case when radnja='cancel' then 'Privatno' end))
$$;
do $$
declare
  a uuid:=pg_temp.person('Prvi'); b uuid:=pg_temp.person('Drugi','RS',true);
  c uuid:=pg_temp.person('Treci','RS',true); d uuid:=pg_temp.person('Posmatrac');
  j uuid; k uuid; prijava uuid; g uuid; h uuid; x uuid; y uuid;
begin
  insert into auth.users(id,email_confirmed_at) select id,now() from private.accounts where id in(a,b,c,d);
  insert into auth.sessions(id,user_id) select gen_random_uuid(),id from private.accounts where id in(a,b,c,d);
  j:=pg_temp.task(a,2,'{"title":"Krečenje dečje sobe"}');
  prijava:=pg_temp.apply_for(b,j);
  g:=pg_temp.pick(a,prijava);
  y:=pg_temp.pick(a,pg_temp.apply_for(c,j));
  perform private.write_domain(a,'messages.send',jsonb_build_object('id',prijava,'text','Privatno'));
  perform private.write_domain(a,'messages.send',jsonb_build_object('id',j,'text','Poruka grupi'));
  perform pg_temp.radnja101(b,g,'submit');
  perform pg_temp.radnja101(a,g,'confirm');
  perform pg_temp.radnja101(b,g,'review');
  perform pg_temp.radnja101(a,g,'review');
  k:=pg_temp.task(a,1,'{"title":"Bojenje kuhinje"}');
  h:=pg_temp.pick(a,pg_temp.apply_for(b,k));
  perform pg_temp.radnja101(b,h,'submit');
  update private.agreements set agreed_at=now()-interval '50 hours',
    submitted_at=now()-interval '49 hours',due_at=now()-interval '1 hour' where id=h;
  perform private.transition_agreement(null,'tick',jsonb_build_object('id',h));
  k:=pg_temp.task(a,1,'{"title":"Obnova hodnika"}');
  x:=pg_temp.pick(a,pg_temp.apply_for(b,k));
  perform pg_temp.radnja101(b,x,'cancel');
  insert into pg_temp.uzorak101 values(a,b,c,d,j,g,h,x,y);
  perform set_config('request.jwt.claims','{}',true);
end $$;
-- Seconds can contain the exact fixture coordinates. Exercise both collisions.
update private.alert_events e set created_at=date_trunc('minute',now())-interval '1 minute'
  +case when e.recipient_id=u.radnik then interval '45.25483 seconds' else interval '19.8319 seconds' end
from pg_temp.uzorak101 u where e.data->>'agreementId'=u.zavrsen::text and e.cue in ('CONFIRMED','REVIEW');
create temporary table pre101 as select e.id,e.recipient_id,e.cue,
  private.alert_summary(e,'SUMMARY') as kratko,private.alert_summary(e,'TASK') as naslov,
  private.alert_summary(e,'PLACE') as mesto,private.alert_row(e) as red
from private.alert_events e cross join pg_temp.uzorak101 u
where e.recipient_id in (u.autor,u.radnik,u.drugi,u.stranac);

create temporary table prikaz101(id uuid primary key,red jsonb);
do $$
declare
  u pg_temp.uzorak101;
  ko uuid; l jsonb; n int; vrsta text; red jsonb; x uuid;
  privatno constant text:='(Privatno|Ulaz|45\.25|19\.83|Poruka grupi)';
begin
  select * into strict u from pg_temp.uzorak101;
  foreach ko in array array[u.autor,u.radnik,u.drugi,u.stranac] loop
    l:=pg_temp.lista101(ko);
    insert into pg_temp.prikaz101 select (x.stavka->>'id')::uuid,x.stavka
      from jsonb_array_elements(l->'items') as x(stavka);
    perform pg_temp.expect(not exists(select from jsonb_array_elements(l->'items') as x(stavka)
      join private.alert_events e on e.id=(x.stavka->>'id')::uuid where e.recipient_id<>ko),'izolacija naloga');
    perform pg_temp.expect((l-'items')::text !~ privatno,'bez privatnih podataka u zaglavlju liste');
  end loop;
  -- Check the timestamp against its source, then scan every other field, including nested data.
  perform pg_temp.expect(not exists(select from pg_temp.prikaz101 p left join private.alert_events e using(id)
    where p.red->'createdAt' is distinct from to_jsonb(e.created_at)
      or (p.red-'createdAt')::text ~ privatno),'bez adrese, pina i razgovora');
  perform pg_temp.expect(pg_temp.lista101(u.stranac)->'items'='[]','treće lice');
  perform pg_temp.expect(pg_temp.red101(u.drugi,u.zavrsen,'REVIEW') is null,
    'drugi učesnik istog zadatka nema uvid u tuđe ocene');
  perform pg_temp.expect(pg_temp.red101(u.radnik,u.zavrsen,'CONFIRMED')#>>'{summary,title}'='Krečenje dečje sobe',
    'potvrda izvršiocu po završetku njegovog dela');
  perform pg_temp.expect(pg_temp.red101(u.radnik,u.zavrsen,'REVIEW')#>>'{summary,title}'='Krečenje dečje sobe'
    and pg_temp.red101(u.autor,u.zavrsen,'REVIEW')#>>'{summary,title}'='Krečenje dečje sobe','ocena za obe strane');
  perform pg_temp.expect(pg_temp.red101(u.radnik,u.automatski,'AUTO_CONFIRMED')#>>'{summary,title}'='Bojenje kuhinje'
    and pg_temp.red101(u.autor,u.automatski,'AUTO_CONFIRMED')#>>'{summary,title}'='Bojenje kuhinje',
    'automatska potvrda za obe strane');
  perform pg_temp.expect(pg_temp.red101(u.drugi,u.zaseban,'SELECTION')#>>'{summary,title}'='Krečenje zidova',
    'početni izbor ostaje zaštićen po testu 36');
  -- The authenticated counterpart is a separate field. The device summaries
  -- and the rest of the original title comparison must remain identical.
  perform pg_temp.expect(not exists(select from pg_temp.pre101 p where p.red?'otherName')
    and pg_temp.red101(u.radnik,u.zavrsen,'CONFIRMED')->>'otherName'='Prvi'
    and pg_temp.red101(u.autor,u.automatski,'AUTO_CONFIRMED')->>'otherName'='Drugi'
    and pg_temp.red101(u.drugi,u.zaseban,'SELECTION')->>'otherName'='Prvi',
    'samo prijavljeni učesnik dobija ime iz svog dogovora');
  perform pg_temp.expect(not exists(select from pg_temp.pre101 a join pg_temp.prikaz101 b using(id)
    where a.red#-'{summary,title}' is distinct from (b.red-'otherName')#-'{summary,title}')
    and (select count(*)=5 and bool_and(a.cue in ('CONFIRMED','AUTO_CONFIRMED','REVIEW'))
      from pg_temp.pre101 a join pg_temp.prikaz101 b using(id) where a.red<>b.red-'otherName'),
    'menja se samo pet dozvoljenih naziva');
  perform pg_temp.expect(not exists(select from private.alert_events e join pg_temp.prikaz101 t using(id)
    join pg_temp.pre101 p using(id) where e.data->>'agreementId'=u.prekinut::text and p.red<>t.red),
    'bez promene prekinutog dogovora');
  perform pg_temp.expect(not exists(select from private.alert_events e cross join
      (values('SUMMARY'),('TASK'),('PLACE')) levels(preview)
      where e.cue in ('CONFIRMED','AUTO_CONFIRMED','REVIEW') and
        private.alert_summary(e,levels.preview)->>'title' in ('Krečenje dečje sobe','Bojenje kuhinje')),
      'učesnik na zaključanom uređaju ne dobija ime završenog zadatka');

  -- Privremeni negativni primeri automatski se poništavaju po grani.
  foreach vrsta in array array['BLOK','BLOK_DRUGI','AGREEMENT','TASK','AUTOR','RADNIK','SUSPENDED','POVUČEN'] loop
    begin
      case vrsta
        when 'BLOK' then insert into private.blocks(by_user,blocked_user) values(u.autor,u.radnik);
        when 'BLOK_DRUGI' then insert into private.blocks(by_user,blocked_user) values(u.radnik,u.autor);
        when 'AGREEMENT' then perform pg_temp.mask_thread('AGREEMENT',u.zavrsen,u.radnik,u.autor);
        when 'TASK' then perform pg_temp.mask_thread('TASK',u.zadatak,u.autor);
        when 'AUTOR' then perform pg_temp.mask_thread('PERSON',u.autor,u.autor);
        when 'RADNIK' then perform pg_temp.mask_thread('PERSON',u.radnik,u.radnik);
        when 'SUSPENDED' then update private.accounts set status='SUSPENDED' where id=u.radnik;
        when 'POVUČEN' then update private.agreements set state='CANCELLED',done_at=null where id=u.zavrsen;
      end case;
      perform pg_temp.expect((pg_temp.red101(u.autor,u.zavrsen,'REVIEW')#>>'{summary,title}')
        is distinct from 'Krečenje dečje sobe',vrsta||' autor');
      perform pg_temp.expect((pg_temp.red101(u.autor,u.zavrsen,'REVIEW')?'otherName') is not true,
        vrsta||' bez imena druge strane');
      if vrsta<>'SUSPENDED' then
        perform pg_temp.expect((pg_temp.red101(u.radnik,u.zavrsen,'CONFIRMED')#>>'{summary,title}')
          is distinct from 'Krečenje dečje sobe',vrsta||' izvršilac');
      end if;
      raise exception 'kraj_grane';
    exception when raise_exception then if sqlerrm<>'kraj_grane' then raise; end if; end;
  end loop;
  update private.reviews set hidden=true where agreement_id=u.zavrsen;
  perform pg_temp.expect((pg_temp.red101(u.autor,u.zavrsen,'REVIEW')#>>'{summary,title}')
    is distinct from 'Krečenje dečje sobe','ocena više nije vidljiva');
  perform pg_temp.expect((pg_temp.red101(u.autor,u.zavrsen,'REVIEW')?'otherName') is not true,
    'skrivena ocena ne prikazuje ime');
  foreach vrsta in array array['Krečenje u Ulici lipa','Krečenje 25 soba','Kontakt telefonom',repeat('x',101)] loop
    update private.jobs set title=vrsta where id=u.zadatak;
    perform pg_temp.expect(pg_temp.red101(u.radnik,u.zavrsen,'CONFIRMED')#>>'{summary,title}'='Krečenje zidova',
      'nesiguran naslov ostaje samo oblast');
  end loop;
  update auth.sessions set not_after=now()-interval '1 second' where user_id=u.radnik;
  begin
    perform pg_temp.lista101(u.radnik);
    raise exception 'istekla sesija dobila podatke';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
end $$;
