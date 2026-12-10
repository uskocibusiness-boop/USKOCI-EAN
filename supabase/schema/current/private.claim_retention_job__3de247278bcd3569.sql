CREATE OR REPLACE FUNCTION private.claim_retention_job(p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;candidate record;c public.ai_conversations;v jsonb;j private.retention_jobs;now_at timestamptz;due timestamptz;token uuid;
 scan private.retention_scan_cursors;scope uuid:=coalesce(p_account_id,'00000000-0000-0000-0000-000000000000'::uuid);
begin
 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 b:=private.retention_execution_binding();if b is null then return jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');end if;
 if not coalesce(private.retention_ai_source_ready(),false) then return jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');end if;
 if p_account_id is not null then
  if not pg_try_advisory_xact_lock_shared(private.closure_account_key(p_account_id)) then return jsonb_build_object('kind','NONE');end if;
  if private.closure_account_restricted(p_account_id) then return jsonb_build_object('kind','NONE');end if;
 end if;
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:retention-scan:'||scope::text,0)) then return jsonb_build_object('kind','NONE');end if;
 insert into private.retention_scan_cursors(scope_id) values(scope) on conflict do nothing;
 select * into scan from private.retention_scan_cursors where scope_id=scope for update;
 now_at:=clock_timestamp();
 if scan.abandoned_at is not null and not exists(select 1 from public.ai_conversations c0 where c0.status='ABANDONED' and c0.retention_unbound_origin
  and not private.closure_account_restricted(c0.account_id) and c0.retention_abandoned_at is not null and (p_account_id is null or c0.account_id=p_account_id)
  and (c0.retention_abandoned_at,c0.id)>(scan.abandoned_at,scan.conversation_id)
  and c0.retention_abandoned_at<=now_at-make_interval(secs=>(b->>'retentionSeconds')::integer)) then
  scan.abandoned_at:=null;scan.conversation_id:=null;
 end if;
 for candidate in select c0.id,c0.account_id,c0.retention_abandoned_at from public.ai_conversations c0 where c0.status='ABANDONED' and c0.retention_unbound_origin and c0.retention_abandoned_at is not null
 and not private.closure_account_restricted(c0.account_id) and (p_account_id is null or c0.account_id=p_account_id) and c0.retention_abandoned_at<=now_at-make_interval(secs=>(b->>'retentionSeconds')::integer)
 and (scan.abandoned_at is null or (c0.retention_abandoned_at,c0.id)>(scan.abandoned_at,scan.conversation_id))
 order by c0.retention_abandoned_at,c0.id limit 100 loop
   -- Closure always precedes retention and parent locks. Busy/restricted accounts
   -- are skipped; no new CLAIMED row can deadlock its closure guard.
   if not pg_try_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id)) then continue;end if;
   if private.closure_account_restricted(candidate.account_id) then continue;end if;
   update private.retention_scan_cursors set abandoned_at=candidate.retention_abandoned_at,conversation_id=candidate.id where scope_id=scope;
   if not pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||candidate.account_id::text,0)) then continue;end if;
   select * into c from public.ai_conversations where id=candidate.id for update skip locked;if not found then continue;end if;
   now_at:=clock_timestamp();v:=private.retention_ai_candidate(c.id);if v is null then continue;end if;
   due:=(v->>'abandonedAt')::timestamptz+make_interval(secs=>(b->>'retentionSeconds')::integer);if due>now_at then continue;end if;
   if exists(select 1 from private.retention_holds where account_id=c.account_id and active and (conversation_id is null or conversation_id=c.id)) then continue;end if;
   select * into j from private.retention_jobs where conversation_id=c.id for update;
   if found and (j.status='SUCCEEDED' or j.attempt_number>=5 or (j.status='CLAIMED' and j.lease_until>now_at) or j.next_attempt_at>now_at) then continue;end if;
   token:=gen_random_uuid();
   insert into private.retention_jobs(account_id,conversation_id,status,attempt_id,attempt_number,lease_until,policy_id,policy_sha256,source_sha256,due_at)
   values(c.account_id,c.id,'CLAIMED',token,1,now_at+interval '120 seconds',(b->>'policyId')::uuid,b->>'sha256',v->>'sha256',due)
   on conflict(conversation_id) do update set status='CLAIMED',attempt_id=excluded.attempt_id,attempt_number=retention_jobs.attempt_number+1,
    lease_until=excluded.lease_until,policy_id=excluded.policy_id,policy_sha256=excluded.policy_sha256,source_sha256=excluded.source_sha256,due_at=excluded.due_at,
    next_attempt_at=null,last_code=null,result=null,updated_at=now_at returning * into j;
   perform private.audit_marketplace(null,'RETENTION_JOB_CLAIMED','SYSTEM',j.id,null,jsonb_build_object('attempt',j.attempt_number,'policyId',j.policy_id,'dataset',j.dataset));
   return jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,'dataset',j.dataset,'policyVersion',b->>'policyVersion');
 end loop;
 return jsonb_build_object('kind','NONE');
end $function$
