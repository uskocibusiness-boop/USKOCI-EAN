BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$ BEGIN
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '1880d4ea235d274b4d59f4c8c4d05499cb1209ab293317853d43f08468b27a97'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '66e2532bc05e86df91bd3768945afaecb939cec894dce5c215584807729192e9'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '9b08c2a37c3f91df768f638242b0cf5f7c7944fa070b5bd4ef725459b2c92184'
  OR EXISTS (SELECT 1 FROM private.closure_source_v5)
  OR EXISTS (SELECT 1 FROM private.closure_erasure_source_v5)
  OR EXISTS (SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
  OR EXISTS (SELECT 1 FROM pg_class WHERE relnamespace='private'::regnamespace AND relname = ANY(ARRAY['work_taxonomy_legacy_kind_map','work_taxonomy_risk_actions','work_taxonomy_sentence_prefixes','work_taxonomy_service_meanings','work_taxonomy_service_scopes','work_taxonomy_service_verbs','work_taxonomy_standard_coverage']))
  OR EXISTS (SELECT 1 FROM pg_proc WHERE pronamespace='private'::regnamespace AND proname = ANY(ARRAY['taxonomy_check_standard_coverage_v1','taxonomy_requirement_tier_inherited_v1','taxonomy_service_meaning_ids_v1','taxonomy_service_needs_disambiguation_v1']))
 THEN RAISE EXCEPTION 'SQL018_ROLLBACK_PREFLIGHT'; END IF;
END $preflight$;

-- Captured table definitions
CREATE TABLE "private"."work_taxonomy_legacy_kind_map" (
  "legacy_kind" text COLLATE "default" NOT NULL,
  "category_id" uuid NOT NULL,
  "authority" text COLLATE "default" NOT NULL,
  "family_only" boolean NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL,
  "mapped_at" timestamp with time zone NOT NULL
);
CREATE TABLE "private"."work_taxonomy_risk_actions" (
  "normalized_action" text COLLATE "default" NOT NULL,
  "policy_version" bigint NOT NULL,
  "enabled" boolean NOT NULL
);
CREATE TABLE "private"."work_taxonomy_sentence_prefixes" (
  "normalized_prefix" text COLLATE "default" NOT NULL,
  "provenance_ref" text COLLATE "default" NOT NULL
);
CREATE TABLE "private"."work_taxonomy_service_meanings" (
  "category_id" uuid NOT NULL,
  "canonical_action" text COLLATE "default" NOT NULL,
  "canonical_object" text COLLATE "default" NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL,
  "verified_at" timestamp with time zone NOT NULL
);
CREATE TABLE "private"."work_taxonomy_service_scopes" (
  "category_id" uuid NOT NULL,
  "normalized_scope" text COLLATE "default" NOT NULL,
  "scope_role" text COLLATE "default" NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL
);
CREATE TABLE "private"."work_taxonomy_service_verbs" (
  "category_id" uuid NOT NULL,
  "normalized_action" text COLLATE "default" NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL
);
CREATE TABLE "private"."work_taxonomy_standard_coverage" (
  "parent_category_id" uuid NOT NULL,
  "child_category_id" uuid NOT NULL,
  "verification" text COLLATE "default" NOT NULL,
  "evidence_ref" text COLLATE "default" NOT NULL,
  "reviewed_at" timestamp with time zone NOT NULL
);

-- Captured helper definitions
CREATE OR REPLACE FUNCTION private.taxonomy_check_standard_coverage_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM private.work_taxonomy_categories c
  JOIN private.work_taxonomy_categories p ON p.id=NEW.parent_category_id
  WHERE c.id=NEW.child_category_id AND c.parent_id=p.id
    AND c.state='ESTABLISHED' AND p.state='ESTABLISHED'
    AND EXISTS (
      SELECT 1 FROM private.work_taxonomy_category_modes cm
      JOIN private.work_taxonomy_category_modes pm
        ON pm.execution_scope=cm.execution_scope AND pm.category_id=p.id
      WHERE cm.category_id=c.id
    )
 ) THEN RAISE EXCEPTION 'TAXONOMY_COVERAGE_NOT_VERIFIED_PARENT_SCOPE'; END IF;
 RETURN NEW;
