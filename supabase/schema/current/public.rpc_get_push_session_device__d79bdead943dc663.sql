CREATE OR REPLACE FUNCTION public.rpc_get_push_session_device(p_expected_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); sid uuid; d public.notification_push_devices%rowtype; n integer;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 begin sid:=(auth.jwt()->>'session_id')::uuid; exception when invalid_text_representation then raise exception 'AUTH_REQUIRED' using errcode='28000'; end;
 if not private.push_session_valid(u,sid) then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select count(*) into n from public.notification_push_devices where user_id=u and active and bound_session_id=sid and bound_revision=revision;
 if n<>1 then return jsonb_build_object('kind',case when n=0 then 'NONE' else 'AMBIGUOUS' end); end if;
 select * into d from public.notification_push_devices where user_id=u and active and bound_session_id=sid and bound_revision=revision;
 return jsonb_build_object('kind','DEVICE','id',d.id,'revision',d.revision,'expoPushToken',d.expo_push_token,'platform',d.platform);
end $function$
