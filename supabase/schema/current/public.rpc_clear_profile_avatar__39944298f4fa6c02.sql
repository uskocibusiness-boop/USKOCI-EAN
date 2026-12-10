CREATE OR REPLACE FUNCTION public.rpc_clear_profile_avatar(p_profile_id uuid, p_expected_avatar_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into p from public.app_profiles where id=p_profile_id and account_id=auth.uid() and profile_status in('DRAFT','ACTIVE') for update;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if p.avatar_path is not null then
  if p.avatar_path is distinct from p_expected_avatar_path then raise exception 'MEDIA_VERSION_CONFLICT' using errcode='PT409'; end if;
  update public.app_profiles set avatar_path=null where id=p.id;
 end if;
 return public.rpc_read_profile_avatar(p.id);
end $function$
