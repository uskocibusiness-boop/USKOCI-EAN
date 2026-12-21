-- Run with 00_fixture.sql under rollback. All parties and receipts are local.
create function pg_temp.offer_view(member_id uuid,offer_id uuid) returns jsonb language sql as $$
  select private.read_domain($1,'applications.get',jsonb_build_object('id',$2))
$$;
create function pg_temp.change_search(author uuid,target uuid,action text) returns void language plpgsql as $$
begin
  perform private.write_domain(author,'tasks.'||action,jsonb_build_object('id',target,'confirm',true,
    'version',(select version from private.jobs where id=target)));
end $$;

do $$
declare
  host uuid:=pg_temp.person('Autor');
  worker uuid:=pg_temp.person('Kandidat','RS',true);
  team uuid:=pg_temp.person('Ekipa','RS',true);
  first_one uuid:=pg_temp.person('Prvi','RS',true);
  second_one uuid:=pg_temp.person('Drugi','RS',true);
  job uuid:=pg_temp.task(host,2);
  single_offer uuid:=pg_temp.apply_for(worker,job);
  two_places uuid:=pg_temp.apply_for(team,job,2);
  chosen uuid; replacement uuid; current_view jsonb; saved jsonb;
begin
  perform pg_temp.expect(pg_temp.offer_view(worker,single_offer)->>'selectionStatus'='ELIGIBLE'
    and pg_temp.offer_view(host,single_offer)->>'selectionStatus'='ELIGIBLE'
    and private.read_domain(worker,'applications.mine','{"active":true}')#>>'{0,selectionStatus}'='ELIGIBLE',
    'list and detail agree on the live proposal');
  update private.work_profiles set active=false where user_id=worker;
  perform pg_temp.expect(pg_temp.offer_view(host,single_offer) @>
    '{"state":"PENDING","selectionStatus":"UNAVAILABLE","selectionAmount":null}',
    'a paused provider cannot be picked by a client relying on the old amount');
  update private.work_profiles set active=true where user_id=worker;
  insert into private.blocks(by_user,blocked_user) values(worker,host);
  perform pg_temp.expect(pg_temp.offer_view(worker,single_offer) @>
      '{"state":"PENDING","selectionStatus":"UNAVAILABLE","blocked":true,"task":null}'
    and pg_temp.offer_view(host,single_offer) @> '{"worker":null,"note":null,"selectionAmount":null}'
    and (select private.is_open(j) from private.jobs j where j.id=job)
    and pg_temp.offer_view(team,two_places)->>'selectionStatus'='ELIGIBLE',
    'a personal block protects the pair only');
  delete from private.blocks where by_user=worker and blocked_user=host;
  perform pg_temp.expect(pg_temp.offer_view(host,single_offer)->>'selectionStatus'='ELIGIBLE',
    'a personal block never retires a bid');
  chosen:=pg_temp.pick(host,pg_temp.apply_for(first_one,job));
  perform pg_temp.expect(pg_temp.offer_view(team,two_places) @>
      '{"state":"EXPIRED","selectionStatus":"NOT_ENOUGH_PLACES"}'
    and pg_temp.offer_view(worker,single_offer)->>'selectionStatus'='ELIGIBLE',
    'a team no longer fits while one candidate still does');
  replacement:=pg_temp.pick(host,pg_temp.apply_for(second_one,job));
  current_view:=private.read_domain(worker,'applications.mine','{"active":false}');
  perform pg_temp.expect(current_view->0 @> '{"selectionStatus":"FILLED","state":"EXPIRED"}'
    and current_view#>>'{0,id}'=single_offer::text and private.read_domain(worker,'applications.mine','{"active":true}')='[]',
    'a filled job stays in previous applications');
  select to_jsonb(a) into saved from private.applications a where id=single_offer;
  perform private.write_domain(second_one,'agreements.cancel',jsonb_build_object(
    'id',replacement,'version',1,'confirm',true,'detail','Promena termina'));
  perform pg_temp.expect(pg_temp.offer_view(worker,single_offer)->>'selectionStatus'='CLOSED',
    'a free seat is not an open search');
  perform pg_temp.change_search(host,job,'reopen');
  perform pg_temp.expect(pg_temp.offer_view(worker,single_offer) @>
      '{"state":"EXPIRED","selectionStatus":"ENDED","selectionAmount":null,"task":{"state":"OPEN"}}'
    and (select to_jsonb(a)=saved from private.applications a where id=single_offer)
    and (select state='ACTIVE' from private.agreements where id=chosen),
    'reopening keeps the expired original and the other agreement intact');
  begin perform pg_temp.pick(host,single_offer); raise exception 'selected retired proposal';
  exception when raise_exception then if sqlerrm<>'CLOSED' then raise; end if; end;
  begin perform pg_temp.apply_for(worker,job); raise exception 'overwrote an existing proposal';
  exception when raise_exception then if sqlerrm<>'ALREADY_APPLIED' then raise; end if; end;

  job:=pg_temp.task(host);
  single_offer:=pg_temp.apply_for(worker,job);
  perform pg_temp.change_search(host,job,'cancel');
  perform pg_temp.expect(private.read_domain(worker,'applications.mine','{"active":false}')
    @> jsonb_build_array(jsonb_build_object('id',single_offer,'state','EXPIRED','selectionStatus','TASK_CANCELLED')),
    'publisher cancellation remains distinct in history');
  job:=pg_temp.task(host);
  single_offer:=pg_temp.apply_for(worker,job);
  update private.jobs set ends_at=now() where id=job;
  perform pg_temp.expect(pg_temp.offer_view(worker,single_offer)->>'selectionStatus'='EXPIRED',
    'deadline applies before maintenance');
  perform private.advance_work();
  perform pg_temp.expect(pg_temp.offer_view(worker,single_offer)->>'selectionStatus'='EXPIRED',
    'deadline after maintenance');
