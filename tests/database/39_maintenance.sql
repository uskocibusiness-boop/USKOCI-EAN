-- Synthetic jobs only. Runs inside the rollback contract suite.
do $$
declare
  host uuid:=pg_temp.person('Jelica');
  worker uuid:=pg_temp.person('Miloš','RS',true);
  other_person uuid:=pg_temp.person('Iva','RS',true);
  unfilled uuid:=pg_temp.task(host);
  pending uuid:=pg_temp.apply_for(worker,unfilled);
  partial_job uuid:=pg_temp.task(host,2);
  active_work uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,partial_job));
  auto_id uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host)));
  disputed uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host)));
  proposal uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host)));
  completed uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host)));
  recently_done uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host)));
  answer jsonb;
  key_id uuid;
  args jsonb;
  first_events integer;
begin
  perform pg_temp.expect(has_function_privilege('service_role','public.uskoci_maintenance(text,jsonb)','execute')
    and not has_function_privilege('anon','public.uskoci_maintenance(text,jsonb)','execute')
    and not has_function_privilege('authenticated','public.uskoci_maintenance(text,jsonb)','execute')
    and not has_function_privilege('authenticated','gateway.maintenance(text,jsonb)','execute')
    and not has_function_privilege('service_role','private.advance_work()','execute')
    and not has_function_privilege('service_role','private.close_review_windows()','execute'),
    'only the restricted service RPC is callable');
  perform pg_temp.expect(public.uskoci_maintenance('auth_ready',jsonb_build_object('userId',host,'requestId',worker))='false',
    'active synthetic accounts cannot be removed');
  perform pg_temp.expect(not exists(select from jsonb_array_elements(public.uskoci_maintenance('auth_work','{}')) c
    where c->>'userId'=host::text),'an active account is not a candidate');
  begin perform public.uskoci_maintenance('tick',jsonb_build_object('id',active_work));raise exception 'caller chose item';
  exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  begin perform public.uskoci_maintenance('delete','{}');raise exception 'unexpected action';
  exception when raise_exception then if sqlerrm<>'UNKNOWN_OPERATION' then raise; end if; end;
  perform pg_temp.apply_for(other_person,partial_job);
  update private.jobs set ends_at=now() where id in (partial_job,unfilled);
  foreach key_id in array array[auto_id,disputed,completed,recently_done] loop
    args:=jsonb_build_object('id',key_id,'confirm',true);
    perform private.write_domain(worker,'agreements.submit',args||'{"version":1}');
    if key_id=disputed then
      perform private.write_domain(host,'agreements.object',args||'{"version":2,"detail":"Ostao je još jedan zid."}');
      perform private.write_domain(worker,'agreements.submit',args||'{"version":3}');
    elsif key_id in (completed,recently_done) then
      perform private.write_domain(host,'agreements.confirm',args||'{"version":2}');
      perform private.write_domain(host,'agreements.review',args||'{"version":3,"score":4}');
    end if;
  end loop;
  perform private.write_domain(worker,'agreements.propose',jsonb_build_object('id',proposal,'confirm',true,'version',1));
  update private.agreements set submitted_at=now()-interval '49 hours',due_at=now() where id=auto_id;
  update private.agreements set cancel_at=now()-interval '49 hours',cancel_until=now() where id=proposal;
  update private.agreements set done_at=now()-interval '336 hours' where id=completed;
  update private.agreements set done_at=now()-interval '335 hours' where id=recently_done;
  answer:=public.uskoci_maintenance('tick','{}');
  perform pg_temp.expect(answer->>'busy'='false' and (answer->>'expired')::int>=2 and
    (answer->>'transitions')::int>=2 and (answer->>'reviews')::int>=1,'tick reports counts');
  perform pg_temp.expect((select state='EXPIRED' from private.jobs where id=unfilled)
    and (select state='EXPIRED' from private.applications where id=pending)
    and (select state='CLOSED' from private.jobs where id=partial_job)
    and (select state='EXPIRED' from private.applications where job_id=partial_job and worker_id=other_person)
    and (select state='ACTIVE' from private.agreements where id=active_work),
    'expiry only releases the outstanding applications and never finishes work');
  perform pg_temp.expect((select state='DONE' and auto_done and due_at is null from private.agreements where id=auto_id)
    and (select state='AWAITING' and due_at is null and problem_at is not null from private.agreements where id=disputed)
    and (select state='ACTIVE' and cancel_until is null from private.agreements where id=proposal),
    'auto approval, prior objection and unanswered cancellation are independent');
  perform pg_temp.expect((select count(*)=2 from private.alert_events where kind='REVIEW'
    and data->>'agreementId'=completed::text and recipient_id in (host,worker))
    and not exists(select from private.alert_events where kind='REVIEW' and data->>'agreementId'=recently_done::text)
    and (select review_window_closed_at is null from private.agreements where id=recently_done),
    'single review becomes public once the window elapses, never earlier');
  select count(*) into first_events from private.alert_events where recipient_id in (host,worker,other_person);
  perform public.uskoci_maintenance('tick','{}');
  perform pg_temp.expect((select count(*)=first_events from private.alert_events where recipient_id in (host,worker,other_person))
    and (select count(*)=1 from private.agreement_events where agreement_id=auto_id and kind='AUTO_CONFIRMED')
    and (select count(*)=1 from private.agreement_events where agreement_id=proposal and kind='CANCEL_EXPIRED'),
    'a second tick cannot repeat a notification or a transition');
end $$;
