-- Real API claims and temporary actors, rolled back by contracts.py.
do $$
declare
  host uuid:=pg_temp.person('Mirna');
  second_host uuid:=pg_temp.person('Sara');
  sid uuid:=gen_random_uuid();
  other_sid uuid:=gen_random_uuid();
  first_job uuid;
  other_job uuid;
  attempt jsonb;
  original integer;
  other_pending integer;
  disabled uuid;
begin
  perform pg_temp.expect(
    has_function_privilege('service_role','public.uskoci_dispatch_job(uuid,uuid,uuid)','execute')
    and not has_function_privilege('anon','public.uskoci_dispatch_job(uuid,uuid,uuid)','execute')
    and not has_function_privilege('authenticated','public.uskoci_dispatch_job(uuid,uuid,uuid)','execute')
    and not has_function_privilege('authenticated','gateway.dispatch_job(uuid,uuid,uuid)','execute'),
    'only the verified worker can call the match batch');
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(host,now(),false),(second_host,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,host,now()),(other_sid,second_host,now());
  for i in 1..8 loop
    perform pg_temp.person('Član '||i::text,'RS',true);
  end loop;
  first_job:=pg_temp.task(host);
  other_job:=pg_temp.task(second_host);
  select count(*) into original from private.publication_matches where job_id=first_job and processed_at is null;
  select count(*) into other_pending from private.publication_matches where job_id=other_job and processed_at is null;
  perform pg_temp.expect(original>1 and other_pending>1,'both snapshots have overflow');
  perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
  begin
    perform public.uskoci_dispatch_job(host,sid,first_job);
    raise exception 'no server claim';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  begin
    perform public.uskoci_dispatch_job(host,other_sid,first_job);
    raise exception 'mismatched session';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  begin
    perform public.uskoci_dispatch_job(host,sid,other_job);
    raise exception 'unrelated publication';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  select m.user_id into strict disabled from private.publication_matches m
    where m.job_id=first_job and m.processed_at is null order by m.user_id limit 1;
  update private.preferences set tasks=false where user_id=disabled;
  attempt:=public.uskoci_dispatch_job(host,sid,first_job);
  perform pg_temp.expect(attempt=jsonb_build_object('processed',original,'pending',false)
    and not exists(select from private.publication_matches where job_id=first_job and processed_at is null)
    and (select count(*) from private.publication_matches where job_id=other_job and processed_at is null)=other_pending,
    'only the requested snapshot drains');
  perform pg_temp.expect(public.uskoci_dispatch_job(host,sid,first_job)='{"processed":0,"pending":false}'::jsonb,
    'a repeated receipt is harmless');
  perform pg_temp.expect((select count(*)=7 and count(distinct recipient_id)=7 and bool_and(recipient_id<>disabled)
      from private.alert_events where data->>'taskId'=first_job::text and kind='TASK_MATCH'),
    'one alert per eligible worker, respecting an opt-out after publication');
  update auth.sessions set not_after=now()-interval '1 minute' where id=other_sid;
  begin
    perform public.uskoci_dispatch_job(second_host,other_sid,other_job);
    raise exception 'expired session';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
end $$;
