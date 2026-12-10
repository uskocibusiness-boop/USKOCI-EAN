CREATE OR REPLACE FUNCTION private.ai_test_price_microusd(p_prompt_tokens integer, p_output_tokens integer)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select ceil(coalesce(p_prompt_tokens,0) * 0.75 + coalesce(p_output_tokens,0) * 3.75)::bigint;
$function$
