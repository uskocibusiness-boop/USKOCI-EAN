CREATE OR REPLACE FUNCTION private.taxonomy_worker_scoped_capability_preview_v1(p_execution_location_mode text, p_skill_label text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_scope text;
 v_preview jsonb;
 v_id uuid;
BEGIN
 v_scope:=private.taxonomy_execution_scope_v1(p_execution_location_mode);
 IF v_scope IS NULL THEN
  RETURN jsonb_build_object('action','CLARIFY','reason','WORKER_MODE_REQUIRED',
   'capabilityAuthority','NONE','notificationAuthority','NONE');
 END IF;
 v_preview:=private.taxonomy_preview_v1(p_skill_label);
 IF v_preview->>'action'='REUSE_EXISTING' THEN
  BEGIN v_id:=(v_preview->>'categoryId')::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CATALOG_ID_INVALID',
    'executionScope',v_scope,'capabilityAuthority','NONE','notificationAuthority','NONE');
  END;
  IF NOT EXISTS(
    SELECT 1 FROM private.work_taxonomy_category_modes m
    JOIN private.work_taxonomy_categories c ON c.id=m.category_id
    WHERE m.category_id=v_id AND m.execution_scope=v_scope AND c.state<>'RETIRED'
  ) THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','SKILL_NOT_IN_WORKER_MODE',
    'executionScope',v_scope,'capabilityAuthority','NONE','notificationAuthority','NONE');
  END IF;
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_legacy_kind_map
     WHERE category_id=v_id AND family_only)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE id=v_id AND parent_id IS NULL)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE parent_id=v_id AND state<>'RETIRED')
  THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CONFIRM_SPECIFIC_WORK_TYPE',
    'executionScope',v_scope,'capabilityAuthority','NONE','notificationAuthority','NONE');
  END IF;
 END IF;
 RETURN v_preview || jsonb_build_object(
  'executionScope',v_scope,'requiresWorkerReview',true,
  'requiresExplicitWorkerConfirmation',true,
  'capabilityAuthority','NONE','notificationAuthority','NONE');
END $function$
