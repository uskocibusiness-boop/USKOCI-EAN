BEGIN;

SET LOCAL statement_timeout='120s';

SET LOCAL lock_timeout='5s';

DO $lab_orphan$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
  OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
  OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
  OR (SELECT sum(cardinality(relations)) FROM private.closure_dataset_catalog_v5) <> 126
  OR private.closure_source_digest_v5() IS DISTINCT FROM 'd01e9d45ddd50a4a121c2a893983ef8d849c0c25ac7f30786ae6336774d14384'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '92d636202d67022442b68b73addff21b6a075f4984489814a1ce9bb95b5f5add'
  OR to_regprocedure('private.taxonomy_ai_claim_review_v1(text,jsonb)') IS NOT NULL OR to_regprocedure('private.taxonomy_natural_task_preview_v1(text)') IS NOT NULL
  OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
 THEN RAISE EXCEPTION 'LAB_ORPHAN_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_orphan$;

DO $preflight$ BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_GRAMMAR_ROLLBACK_OWNER_REQUIRED'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'TAXONOMY_GRAMMAR_ROLLBACK_R10_GATES_OPEN'; END IF;
 IF to_regprocedure('private.taxonomy_ai_claim_review_v1(text,jsonb)') IS NOT NULL
  OR to_regprocedure('private.taxonomy_natural_task_preview_v1(text)') IS NOT NULL
 THEN RAISE EXCEPTION 'TAXONOMY_GRAMMAR_ROLLBACK_OBJECT_PRESENT'; END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION private.taxonomy_natural_task_preview_v1(p_task text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_raw text;
 v_body text;
 v_prefix text;
 v_area_txt text;
 v_area integer;
 v_subject text;
 v_ids uuid[];
 v_version bigint;
 v_action text;
 v_scope text;
BEGIN
 IF p_task IS NULL OR char_length(btrim(p_task)) NOT BETWEEN 7 AND 1000
    OR p_task ~ '[<>{}\\]' OR p_task ~ '[[:cntrl:]]'
 THEN RETURN jsonb_build_object('action','CLARIFY','reason','INVALID_TEXT',
                                'notificationAuthority','NONE'); END IF;
 -- Trim only terminal sentence punctuation. Retain all actual work clauses.
 v_raw:=regexp_replace(
   private.taxonomy_normalize_v1(p_task),
   '[[:space:]]*[.!?]+[[:space:]]*$',''
 );
 IF EXISTS (
   SELECT 1 FROM private.work_taxonomy_risk_rules r
   WHERE r.enabled AND r.decision='BLOCKED' AND v_raw ~ r.pattern
 ) THEN RETURN jsonb_build_object('action','REJECT','reason','PROHIBITED_CONTENT',
                                   'notificationAuthority','NONE'); END IF;
 IF EXISTS (
   SELECT 1 FROM private.work_taxonomy_risk_rules r
   WHERE r.enabled AND r.decision='REVIEW_REQUIRED' AND v_raw ~ r.pattern
 ) THEN RETURN jsonb_build_object('action','SAFETY_REVIEW',
                                   'reason','POSSIBLY_REGULATED_CONTENT',
                                   'notificationAuthority','NONE'); END IF;

 -- Prefixes are vetted, non-user-editable data. Prefer longest matching one.
 SELECT x.normalized_prefix INTO v_prefix
 FROM private.work_taxonomy_sentence_prefixes x
 WHERE v_raw LIKE x.normalized_prefix||' %'
 ORDER BY char_length(x.normalized_prefix) DESC
 LIMIT 1;
 IF v_prefix IS NOT NULL THEN
   v_body:=substr(v_raw,char_length(v_prefix)+2);
 ELSE
   v_body:=v_raw;
 END IF;
 -- Only one explicit area format is safe to extract automatically here.
 -- Do NOT discard other tails, conjunctions, prices or qualifications.
 v_area_txt:=substring(v_body FROM
   '[[:space:]]+od[[:space:]]+([1-9][0-9]{0,3})[[:space:]]*(kvadrata|m2|m²)$');
 IF v_area_txt IS NOT NULL THEN
   v_area:=v_area_txt::integer;
   v_body:=regexp_replace(v_body,
     '[[:space:]]+od[[:space:]]+[1-9][0-9]{0,3}[[:space:]]*(kvadrata|m2|m²)$','');
 END IF;
 v_subject:=v_body;
 v_action:=split_part(v_subject,' ',1);
 v_scope:=substr(v_subject,char_length(v_action)+2);
 -- Avoid a bare "paint" action matching all kinds of objects.
 IF v_scope IS NULL OR char_length(v_scope)<3 THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','MISSING_VERIFIED_SCOPE',
                             'notificationAuthority','NONE'); END IF;
 SELECT catalog_version INTO v_version
 FROM private.work_taxonomy_control WHERE singleton=true;
 IF v_version IS NULL THEN RETURN jsonb_build_object('action','UNAVAILABLE',
   'reason','CATALOG_UNAVAILABLE','notificationAuthority','NONE'); END IF;

 -- Shared exact service resolver; no model-proposed IDs or freeform similarity.
 v_ids:=private.taxonomy_service_meaning_ids_v1(v_subject);
 IF coalesce(cardinality(v_ids),0)>1 THEN
  RETURN jsonb_build_object('action','CLARIFY','reason','AMBIGUOUS_SERVICE',
                            'catalogVersion',v_version,
                            'notificationAuthority','NONE');
 END IF;
 IF coalesce(cardinality(v_ids),0)=1 THEN
  RETURN jsonb_build_object(
   'action','REUSE_EXISTING','categoryId',v_ids[1],
   'normalizedAction',v_action,'normalizedScope',v_scope,
   'areaSqm',v_area,'catalogVersion',v_version,
   'requiresRequesterReview',true,'requiresFullEligibility',true,
   'proofType','VERIFIED_GRAMMAR','notificationAuthority','NONE');
 END IF;
 RETURN jsonb_build_object(
   'action','CLARIFY','reason','UNVERIFIED_SERVICE_OR_COMPOUND_TASK',
   'normalizedAction',v_action,'catalogVersion',v_version,
   'notificationAuthority','NONE');
