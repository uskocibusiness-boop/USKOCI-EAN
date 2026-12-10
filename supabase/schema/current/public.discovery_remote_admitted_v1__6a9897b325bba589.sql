CREATE OR REPLACE FUNCTION public.discovery_remote_admitted_v1(p_need_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Same visibility as the discovery list: a hidden, draft or closed task answers false.
  SELECT EXISTS(SELECT 1 FROM public.needs n WHERE n.id=p_need_id AND n.status IN ('PUBLISHED','SELECTION') AND n.published_at IS NOT NULL)
    AND coalesce(private.taxonomy_need_scope_admitted_v2(p_need_id,'REMOTE'),false);
$function$
