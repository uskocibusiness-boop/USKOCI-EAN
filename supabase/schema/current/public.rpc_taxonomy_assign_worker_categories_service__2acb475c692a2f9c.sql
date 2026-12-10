CREATE OR REPLACE FUNCTION public.rpc_taxonomy_assign_worker_categories_service(p_worker_account_id uuid, p_category_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
  v_cat_id uuid;
  v_labels text[] := ARRAY[]::text[];
  v_label text;
  v_assigned integer := 0;
BEGIN
 PERFORM private.closure_assert_open(p_worker_account_id);
  IF p_worker_account_id IS NULL OR p_category_ids IS NULL THEN
    RAISE EXCEPTION 'WORKER_OR_CATEGORIES_NULL' USING errcode='22023';
  END IF;

  FOREACH v_cat_id IN ARRAY p_category_ids LOOP
    SELECT label INTO v_label
    FROM private.work_taxonomy_categories
    WHERE id = v_cat_id AND state <> 'RETIRED';

    IF v_label IS NOT NULL THEN
      v_labels := array_append(v_labels, v_label);

      INSERT INTO private.work_taxonomy_worker_capabilities (
        worker_account_id, category_id, confirmed_at, allow_related_offers, excluded, origin
      ) VALUES (
        p_worker_account_id, v_cat_id, statement_timestamp(), true, false, 'WORKER_CONFIRMED'
      ) ON CONFLICT (worker_account_id, category_id) DO UPDATE
        SET confirmed_at = statement_timestamp(), updated_at = statement_timestamp(), excluded = false;

      v_assigned := v_assigned + 1;
    END IF;
  END LOOP;

  -- Synchronize canonical labels into public.app_profiles.skills
  IF cardinality(v_labels) > 0 THEN
    UPDATE public.app_profiles
    SET skills = array(SELECT DISTINCT unnest(coalesce(skills, ARRAY[]::text[]) || v_labels)),
        updated_at = statement_timestamp()
    WHERE account_id = p_worker_account_id AND kind = 'WORKER';
  END IF;

  RETURN jsonb_build_object(
    'workerAccountId', p_worker_account_id,
    'assignedCount', v_assigned,
    'skills', to_jsonb(v_labels)
  );
END $function$
