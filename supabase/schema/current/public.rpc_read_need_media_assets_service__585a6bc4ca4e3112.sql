CREATE OR REPLACE FUNCTION public.rpc_read_need_media_assets_service(p_need_id uuid, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; result jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 select * into n from public.needs where id=p_need_id;
 if not found or n.revision is distinct from p_expected_revision then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if not private.media_refs_ready(n.requester_account_id,n.public_photo_paths) then raise exception 'PUBLIC_MEDIA_NOT_READY' using errcode='55000'; end if;
 select coalesce(jsonb_agg(private.media_asset_document(a) order by position(a.storage_path in array_to_string(n.public_photo_paths,','))),'[]'::jsonb)
 into result from private.owned_media_assets a where a.storage_path=any(n.public_photo_paths);
 return result;
end $function$
