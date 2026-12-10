CREATE OR REPLACE FUNCTION public.rpc_rotate_push_device_owned(p_expected_user_id uuid, p_previous_device_id uuid, p_previous_revision bigint, p_expo_push_token text, p_platform text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); sid uuid; old_device public.notification_push_devices%rowtype; next_device public.notification_push_devices%rowtype; token text; result jsonb;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 begin sid:=(auth.jwt()->>'session_id')::uuid; exception when invalid_text_representation then raise exception 'AUTH_REQUIRED' using errcode='28000'; end;
 if not private.push_session_valid(u,sid) then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_previous_device_id is null or p_previous_revision is null or p_previous_revision<1 or p_expo_push_token is null or length(p_expo_push_token)>256 or p_expo_push_token!~'^(ExpoPushToken|ExponentPushToken)\[[A-Za-z0-9_-]+\]$' or p_platform is null or p_platform not in ('IOS','ANDROID') then raise exception 'INVALID_PUSH_REGISTRATION' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:push-user:'||u::text,0));
 select * into old_device from public.notification_push_devices where id=p_previous_device_id and user_id=u;
 if not found or not old_device.active or old_device.revision<>p_previous_revision or old_device.bound_revision is distinct from old_device.revision or old_device.bound_session_id is distinct from sid then raise exception 'PUSH_REVISION_CONFLICT' using errcode='PT409'; end if;
 if old_device.expo_push_token=p_expo_push_token or old_device.platform<>p_platform then raise exception 'INVALID_PUSH_REGISTRATION' using errcode='22023'; end if;
 for token in select x from unnest(array[old_device.expo_push_token,p_expo_push_token]) x order by x loop
  perform pg_advisory_xact_lock(hashtextextended('uskoci:push-token:'||token,0));
 end loop;
 -- Legacy N06 writers do not take the user lock; recheck after both token locks.
 select * into old_device from public.notification_push_devices where id=p_previous_device_id for update;
 if not old_device.active or old_device.revision<>p_previous_revision or old_device.bound_revision is distinct from old_device.revision or old_device.bound_session_id is distinct from sid then raise exception 'PUSH_REVISION_CONFLICT' using errcode='PT409'; end if;
 select * into next_device from public.notification_push_devices where user_id=u and expo_push_token=p_expo_push_token;
 if not private.push_session_valid(u,sid) then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform public.rpc_set_push_device(old_device.expo_push_token,old_device.platform,false,p_previous_revision);
 update public.notification_push_devices set bound_session_id=null,bound_revision=null where id=old_device.id;
 result:=public.rpc_set_push_device(p_expo_push_token,p_platform,true,coalesce(next_device.revision,0));
 update public.notification_push_devices set bound_session_id=sid,bound_revision=revision where id=(result->>'id')::uuid;
 return result||jsonb_build_object('sessionBound',true,'previousDeviceId',old_device.id,'previousRevision',p_previous_revision+1);
end $function$
