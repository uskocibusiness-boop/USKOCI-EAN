CREATE OR REPLACE FUNCTION public.rpc_fail_qa_classification_service(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.qa_ai_commands;
begin
 if p_account_id is null or p_need_id is null or p_client_request_id is null or p_attempt_id is null then
  raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('v5-qa:'||p_account_id::text||':'||p_client_request_id::text,0));
 select * into c from private.qa_ai_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or c.need_id<>p_need_id or c.attempt_id is distinct from p_attempt_id then
  raise exception 'QA_CLASSIFICATION_NOT_FOUND' using errcode='42501';end if;
 if c.state<>'PROCESSING' then return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);end if;
 -- Honor retained canonical writers as well; never claim cancellation over an
 -- existing receipt. The owned client reads that receipt before classification.
 perform pg_advisory_xact_lock(hashtextextended(p_account_id::text||E'\n'||p_client_request_id::text,
  case when c.command_type='ASK' then 4412 else 4413 end));
 if exists(select 1 from private.preselection_qa_commands where actor_account_id=p_account_id and request_id=p_client_request_id) then
  return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);end if;
 -- Reuse the existing technical cancellation state (also used by the sweep).
 -- No policy decision, refund, lease refresh or repeat provider dispatch.
 update private.qa_ai_commands set state='CANCELLED',safe_reason_codes=array['QA_PROCESSING_FAILED'],updated_at=clock_timestamp()
  where id=c.id;
 return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);
end;
$function$
