-- SOURCE ONLY: retire two orphan aggregate V1 match-tier wrappers. Current
-- matching calls taxonomy_scope_fit_v2; the separate requirement helper stays.
-- Historical migrations and business data are untouched. Admit only in the
-- coordinated R10 package after a fresh external-caller census.
DO $source_only$ BEGIN RAISE EXCEPTION 'TAXONOMY_CAPABILITY_TIER_RETIREMENT_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ DECLARE v_cron boolean; BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_CAPABILITY_TIER_OWNER_REQUIRED'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'TAXONOMY_CAPABILITY_TIER_R10_GATES_OPEN'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('private.taxonomy_capability_tier_v1(uuid,integer,uuid)')))
      IS DISTINCT FROM 'fa470ef81e607bc103a0657dce3cd8ba'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_capability_tier_v1(uuid,integer,uuid)'))
      IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_capability_tier_v1(uuid,integer,uuid)'))
      IS DISTINCT FROM 'postgres'
  OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)')))
      IS DISTINCT FROM '337e9ef3fa800d9e902c3d590b788d67'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)'))
      IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)'))
      IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'TAXONOMY_CAPABILITY_TIER_PREIMAGE_MISMATCH'; END IF;
 IF to_regclass('cron.job') IS NOT NULL THEN
  EXECUTE 'SELECT EXISTS (SELECT 1 FROM cron.job WHERE command ~* ''taxonomy_capability_tier(_inherited)?_v1'')' INTO v_cron;
  IF v_cron THEN RAISE EXCEPTION 'TAXONOMY_CAPABILITY_TIER_CRON_CALLER'; END IF;
 END IF;
END $preflight$;

DROP FUNCTION private.taxonomy_capability_tier_v1(uuid,integer,uuid) RESTRICT;
DROP FUNCTION private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid) RESTRICT;

DO $postflight$ BEGIN
 IF to_regprocedure('private.taxonomy_capability_tier_v1(uuid,integer,uuid)') IS NOT NULL
  OR to_regprocedure('private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)') IS NOT NULL
  OR EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname NOT IN ('pg_catalog','information_schema') AND p.prokind IN ('f','p')
      AND p.prosrc ~* 'taxonomy_capability_tier(_inherited)?_v1')
 THEN RAISE EXCEPTION 'TAXONOMY_CAPABILITY_TIER_CALLER_REMAINS'; END IF;
END $postflight$;
COMMIT;
