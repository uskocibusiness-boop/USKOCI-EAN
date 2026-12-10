CREATE OR REPLACE FUNCTION public.rpc_discard_profile_avatar(p_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=auth.uid() and scope='AVATAR';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 perform 1 from public.app_profiles where id=a.profile_id and account_id=auth.uid() for update;
 select * into a from private.owned_media_assets where id=p_asset_id for update;
 if a.avatar_apply_receipt is not null then raise exception 'MEDIA_NOT_EDITABLE' using errcode='55000'; end if;
 update private.owned_media_assets set selected=false where id=a.id;
 return jsonb_build_object('assetId',a.id,'profileId',a.profile_id,'accountId',auth.uid(),'discarded',true,'authoritative',true);
end $function$
