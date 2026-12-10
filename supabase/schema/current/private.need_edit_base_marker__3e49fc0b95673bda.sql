CREATE OR REPLACE FUNCTION private.need_edit_base_marker(p_need_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'fingerprint',private.need_publication_fingerprint_snapshot(n.id)->>'canonicalFingerprint',
    'taskCountryCode',n.task_country_code,'taskTimezone',n.task_timezone
  )::text,'UTF8'),'sha256'),'hex') from public.needs n where n.id=p_need_id;
$function$
