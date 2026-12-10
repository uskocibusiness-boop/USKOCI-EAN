CREATE OR REPLACE FUNCTION private.task_replacement_origin(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select d.result->'replacement' from private.need_draft_save_commands d
 where d.need_id=p_need_id and d.result->'replacement'->>'version'='TASK_REPLACEMENT_V1'
 order by d.created_at limit 1;
$function$
