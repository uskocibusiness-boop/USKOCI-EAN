CREATE OR REPLACE FUNCTION public.rpc_support_find_context_v5(p_expected_user_id uuid, p_kind text, p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);cid uuid;begin
 if p_kind is null or p_kind not in('TASK','AGREEMENT','AGREEMENT_MESSAGE','GROUP_MESSAGE','TASK_REVIEW','SAFETY_REPORT') or p_id is null then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
 -- A selected message can be evidence while the case context is its Agreement.
 -- Recovery still searches only this author's cases, never an operator inbox.
 select c.id into cid from private.support_cases_v5 c where c.account_id=u and(
  (c.context->>'kind'=p_kind and c.context->>'id'=p_id::text)
  or exists(select 1 from private.support_evidence_v5 e where e.case_id=c.id and e.submitted_by_account_id=u
   and e.source_kind=p_kind and e.source_id=p_id)) order by c.case_number desc limit 1;
 return jsonb_build_object('accountId',u,'caseId',cid,'authoritative',true);
end $function$