END
$function$;

REVOKE ALL ON FUNCTION private.taxonomy_natural_task_preview_v1(text) FROM PUBLIC, anon, authenticated, service_role, postgres;

GRANT EXECUTE ON FUNCTION private.taxonomy_natural_task_preview_v1(text) TO postgres, service_role;

CREATE OR REPLACE FUNCTION private.taxonomy_ai_claim_review_v1(p_original_task text, p_claim jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_server jsonb;
 v_decision text;
BEGIN
 -- Always inspect the actual original task FIRST, even for malformed AI JSON.
 v_server:=private.taxonomy_natural_task_preview_v1(p_original_task);
 v_decision:=v_server->>'action';
 IF v_decision <> 'REUSE_EXISTING' THEN
   RETURN jsonb_build_object(
    'action',v_decision,'reason',coalesce(v_server->>'reason','NOT_VERIFIED'),
    'publishAuthority','NONE','notificationAuthority','NONE');
 END IF;
 IF p_claim IS NULL OR jsonb_typeof(p_claim)<>'object'
 OR NOT (p_claim ? 'categoryId')
 OR NOT (p_claim ? 'normalizedAction')
 OR NOT (p_claim ? 'normalizedScope')
 OR NOT (p_claim ? 'areaSqm')
 OR p_claim->>'categoryId' IS DISTINCT FROM v_server->>'categoryId'
 OR p_claim->>'normalizedAction' IS DISTINCT FROM v_server->>'normalizedAction'
 OR p_claim->>'normalizedScope' IS DISTINCT FROM v_server->>'normalizedScope'
 OR p_claim->>'areaSqm' IS DISTINCT FROM v_server->>'areaSqm'
 OR jsonb_typeof(p_claim->'categoryId') <> 'string'
 OR jsonb_typeof(p_claim->'normalizedAction') <> 'string'
 OR jsonb_typeof(p_claim->'normalizedScope') <> 'string'
 OR jsonb_typeof(p_claim->'areaSqm') NOT IN ('number','null') THEN
   RETURN jsonb_build_object('action','CLARIFY',
       'reason','AI_CLAIM_NOT_VERIFIED','publishAuthority','NONE',
       'notificationAuthority','NONE');
 END IF;
 RETURN jsonb_build_object(
   'action','READY_FOR_REQUESTER_REVIEW',
   'categoryId',v_server->>'categoryId',
   'normalizedAction',v_server->>'normalizedAction',
   'normalizedScope',v_server->>'normalizedScope',
   'areaSqm',v_server->'areaSqm',
   'catalogVersion',(v_server->>'catalogVersion')::bigint,
   'proofType','INDEPENDENT_SERVER_GRAMMAR',
   'requiresRequesterReview',true,
   'requiresFullEligibility',true,
   'publishAuthority','NONE','notificationAuthority','NONE');
END
$function$;

REVOKE ALL ON FUNCTION private.taxonomy_ai_claim_review_v1(text,jsonb) FROM PUBLIC, anon, authenticated, service_role, postgres;

GRANT EXECUTE ON FUNCTION private.taxonomy_ai_claim_review_v1(text,jsonb) TO postgres, service_role;

DO $postflight$ BEGIN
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
 THEN RAISE EXCEPTION 'TAXONOMY_GRAMMAR_ROLLBACK_POSTIMAGE_MISMATCH'; END IF;
END $postflight$;

COMMIT;
