CREATE OR REPLACE FUNCTION private.worker_ai_source_hash(aid uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(coalesce(private.worker_ai_source(aid),'null'::jsonb)::text,'sha256'),'hex');
$function$
