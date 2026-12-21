-- Only synthetic accounts. scripts/local/contracts.py rolls this back.
-- The usual pg_temp.person helper explicitly sets tasks=true, so exercise
-- real acceptance and the actual database default for the new account.
do $$
declare
  host uuid:=pg_temp.person('Iva');
  existing uuid:=pg_temp.person('Vlada','RS',true);
  worker uuid:=gen_random_uuid();
  sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  accept_body jsonb:='{"market":"RS","name":"Milan","language":"sr-Latn","adult":true,
    "agreed":true,"termsVersion":"trial.1","privacyVersion":"trial.1"}';
  saved jsonb;
  first_job uuid;
  paused_job uuid;
  next_job uuid;
  local_now time:=(now() at time zone 'Europe/Belgrade')::time;
begin
  perform private.write_domain(existing,'account.preferences',
    '{"version":1,"tasks":false,"reminders":false,"quietFrom":"22:00","quietUntil":"07:00"}');
  select to_jsonb(p) into strict saved from private.preferences p where p.user_id=existing;
  perform private.write_domain(existing,'account.accept',accept_body||'{"name":"Vlada"}');
  perform pg_temp.expect((select to_jsonb(p)=saved and not tasks from private.preferences p where p.user_id=existing),
    'repeat acceptance preserves prior opt-out, other settings and quiet hours');

  insert into auth.users(id,email_confirmed_at) values(worker,now());
  insert into auth.sessions(id,user_id) values(sid,worker);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',worker,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  perform public.uskoci_commit('account.accept',accept_body,gen_random_uuid());
  saved:=public.uskoci_read('account.self','{}')->'preferences';
  reset role;
  perform pg_temp.expect(saved='{"tasks":true,"messages":true,"agreements":true,"reminders":true,
    "quietFrom":null,"quietUntil":null}'::jsonb and not exists(select from private.push_devices where owner_id=worker),
    'all four categories on without a device or quiet period');

  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
    values(draft,worker,'WORKER','RS','READY',1,
      '{"services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"],
        "capacity":"PRIVATE"}],"radiusKm":10}',
      '[{"placeId":"gn:3194360","latitude":45.25,"longitude":19.83,"confirmed":true}]');
  perform public.uskoci_commit('work.accept',jsonb_build_object(
    'draftId',draft,'version',1,'profileVersion',0,'confirmCapacity',true),gen_random_uuid());
  first_job:=pg_temp.task(host);
  perform pg_temp.expect((select private.fits_job(worker,j) and private.fits_job(existing,j)
    from private.jobs j where j.id=first_job),'both profiles still match the search');
  perform private.dispatch_matches();
  perform private.dispatch_matches();
  perform pg_temp.expect((select count(*)=1 and bool_and(e.recipient_id=worker and private.alert_visible(e)
      and q.state='SUPPRESSED' and q.reason='NO_DEVICE')
    from private.alert_events e join private.push_queue q on q.event_id=e.id
    where e.kind='TASK_MATCH' and e.data->>'taskId'=first_job::text),
    'only new profile gets one inbox event, no phone enrollment');

  -- Synthetic registration represents prior system permission. Exercise both
  -- sides of a quiet interval in the market time zone without a wall clock wait.
  perform public.uskoci_commit('alerts.register',jsonb_build_object(
    'installationKey',repeat('e',64),'token','ExpoPushToken[synthetic_task_notice]'),gen_random_uuid());
  perform public.uskoci_commit('account.preferences',jsonb_build_object('version',1,
    'quietFrom',local_now-interval '1 hour','quietUntil',local_now+interval '1 hour'),gen_random_uuid());
  paused_job:=pg_temp.task(host);
  perform private.dispatch_matches();
  perform pg_temp.expect(exists(select from private.alert_events e join private.push_queue q on q.event_id=e.id
    where e.kind='TASK_MATCH' and e.recipient_id=worker and e.data->>'taskId'=paused_job::text
      and private.alert_visible(e) and q.state='SUPPRESSED' and q.reason='QUIET'),
    'quiet time keeps the matching inbox event and suppresses phone delivery');

  perform public.uskoci_commit('account.preferences',jsonb_build_object('version',2,
    'quietFrom',local_now+interval '1 hour','quietUntil',local_now+interval '2 hours'),gen_random_uuid());
  next_job:=pg_temp.task(host);
  perform private.dispatch_matches();
  perform pg_temp.expect((select count(*)=1 and bool_and(e.data->>'taskId'=next_job::text)
    from private.alert_events e join private.push_queue q on q.event_id=e.id
    where e.kind='TASK_MATCH' and e.recipient_id=worker and q.state='READY'),
    'the following task is ready without a new registration or replaying quiet events');
  perform pg_temp.expect((select count(*)=1 from private.push_devices where owner_id=worker and token is not null)
    and (select tasks from private.preferences where user_id=worker),
    'quiet hours do not reset the category or the registration');

  perform public.uskoci_commit('account.preferences','{"version":3,"tasks":false}',gen_random_uuid());
  perform public.uskoci_commit('account.accept',accept_body,gen_random_uuid());
  perform pg_temp.expect((select not tasks and quiet_from=local_now+interval '1 hour'
    and quiet_until=local_now+interval '2 hours' from private.preferences where user_id=worker)
    and exists(select from private.alert_events e where e.recipient_id=worker and e.data->>'taskId'=next_job::text
      and private.alert_suppression(e)='PREFERENCE'),
    'subsequent opt-out blocks waiting deliveries and survives a new acceptance');
end $$;
