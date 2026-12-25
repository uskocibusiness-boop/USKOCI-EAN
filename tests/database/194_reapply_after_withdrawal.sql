-- Migration 176. Run after 00_fixture.sql in the same rollback-only transaction.
-- Only the applicant's own withdrawal releases the next submission.
create function pg_temp.check_current_offer(who uuid,listing uuid,expected_id uuid,expected_state text)
returns void language plpgsql as $$
declare detail jsonb; card jsonb;
begin
  detail:=private.read_domain(who,'tasks.get',jsonb_build_object('id',listing));
  select private.job_card(who,j) into strict card from private.jobs j where j.id=listing;
  perform pg_temp.expect(detail @> jsonb_build_object('applicationId',expected_id,'applied',expected_state)
    and card @> jsonb_build_object('applied',expected_state),
    'task detail and card agree, including explicit nulls for a fresh submission');
end $$;

create function pg_temp.reject_offer(who uuid,listing uuid,qty int,props jsonb,expected text)
returns void language plpgsql as $$
begin
  perform pg_temp.apply_for(who,listing,qty,props);
  raise exception 'unexpected application success, expected %',expected;
exception when raise_exception then if sqlerrm<>expected then raise; end if;
end $$;

do $$
declare
  host uuid:=pg_temp.person('Milica');
  worker uuid:=pg_temp.person('Iva','RS',true);
  job uuid:=pg_temp.task(host,3,'{"priceMode":"OFFERS"}');
  task_ref jsonb:=jsonb_build_object('taskId',job);
  old_id uuid:=pg_temp.apply_for(worker,job,1,'{"amount":120000,"capacity":"PRIVATE","note":"Prva ponuda"}');
  old_ref jsonb:=jsonb_build_object('id',old_id);
  fresh_id uuid; fresh_ref jsonb; deal uuid;
  old_notice private.alert_events; withdrawal private.alert_events; fresh_notice private.alert_events;
  history jsonb; page jsonb; trace jsonb; reader uuid;
