CREATE OR REPLACE FUNCTION public.rpc_read_agreement_location_command(p_expected_user_id uuid, p_agreement_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); c private.agreement_location_commands;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_expected_user_id is distinct from u then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='42501'; end if;
 select * into c from private.agreement_location_commands where actor_account_id=u and agreement_id=p_agreement_id and client_request_id=p_client_request_id;
 return jsonb_build_object('found',found,'command',case when found then private.agreement_location_receipt(c) else null end);
end; $function$
