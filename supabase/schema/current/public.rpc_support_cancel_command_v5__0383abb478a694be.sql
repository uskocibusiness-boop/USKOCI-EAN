CREATE OR REPLACE FUNCTION public.rpc_support_cancel_command_v5(p_expected_user_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);begin
 if p_client_request_id is null then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
 -- Opaque cancellation is safe even when an executor already restricts writes:
 -- no case/event/provider exists, and retained account subjects are not deleted.
 perform pg_advisory_xact_lock_shared(private.closure_account_key(u));perform pg_advisory_xact_lock(private.support_command_key_v5(u,p_client_request_id));perform private.support_auth_v5(u);
 insert into private.support_commands_v5(account_id,client_request_id,state) values(u,p_client_request_id,'CANCELLED') on conflict do nothing;
 return private.support_command_document_v5(u,p_client_request_id);
end $function$