begin
  perform pg_temp.check_current_offer(worker,job,old_id,'PENDING');
  perform pg_temp.reject_offer(worker,job,1,'{"amount":130000}','ALREADY_APPLIED');
  perform private.write_domain(host,'messages.send',old_ref||'{"text":"Prvi razgovor"}');
  perform private.write_domain(worker,'messages.send',old_ref||'{"text":"Prvi odgovor"}');
  select * into strict old_notice from private.alert_events e where e.recipient_id=host
    and e.kind='OFFER' and e.data->>'applicationId'=old_id::text;

  perform private.write_domain(worker,'applications.withdraw',old_ref||'{"version":1}');
  perform pg_temp.check_current_offer(worker,job,null,null);
  perform pg_temp.expect(private.read_domain(host,'tasks.get',jsonb_build_object('id',job))
    @> '{"free":3,"pending":0}', 'a withdrawn proposal consumes no slot or pending count');
  select * into strict withdrawal from private.alert_events e where e.recipient_id=host
    and e.cue='WITHDRAWN' and e.data->>'applicationId'=old_id::text;
  perform pg_temp.expect(private.alert_push_relevant(withdrawal),
    'a withdrawal is relevant until the applicant submits again');
  select to_jsonb(a) into strict history from private.applications a where a.id=old_id;

  fresh_id:=pg_temp.apply_for(worker,job,2,'{"amount":275000,"capacity":"BUSINESS","note":"Druga ponuda"}');
  fresh_ref:=jsonb_build_object('id',fresh_id);
  perform pg_temp.expect(fresh_id<>old_id,'the ordinary apply operation creates a distinct application');
  perform pg_temp.check_current_offer(worker,job,fresh_id,'PENDING');
  perform pg_temp.reject_offer(worker,job,1,'{"amount":125000}','ALREADY_APPLIED');
  perform pg_temp.expect(private.read_domain(host,'tasks.get',jsonb_build_object('id',job))
    @> '{"free":3,"pending":1}', 'one pending application for two people does not reserve seats');

  foreach reader in array array[host,worker] loop
    perform pg_temp.expect(private.read_domain(reader,'applications.get',old_ref) @>
      '{"state":"WITHDRAWN","version":2,"capacity":"PRIVATE","covers":1,"amount":120000,
        "minimum":120000,"note":"Prva ponuda","selectionAmount":null,"agreementId":null}'
      and private.read_domain(reader,'applications.get',fresh_ref) @>
      '{"state":"PENDING","version":1,"capacity":"BUSINESS","covers":2,"amount":275000,
        "minimum":275000,"note":"Druga ponuda","selectionAmount":275000,"agreementId":null}',
      'both parties read each quote with its own declaration, quantity and original note');
    trace:=private.read_domain(reader,'messages.thread',old_ref);
    perform pg_temp.expect(trace->>'applicationId'=old_id::text and trace @>
      '{"kind":"APPLICATION","writable":false,"waitingForOwner":false,"applicationNote":{"text":"Prva ponuda"}}'
      and jsonb_array_length(trace->'posts')=2 and trace#>>'{posts,0,text}'='Prvi odgovor',
      'the old conversation remains readable and closed');
    trace:=private.read_domain(reader,'messages.thread',fresh_ref);
    perform pg_temp.expect(trace->>'applicationId'=fresh_id::text and trace @>
      '{"kind":"APPLICATION","posts":[],"last":null,"unread":0,"applicationNote":{"text":"Druga ponuda"}}'
      and (trace->>'writable')::boolean=(reader=host) and (trace->>'waitingForOwner')::boolean=(reader=worker),
      'the new conversation starts empty and only the publisher may start it');
  end loop;
  begin
    perform private.write_domain(host,'messages.send',old_ref||'{"text":"Zakasnela poruka"}');
    raise exception 'old thread reopened';
  exception when raise_exception then if sqlerrm<>'CHAT_CLOSED' then raise; end if; end;
  perform private.write_domain(host,'messages.send',fresh_ref||'{"text":"Drugi razgovor"}');

  page:=private.read_domain(worker,'applications.mine','{"active":false}');
  perform pg_temp.expect(jsonb_array_length(page)=1 and page#>>'{0,id}'=old_id::text
    and page#>>'{0,state}'='WITHDRAWN','only the original is archived');
  page:=private.read_domain(worker,'applications.mine','{"active":true}');
  perform pg_temp.expect(jsonb_array_length(page)=1 and page#>>'{0,id}'=fresh_id::text,
    'only the replacement is active');
  page:=private.read_domain(host,'applications.list',task_ref);
  perform pg_temp.expect(jsonb_array_length(page)=2 and page @> jsonb_build_array(old_ref,fresh_ref),
    'legacy list preserves both application IDs');
  page:=private.read_domain(host,'applications.list',task_ref||'{"firstSubmitted":true,"omitWithdrawn":true}');
  perform pg_temp.expect(jsonb_array_length(page)=1 and page#>>'{0,id}'=fresh_id::text,
    'the publisher queue excludes the retired row');

  select * into strict fresh_notice from private.alert_events e where e.recipient_id=host
    and e.kind='OFFER' and e.data->>'applicationId'=fresh_id::text;
  perform pg_temp.expect(not private.alert_push_relevant(withdrawal)
    and private.alert_suppression(withdrawal)='UNAVAILABLE',
    'a queued withdrawal cannot supersede the pending replacement');
  perform pg_temp.expect(old_notice.id<>fresh_notice.id and not private.alert_push_relevant(old_notice)
    and private.alert_push_relevant(fresh_notice)
    and private.read_domain(host,'alerts.open',jsonb_build_object('id',old_notice.id))#>>'{data,applicationId}'=old_id::text
    and private.read_domain(host,'alerts.open',jsonb_build_object('id',withdrawal.id))#>>'{data,applicationId}'=old_id::text
    and private.read_domain(host,'alerts.open',jsonb_build_object('id',fresh_notice.id))#>>'{data,applicationId}'=fresh_id::text,
    'old offer, withdrawal and new offer keep separate targets without reviving the original delivery');

  begin
    perform pg_temp.pick(host,old_id);
    raise exception 'accepted the withdrawn quote instead of the current one';
  exception when raise_exception then if sqlerrm<>'CLOSED' then raise; end if; end;
  begin
    perform pg_temp.pick(host,fresh_id,'{"capacity":"PRIVATE"}');
    raise exception 'accepted the previous declaration for the replacement';
  exception when raise_exception then if sqlerrm<>'CAPACITY_REQUIRED' then raise; end if; end;
  deal:=pg_temp.pick(host,fresh_id,'{"capacity":"BUSINESS"}');
  perform pg_temp.check_current_offer(worker,job,fresh_id,'SELECTED');
  perform pg_temp.reject_offer(worker,job,1,'{"amount":180000}','ALREADY_APPLIED');
  -- The job still has a place. A closed job would suppress the push anyway.
  perform pg_temp.expect(not private.alert_push_relevant(withdrawal)
    and private.alert_suppression(withdrawal)='UNAVAILABLE'
    and private.read_domain(host,'alerts.open',jsonb_build_object('id',withdrawal.id))#>>'{data,applicationId}'=old_id::text,
    'selection leaves the withdrawal in the inbox without sending it late');
  trace:=private.read_domain(worker,'applications.get',old_ref);
  page:=private.read_domain(worker,'applications.mine','{"active":false}');
  perform pg_temp.expect(trace @> (old_ref||'{"state":"WITHDRAWN","agreementId":null,"agreementState":null,
      "selectionAmount":null,"selectionStatus":"ENDED","task":{"applied":"SELECTED"}}'::jsonb)
    and trace#>>'{task,id}'=job::text and jsonb_array_length(page)=1 and page->0 @> old_ref
    and private.read_domain(worker,'tasks.get',jsonb_build_object('id',trace#>>'{task,id}')) @>
      jsonb_build_object('applicationId',fresh_id,'agreementId',deal,'applied','SELECTED'),
    'opening the task from the withdrawn application leads to the selected replacement');
  page:=private.read_domain(worker,'applications.mine','{"active":true}');
  perform pg_temp.expect(jsonb_array_length(page)=1 and page->0 @>
      jsonb_build_object('id',fresh_id,'state','SELECTED','agreementId',deal,'agreementState','ACTIVE'),
    'only the selected application is active while its agreement is in progress');
  perform pg_temp.expect((select application_id=fresh_id and amount=275000 and assigned_slots=array[1,2]
      from private.agreements where id=deal)
    and (select state='OPEN' and free_slots=array[3] from private.jobs where id=job)
    and private.read_domain(host,'agreements.list',task_ref||'{"withApplicationNote":true}') @>
      jsonb_build_array(jsonb_build_object('id',deal,'applicationId',fresh_id,'capacity','BUSINESS',
        'applicationNote','Druga ponuda')),
    'only the new offer supplies the price, two seats, declaration and agreement note');
  perform pg_temp.expect(private.read_domain(worker,'messages.thread',fresh_ref) @>
      '{"kind":"AGREEMENT","posts":[{"text":"Drugi razgovor"}],"last":{"position":1}}'
    and private.read_domain(worker,'messages.thread',old_ref) @>
      '{"kind":"APPLICATION","writable":false,"last":{"position":2}}'
    and (select to_jsonb(a)=history from private.applications a where a.id=old_id),
    'the old conversation and archived row survive selection unchanged');
  perform private.write_domain(worker,'agreements.cancel',jsonb_build_object(
    'id',deal,'version',1,'confirm',true,'detail','Promena termina'));
  perform pg_temp.expect((select private.is_open(j) and cardinality(j.free_slots)=3
    from private.jobs j where j.id=job),'the seats are available to other applicants');
  perform pg_temp.reject_offer(worker,job,1,'{"amount":190000}','ALREADY_APPLIED');
end $$;

-- Multiple withdrawals, current capacity, closing and reopening.
do $$
declare
  host uuid:=pg_temp.person('Filip');
  worker uuid:=pg_temp.person('Lana','RS',true);
  peer uuid:=pg_temp.person('Tara','RS',true);
  job uuid:=pg_temp.task(host,2);
  first_id uuid:=pg_temp.apply_for(worker,job,2);
  next_id uuid; last_id uuid;
begin
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',first_id,'version',1));
  update private.applications set applied_at=now()-interval '10 minutes' where id=first_id;
  next_id:=pg_temp.apply_for(worker,job);
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',next_id,'version',1));
  perform pg_temp.check_current_offer(worker,job,null,null);
  -- Closing is allowed only when somebody already has a seat.
  perform pg_temp.pick(host,pg_temp.apply_for(peer,job));
  perform pg_temp.expect((select private.alert_push_relevant(e) from private.alert_events e
    where e.recipient_id=host and e.cue='WITHDRAWN' and e.data->>'applicationId'=next_id::text),
    'selecting a different worker does not suppress this applicant''s withdrawal');
  perform private.write_domain(host,'tasks.close',jsonb_build_object('id',job,'version',2,'confirm',true));
  perform pg_temp.check_current_offer(worker,job,next_id,'WITHDRAWN');
  perform pg_temp.reject_offer(worker,job,1,'{}','CLOSED');
  perform private.write_domain(host,'tasks.reopen',jsonb_build_object('id',job,'version',3,'confirm',true));
  perform pg_temp.check_current_offer(worker,job,null,null);
  perform pg_temp.reject_offer(worker,job,1,'{"taskVersion":1}','STALE');
  perform pg_temp.reject_offer(worker,job,2,'{}','CAPACITY_CHANGED');
  perform pg_temp.reject_offer(worker,job,1,'{"amount":1}','PRICE_CHANGED');
  last_id:=pg_temp.apply_for(worker,job);
  perform pg_temp.expect(first_id<>next_id and last_id not in (first_id,next_id)
    and (select count(*)=3 from private.applications a where a.job_id=job and a.worker_id=worker),
    'a third submission is independent of two archived withdrawals');
  perform pg_temp.check_current_offer(worker,job,last_id,'PENDING');
  perform private.write_domain(host,'applications.decline',jsonb_build_object('id',last_id,'version',1));
  perform pg_temp.check_current_offer(worker,job,last_id,'DECLINED');
  perform pg_temp.reject_offer(worker,job,1,'{}','ALREADY_APPLIED');
  perform pg_temp.expect((select private.is_open(j) and cardinality(j.free_slots)=1
    from private.jobs j where j.id=job),'the decline locks only this applicant despite a free place');

  job:=pg_temp.task(host);
  first_id:=pg_temp.apply_for(worker,job);
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',first_id,'version',1));
  perform pg_temp.pick(host,pg_temp.apply_for(peer,job));
  perform pg_temp.check_current_offer(worker,job,first_id,'WITHDRAWN');
  perform pg_temp.reject_offer(worker,job,1,'{}','CLOSED');
end $$;

-- A later agreement by the same worker does not extend the lifetime of
-- the first conversation. As in 116 and 119, age only synthetic rows.
do $retention$
declare
  host uuid:=pg_temp.person('Dejan');
  worker uuid:=pg_temp.person('Jana','RS',true);
  job uuid:=pg_temp.task(host);
  old_id uuid:=pg_temp.apply_for(worker,job,1,'{"note":"Prethodna prijava"}');
  fresh_id uuid; deal uuid; summary jsonb;
  boundary timestamptz:=transaction_timestamp()-interval '720 hours';
begin
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',old_id,'text','Prvi razgovor.'));
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',old_id,'version',1));
  fresh_id:=pg_temp.apply_for(worker,job,1,'{"note":"Izabrana prijava"}');
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',fresh_id,'text','Drugi razgovor.'));
  deal:=pg_temp.pick(host,fresh_id);
  update private.applications set applied_at=boundary-interval '6 days',updated_at=boundary-interval '5 days'
    where id=old_id;
  update private.applications set applied_at=boundary-interval '4 days',updated_at=boundary-interval '3 days'
    where id=fresh_id;
  update private.threads set last_at=case when id=old_id then boundary-interval '5 days 1 hour'
    else boundary-interval '3 days 1 hour' end where id in (old_id,fresh_id);
  update private.posts p set created_at=t.last_at from private.threads t
    where t.id=p.thread_id and t.id in (old_id,fresh_id);
  perform pg_temp.expect((select not private.rs_thread_due(t,j) and private.can_chat(worker,t,false)
      and not private.can_chat(worker,t,true)
    from private.threads t join private.jobs j on j.id=t.job_id where t.id=old_id),
    'old timestamps alone do not retire a withdrawn conversation on an ongoing job');
  perform private.write_domain(worker,'agreements.submit',jsonb_build_object('id',deal,'version',1,'confirm',true));
  perform private.write_domain(host,'agreements.confirm',jsonb_build_object('id',deal,'version',2,'confirm',true));
  update private.agreements set agreed_at=boundary-interval '3 days',
    submitted_at=boundary-interval '1 day',done_at=boundary where id=deal;
  update private.jobs set changed_at=boundary+interval '1 microsecond' where id=job;
  summary:=private.prune_conversations();
  perform pg_temp.expect(summary @> '{"applications":0,"posts":0}'
    and (select j.state='FINISHED' and not private.rs_thread_due(t,j)
      and private.can_chat(host,t,false) and private.can_chat(worker,t,false)
      from private.threads t join private.jobs j on j.id=t.job_id where t.id=old_id)
    and private.read_domain(worker,'messages.thread',jsonb_build_object('id',old_id)) @>
      '{"kind":"APPLICATION","writable":false,"applicationNote":{"text":"Prethodna prijava"},"posts":[{"text":"Prvi razgovor."}]}',
    'both parties retain the old conversation until the end of its full window');
  update private.jobs set changed_at=boundary where id=job;
  perform pg_temp.expect((select private.rs_thread_due(t,j) and not private.can_chat(host,t,false)
      and not private.can_chat(worker,t,false)
    from private.threads t join private.jobs j on j.id=t.job_id where t.id=old_id)
    and exists(select from private.posts where thread_id=old_id and not hidden)
    and (select not private.rs_thread_due(t,j) and private.can_chat(worker,t,false)
      from private.threads t join private.jobs j on j.id=t.job_id where t.id=fresh_id),
    'at 720 hours the old conversation becomes unreadable even before the sweep');
  summary:=private.prune_conversations();
  perform pg_temp.expect(summary @> '{"applications":1,"posts":1}'
    and not exists(select from private.applications where id=old_id)
    and not exists(select from private.threads where id=old_id)
    and not exists(select from private.posts where thread_id=old_id)
    and not exists(select from private.alert_events e where e.data->>'applicationId'=old_id::text
      or e.data->>'threadId'=old_id::text)
    and exists(select from private.agreements where id=deal and application_id=fresh_id and state='DONE')
    and private.read_domain(worker,'messages.thread',jsonb_build_object('id',fresh_id)) @>
      '{"kind":"AGREEMENT","applicationNote":{"text":"Izabrana prijava"},"posts":[{"text":"Drugi razgovor."}]}',
    'the sweep removes only the withdrawn history and keeps the selected row, agreement and conversation');
end $retention$;
