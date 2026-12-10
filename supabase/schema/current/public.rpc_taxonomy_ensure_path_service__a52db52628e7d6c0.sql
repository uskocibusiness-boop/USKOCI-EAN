CREATE OR REPLACE FUNCTION public.rpc_taxonomy_ensure_path_service(p_path text[], p_execution_location_mode text DEFAULT 'STATIONARY'::text, p_related_labels text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
BEGIN
 RAISE EXCEPTION 'LEGACY_AUTO_CATEGORY_PATH_DISABLED_USE_REVIEWED_ADMISSION'
 USING ERRCODE='42501';
END $function$
