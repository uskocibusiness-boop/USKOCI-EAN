CREATE OR REPLACE FUNCTION public.rpc_set_push_device(p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid:=auth.uid(); d public.notification_push_devices%rowtype;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_expo_push_token is null or p_expo_push_token !~ '^(ExpoPushToken|ExponentPushToken)\[[A-Za-z0-9_-]+\]$'
     or p_platform is null or p_platform not in ('IOS','ANDROID') or p_active is null
     or p_expected_revision is null or p_expected_revision<0 then
    raise exception 'INVALID_PUSH_REGISTRATION' using errcode='22023'; end if;
  -- Serialize the transport address across users, including initial insert and
  -- account switches. A lock-hash collision only serializes unrelated tokens.
  perform pg_advisory_xact_lock(hashtextextended('uskoci:push-token:'||p_expo_push_token,0));
  select * into d from public.notification_push_devices
    where user_id=v_uid and expo_push_token=p_expo_push_token for update;
  if found then
    -- Exact retry returns the original acknowledged revision. A delayed enable
    -- cannot cross a later revoke or cross-account rebinding revision.
    if d.revision=p_expected_revision+1 and d.active=p_active and d.platform=p_platform then
      return jsonb_build_object('id',d.id,'revision',d.revision,'active',d.active,'platform',d.platform,'lastSeenAt',d.last_seen_at);
    end if;
    if d.revision<>p_expected_revision then raise exception 'PUSH_REVISION_CONFLICT' using errcode='PT409'; end if;
  elsif p_expected_revision<>0 then
    raise exception 'PUSH_REVISION_CONFLICT' using errcode='PT409';
  end if;
  if p_active then
    -- One Expo address must never deliver two logged-in accounts' notifications.
    -- No foreign row or identifier is returned to this authenticated caller.
    update public.notification_push_devices set active=false,revision=revision+1
      where expo_push_token=p_expo_push_token and user_id<>v_uid and active;
  end if;
  if d.id is null then
    -- Revoking an unseen token creates an inactive tombstone: late revision-0
    -- registration must fail instead of resurrecting after logout.
    insert into public.notification_push_devices(user_id,expo_push_token,platform,active,revision)
      values(v_uid,p_expo_push_token,p_platform,p_active,1) returning * into d;
  else
    update public.notification_push_devices set platform=p_platform,active=p_active,
      revision=revision+1,last_seen_at=statement_timestamp() where id=d.id returning * into d;
  end if;
  return jsonb_build_object('id',d.id,'revision',d.revision,'active',d.active,'platform',d.platform,'lastSeenAt',d.last_seen_at);
end
$function$
