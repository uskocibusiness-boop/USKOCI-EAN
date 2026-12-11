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
    (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname IN ('private', 'public') AND p.prokind IN ('f','p')) AS app_routines,
    to_regprocedure('public.rpc_get_worker_availability()') IS NULL
      AND to_regprocedure('public.rpc_save_worker_availability(text,jsonb)') IS NULL
      AND to_regprocedure('private.worker_availability_document(uuid)') IS NULL
      AND to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)') IS NULL
      AND to_regprocedure('private.worker_dispatch_time_admitted(uuid,uuid)') IS NULL
      AS retired_availability_absent,
    to_regprocedure('private.worker_saved_remote_only_v1(uuid)') IS NULL
      AS retired_remote_classifier_absent,
    md5(pg_get_functiondef('private.guard_profile_write()'::regprocedure))
      AS profile_guard_md5,
    md5(pg_get_functiondef('public.rpc_get_worker_profile_for_edit()'::regprocedure))
      AS worker_reader_md5,
    private.closure_source_digest_v5() AS closure_source_digest,
    private.closure_erasure_program_digest_v5() AS closure_erasure_digest,
    private.closure_schema_digest_v5_139() AS closure_schema_digest,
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
       AND app_routines = 756 AND retired_availability_absent
       AND retired_remote_classifier_absent
       AND profile_guard_md5 = 'cd040e6e6282cdaa99971867f66c494f'
       AND worker_reader_md5 = '8488ae4d6b02668f586f816a42bd8922'
       -- These are the observed LAB digests after the already applied,
       -- pinned C01/P01/P02 replay. This read-only assertion does not approve
       -- retention/closure execution or change their binding policy.
       AND closure_source_digest = 'bfe0e888554eb9a059d082517f19171247ca5db3354af330aa3be7bfcf717685'
       AND closure_erasure_digest = '173f6f19e12c995dec236682e4dca089d759816e39203ed541338d234f2e6d36'
       AND closure_schema_digest = '6ea37972d4590caf1c06b3a3fffd48e9e9dafcb1756ac18f6fd272e9c7b53a2a'
       AND (dispatch_config->>'workerNotifyPerTransaction')::integer = 1000
       AS checkpoint_pass
  FROM facts;
