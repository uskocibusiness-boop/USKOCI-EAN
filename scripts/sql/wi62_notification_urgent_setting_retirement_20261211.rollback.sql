-- Source-only rollback preimages; only for the paired candidate before a subsequent preferences change.
DO $source_only$ BEGIN RAISE EXCEPTION 'NOTIFICATION_PREFS_RETIREMENT_ROLLBACK_SOURCE_ONLY_R10_REQUIRED'; END $source_only$;
begin;
do $guard$ begin
  if md5(pg_get_functiondef('private.notification_preferences_settings(public.notification_preferences)'::regprocedure)) <> '0727a58c1212eef26da4456dd566440f' then raise exception 'NOTIFICATION_PREFS_POSTIMAGE_CHANGED: private.notification_preferences_settings'; end if;
  if md5(pg_get_functiondef('public.rpc_get_notification_preferences(uuid,text)'::regprocedure)) <> 'd2da265893320a50939be9b10546a1cd' then raise exception 'NOTIFICATION_PREFS_POSTIMAGE_CHANGED: public.rpc_get_notification_preferences'; end if;
  if md5(pg_get_functiondef('public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)'::regprocedure)) <> 'fb2b7f194f8af02bdef0cbb88716e2c5' then raise exception 'NOTIFICATION_PREFS_POSTIMAGE_CHANGED: public.rpc_set_notification_preferences'; end if;