END $function$;
CREATE OR REPLACE FUNCTION private.taxonomy_requirement_tier_inherited_v1(p_req uuid, p_worker_account_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF p_req IS NULL OR p_worker_account_id IS NULL OR NOT EXISTS (
  SELECT 1 FROM private.work_taxonomy_categories c
  WHERE c.id=p_req AND c.state<>'RETIRED'
 ) THEN RETURN 'NO_SAFE_MATCH'; END IF;

 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_worker_capabilities w
  WHERE w.worker_account_id=p_worker_account_id
    AND w.category_id=p_req AND w.excluded
 ) THEN RETURN 'NO_SAFE_MATCH'; END IF;

 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_worker_capabilities w
  WHERE w.worker_account_id=p_worker_account_id
    AND w.category_id=p_req AND NOT w.excluded
 ) THEN RETURN 'EXACT'; END IF;

 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_worker_capabilities w
  JOIN private.work_taxonomy_relations r
    ON r.source_id=w.category_id AND r.target_id=p_req
  WHERE w.worker_account_id=p_worker_account_id AND NOT w.excluded
    AND r.relation='EQUIVALENT_VERIFIED' AND r.verification='VERIFIED'
    AND r.evidence_ref IS NOT NULL AND left(r.evidence_ref,3) <> 'AI_'
 ) THEN RETURN 'EQUIVALENT'; END IF;

 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_worker_capabilities w
  JOIN private.work_taxonomy_relations r
    ON r.source_id=w.category_id AND r.target_id=p_req
  JOIN private.work_taxonomy_related_acceptances a
    ON a.worker_account_id=w.worker_account_id
      AND a.source_category_id=w.category_id AND a.target_category_id=p_req
      AND a.relationship_version=r.version
  WHERE w.worker_account_id=p_worker_account_id AND NOT w.excluded
    AND w.allow_related_offers AND r.relation='CAPABILITY_CONFIRMED'
    AND r.verification='VERIFIED' AND r.evidence_ref IS NOT NULL AND left(r.evidence_ref,3) <> 'AI_'
 ) THEN RETURN 'RELATED_CONFIRMED'; END IF;

 -- Standard coverage tree walk with strict RELEVANCE CEILING (STOP LINE):
 -- Cannot walk up to Level 0 (Crown) or Level 1 (Macro Sectors).
 IF EXISTS (
  WITH RECURSIVE coverage(ancestor_id,visited,depth) AS (
    SELECT e.parent_category_id,
           ARRAY[e.child_category_id,e.parent_category_id]::uuid[],1
    FROM private.work_taxonomy_standard_coverage e
    JOIN private.work_taxonomy_categories c
      ON c.id=e.child_category_id AND c.parent_id=e.parent_category_id
         AND c.state='ESTABLISHED'
    JOIN private.work_taxonomy_categories p
      ON p.id=e.parent_category_id AND p.state='ESTABLISHED'
    WHERE e.child_category_id=p_req
      AND left(e.evidence_ref,3) <> 'AI_'
      -- RELEVANCE CEILING: Exclude Crown (parent_id IS NULL) and Sectors (parent is Crown)
      AND p.parent_id IS NOT NULL
      AND p.parent_id <> '00000000-0000-4000-8000-000000000001'::uuid
      AND EXISTS (
        SELECT 1 FROM private.work_taxonomy_category_modes cm
        JOIN private.work_taxonomy_category_modes pm
          ON pm.category_id=p.id AND pm.execution_scope=cm.execution_scope
        WHERE cm.category_id=c.id
      )
    UNION ALL
    SELECT e.parent_category_id,
           coverage.visited || e.parent_category_id,coverage.depth+1
    FROM coverage
    JOIN private.work_taxonomy_standard_coverage e
      ON e.child_category_id=coverage.ancestor_id
    JOIN private.work_taxonomy_categories c
      ON c.id=e.child_category_id AND c.parent_id=e.parent_category_id
        AND c.state='ESTABLISHED'
    JOIN private.work_taxonomy_categories p
      ON p.id=e.parent_category_id AND p.state='ESTABLISHED'
    WHERE coverage.depth<32
      AND left(e.evidence_ref,3) <> 'AI_'
      AND NOT e.parent_category_id=ANY(coverage.visited)
      -- RELEVANCE CEILING: Exclude Crown and Sectors from upward expansion
      AND p.parent_id IS NOT NULL
      AND p.parent_id <> '00000000-0000-4000-8000-000000000001'::uuid
      AND EXISTS (
        SELECT 1 FROM private.work_taxonomy_category_modes cm
        JOIN private.work_taxonomy_category_modes pm
          ON pm.category_id=p.id AND pm.execution_scope=cm.execution_scope
        WHERE cm.category_id=c.id
      )
  )
  SELECT 1 FROM coverage path
  JOIN private.work_taxonomy_worker_capabilities w
    ON w.category_id=path.ancestor_id
    AND w.worker_account_id=p_worker_account_id AND NOT w.excluded
  WHERE NOT EXISTS (
    SELECT 1 FROM private.work_taxonomy_worker_capabilities x
    WHERE x.worker_account_id=p_worker_account_id
      AND x.excluded AND x.category_id=ANY(path.visited)
  )
 ) THEN RETURN 'INHERITED_STANDARD'; END IF;

 RETURN 'NO_SAFE_MATCH';
