CREATE OR REPLACE FUNCTION private.media_task_refs(cid uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select coalesce(array(select jsonb_array_elements_text(f.fact_value) from public.ai_structured_facts f where f.conversation_id=cid
  and f.fact_key='need.public_photo_paths' and f.superseded_at is null order by f.id),'{}'::text[]);
$function$
