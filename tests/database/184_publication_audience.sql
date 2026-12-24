-- Synthetic accounts in a rollback transaction with 00_fixture.sql. The
-- launch snapshot must remain equivalent to the single-person rule, even
-- when a profile could qualify through more than one matching offer.
create function pg_temp.equal_audience(j private.jobs, wanted integer)
returns void language plpgsql as $$
begin
  perform pg_temp.expect((
    with actual as materialized (select * from private.match_recipients(j)),
    expected as materialized (
      select p.user_id,p.version from private.work_profiles p
        join private.preferences f using(user_id)
        where f.tasks and private.allowed(p.user_id) and private.fits_job(p.user_id,j)
    )
    select (select count(*) from actual)=wanted
      and not exists((table actual except all table expected)
        union all (table expected except all table actual))
  ),'exact audience and profile versions, expected '||wanted);
end $$;

do $$
declare
  author uuid:=pg_temp.person('Una','RS',true);
  sample private.jobs;
  active_job uuid;
  pending uuid[];
  workers uuid[];
begin
  active_job:=pg_temp.task(author);
  select * into sample from private.jobs where id=active_job;
  perform pg_temp.equal_audience(sample,0);
  select array_agg(pg_temp.person('Radnik','RS',true)) into workers from generate_series(1,18);
  update private.work_profiles set version=3 where user_id=workers[1];
  perform pg_temp.equal_audience(sample,18);
  perform private.write_domain(workers[2],'account.block',jsonb_build_object('userId',author));
  perform private.write_domain(author,'account.block',jsonb_build_object('userId',workers[3]));
  update private.preferences set tasks=false where user_id=workers[4];
  update private.work_profiles set active=false where user_id=workers[5];
  update private.work_profiles set excluded=array[sample.service_id] where user_id=workers[6];
  delete from private.acceptances where user_id=workers[7];
  perform pg_temp.equal_audience(sample,12);
  sample.closes_at:=now();
  perform pg_temp.equal_audience(sample,0);

  active_job:=pg_temp.task(author);
  select array_agg(m.user_id order by m.user_id) into pending from private.publication_matches m
    where m.job_id=active_job and m.processed_at is null;
  perform pg_temp.expect(cardinality(pending)=8 and (select count(*)=12 and count(distinct user_id)=12
    from private.publication_matches where job_id=active_job),'snapshot and fast batch are distinct');
  -- Changes after publication still take effect before the queued delivery.
  update private.work_profiles set excluded=array[sample.service_id] where user_id=pending[1];
  delete from private.acceptances where user_id=pending[2];
  perform private.write_domain(author,'account.block',jsonb_build_object('userId',pending[3]));
  perform pg_temp.expect(private.dispatch_job_matches(active_job,100)=8,'drain the existing queue');
  perform pg_temp.expect(private.dispatch_job_matches(active_job,100)=0 and
    (select count(*)=9 and count(distinct recipient_id)=9 and not bool_or(recipient_id=any(pending[1:3]))
      from private.alert_events where kind='TASK_MATCH' and data->>'taskId'=active_job::text),
    'no repeats and no stale deliveries');
end $$;
