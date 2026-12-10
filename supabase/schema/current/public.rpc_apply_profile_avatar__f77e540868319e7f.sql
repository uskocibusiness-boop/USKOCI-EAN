CREATE OR REPLACE FUNCTION public.rpc_apply_profile_avatar(p_asset_id uuid, p_expected_avatar_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; p public.app_profiles; receipt jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=auth.uid() and scope='AVATAR' and state='READY';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 select * into p from public.app_profiles where id=a.profile_id and account_id=auth.uid() and profile_status in('DRAFT','ACTIVE') for update;
 if not found then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501'; end if;
 select * into a from private.owned_media_assets where id=a.id for update;
 if a.avatar_apply_receipt is not null then return a.avatar_apply_receipt; end if;
 if not a.selected then raise exception 'MEDIA_NOT_EDITABLE' using errcode='55000'; end if;
 if p.avatar_path is distinct from p_expected_avatar_path or a.avatar_source_marker is distinct from encode(extensions.digest((to_jsonb(p)-ARRAY['worker_dispatch_eligible_since','worker_dispatch_clock_source'])::text,'sha256'),'hex')
 then raise exception 'MEDIA_VERSION_CONFLICT' using errcode='PT409'; end if;
 update public.app_profiles set avatar_path=a.storage_path where id=p.id;
 receipt:=jsonb_build_object('profileId',p.id,'accountId',auth.uid(),'assetId',a.id,'avatarPath',a.storage_path,'saved',true,'authoritative',true);
 update private.owned_media_assets set avatar_apply_receipt=receipt where id=a.id;
 return receipt;
end $function$
