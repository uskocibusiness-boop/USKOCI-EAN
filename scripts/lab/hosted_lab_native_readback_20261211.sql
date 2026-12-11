-- Read-only checkpoint for the isolated hosted LAB. Never run this against DEV
-- as a substitute for its independent read-only source capture.
WITH RECURSIVE tree AS (
  SELECT id, parent_id, 0 AS depth, ARRAY[id] AS path
    FROM private.work_taxonomy_categories
   WHERE state = 'ESTABLISHED' AND parent_id IS NULL
  UNION ALL
  SELECT c.id, c.parent_id, t.depth + 1, t.path || c.id
    FROM private.work_taxonomy_categories c
    JOIN tree t ON c.parent_id = t.id
   WHERE c.state = 'ESTABLISHED' AND NOT c.id = ANY(t.path)
), facts AS (
  SELECT
    (SELECT count(*) FROM uskoci_lab.environment_marker
      WHERE project_ref = 'fvyqqudqvizjrxaflhex') AS lab_markers,
    (SELECT count(*) FROM auth.users) AS auth_users,
    (SELECT count(*) FROM storage.objects) AS storage_objects,
    (SELECT count(*) FROM cron.job WHERE active) AS active_cron,
    (SELECT count(*) FROM private.rs_district_boundary) AS districts,
    (SELECT md5(string_agg(code || encode(extensions.st_asewkb(geom), 'hex'), ''
                       ORDER BY code)) FROM private.rs_district_boundary) AS district_fingerprint,
    (SELECT count(*) FROM private.work_taxonomy_categories
      WHERE state = 'ESTABLISHED') AS v2_active,
    (SELECT count(*) FROM tree) AS v2_reachable,
    (SELECT count(*) FROM private.work_taxonomy_category_modes) AS v2_modes,
    (SELECT count(*) FROM private.closure_dataset_catalog_v5) AS closure_categories,
    (SELECT count(*) FROM private.marketplace_config) AS marketplace_config_rows,
    (SELECT value FROM private.marketplace_config
      WHERE key = 'match_v1_dispatch') AS dispatch_config,
    (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname IN ('private', 'public')) AS app_functions,
    (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname IN ('private', 'public') AND c.relkind = 'r') AS app_tables
)
SELECT *,
       lab_markers = 1 AND auth_users = 0 AND storage_objects = 0 AND active_cron = 0
       AND districts = 25 AND district_fingerprint = 'c1f800218e17cfa100e6ecea6ec62fa1'
       AND v2_active = 369 AND v2_reachable = v2_active AND v2_modes = 392
       AND closure_categories = 15 AND marketplace_config_rows = 1
       AND (dispatch_config->>'workerNotifyPerTransaction')::integer = 1000
       AS checkpoint_pass
  FROM facts;