END;
$function$;
CREATE OR REPLACE FUNCTION private.taxonomy_service_meaning_ids_v1(p_label text)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
 SELECT coalesce(array_agg(DISTINCT v.category_id),ARRAY[]::uuid[])
 FROM private.work_taxonomy_service_verbs v
 JOIN private.work_taxonomy_service_scopes s
   ON s.category_id=v.category_id
 JOIN private.work_taxonomy_service_meanings m
   ON m.category_id=v.category_id
 JOIN private.work_taxonomy_categories c
   ON c.id=v.category_id
 WHERE c.state<>'RETIRED'
   AND v.normalized_action =
     split_part(private.taxonomy_normalize_v1(p_label),' ',1)
   -- A numeric quantity (e.g. "2 sobe") is task SCOPE, not a work kind.
   -- Strip it only when the remaining complete phrase is VERIFIED in the
   -- trusted scope registry; "2 automobila" cannot become "sobe".
   AND s.normalized_scope =
     regexp_replace(
       substr(private.taxonomy_normalize_v1(p_label),
              char_length(v.normalized_action)+2),
       '^[1-9][0-9]{0,2}[[:space:]]+', ''
     )
$function$;
CREATE OR REPLACE FUNCTION private.taxonomy_service_needs_disambiguation_v1(p_label text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
 SELECT EXISTS (
   SELECT 1 FROM private.work_taxonomy_service_verbs v
   JOIN private.work_taxonomy_categories c ON c.id=v.category_id
   WHERE c.state<>'RETIRED'
     AND v.normalized_action=split_part(private.taxonomy_normalize_v1(p_label),' ',1)
 )
$function$;

-- Defaults
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "authority" SET DEFAULT 'NONE'::text;
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "family_only" SET DEFAULT true;
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "source_ref" SET DEFAULT 'WORK_KINDS_HEAD_V1'::text;
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "mapped_at" SET DEFAULT now();
ALTER TABLE "private"."work_taxonomy_risk_actions" ALTER COLUMN "policy_version" SET DEFAULT 1;
ALTER TABLE "private"."work_taxonomy_risk_actions" ALTER COLUMN "enabled" SET DEFAULT true;
ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "verification" SET DEFAULT 'VERIFIED'::text;
ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "reviewed_at" SET DEFAULT now();

-- Storage
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "legacy_kind" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "category_id" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "authority" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "family_only" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "mapped_at" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_risk_actions" ALTER COLUMN "normalized_action" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_risk_actions" ALTER COLUMN "policy_version" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_risk_actions" ALTER COLUMN "enabled" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ALTER COLUMN "normalized_prefix" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ALTER COLUMN "provenance_ref" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_service_meanings" ALTER COLUMN "category_id" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_service_meanings" ALTER COLUMN "canonical_action" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_service_meanings" ALTER COLUMN "canonical_object" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_service_meanings" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_service_meanings" ALTER COLUMN "verified_at" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_service_scopes" ALTER COLUMN "category_id" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_service_scopes" ALTER COLUMN "normalized_scope" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_service_scopes" ALTER COLUMN "scope_role" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_service_scopes" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_service_verbs" ALTER COLUMN "category_id" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_service_verbs" ALTER COLUMN "normalized_action" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_service_verbs" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "parent_category_id" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "child_category_id" SET STORAGE PLAIN;
ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "verification" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "evidence_ref" SET STORAGE EXTENDED;
ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "reviewed_at" SET STORAGE PLAIN;

-- Constraints
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ADD CONSTRAINT "work_taxonomy_legacy_kind_map_pkey" PRIMARY KEY (legacy_kind);
ALTER TABLE "private"."work_taxonomy_risk_actions" ADD CONSTRAINT "work_taxonomy_risk_actions_pkey" PRIMARY KEY (normalized_action);
ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ADD CONSTRAINT "work_taxonomy_sentence_prefixes_pkey" PRIMARY KEY (normalized_prefix);
ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_pkey" PRIMARY KEY (category_id);
ALTER TABLE "private"."work_taxonomy_service_scopes" ADD CONSTRAINT "work_taxonomy_service_scopes_pkey" PRIMARY KEY (category_id, normalized_scope);
ALTER TABLE "private"."work_taxonomy_service_verbs" ADD CONSTRAINT "work_taxonomy_service_verbs_pkey" PRIMARY KEY (category_id, normalized_action);
ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_pkey" PRIMARY KEY (child_category_id);
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ADD CONSTRAINT "work_taxonomy_legacy_kind_map_category_id_key" UNIQUE (category_id);
ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meaning_canonical_action_canonical_ob_key" UNIQUE (canonical_action, canonical_object);
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ADD CONSTRAINT "work_taxonomy_legacy_kind_map_authority_check" CHECK (authority = 'NONE'::text);
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ADD CONSTRAINT "work_taxonomy_legacy_kind_map_family_only_check" CHECK (family_only = true);
ALTER TABLE "private"."work_taxonomy_risk_actions" ADD CONSTRAINT "work_taxonomy_risk_actions_normalized_action_check" CHECK (char_length(normalized_action) >= 3 AND char_length(normalized_action) <= 50);
ALTER TABLE "private"."work_taxonomy_risk_actions" ADD CONSTRAINT "work_taxonomy_risk_actions_policy_version_check" CHECK (policy_version > 0);
ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ADD CONSTRAINT "work_taxonomy_sentence_prefixes_normalized_prefix_check" CHECK (char_length(normalized_prefix) >= 6 AND char_length(normalized_prefix) <= 120);
ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ADD CONSTRAINT "work_taxonomy_sentence_prefixes_normalized_prefix_check1" CHECK (normalized_prefix = private.taxonomy_normalize_v1(normalized_prefix));
ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ADD CONSTRAINT "work_taxonomy_sentence_prefixes_provenance_ref_check" CHECK (char_length(provenance_ref) >= 3 AND char_length(provenance_ref) <= 200);
ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_canonical_action_check" CHECK (canonical_action = private.taxonomy_normalize_v1(canonical_action));
ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_canonical_action_check1" CHECK (char_length(canonical_action) >= 3 AND char_length(canonical_action) <= 80);
ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_canonical_object_check" CHECK (canonical_object = private.taxonomy_normalize_v1(canonical_object));
ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_canonical_object_check1" CHECK (char_length(canonical_object) >= 3 AND char_length(canonical_object) <= 120);
ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_source_ref_check" CHECK (char_length(source_ref) >= 3 AND char_length(source_ref) <= 200);
ALTER TABLE "private"."work_taxonomy_service_scopes" ADD CONSTRAINT "work_taxonomy_service_scopes_normalized_scope_check" CHECK (normalized_scope = private.taxonomy_normalize_v1(normalized_scope));
ALTER TABLE "private"."work_taxonomy_service_scopes" ADD CONSTRAINT "work_taxonomy_service_scopes_normalized_scope_check1" CHECK (char_length(normalized_scope) >= 3 AND char_length(normalized_scope) <= 120);
ALTER TABLE "private"."work_taxonomy_service_scopes" ADD CONSTRAINT "work_taxonomy_service_scopes_scope_role_check" CHECK (scope_role = ANY (ARRAY['PLACE'::text, 'SIZE'::text, 'TARGET'::text]));
ALTER TABLE "private"."work_taxonomy_service_verbs" ADD CONSTRAINT "work_taxonomy_service_verbs_normalized_action_check" CHECK (normalized_action = private.taxonomy_normalize_v1(normalized_action));
ALTER TABLE "private"."work_taxonomy_service_verbs" ADD CONSTRAINT "work_taxonomy_service_verbs_normalized_action_check1" CHECK (normalized_action ~ '^[[:alnum:]]+$'::text);
ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_check" CHECK (parent_category_id <> child_category_id);
ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_evidence_ref_check" CHECK (char_length(btrim(evidence_ref)) >= 8 AND char_length(btrim(evidence_ref)) <= 240);
ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_verification_check" CHECK (verification = 'VERIFIED'::text);
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ADD CONSTRAINT "work_taxonomy_legacy_kind_map_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id) ON DELETE RESTRICT;
ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id);
ALTER TABLE "private"."work_taxonomy_service_scopes" ADD CONSTRAINT "work_taxonomy_service_scopes_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_service_meanings(category_id);
ALTER TABLE "private"."work_taxonomy_service_verbs" ADD CONSTRAINT "work_taxonomy_service_verbs_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_service_meanings(category_id);
ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_child_category_id_fkey" FOREIGN KEY (child_category_id) REFERENCES private.work_taxonomy_categories(id) ON DELETE RESTRICT;
ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_parent_category_id_fkey" FOREIGN KEY (parent_category_id) REFERENCES private.work_taxonomy_categories(id) ON DELETE RESTRICT;

