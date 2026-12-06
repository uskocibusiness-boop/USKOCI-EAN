-- WI-12 / F-325 DEV proof, 2026-12-04, DEV leqcwgzvjsxugfgzdmth. All blocks rolled back (end in RAISE); no rows remain.
-- 1) Full RPC path: rpc_claim_account_closure_action_service on a synthetic execution raises CLOSURE_POLICY_CHANGED in
--    closure_assert_current_v5 before reaching the new step. Every closure on DEV stops there today (no current closure
--    policy / R10 seal), so the end-to-end path is proven in PGlite (scripts/wi12-closure-storage-redispatch.test.cjs, 5/5).
-- 2) The new step against the real DEV schema, constraints and storage.objects (byte-identical statement, body presence checked):
--    result rows=1  old(1h, object present)=PENDING/new attempt; fresh(5 min)=DISPATCHED/same; gone(object absent)=DISPATCHED/same;
--    AUTH_IDENTITY_ERASE=DISPATCHED/same.
do $p$
declare acc uuid; req uuid:=gen_random_uuid(); gen uuid:=gen_random_uuid(); att uuid:=gen_random_uuid();
 s_old uuid:=gen_random_uuid(); s_fresh uuid:=gen_random_uuid(); s_gone uuid:=gen_random_uuid(); r text:=''; n int;
begin
 select id into acc from public.app_accounts a where not exists(select 1 from private.account_closure_requests q where q.account_id=a.id) and not exists(select 1 from private.closure_executions_v5 x where x.account_id=a.id) order by created_at limit 1;
 set local session_replication_role=replica;
 insert into private.account_closure_requests(id,account_id,state,revision) values(req,acc,'REQUESTED',1);
 insert into private.closure_executions_v5(account_id,request_id,generation,policy_id,policy_sha256,binding) values(acc,req,gen,gen_random_uuid(),repeat('a',64),'{}');
 insert into private.closure_actions_v5(id,generation,account_id,kind,bucket,object_path,attempt_id,state,dispatched_at) values
  (s_old,gen,acc,'STORAGE_DELETE','profile-media',acc::text||'/old.jpg',att,'DISPATCHED',clock_timestamp()-interval '1 hour'),
  (s_fresh,gen,acc,'STORAGE_DELETE','profile-media',acc::text||'/fresh.jpg',att,'DISPATCHED',clock_timestamp()-interval '5 minutes'),
  (s_gone,gen,acc,'STORAGE_DELETE','profile-media',acc::text||'/gone.jpg',att,'DISPATCHED',clock_timestamp()-interval '1 hour');
 insert into private.closure_actions_v5(generation,account_id,kind,attempt_id,state,dispatched_at) values(gen,acc,'AUTH_IDENTITY_ERASE',att,'DISPATCHED',clock_timestamp()-interval '1 hour');
 insert into storage.objects(bucket_id,name) values('profile-media',acc::text||'/old.jpg'),('profile-media',acc::text||'/fresh.jpg');
 update private.closure_actions_v5 x set state='PENDING',dispatched_at=null,attempt_id=gen_random_uuid()
  where x.generation=gen and x.kind='STORAGE_DELETE' and x.state='DISPATCHED' and x.dispatched_at<=clock_timestamp()-interval '15 minutes'
   and exists(select 1 from storage.objects o where o.bucket_id=x.bucket and o.name=x.object_path);
 get diagnostics n=row_count;
 select string_agg(case id when s_old then 'old' when s_fresh then 'fresh' when s_gone then 'gone' else 'auth' end||'='||state||'/'||(attempt_id<>att),' ' order by kind,object_path) into r from private.closure_actions_v5 where generation=gen;
 if position('update private.closure_actions_v5 x set state=''PENDING'',dispatched_at=null,attempt_id=gen_random_uuid()' in pg_get_functiondef('public.rpc_claim_account_closure_action_service(uuid,uuid)'::regprocedure))=0 then r:=r||' BODY_MISSING'; end if;
 raise exception 'WI12_F325_PROOF rows=% %', n, r;
end $p$;
