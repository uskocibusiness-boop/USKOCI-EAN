CREATE OR REPLACE FUNCTION public.rpc_revoke_data_export_download(p_receipt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 return private.revoke_data_export_receipt(p_receipt_id,auth.uid());
end $function$
