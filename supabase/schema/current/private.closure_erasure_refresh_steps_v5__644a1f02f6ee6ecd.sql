CREATE OR REPLACE FUNCTION private.closure_erasure_refresh_steps_v5(e private.closure_executions_v5)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.closure_redaction_steps_v5;remaining boolean;begin
 -- A peer may finish erasing a shared decision, or an explicitly scoped hold
 -- may be resolved separately. Recheck compiled predicates before the Auth
 -- boundary; a previously deferred row never becomes silently "already done".
 for s in select * from private.closure_redaction_steps_v5 where generation=e.generation and state='VERIFIED' order by ordinal loop
  execute format('select exists(select 1 from %s t where (%s) and private.closure_redaction_patch_v5($2,to_jsonb(t),$1,$3) is not null)',s.relation_name::regclass,private.closure_redaction_scope_v5(s.relation_name)) into remaining using e.account_id,s.relation_name,e.generation;
  if remaining then
   update private.closure_redaction_steps_v5 set state='PENDING',verified_at=null where action_id=s.action_id and ordinal=s.ordinal;
   update private.closure_actions_v5 set state='DISPATCHED',verified_at=null,evidence=null where id=s.action_id and state='VERIFIED';
  end if;
 end loop;
end $function$