end $$;

do $$
declare
  affected uuid:=pg_temp.person('Objavio','RS',true);
  other uuid:=pg_temp.person('Drugi autor');
  party uuid:=pg_temp.person('Zauzet','RS',true);
  interested uuid:=pg_temp.person('Kandidat','RS',true);
  hidden uuid:=pg_temp.person('Nedostupan','RS',true);
  ignored uuid:=pg_temp.person('Odbijen','RS',true);
  owned uuid:=pg_temp.task(affected,2);
  elsewhere uuid:=pg_temp.task(other);
  live_deal uuid:=pg_temp.pick(affected,pg_temp.apply_for(party,owned));
  pending uuid:=pg_temp.apply_for(interested,owned);
  masked uuid:=pg_temp.apply_for(hidden,owned);
  rejected uuid:=pg_temp.apply_for(ignored,owned);
  outgoing uuid:=pg_temp.apply_for(affected,elsewhere,1,'{"note":"Sopstvena ponuda"}');
  contract_before jsonb;
  bid_notice private.alert_events; task_notice private.alert_events;
  details jsonb; second_job uuid; sid uuid:=gen_random_uuid();
begin
  if exists(select from private.push_queue q where q.state in ('READY','SENDING','CHECKING','RECEIPT')
      or q.quiet_since is not null) then raise exception 'Use an isolated queue'; end if;
  perform private.write_domain(affected,'applications.decline',jsonb_build_object('id',rejected,'version',1));
  insert into private.blocks(by_user,blocked_user) values(hidden,affected);
  update private.preferences set agreements=false where user_id=other;
  insert into auth.users(id,email_confirmed_at) values(interested,now());
  insert into auth.sessions(id,user_id) values(sid,interested);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',interested,'role','authenticated',
    'session_id',sid,'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  perform private.write_alerts(interested,'alerts.register',jsonb_build_object('installationKey',repeat('b',64),
    'token','ExpoPushToken[synthetic_availability]'));
  select to_jsonb(g) into contract_before from private.agreements g where g.id=live_deal;
  update private.accounts set status='SUSPENDED' where id=affected;
  perform pg_temp.expect((select state='CLOSED' and free_slots=array[2] and not private.is_open(j)
      from private.jobs j where j.id=owned)
    and (select private.is_open(j) from private.jobs j where j.id=elsewhere)
    and (select count(*)=3 from private.applications a where a.id in (pending,masked,outgoing) and a.state='EXPIRED')
    and (select state='DECLINED' from private.applications a where id=rejected)
    and (select to_jsonb(g)=contract_before from private.agreements g where g.id=live_deal)
    and (select count(*)=1 from private.agreement_events where agreement_id=live_deal)
    and private.read_domain(party,'agreements.get',jsonb_build_object('id',live_deal)) @>
      '{"restricted":true,"person":null,"state":"ACTIVE"}',
    'no forced cancellation, slot changes or penalty when a listing becomes unavailable');
  details:=pg_temp.offer_view(interested,pending);
  perform pg_temp.expect(details @> '{"selectionStatus":"UNAVAILABLE","state":"EXPIRED","task":null}'
    and position(affected::text in details::text)=0 and position('SUSPENDED' in details::text)=0
    and private.read_domain(interested,'applications.mine','{"active":false}')->0=details
    and pg_temp.offer_view(other,outgoing) @> '{"selectionStatus":"UNAVAILABLE","state":"EXPIRED","worker":null,"note":null}'
    and private.person(affected) @> '{"id":null,"name":null,"avatarId":null}',
    'history of both sides without disclosing the unavailable account');
  begin perform private.read_domain(interested,'tasks.get',jsonb_build_object('id',owned));
    raise exception 'listing exposed by history';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  begin perform private.read_domain(other,'work.profile',jsonb_build_object('userId',affected));
    raise exception 'inactive work profile exposed';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  begin perform pg_temp.pick(other,outgoing); raise exception 'inactive offer selected';
  exception when raise_exception then if sqlerrm<>'CLOSED' then raise; end if; end;
  second_job:=pg_temp.task(other);
  perform private.dispatch_matches();
  perform pg_temp.expect(not exists(select from private.publication_matches m where m.user_id=affected
      and (m.job_id=second_job or m.processed_at is null))
    and not exists(select from private.alert_events e where e.recipient_id=affected and private.alert_visible(e)),
    'no fresh recommendations or deliverable stale alerts');
  select * into strict task_notice from private.alert_events e where e.cue='TASK_UNAVAILABLE'
    and e.recipient_id=interested and e.data->>'applicationId'=pending::text;
  select * into strict bid_notice from private.alert_events e where e.cue='APPLICATION_UNAVAILABLE'
    and e.recipient_id=other and e.data->>'applicationId'=outgoing::text;
  perform pg_temp.expect(task_notice.data=jsonb_build_object('taskId',owned,'applicationId',pending)
    and (select state='READY' from private.push_queue where event_id=task_notice.id)
    and (select state='SUPPRESSED' and reason='PREFERENCE' from private.push_queue where event_id=bid_notice.id)
    and private.alert_summary(task_notice,'PLACE')='{"cue":"TASK_UNAVAILABLE"}'
    and private.alert_suppression(task_notice) is null and private.alert_suppression(bid_notice)='PREFERENCE'
    and private.alert_visible(bid_notice) and private.alert_push_relevant(bid_notice)
    and private.read_domain(interested,'alerts.open',jsonb_build_object('id',task_notice.id))->'data'=task_notice.data
    and not exists(select from private.alert_events e where e.cue in ('TASK_UNAVAILABLE','APPLICATION_UNAVAILABLE')
      and e.data->>'taskId'=owned::text and e.recipient_id<>interested),
    'only live affected parties get a neutral notice and an authorised application link');
  begin perform private.read_domain(hidden,'alerts.open',jsonb_build_object('id',task_notice.id));
    raise exception 'another candidate opened a notice';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  insert into private.blocks(by_user,blocked_user) values(interested,affected);
  perform pg_temp.expect(not private.alert_visible(task_notice) and private.alert_suppression(task_notice)='UNAVAILABLE',
    'new blocks revoke delayed delivery');
  update private.push_queue set due_at=now()-interval '1 day' where event_id=task_notice.id;
  perform pg_temp.expect(private.next_push(false) @> '{"skipped":true}','recheck contact before handing off to the phone');
  perform pg_temp.expect((select state='SUPPRESSED' and reason='UNAVAILABLE' from private.push_queue
      where event_id=task_notice.id),'no delivery after a block');
  delete from private.blocks where by_user=interested and blocked_user=affected;
  update private.accounts set status='ACTIVE' where id=affected;
  perform pg_temp.expect((select state='CLOSED' from private.jobs where id=owned)
    and pg_temp.offer_view(other,outgoing) @> '{"selectionStatus":"ENDED","state":"EXPIRED"}',
    'restoring the account never accepts, renews or republishes an old bid');
  perform pg_temp.change_search(affected,owned,'reopen');
  perform pg_temp.expect(not private.alert_push_relevant(task_notice)
    and pg_temp.offer_view(interested,pending)->>'selectionStatus'='ENDED','a stale status does not reach the phone');
  update private.accounts set status='SUSPENDED' where id=affected;
  perform pg_temp.expect((select count(*)=2 from private.alert_events e where e.cue in
    ('TASK_UNAVAILABLE','APPLICATION_UNAVAILABLE') and e.data->>'taskId' in (owned::text,elsewhere::text)),
    'repeated suspension does not replay prior application events');
  perform pg_temp.expect(not has_function_privilege('authenticated','private.suspend_market_activity()','execute')
    and not has_function_privilege('anon','private.market_peer_hidden(uuid)','execute')
    and not has_table_privilege('authenticated','private.accounts','update'),
    'no new route to account status or suspension');
end $$;
