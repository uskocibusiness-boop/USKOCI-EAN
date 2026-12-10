CREATE OR REPLACE FUNCTION public.rpc_revoke_push_session(p_expected_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); sid uuid; d record; n integer:=0;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 begin sid:=(auth.jwt()->>'session_id')::uuid; exception when invalid_text_representation then raise exception 'AUTH_REQUIRED' using errcode='28000'; end;
 if sid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:push-user:'||u::text,0));
 for d in select id,expo_push_token from public.notification_push_devices where user_id=u and bound_session_id=sid order by expo_push_token loop
  perform pg_advisory_xact_lock(hashtextextended('uskoci:push-token:'||d.expo_push_token,0));
  update public.notification_push_devices set active=false,revision=revision+1,bound_session_id=null,bound_revision=null where id=d.id and user_id=u and bound_session_id=sid;
  if found then n:=n+1; end if;
 end loop;
 return jsonb_build_object('userId',u,'revoked',true);
end $function$
