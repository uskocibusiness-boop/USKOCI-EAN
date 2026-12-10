CREATE OR REPLACE FUNCTION public.rpc_redact_account_closure_step_service(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;act private.closure_actions_v5;s private.closure_redaction_steps_v5;
 r record;plan jsonb;where_sql text;rel regclass;sets text;cnt integer:=0;more boolean;finished boolean;next_row jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 perform private.closure_erasure_assert_current_v5(e);
 select * into act from private.closure_actions_v5 where id=p_action_id and generation=e.generation and account_id=e.account_id for update;
 if not found or act.kind<>'RELATIONAL_REDACT' or p_attempt_id is null or act.attempt_id is distinct from p_attempt_id or act.state='PENDING' then raise exception 'CLOSURE_ATTEMPT_STALE' using errcode='PT409';end if;
 if exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED') then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
 select * into s from private.closure_redaction_steps_v5 where action_id=act.id and state='PENDING' order by ordinal limit 1 for update;
 if found then
  where_sql:=private.closure_redaction_scope_v5(s.relation_name);rel:=s.relation_name::regclass;
  if where_sql is null then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
  for r in execute format('select t.ctid as row_ctid,to_jsonb(t) as row_json from %s t where (%s) and private.closure_redaction_patch_v5($2,to_jsonb(t),$1,$3) is not null order by t.ctid limit 100 for update of t',rel,where_sql) using e.account_id,s.relation_name,e.generation loop
   plan:=private.closure_redaction_patch_v5(s.relation_name,r.row_json,e.account_id,e.generation);
   if plan is null then continue;end if;
   insert into private.closure_redaction_certificate_v5 values(pg_backend_pid(),txid_current(),e.account_id,e.generation,act.id,rel::oid,plan->>'operation',
    encode(extensions.digest(convert_to(r.row_json::text,'UTF8'),'sha256'),'hex'),plan->'patch');
   if plan->>'operation'='DELETE' then
    execute format('delete from %s where ctid=$1',rel) using r.row_ctid;
   elsif plan->>'operation'='UPDATE' then
    select string_agg(format('%I=(jsonb_populate_record(NULL::%s,$2)).%I',k,rel,k),',' order by k) into sets from jsonb_object_keys(plan->'patch') k;
    execute format('update %s as target set %s where ctid=$1 returning to_jsonb(target)',rel,sets) into next_row using r.row_ctid,plan->'patch';
    if rel='public.needs'::regclass and plan->'patch'@>'{"approximate_lat":null,"approximate_lng":null}'::jsonb and next_row->'approx_geog' is distinct from 'null'::jsonb then raise exception 'ERASURE_GENERATED_LOCATION_NOT_CLEAN';end if;
   else raise exception 'ERASURE_PATCH_INVALID';end if;
   delete from private.closure_redaction_certificate_v5 where backend_pid=pg_backend_pid() and transaction_id=txid_current();cnt:=cnt+1;
  end loop;
  execute format('select exists(select 1 from %s t where (%s) and private.closure_redaction_patch_v5($2,to_jsonb(t),$1,$3) is not null)',rel,where_sql) into more using e.account_id,s.relation_name,e.generation;
  if not more and rel='public.ai_structured_facts'::regclass and exists(select 1 from public.ai_structured_facts f where account_id=e.account_id and not exists(select 1 from private.retention_holds h where h.account_id=e.account_id and h.active and h.conversation_id=f.conversation_id)) then raise exception 'ERASURE_FOREIGN_REFERENCE';end if;
  update private.closure_redaction_steps_v5 set affected_rows=affected_rows+cnt,state=case when more then 'PENDING' else 'VERIFIED' end,verified_at=case when more then null else clock_timestamp() end where action_id=act.id and ordinal=s.ordinal;
 end if;
 finished:=not exists(select 1 from private.closure_redaction_steps_v5 where action_id=act.id and state<>'VERIFIED');
 if finished and act.state<>'VERIFIED' then update private.closure_actions_v5 set state='VERIFIED',verified_at=clock_timestamp(),evidence='RELATIONAL_ORDINARY_CONTENT_ERASED' where id=act.id;end if;
 return jsonb_build_object('accountId',e.account_id,'generation',e.generation,'actionId',act.id,'attemptId',act.attempt_id,'kind','RELATIONAL_REDACT',
  'state',case when finished then 'VERIFIED' else 'DISPATCHED' end,'rowsChanged',cnt,'completedSteps',(select count(*) from private.closure_redaction_steps_v5 where action_id=act.id and state='VERIFIED'),
  'totalSteps',cardinality(private.closure_redaction_relations_v5()),'authoritative',true);
end $function$
