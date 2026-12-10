CREATE OR REPLACE FUNCTION public.rpc_ai_read_need_turn_v2(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 return private.ai_need_turn_status(auth.uid(),p_conversation_id,p_client_request_id);
end $function$
