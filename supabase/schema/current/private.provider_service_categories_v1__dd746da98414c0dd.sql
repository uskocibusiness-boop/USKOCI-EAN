CREATE OR REPLACE FUNCTION private.provider_service_categories_v1(a uuid)
 RETURNS TABLE(category_id uuid, label text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT DISTINCT c.id,c.label
 FROM private.work_taxonomy_worker_capabilities cap
 JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.worker_account_id=cap.worker_account_id AND m.category_id=cap.category_id AND m.active AND m.confirmed_at=cap.confirmed_at
 JOIN private.work_taxonomy_categories c ON c.id=cap.category_id AND c.state='ESTABLISHED'
 JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope=m.execution_scope
 WHERE cap.worker_account_id=a AND cap.origin='WORKER_CONFIRMED' AND NOT cap.excluded AND cap.updated_at<=m.confirmed_at
 AND private.taxonomy_category_path_valid_v1(c.id)
 AND EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.account_id=a AND p.kind='WORKER');
$function$
