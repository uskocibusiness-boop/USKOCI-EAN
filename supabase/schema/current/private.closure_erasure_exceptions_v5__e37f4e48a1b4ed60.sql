CREATE OR REPLACE FUNCTION private.closure_erasure_exceptions_v5(a uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare reasons text[]:='{}';
begin
 if exists(select 1 from private.support_cases_v5 where account_id=a)
 or exists(select 1 from private.support_events_v5 where actor_account_id=a and body is not null)
 or exists(select 1 from private.support_decisions_v5 where operator_account_id=a)
 or exists(with refs as (
  select context->>'kind' kind,(context->>'id')::uuid id from private.support_cases_v5 where context?'id'
  union all select source_kind,source_id from private.support_evidence_v5)
  select 1 from refs r where
   (r.kind='TASK' and exists(select 1 from public.needs where id=r.id and requester_account_id=a))
   or(r.kind='AGREEMENT_MESSAGE' and exists(select 1 from public.agreement_messages where id=r.id and sender_account_id=a))
   or(r.kind='GROUP_MESSAGE' and exists(select 1 from private.group_messages_v5 where id=r.id and sender_account_id=a))
   or(r.kind='TASK_REVIEW' and exists(select 1 from private.ai_task_reviews where id=r.id and account_id=a)))
 or exists(select 1 from private.retention_holds where account_id=a and active and conversation_id is not null)
 or exists(select 1 from private.safety_reports where reporter_account_id=a or target_account_id=a)
 or exists(select 1 from public.agreements g where a in(g.requester_account_id,g.worker_account_id)
  and private.closure_erasure_agreement_protected_v5(g.id))
 then reasons:=array_append(reasons,'SCOPED_EVIDENCE_REVIEW_REQUIRED');end if;
 if private.media_owner_protected_v5(a) then reasons:=array_append(reasons,'MEDIA_EVIDENCE_REVIEW_REQUIRED');end if;
 if exists(select 1 from private.closure_scope_sources_v5 ss where account_id=a and scope_author is null and
  (case when source_kind='VERSION' then (select v.terms->>'scope_note' from public.agreement_versions v where v.agreement_id=ss.agreement_id and v.version::text=ss.source_id)
   else (select p.proposed_terms->>'scope_note' from public.agreement_change_proposals p where p.id::text=ss.source_id) end) is distinct from '') then reasons:=array_append(reasons,'HISTORY_ATTRIBUTION_REVIEW_REQUIRED');end if;
 if exists(select 1 from private.qa_ai_commands own join private.qa_ai_commands peer
  on (peer.policy_decision_id=own.policy_decision_id or peer.materiality_decision_id=own.materiality_decision_id)
  where (own.account_id=a or own.need_id in(select id from public.needs where requester_account_id=a)) and peer.account_id<>a
  and not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
   where e.account_id=peer.account_id and ac.kind='RELATIONAL_REDACT' and ac.state='VERIFIED')) then reasons:=array_append(reasons,'SHARED_DECISION_REVIEW_REQUIRED');end if;
 return reasons;
end $function$
