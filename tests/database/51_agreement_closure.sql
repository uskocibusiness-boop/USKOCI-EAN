-- Only the final cancellation event and its immediate, accepted proposal
-- may contribute to the summary. Run with the synthetic fixture + rollback.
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
  host uuid:=pg_temp.person('Iva');
  worker uuid:=pg_temp.person('Elena','RS',true);
  outsider uuid:=pg_temp.person('Petar');
  task_id uuid:=pg_temp.task(host);
  target uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,task_id));
  first_view jsonb; second_view jsonb; card jsonb; instant timestamptz;
  note text:=repeat('Пример ',23)||'kraj';
begin
  perform pg_temp.expect(not (pg_temp.one_agreement(host,target)?'cancellation'),'active agreement has no closure');
  perform pg_temp.act(worker,target,'propose','Stari predlog');
  perform pg_temp.expect(not (pg_temp.one_agreement(host,target)?'cancellation'),'proposal is not a closure');
  perform pg_temp.act(host,target,'decline');
  perform pg_temp.act(host,target,'propose','Povučeni predlog');
  perform pg_temp.act(host,target,'retract');
  perform pg_temp.act(worker,target,'propose','Istekli predlog');
  update private.agreements set cancel_until=now()-interval '1 second' where id=target;
  perform private.transition_agreement(null,'tick',jsonb_build_object('id',target));
  perform pg_temp.expect(not (pg_temp.one_agreement(worker,target)?'cancellation'),'expiry is not a cancellation');
  perform pg_temp.act(host,target,'propose','Prihvaćeni predlog');
  perform pg_temp.act(worker,target,'accept');
  select e.created_at into strict instant from private.agreement_events e
    where e.agreement_id=target and e.kind='CANCEL_ACCEPTED';
  update private.agreements set updated_at=instant+interval '2 hours' where id=target;
  first_view:=pg_temp.one_agreement(host,target)->'cancellation';
  second_view:=pg_temp.one_agreement(worker,target)->'cancellation';
  card:=private.read_domain(host,'agreements.list','{"active":false}')#>'{0,cancellation}';
  perform pg_temp.expect(first_view=second_view and first_view=card
    and first_view=jsonb_build_object('kind','MUTUAL','byMe',null,'at',instant,'reason','Prihvaćeni predlog'),
    'accepted proposal, no unilateral side and exact event time');
  begin
    perform pg_temp.one_agreement(outsider,target); raise exception 'unrelated agreement';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform pg_temp.expect(private.read_domain(outsider,'agreements.list','{"active":false}')='[]'::jsonb,
    'no third-party history');
  delete from private.agreement_events where agreement_id=target and kind='CANCEL_PROPOSED'
    and detail='Prihvaćeni predlog';
  perform pg_temp.expect(pg_temp.one_agreement(worker,target)#>>'{cancellation,reason}' is null,
    'absent accepted note never falls back to a previous proposal');

  task_id:=pg_temp.task(host);
  target:=pg_temp.pick(host,pg_temp.apply_for(worker,task_id));
  perform pg_temp.act(worker,target,'cancel',note);
  first_view:=pg_temp.one_agreement(host,target)->'cancellation';
  second_view:=pg_temp.one_agreement(worker,target)->'cancellation';
  perform pg_temp.expect(first_view->>'kind'='UNILATERAL' and first_view->>'byMe'='false'
    and second_view->>'byMe'='true' and second_view->>'reason'=note and first_view->>'reason'=note,
    'each participant sees the exact cancellation side and full authorized note');
  card:=private.read_domain(host,'agreements.list',jsonb_build_object('taskId',task_id))#>'{0,cancellation}';
  perform pg_temp.expect(char_length(card->>'reason')=110 and right(card->>'reason',1)='…'
    and card->>'byMe'='false','list limits free-text preview');
  perform private.write_domain(host,'account.block',jsonb_build_object('userId',worker));
  perform pg_temp.expect(pg_temp.one_agreement(host,target)#>>'{cancellation,reason}' is null
    and pg_temp.one_agreement(worker,target)#>>'{cancellation,reason}'=note,
    'a later block immediately protects the other person');
  perform private.write_domain(host,'account.unblock',jsonb_build_object('userId',worker));
  delete from private.agreement_events where agreement_id=target and kind='CANCELLED';
  perform pg_temp.expect(not (pg_temp.one_agreement(host,target)?'cancellation'),
    'no event means no invented time, side, or explanation');

  task_id:=pg_temp.task(host);
  target:=pg_temp.pick(host,pg_temp.apply_for(worker,task_id));
  perform private.write_domain(host,'account.block',jsonb_build_object('userId',worker));
  perform pg_temp.act(host,target,'cancel','Moja nedostupna poruka');
  perform private.write_domain(host,'account.unblock',jsonb_build_object('userId',worker));
  first_view:=pg_temp.one_agreement(host,target)->'cancellation';
  second_view:=pg_temp.one_agreement(worker,target)->'cancellation';
  perform pg_temp.expect(first_view->>'byMe'='true' and first_view->>'reason'='Moja nedostupna poruka'
    and second_view->>'byMe'='false' and second_view->>'reason' is null,
    'text written under a block stays private after unblocking');
end $$;
