CREATE OR REPLACE FUNCTION public.rpc_dispatch_media_upload_service(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found or p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'MEDIA_ATTEMPT_STALE' using errcode='PT409'; end if;
 if a.state<>'STAGED' or a.dispatch_state<>'NOT_DISPATCHED' then return false; end if;
 update private.owned_media_assets set dispatch_state='DISPATCHING' where id=a.id;
 return true;
end $function$
