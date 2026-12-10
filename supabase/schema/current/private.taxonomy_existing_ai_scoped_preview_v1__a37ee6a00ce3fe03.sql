CREATE OR REPLACE FUNCTION private.taxonomy_existing_ai_scoped_preview_v1(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_scope text;
 v_raw jsonb;
 v_cat_id uuid;
 v_action text;
BEGIN
 v_scope:=private.taxonomy_execution_scope_v1(p_execution_location_mode);
 IF v_scope IS NULL THEN
  RETURN jsonb_build_object('action','CLARIFY','reason','EXECUTION_MODE_REQUIRED',
    'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;

 v_raw:=private.taxonomy_existing_ai_category_preview_v1(
   p_ai_category,p_public_description,p_explicit_required_skills);
 v_action:=v_raw->>'action';

 -- No speculative mode is ever substituted for a model suggestion.
 -- The claimed kind can reuse an established category ONLY if verified
 -- category-mode record exists for the relevant execution branch.
 IF v_action='SUGGEST_EXISTING_SERVICE' THEN
  BEGIN
   v_cat_id:=(v_raw->>'categoryId')::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CATALOG_ID_INVALID',
     'executionScope',v_scope,'classificationAuthority','NONE',
     'notificationAuthority','NONE');
  END;
  IF NOT EXISTS (
   SELECT 1 FROM private.work_taxonomy_category_modes m
   JOIN private.work_taxonomy_categories c ON c.id=m.category_id
   WHERE m.category_id=v_cat_id AND m.execution_scope=v_scope
     AND c.state<>'RETIRED'
  ) THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CATEGORY_NOT_IN_EXECUTION_SCOPE',
     'executionScope',v_scope,'requiresRequesterReview',true,
     'classificationAuthority','NONE','notificationAuthority','NONE');
  END IF;
  -- Parent/family names cannot be auto-interpreted as specific competencies.
  IF EXISTS (SELECT 1 FROM private.work_taxonomy_legacy_kind_map
             WHERE category_id=v_cat_id AND family_only)
    OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE id=v_cat_id AND parent_id IS NULL)
    OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE parent_id=v_cat_id AND state<>'RETIRED')
  THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CHOOSE_SPECIFIC_SERVICE',
     'executionScope',v_scope,'requiresRequesterReview',true,
     'classificationAuthority','NONE','notificationAuthority','NONE');
  END IF;
 END IF;

 -- For novel labels, the desired mode becomes a mandatory future binding,
 -- never a second free-floating category that the app cannot browse.
 -- Registration remains OFF and this function performs zero writes.
 RETURN v_raw || jsonb_build_object(
  'executionScope',v_scope,'requiresModeBinding',true,
  'requiresRequesterReview',true,'classificationAuthority','NONE',
  'notificationAuthority','NONE');
END $function$
