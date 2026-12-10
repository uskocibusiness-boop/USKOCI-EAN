CREATE OR REPLACE FUNCTION public.rpc_get_push_device(p_expo_push_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid:=auth.uid(); d public.notification_push_devices%rowtype;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_expo_push_token is null or p_expo_push_token !~ '^(ExpoPushToken|ExponentPushToken)\[[A-Za-z0-9_-]+\]$' then
    raise exception 'INVALID_PUSH_TOKEN' using errcode='22023'; end if;
  select * into d from public.notification_push_devices where user_id=v_uid and expo_push_token=p_expo_push_token;
  if not found then return jsonb_build_object('exists',false,'revision',0,'active',false); end if;
  return jsonb_build_object('exists',true,'id',d.id,'revision',d.revision,'active',d.active,'platform',d.platform,'lastSeenAt',d.last_seen_at);
end
$function$
