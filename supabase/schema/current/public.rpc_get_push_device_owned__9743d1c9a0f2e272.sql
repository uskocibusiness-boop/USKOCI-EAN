CREATE OR REPLACE FUNCTION public.rpc_get_push_device_owned(p_expected_user_id uuid, p_expo_push_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); sid uuid; d public.notification_push_devices%rowtype; result jsonb;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 begin sid:=(auth.jwt()->>'session_id')::uuid; exception when invalid_text_representation then raise exception 'AUTH_REQUIRED' using errcode='28000'; end;
 if not private.push_session_valid(u,sid) then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_expo_push_token is null or length(p_expo_push_token)>256 then raise exception 'INVALID_PUSH_TOKEN' using errcode='22023'; end if;
 result:=public.rpc_get_push_device(p_expo_push_token);
 select * into d from public.notification_push_devices where user_id=u and expo_push_token=p_expo_push_token;
 return result||jsonb_build_object('sessionBound',coalesce(d.active and d.bound_session_id=sid and d.bound_revision=d.revision,false));
end $function$
