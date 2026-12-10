CREATE OR REPLACE FUNCTION public.rpc_read_preselection_qa_context(p_expected_user_id uuid, p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();n public.needs;is_owner boolean;active_worker boolean;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_need_id is null then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 select * into n from public.needs where id=p_need_id;
 if not found then raise exception 'NEED_NOT_FOUND' using errcode='42501';end if;
 is_owner:=n.requester_account_id=u;
 if not is_owner and (n.status not in('PUBLISHED','SELECTION') or private.safety_pair_blocked(u,n.requester_account_id)) then raise exception 'NEED_NOT_FOUND' using errcode='42501';end if;
 perform private.closure_assert_open(u,n.requester_account_id);
 active_worker:=exists(select 1 from public.app_profiles where account_id=u and kind='WORKER' and profile_status='ACTIVE');
 -- Numeric policy V5_QA_LIMITS_1 is present. Every exact content decision
 -- remains required by the canonical command and provider adapter.
 return jsonb_build_object('accountId',u,'needId',n.id,'needRevision',n.revision,'title',n.title,
 'mode',case when is_owner then 'OWNER' else 'PUBLIC' end,'publicRevision',n.status in('PUBLISHED','SELECTION'),
 'activeWorker',active_worker,'canAsk',not is_owner and active_worker and n.status in('PUBLISHED','SELECTION'),'canComposeAnswer',is_owner and n.status in('PUBLISHED','SELECTION'),
 'ratePolicyState','READY','ratePolicyCode',null,'questionMaxChars',500,'answerMaxChars',1000,
 'contentDecision','EXACT_SERVER_DECISION_REQUIRED','authoritative',true);
end $function$
