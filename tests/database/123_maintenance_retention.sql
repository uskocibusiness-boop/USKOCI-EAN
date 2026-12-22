-- Already inside a rollback-only test. The ordinary caller supplies no ID,
-- retention date, SQL or record type and cannot reach a single routine.
do $test$
declare
  a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Saradnik','RS',true);
  j uuid:=pg_temp.task(a); p uuid:=pg_temp.pick(a,pg_temp.apply_for(b,j));
  old_draft uuid:=gen_random_uuid(); fresh_draft uuid:=gen_random_uuid();
  token uuid:=gen_random_uuid(); r jsonb; again jsonb;
begin
  perform pg_temp.expect(not has_function_privilege('anon','private.rs_maintenance_pass()','execute')
    and not has_function_privilege('authenticated','private.rs_maintenance_pass()','execute')
    and not has_function_privilege('service_role','private.rs_maintenance_pass()','execute')
    and not has_table_privilege('authenticated','private.rs_retention_runs','select')
    and not has_table_privilege('anon','private.rs_retention_runs','insert')
    and not has_table_privilege('service_role','private.rs_retention_runs','update'),'private status only');
  insert into private.drafts(id,owner_id,kind,market,stage,version,created_at,updated_at)
    values(old_draft,a,'NEED','RS','READY',1,now()-interval '31 days',now()-interval '31 days'),
      (fresh_draft,a,'NEED','RS','READY',1,now()-interval '29 days',now()-interval '29 days');
  insert into private.receipts(user_id,request_id,operation,fingerprint,result,created_at)
    values(a,token,'alerts.read','\x','{}',now()-interval '31 days');
  perform private.write_domain(b,'agreements.submit',jsonb_build_object('id',p,'version',1,'confirm',true));
  perform private.write_domain(a,'agreements.confirm',jsonb_build_object('id',p,'version',2,'confirm',true));
  set local role service_role;
  r:=public.uskoci_maintenance('tick','{}');
  reset role;
  perform pg_temp.expect(r->'retention' @> '{"processed":6,"failed":0,"busy":0,"waiting":0}'
    and not (r->>'busy')::boolean and r ?& array['accounts','matches','reviews','reminders','transitions','expired'],
    'one tick visits all routines');
  perform pg_temp.expect((select count(*)=6 and bool_and(succeeded_at=attempted_at and failed_at is null
        and last_failure is null and failures=0 and elapsed_ms>=0) from private.rs_retention_runs)
    and not exists(select from private.rs_retention_runs where counters::text like '%'||a::text||'%'
      or counters::text like '%'||token::text||'%'),'aggregate health only');
  perform pg_temp.expect(not exists(select from private.receipts where request_id=token)
    and not exists(select from private.drafts where id=old_draft and stage<>'DELETED')
    and exists(select from private.drafts where id=fresh_draft and stage='READY')
    and exists(select from private.agreements where id=p and state='DONE')
    and exists(select from private.job_points where job_id=j and archived_point is not null and exact_point is null),
    'old receipts and inactive drafts cleared, fresh records and rating rights stay, point protected');
  again:=gateway.maintenance('tick','{}');
  perform pg_temp.expect(again->'retention'=r->'retention'
    and (select count(*)=6 and bool_and(failures=0) from private.rs_retention_runs),'no double processing');
end $test$;

-- Prove that a failed subtask is observable without losing task expiration
-- and that details from its exception never become RPC or status contents.
savepoint damaged;
create or replace function private.prune_acceptances(batch_size integer default 10) returns jsonb
language plpgsql set search_path='' as $$
begin
  raise exception using errcode='22023',message='private-test-only';
end $$;
do $test$
declare a uuid:=pg_temp.person('Još jedan'); j uuid:=pg_temp.task(a); result jsonb;
begin
  update private.jobs set ends_at=now() where id=j;
  result:=gateway.maintenance('tick','{}');
  perform pg_temp.expect(result#>>'{retention,failed}'='1' and (result->>'expired')::integer>=1
    and exists(select from private.jobs where id=j and state='EXPIRED')
    and exists(select from private.rs_retention_runs where routine='acceptances' and failures=1
      and failed_at=attempted_at and last_failure='22023' and counters='{}')
    and result::text not like '%private-test-only%'
    and not exists(select from private.rs_retention_runs r where r::text like '%private-test-only%'),
    'record only the error code and honor business deadlines');
end $test$;
rollback to savepoint damaged;
release savepoint damaged;
