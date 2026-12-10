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
$function$