-- Indexes
CREATE INDEX work_taxonomy_service_scopes_lookup ON private.work_taxonomy_service_scopes USING btree (category_id, normalized_scope);
CREATE INDEX work_taxonomy_service_verbs_lookup ON private.work_taxonomy_service_verbs USING btree (normalized_action, category_id);
CREATE INDEX work_taxonomy_coverage_parent_idx ON private.work_taxonomy_standard_coverage USING btree (parent_category_id);

-- Row security
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_legacy_kind_map" NO FORCE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_risk_actions" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_risk_actions" NO FORCE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_sentence_prefixes" NO FORCE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_service_meanings" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_service_meanings" NO FORCE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_service_scopes" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_service_scopes" NO FORCE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_service_verbs" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_service_verbs" NO FORCE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_standard_coverage" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "private"."work_taxonomy_standard_coverage" NO FORCE ROW LEVEL SECURITY;

-- Trigger
CREATE TRIGGER taxonomy_check_standard_coverage BEFORE INSERT OR UPDATE ON private.work_taxonomy_standard_coverage FOR EACH ROW EXECUTE FUNCTION private.taxonomy_check_standard_coverage_v1();

-- Privileges
REVOKE ALL ON TABLE private.work_taxonomy_legacy_kind_map FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON TABLE private.work_taxonomy_risk_actions FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON TABLE private.work_taxonomy_sentence_prefixes FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON TABLE private.work_taxonomy_service_meanings FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON TABLE private.work_taxonomy_service_scopes FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON TABLE private.work_taxonomy_service_verbs FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON TABLE private.work_taxonomy_standard_coverage FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION private.taxonomy_check_standard_coverage_v1() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION private.taxonomy_requirement_tier_inherited_v1(uuid,uuid) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION private.taxonomy_service_meaning_ids_v1(text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION private.taxonomy_service_needs_disambiguation_v1(text) FROM PUBLIC, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_legacy_kind_map" TO "postgres";
GRANT SELECT ON TABLE "private"."work_taxonomy_legacy_kind_map" TO "service_role";
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_risk_actions" TO "postgres";
GRANT SELECT ON TABLE "private"."work_taxonomy_risk_actions" TO "service_role";
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_sentence_prefixes" TO "postgres";
GRANT SELECT ON TABLE "private"."work_taxonomy_sentence_prefixes" TO "service_role";
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_service_meanings" TO "postgres";
GRANT SELECT ON TABLE "private"."work_taxonomy_service_meanings" TO "service_role";
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_service_scopes" TO "postgres";
GRANT SELECT ON TABLE "private"."work_taxonomy_service_scopes" TO "service_role";
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_service_verbs" TO "postgres";
GRANT SELECT ON TABLE "private"."work_taxonomy_service_verbs" TO "service_role";
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_standard_coverage" TO "postgres";
GRANT SELECT ON TABLE "private"."work_taxonomy_standard_coverage" TO "service_role";
GRANT EXECUTE ON FUNCTION "private"."taxonomy_check_standard_coverage_v1"() TO "postgres";
GRANT EXECUTE ON FUNCTION "private"."taxonomy_requirement_tier_inherited_v1"(p_req uuid, p_worker_account_id uuid) TO "postgres";
GRANT EXECUTE ON FUNCTION "private"."taxonomy_requirement_tier_inherited_v1"(p_req uuid, p_worker_account_id uuid) TO "service_role";
GRANT EXECUTE ON FUNCTION "private"."taxonomy_service_meaning_ids_v1"(p_label text) TO "postgres";
GRANT EXECUTE ON FUNCTION "private"."taxonomy_service_meaning_ids_v1"(p_label text) TO "service_role";
GRANT EXECUTE ON FUNCTION "private"."taxonomy_service_needs_disambiguation_v1"(p_label text) TO "postgres";
GRANT EXECUTE ON FUNCTION "private"."taxonomy_service_needs_disambiguation_v1"(p_label text) TO "service_role";

DO $postflight$ BEGIN
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '431d9c3d17ef6d4f6007a01e5a860a03ff0cdcabd78a46362938cf76862616c3'
  OR private.closure_source_digest_v5() IS DISTINCT FROM 'acaaf8deae4a710657c8cb9cc4a28564cfdd94406bd23fceb8c48112ad52b807'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '3e0412982530f9228a8f8dd8f78e27de826b135b3bfb049f35ea63c6f81100e4'
 THEN RAISE EXCEPTION 'SQL018_ROLLBACK_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