end $guard$;
CREATE OR REPLACE FUNCTION private.notification_preferences_settings(p notification_preferences)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object(
    'in_app_enabled',p.in_app_enabled,'push_enabled',p.push_enabled,
    'opportunities_enabled',p.opportunities_enabled,'responses_enabled',p.responses_enabled,
    'dogovor_enabled',p.dogovor_enabled,'execution_enabled',p.execution_enabled,
    'recovery_enabled',p.recovery_enabled,'account_enabled',p.account_enabled,
    'quiet_hours_enabled',p.quiet_hours_enabled,'quiet_start',p.quiet_start,'quiet_end',p.quiet_end,
    'quiet_timezone',p.quiet_timezone,'urgent_overrides_quiet_hours',p.urgent_overrides_quiet_hours);
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_notification_preferences(p_expected_user_id uuid, p_role text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid:=auth.uid(); d public.notification_preferences%rowtype; v_exists boolean:=true;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_expected_user_id is null or p_expected_user_id<>v_uid then
    raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
  if p_role is null or p_role not in ('REQUESTER','WORKER') then
    raise exception 'INVALID_NOTIFICATION_ROLE' using errcode='22023'; end if;
  select * into d from public.notification_preferences where user_id=v_uid and role_context=p_role;
  if not found then
    v_exists:=false;
    -- An absent row is revision0, with the existing emitter defaults. Reading
    -- never inserts a row and never acquires transport permission.
    d:=jsonb_populate_record(null::public.notification_preferences,
      '{"revision":0,"in_app_enabled":true,"push_enabled":false,"opportunities_enabled":true,
        "responses_enabled":true,"dogovor_enabled":true,"execution_enabled":true,
        "recovery_enabled":true,"account_enabled":true,"quiet_hours_enabled":false,
        "quiet_start":null,"quiet_end":null,"quiet_timezone":"Europe/Belgrade",
        "urgent_overrides_quiet_hours":false}'::jsonb);
    d.role_context:=p_role;
  end if;
  return jsonb_build_object('userId',v_uid,'exists',v_exists,'roleContext',d.role_context,'revision',d.revision,
    'updatedAt',d.updated_at,'settings',private.notification_preferences_settings(d));
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_set_notification_preferences(p_expected_user_id uuid, p_role text, p_settings jsonb, p_expected_revision bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid(); d public.notification_preferences%rowtype;
  wanted public.notification_preferences%rowtype; k text; v_canonical jsonb;
  v_keys constant text[]:=array['in_app_enabled','push_enabled','opportunities_enabled','responses_enabled',
    'dogovor_enabled','execution_enabled','recovery_enabled','account_enabled','quiet_hours_enabled',
    'quiet_start','quiet_end','quiet_timezone','urgent_overrides_quiet_hours'];
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  -- The mobile request captures its initiating account. A later token switch
  -- must fail here, before reads, locks or writes under the new authenticated user.
  if p_expected_user_id is null or p_expected_user_id<>v_uid then
    raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
  if p_role is null or p_role not in ('REQUESTER','WORKER') then
    raise exception 'INVALID_NOTIFICATION_ROLE' using errcode='22023'; end if;
  if p_expected_revision is null or p_expected_revision<0 or p_expected_revision=9223372036854775807
     or p_settings is null or jsonb_typeof(p_settings)<>'object' then
    raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
  if not (p_settings ?& v_keys) or exists(select 1 from jsonb_object_keys(p_settings) x where not(x=any(v_keys))) then
    raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
  foreach k in array v_keys loop
    if k in ('quiet_start','quiet_end') then
      if jsonb_typeof(p_settings->k) not in ('null','string')
         or (jsonb_typeof(p_settings->k)='string' and
           (p_settings->>k) !~ '^([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9](\.[0-9]{1,6})?)?$') then
        raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
    elsif k='quiet_timezone' then
      if jsonb_typeof(p_settings->k)<>'string'
         or not exists(select 1 from pg_catalog.pg_timezone_names z where z.name=p_settings->>k) then
        raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
    elsif jsonb_typeof(p_settings->k)<>'boolean' then
      raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023';
    end if;
  end loop;
  wanted:=jsonb_populate_record(null::public.notification_preferences,p_settings);
  if wanted.quiet_hours_enabled and (wanted.quiet_start is null or wanted.quiet_end is null) then
    raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
  v_canonical:=private.notification_preferences_settings(wanted);
  -- Serialize missing-row first writes as well as updates for this owner/role.
  -- No token, account switch, event, provider call or unrelated row is touched.
  perform pg_advisory_xact_lock(hashtextextended('uskoci:notification-prefs:'||v_uid::text||':'||p_role,0));
  select * into d from public.notification_preferences where user_id=v_uid and role_context=p_role for update;
  if found then
    if d.revision=p_expected_revision+1 and private.notification_preferences_settings(d)=v_canonical then
      return jsonb_build_object('userId',v_uid,'exists',true,'roleContext',d.role_context,'revision',d.revision,
        'updatedAt',d.updated_at,'settings',v_canonical);
    end if;
    if d.revision<>p_expected_revision then
      raise exception 'NOTIFICATION_PREFERENCES_REVISION_CONFLICT' using errcode='PT409'; end if;
    update public.notification_preferences set
      in_app_enabled=wanted.in_app_enabled,push_enabled=wanted.push_enabled,
      opportunities_enabled=wanted.opportunities_enabled,responses_enabled=wanted.responses_enabled,
      dogovor_enabled=wanted.dogovor_enabled,execution_enabled=wanted.execution_enabled,
      recovery_enabled=wanted.recovery_enabled,account_enabled=wanted.account_enabled,
      quiet_hours_enabled=wanted.quiet_hours_enabled,quiet_start=wanted.quiet_start,quiet_end=wanted.quiet_end,
      quiet_timezone=wanted.quiet_timezone,urgent_overrides_quiet_hours=wanted.urgent_overrides_quiet_hours
    where user_id=v_uid and role_context=p_role returning * into d;
  else
    if p_expected_revision<>0 then
      raise exception 'NOTIFICATION_PREFERENCES_REVISION_CONFLICT' using errcode='PT409'; end if;
    insert into public.notification_preferences(user_id,role_context,in_app_enabled,push_enabled,
      opportunities_enabled,responses_enabled,dogovor_enabled,execution_enabled,recovery_enabled,account_enabled,
      quiet_hours_enabled,quiet_start,quiet_end,quiet_timezone,urgent_overrides_quiet_hours)
    values(v_uid,p_role,wanted.in_app_enabled,wanted.push_enabled,wanted.opportunities_enabled,wanted.responses_enabled,
      wanted.dogovor_enabled,wanted.execution_enabled,wanted.recovery_enabled,wanted.account_enabled,
      wanted.quiet_hours_enabled,wanted.quiet_start,wanted.quiet_end,wanted.quiet_timezone,wanted.urgent_overrides_quiet_hours)
    on conflict(user_id,role_context) do nothing returning * into d;
    if not found then -- A concurrent trusted insert cannot be overwritten.
      raise exception 'NOTIFICATION_PREFERENCES_REVISION_CONFLICT' using errcode='PT409'; end if;
  end if;
  return jsonb_build_object('userId',v_uid,'exists',true,'roleContext',d.role_context,'revision',d.revision,
    'updatedAt',d.updated_at,'settings',private.notification_preferences_settings(d));
end
$function$;

commit;
