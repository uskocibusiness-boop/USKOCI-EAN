CREATE OR REPLACE FUNCTION public.rpc_read_profile_avatar(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select * into p from public.app_profiles where id=p_profile_id and account_id=auth.uid();
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 return jsonb_build_object('profileId',p.id,'accountId',auth.uid(),'avatarPath',p.avatar_path,'authoritative',true);
end $function$
