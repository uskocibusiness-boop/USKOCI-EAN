CREATE OR REPLACE FUNCTION private.validate_need_v2_fact_pre_country(p_key text, p_value jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if p_key='need.task_geography' then perform private.normalize_task_geography(p_value); end if;
  perform private.validate_need_v2_fact_pre_location(p_key,p_value);
end;
$function$
