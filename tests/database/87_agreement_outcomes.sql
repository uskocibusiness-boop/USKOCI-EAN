-- One application covers two seats. Decisions and scores belong to its
-- participants, not to every seat or to the entire job.
create function pg_temp.decide(actor uuid,contract uuid,action text,note text default null,stars int default null)
returns jsonb language sql as $$
  select private.write_domain(actor,'agreements.'||action,jsonb_build_object('id',contract,
    'version',(select version from private.agreements where id=contract),'confirm',true,'detail',note,'score',stars))
$$;

do $$
declare
  host uuid:=pg_temp.person('Autor');
  team uuid:=pg_temp.person('Tim','RS',true);
  solo uuid:=pg_temp.person('Izvršilac','RS',true);
  substitute uuid:=pg_temp.person('Zamena','RS',true);
  task uuid; a uuid; b uuid; c uuid; row_version int;
  cancel_first boolean; snapshot jsonb; events integer; alerts integer;
begin
  foreach cancel_first in array array[true,false] loop
    task:=pg_temp.task(host,3);
    a:=pg_temp.pick(host,pg_temp.apply_for(team,task,2));
    b:=pg_temp.pick(host,pg_temp.apply_for(solo,task));
    if cancel_first then
      perform pg_temp.decide(solo,b,'cancel','Promena termina');
      perform pg_temp.expect((select state='ACTIVE' and assigned_slots=array[1,2] from private.agreements where id=a),
        'another participant cannot cancel the two-seat agreement');
    end if;
    perform pg_temp.decide(team,a,'submit');
    perform pg_temp.decide(host,a,'confirm');
    if not cancel_first then
      perform pg_temp.expect((select state='FILLED' from private.jobs where id=task),'one participant still active');
      perform pg_temp.decide(host,b,'propose','Promena termina');
      perform pg_temp.decide(solo,b,'accept');
    end if;
    perform pg_temp.expect((select state='CLOSED' and free_slots=array[3] and not private.is_open(j)
      from private.jobs j where j.id=task),'both orders keep only the vacant seat available for explicit reopening');
    perform pg_temp.expect((select count(*)=2 and count(*) filter(where state='DONE')=1
      and count(*) filter(where state='CANCELLED')=1 from private.agreements where job_id=task),
      'one agreement for each selected application');
    perform pg_temp.expect(jsonb_array_length(private.read_domain(host,'agreements.list',jsonb_build_object('taskId',task)))=2,
      'owner sees both outcomes together');
    begin perform pg_temp.decide(solo,a,'review',null,1); raise exception 'review of someone else';
    exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
    begin perform pg_temp.decide(host,b,'review',null,5); raise exception 'review after cancellation';
    exception when raise_exception then if sqlerrm<>'REVIEW_CLOSED' then raise; end if; end;
    perform pg_temp.decide(host,a,'review',null,5);
    perform pg_temp.decide(team,a,'review',null,4);
    perform pg_temp.expect((select count(*)=2 and bool_and(private.review_public(r))
      from private.reviews r where agreement_id=a),'one public review per side for a two-seat application');
    select version into row_version from private.jobs where id=task;
    if cancel_first then
      perform private.write_domain(host,'tasks.reopen',jsonb_build_object('id',task,'confirm',true,'version',row_version));
      c:=pg_temp.pick(host,pg_temp.apply_for(substitute,task));
      perform pg_temp.expect((select assigned_slots=array[3] from private.agreements where id=c),
        'replacement only occupies the cancelled seat');
      perform pg_temp.decide(substitute,c,'submit');
      perform pg_temp.decide(host,c,'confirm');
      perform pg_temp.expect((select state='FINISHED' and cardinality(free_slots)=0 from private.jobs where id=task),
        'replacement completes the whole job');
    else
      select jsonb_agg(to_jsonb(g) order by g.id) into snapshot from private.agreements g where g.job_id=task;
      select count(*) into events from private.agreement_events where agreement_id in (a,b);
      select count(*) into alerts from private.alert_events;
      update private.jobs set ends_at=now() where id=task;
      perform private.advance_work();
      perform private.advance_work();
      perform pg_temp.expect((select state='FINISHED' and version=row_version+1 and free_slots=array[3]
        from private.jobs where id=task),'mixed outcomes settle once at the deadline');
      perform pg_temp.expect((select jsonb_agg(to_jsonb(g) order by g.id)=snapshot from private.agreements g where g.job_id=task)
        and (select count(*)=events from private.agreement_events where agreement_id in (a,b))
        and (select count(*)=alerts from private.alert_events),
        'no replay of individual decisions, rating windows, events or alerts');
      begin perform private.write_domain(host,'tasks.reopen',jsonb_build_object('id',task,'confirm',true,'version',row_version+1));
        raise exception 'reopened after settlement';
      exception when raise_exception then if sqlerrm<>'CLOSED' then raise; end if; end;
    end if;
  end loop;
  task:=pg_temp.task(host);
  b:=pg_temp.pick(host,pg_temp.apply_for(solo,task));
  perform pg_temp.decide(host,b,'cancel','Promena termina');
  update private.jobs set ends_at=now() where id=task;
  perform private.advance_work();
  perform pg_temp.expect((select state='CANCELLED' and free_slots=array[1] from private.jobs where id=task),
    'all cancelled at deadline is not a completed job');

  task:=pg_temp.task(host,2);
  a:=pg_temp.pick(host,pg_temp.apply_for(team,task));
  b:=pg_temp.pick(host,pg_temp.apply_for(solo,task));
  perform pg_temp.decide(solo,b,'cancel','Promena termina');
  perform pg_temp.decide(team,a,'object','Potrebna je dopuna.');
  update private.jobs set ends_at=now() where id=task;
  perform private.advance_work();
  perform pg_temp.expect((select state='CLOSED' from private.jobs where id=task)
    and (select state='PROBLEM' from private.agreements where id=a),'an unresolved objection survives the deadline');
  perform pg_temp.decide(team,a,'submit');
  perform pg_temp.expect((select state='AWAITING' and due_at is null from private.agreements where id=a),
    'a reported problem permanently requires the owner decision');
  perform pg_temp.decide(host,a,'confirm');
  perform pg_temp.expect((select state='FINISHED' and free_slots=array[2] from private.jobs where id=task),
    'explicit confirmation after the deadline settles without another tick');
end $$;
