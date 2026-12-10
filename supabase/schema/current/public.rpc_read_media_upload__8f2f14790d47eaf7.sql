CREATE OR REPLACE FUNCTION public.rpc_read_media_upload(p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select * into a from private.owned_media_assets where account_id=auth.uid() and client_request_id=p_client_request_id and state<>'CANCELLED';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 return private.media_asset_document(a);
end $function$
