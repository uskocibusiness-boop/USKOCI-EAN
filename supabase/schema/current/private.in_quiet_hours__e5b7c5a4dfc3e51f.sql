CREATE OR REPLACE FUNCTION private.in_quiet_hours(p_prefs notification_preferences)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case
    when not p_prefs.quiet_hours_enabled then false
    when p_prefs.quiet_start is null or p_prefs.quiet_end is null then false
    when p_prefs.quiet_start < p_prefs.quiet_end
      then (statement_timestamp() at time zone p_prefs.quiet_timezone)::time
             between p_prefs.quiet_start and p_prefs.quiet_end
    -- prelazak preko ponoci
    else (statement_timestamp() at time zone p_prefs.quiet_timezone)::time >= p_prefs.quiet_start
      or (statement_timestamp() at time zone p_prefs.quiet_timezone)::time <= p_prefs.quiet_end
  end;
$function$
