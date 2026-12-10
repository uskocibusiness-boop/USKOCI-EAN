CREATE OR REPLACE FUNCTION public.fn_need_urgency(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case when n.id is null then null else jsonb_build_object(
    'needId', n.id,
    'level', 'NORMAL',
    'activatedAt', null,
    'expiresAt', null,
    'policyVersion', null,
    'reasonCodes', jsonb_build_array('URGENCY_RETIRED'),
    'authoritative', true)
  end
  from public.needs n where n.id = p_need_id;
$function$
