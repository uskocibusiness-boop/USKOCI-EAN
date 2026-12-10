CREATE OR REPLACE FUNCTION public.rpc_read_media_asset_service(p_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 select * into a from private.owned_media_assets where id=p_asset_id and state='READY';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 return private.media_asset_document(a);
end $function$
