CREATE OR REPLACE FUNCTION public.rpc_read_qa_classification(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null or auth.uid() is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_need_id is null or p_client_request_id is null then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 return private.qa_ai_status(auth.uid(),p_need_id,p_client_request_id);
end $function$
