-- SOURCE ONLY: retire the orphan V1 server-grammar proof pair. Current V2
-- capture uses Gemini semantics and structural SQL validation. This pair has
-- no current SQL, app or Edge caller; historical migrations remain intact.
-- Admit only in the coordinated R10 package after a fresh caller census.
DO $source_only$ BEGIN RAISE EXCEPTION 'TAXONOMY_GRAMMAR_RETIREMENT_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ DECLARE v_cron boolean; BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_GRAMMAR_OWNER_REQUIRED'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'TAXONOMY_GRAMMAR_R10_GATES_OPEN'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('private.taxonomy_ai_claim_review_v1(text,jsonb)')))
      IS DISTINCT FROM '544a3c741a32aaf1a11cddc260a88213'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_ai_claim_review_v1(text,jsonb)'))
      IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_ai_claim_review_v1(text,jsonb)'))
      IS DISTINCT FROM 'postgres'
  OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_natural_task_preview_v1(text)')))
      IS DISTINCT FROM '81ec046c57531734c59ac8ab0795be07'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_natural_task_preview_v1(text)'))
      IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_natural_task_preview_v1(text)'))
      IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'TAXONOMY_GRAMMAR_PREIMAGE_MISMATCH'; END IF;
 IF to_regclass('cron.job') IS NOT NULL THEN
  EXECUTE 'SELECT EXISTS (SELECT 1 FROM cron.job WHERE command ~* ''(taxonomy_ai_claim_review_v1|taxonomy_natural_task_preview_v1)'')' INTO v_cron;
  IF v_cron THEN RAISE EXCEPTION 'TAXONOMY_GRAMMAR_CRON_CALLER'; END IF;
 END IF;
END $preflight$;

DROP FUNCTION private.taxonomy_ai_claim_review_v1(text,jsonb) RESTRICT;
DROP FUNCTION private.taxonomy_natural_task_preview_v1(text) RESTRICT;

DO $postflight$ BEGIN
 IF to_regprocedure('private.taxonomy_ai_claim_review_v1(text,jsonb)') IS NOT NULL
  OR to_regprocedure('private.taxonomy_natural_task_preview_v1(text)') IS NOT NULL
  OR EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname NOT IN ('pg_catalog','information_schema') AND p.prokind IN ('f','p')
      AND p.prosrc ~* '(taxonomy_ai_claim_review_v1|taxonomy_natural_task_preview_v1)')
 THEN RAISE EXCEPTION 'TAXONOMY_GRAMMAR_CALLER_REMAINS'; END IF;
END $postflight$;
COMMIT;
