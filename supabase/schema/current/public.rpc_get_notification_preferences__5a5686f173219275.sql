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
$function$
