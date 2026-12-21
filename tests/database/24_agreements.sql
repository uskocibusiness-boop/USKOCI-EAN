create function pg_temp.act(actor uuid,target uuid,action text,detail text default null,score integer default null)
returns jsonb language sql as $$
  select private.write_domain(actor,'agreements.'||action,
    jsonb_build_object('id',target,'version',(select version from private.agreements where id=target),
      'confirm',true,'detail',detail,'shareDetail',true,'score',score))
$$;
create function pg_temp.one_agreement(actor uuid,target uuid)
returns jsonb language sql as $$
  select private.read_domain(actor,'agreements.get',jsonb_build_object('id',target))
$$;
do $$
declare
  host uuid:=pg_temp.person('Jelena');
  first_person uuid:=pg_temp.person('Lidija','RS',true);
  second_person uuid:=pg_temp.person('Vukan','RS',true);
  task uuid:=pg_temp.task(host,3);
  first_g uuid:=pg_temp.pick(host,pg_temp.apply_for(first_person,task,2));
  second_g uuid:=pg_temp.pick(host,pg_temp.apply_for(second_person,task));
  a jsonb; b jsonb; first_time timestamptz;
begin
  perform pg_temp.expect(private.read_domain(host,'agreements.list','{}')#>>'{0,state}'='ACTIVE','active overview');
  perform pg_temp.expect(private.read_domain(host,'agreements.list','{"query":"lidi"}')#>>'{0,id}'=first_g::text,'search peer');
  a:=pg_temp.one_agreement(first_person,first_g);
  perform pg_temp.expect(a->>'amount'='66668' and a->>'covers'='2' and a#>>'{exactPlaces,0,note}'='Ulaz u dvorištu',
    'confirmed shares and just-in-time address');
  begin perform pg_temp.one_agreement(second_person,first_g); raise exception 'unrelated read';
    exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  begin perform pg_temp.act(host,first_g,'submit'); raise exception 'owner submitted';
    exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform pg_temp.act(first_person,first_g,'submit');
  begin perform pg_temp.act(first_person,first_g,'confirm'); raise exception 'worker accepted own result';
    exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  begin perform pg_temp.act(host,first_g,'object','  '); raise exception 'empty objection';
    exception when raise_exception then if sqlerrm<>'DETAIL_REQUIRED' then raise; end if; end;
  perform pg_temp.act(host,first_g,'object','Nedostaje druga soba');
  select problem_at into first_time from private.agreements where id=first_g;
  a:=pg_temp.one_agreement(first_person,first_g);
  b:=pg_temp.one_agreement(host,second_g);
  perform pg_temp.expect(a->>'state'='PROBLEM' and a#>>'{events,2,detail}'='Nedostaje druga soba'
    and b->>'state'='ACTIVE' and b::text not like '%Nedostaje%', 'objection stays in the pair');
  perform pg_temp.act(first_person,first_g,'submit');
  perform pg_temp.expect((select state='AWAITING' and due_at is null from private.agreements where id=first_g),
    'first objection permanently disables automatic acceptance');
  perform private.transition_agreement(null,'tick',jsonb_build_object('id',first_g));
  perform pg_temp.act(host,first_g,'object','Još jedan zid');
  perform pg_temp.expect((select problem_at=first_time from private.agreements where id=first_g),'first objection preserved');
  perform pg_temp.act(first_person,first_g,'submit');
  perform pg_temp.act(host,first_g,'confirm');
  a:=pg_temp.one_agreement(first_person,first_g);
  perform pg_temp.expect(a->>'state'='DONE' and a->>'exactPlaces' is null and a->>'mayReview'='true'
    and a->>'autoDone'='false','completion and revocation');
  a:=private.read_domain(first_person,'agreements.earnings','{"active":false}');
  perform pg_temp.expect(a#>>'{totals,0,minor}'='66668' and a#>>'{items,0,covers}'='2','individual earnings');
  perform pg_temp.act(host,first_g,'review','Odlična saradnja',5);
  a:=pg_temp.one_agreement(first_person,first_g);
  perform pg_temp.expect(a->'reviews'='[]' and private.person(first_person)->>'reviews'='0','blind first rating');
  begin perform pg_temp.act(host,first_g,'review',null,1); raise exception 'duplicate review';
    exception when raise_exception then if sqlerrm<>'ALREADY_REVIEWED' then raise; end if; end;
  perform pg_temp.act(first_person,first_g,'review',null,4);
  perform pg_temp.expect(private.person(first_person)->>'reviews'='1' and private.person(host)->>'reviews'='1'
    and private.read_domain(second_person,'agreements.reviews',jsonb_build_object('id',first_person))
      #>>'{items,0,comment}'='Odlična saradnja','mutual publication and shared reputation');
  perform pg_temp.expect((select state='FILLED' from private.jobs where id=task),'one last worker');
  perform pg_temp.act(second_person,second_g,'submit');
  perform pg_temp.act(host,second_g,'confirm');
  perform pg_temp.expect((select state='FINISHED' from private.jobs where id=task),'whole job complete');
end $$;

do $$
declare
  host uuid:=pg_temp.person('Teodora');
  worker uuid:=pg_temp.person('Boris','RS',true);
  task uuid; g uuid; b jsonb;
begin
  task:=pg_temp.task(host,1,jsonb_build_object('schedule',jsonb_build_object('kind','FIXED_WINDOW',
    'startsAt',now()+interval '7 days','endsAt',now()+interval '7 days 2 hours'),'priceBasis','HOURLY','durationMinutes',120));
  g:=pg_temp.pick(host,pg_temp.apply_for(worker,task));
  perform pg_temp.act(worker,g,'submit');
  perform pg_temp.expect((select due_at=starts_at+interval '48 hours' from private.agreements where id=g),
    'a premature submission cannot start the clock early');
  perform private.transition_agreement(null,'tick',jsonb_build_object('id',g));
  perform pg_temp.expect(pg_temp.one_agreement(worker,g)->>'state'='AWAITING','not yet due');
  perform pg_temp.act(host,g,'confirm');
  b:=private.read_domain(worker,'agreements.earnings','{"active":false}');
  perform pg_temp.expect(b#>>'{totals,0,hourlyCount}'='1' and b#>>'{totals,0,minor}'='0','hourly rate is not earnings');
  perform pg_temp.act(worker,g,'review','Po dogovoru',5);
  update private.agreements set done_at=now()-interval '337 hours' where id=g;
  perform pg_temp.expect(private.person(host)->>'reviews'='1','single rating revealed at deadline');
  begin perform pg_temp.act(host,g,'review',null,2); raise exception 'late rating';
    exception when raise_exception then if sqlerrm<>'REVIEW_CLOSED' then raise; end if; end;
  task:=pg_temp.task(host);
  g:=pg_temp.pick(host,pg_temp.apply_for(worker,task));
  perform pg_temp.act(worker,g,'submit');
  update private.agreements set due_at=now()-interval '3 hours',submitted_at=now()-interval '51 hours' where id=g;
  perform private.transition_agreement(null,'tick',jsonb_build_object('id',g));
  perform pg_temp.expect(pg_temp.one_agreement(worker,g)->>'autoDone'='true','eligible automatic completion');
  task:=pg_temp.task(host);
  g:=pg_temp.pick(host,pg_temp.apply_for(worker,task));
  perform pg_temp.act(host,g,'propose');
  begin perform pg_temp.act(host,g,'accept'); raise exception 'self-accepted cancellation';
    exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform pg_temp.act(host,g,'retract');
  perform pg_temp.act(worker,g,'propose');
  perform pg_temp.act(host,g,'decline');
  perform pg_temp.act(host,g,'object','Potreban je dogovor o obimu posla.');
  perform pg_temp.act(worker,g,'propose');
  update private.agreements set cancel_until=now()-interval '1 second' where id=g;
  perform private.transition_agreement(null,'tick',jsonb_build_object('id',g));
  perform pg_temp.expect((select state='PROBLEM' and due_at is null from private.agreements where id=g),
    'expiry restores objection');
  perform pg_temp.act(worker,g,'propose');
  perform pg_temp.act(host,g,'accept');
  perform pg_temp.expect((select state='CLOSED' and free_slots=array[1] from private.jobs where id=task),
    'cancellation returns seats without silent relisting');
  perform private.write_domain(host,'tasks.reopen',jsonb_build_object('id',task,'version',3,'confirm',true));
  perform pg_temp.expect((select private.is_open(x) from private.jobs x where id=task),'explicit relisting');
  task:=pg_temp.task(host);
  g:=pg_temp.pick(host,pg_temp.apply_for(worker,task));
  perform private.write_domain(host,'account.block',jsonb_build_object('userId',worker));
  b:=pg_temp.one_agreement(worker,g);
  perform pg_temp.expect(b->>'exactPlaces' is null and b->>'person' is null and b->>'description' is null
    and b::text not like '%Teodora%' and b::text not like '%Ulaz u dvorištu%','block revokes access within agreement');
  begin perform pg_temp.act(worker,g,'propose'); raise exception 'propose after block';
    exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform pg_temp.act(worker,g,'cancel','Privatan razlog');
  perform pg_temp.expect(pg_temp.one_agreement(host,g)::text not like '%Privatan razlog%','no contact bypass');
  perform private.write_domain(host,'account.unblock',jsonb_build_object('userId',worker));
  perform pg_temp.expect(pg_temp.one_agreement(host,g)::text not like '%Privatan razlog%','private even after unblock');
end $$;
