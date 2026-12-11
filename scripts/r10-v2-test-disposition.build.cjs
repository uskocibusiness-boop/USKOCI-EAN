'use strict';

// Builds a source-only, fail-closed fragment for discarding DEV test business
// rows before the integrated V2/Worker/WI62/R10 transaction. It cannot be
// applied by itself: the first statement is an intentional exception.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const structure = require('../supabase/schema/current/r10-digest-structure-preimage-20261211.json');

const roots = [
  'private.work_taxonomy_worker_capabilities',
  'private.work_taxonomy_need_snapshots',
  'private.ai_task_reviews',
  'private.worker_ai_reviews',
  'private.work_taxonomy_review_batches_v1',
  'private.work_taxonomy_worker_bindings_v1',
  'private.worker_ai_saves',
  'private.worker_ai_sessions',
  'public.needs',
  'private.work_taxonomy_admissions_v1',
  'private.work_taxonomy_gemini_turn_hints_v1',
  'private.work_taxonomy_need_bindings_v1',
  'private.work_taxonomy_review_outbox_v1',
  'private.taxonomy_confirmed_worker_modes_v1',
  'private.ai_task_review_commands',
  'private.worker_ai_turns',
  'private.work_taxonomy_pending_reviews_v1',
  'private.work_taxonomy_audit',
  'private.requester_identity_commands',
  'private.ai_need_turn_commands',
  'private.classification_turn_hints',
  'private.preselection_qa_commands',
  'private.qa_ai_commands',
];
const protectedTables = [
  'private.work_taxonomy_categories',
  'private.work_taxonomy_category_modes',
  'private.work_taxonomy_control',
  'private.work_taxonomy_binding_control_v1',
  'private.work_taxonomy_review_outbox_control_v1',
  'private.taxonomy_match_scope_control_v1',
  'private.closure_dataset_catalog_v5',
  'public.app_accounts',
  'public.app_profiles',
];
const tables = new Set(structure.schemaTables.map(row => row.table));
const inbound = new Map();
for (const table of structure.schemaTables) {
  for (const constraint of table.constraints) {
    const referenced = constraint.match(/REFERENCES ([a-z_]+\.[a-z_0-9]+)/i)?.[1];
    if (!referenced) continue;
    if (!inbound.has(referenced)) inbound.set(referenced, new Set());
    inbound.get(referenced).add(table.table);
  }
}
for (const table of roots) assert.ok(tables.has(table), table);
const reset = new Set(roots);
const queue = [...roots];
while (queue.length) {
  for (const child of inbound.get(queue.shift()) ?? []) {
    if (!reset.has(child)) { reset.add(child); queue.push(child); }
  }
}
const targets = [...reset].sort();
assert.equal(targets.length, 83);
assert.deepEqual(targets.filter(table => protectedTables.includes(table)), []);
assert.ok(targets.every(table => /^[a-z_]+\.[a-z_0-9]+$/.test(table)));

function build() {
  const values = targets.map(table => `  ('${table}')`).join(',\n');
  const truncate = targets.map(table => `  ${table}`).join(',\n');
  return `-- SOURCE ONLY / FRAGMENT: test-business-data disposition for one atomic
-- V2/Worker/WI62/R10 cutover. All DEV business rows are owner-confirmed test data.
-- The 83-table set is the FK inbound closure of task, signed-review and worker
-- claim roots in r10-digest-structure-preimage-20261211.json. It includes
-- agreement/support/safety test rows dependent on tasks. Config, V2 catalog,
-- controls, accounts and profiles remain. No CASCADE, auth reset, or PROD use.
-- Insert this fragment inside the final transaction before catalog changes;
-- ROLLBACK of that transaction restores every test row. After COMMIT, test
-- identities are intentionally discarded and must be re-created, not adapted.
-- Full current-schema execution and test-reference disposition are still NO-GO.
DO $source_only$ BEGIN
 RAISE EXCEPTION 'R10_V2_TEST_DISPOSITION_FRAGMENT_ONLY';
END $source_only$;

CREATE TEMP TABLE r10_v2_test_disposition_targets(name text PRIMARY KEY) ON COMMIT DROP;
INSERT INTO r10_v2_test_disposition_targets(name) VALUES
${values};

DO $preflight$
DECLARE v_target record;
BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_POSTGRES_REQUIRED'; END IF;
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '${structure.schemaDigest}'
    OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '${structure.erasureDigest}'
    OR private.closure_source_digest_v5() IS DISTINCT FROM '${structure.sourceDigest}'
 THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_PREIMAGE_DRIFT'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL
    OR private.closure_binding_v5() IS NOT NULL
    OR private.closure_erasure_binding_v5() IS NOT NULL
    OR private.retention_execution_binding() IS NOT NULL
    OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_GATES_OPEN'; END IF;
 IF (SELECT count(*) FROM r10_v2_test_disposition_targets) <> 83
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 384
    OR (SELECT auto_registration_enabled FROM private.work_taxonomy_control WHERE singleton)
 THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_CATALOG_DRIFT'; END IF;
 FOR v_target IN SELECT name FROM r10_v2_test_disposition_targets LOOP
   IF to_regclass(v_target.name) IS NULL THEN
     RAISE EXCEPTION 'R10_V2_DISPOSITION_TABLE_MISSING: %', v_target.name;
   END IF;
 END LOOP;
 IF EXISTS (
   SELECT 1 FROM pg_constraint c
   WHERE c.contype='f'
     AND c.confrelid IN (SELECT to_regclass(name) FROM r10_v2_test_disposition_targets)
     AND c.conrelid NOT IN (SELECT to_regclass(name) FROM r10_v2_test_disposition_targets)
 ) THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_UNCOVERED_FK'; END IF;
END $preflight$;

TRUNCATE TABLE
${truncate}
RESTRICT;

DO $postflight$
DECLARE v_target record; v_column record; v_id text; v_has_rows boolean;
BEGIN
 FOR v_target IN SELECT name FROM r10_v2_test_disposition_targets LOOP
   EXECUTE format('SELECT EXISTS (SELECT 1 FROM %s)', v_target.name) INTO v_has_rows;
   IF v_has_rows THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_ROW_REMAINS: %', v_target.name; END IF;
 END LOOP;
 IF (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 384
    OR private.closure_source_digest_v5() IS DISTINCT FROM '${structure.sourceDigest}'
 THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_CONFIG_OR_R10_DRIFT'; END IF;
 -- Unknown residual JSON references fail closed. The named signed-review,
 -- handoff and claim surfaces above are reset outright, never re-signed.
 FOR v_column IN SELECT format('%I.%I',n.nspname,c.relname) relation, a.attname
   FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
   JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname IN ('public','private') AND c.relkind IN ('r','p')
     AND a.attnum>0 AND NOT a.attisdropped
     AND a.atttypid IN ('json'::regtype,'jsonb'::regtype)
     AND c.oid NOT IN (SELECT to_regclass(name) FROM r10_v2_test_disposition_targets)
 LOOP
   FOR v_id IN SELECT 'a1300000-0000-4000-8000-'||lpad(n::text,12,'0')
     FROM unnest(ARRAY[82,83,84,90,91,107,109,119,219,220,222,63,64,65,66]) n
   LOOP
     EXECUTE format('SELECT EXISTS(SELECT 1 FROM %s WHERE %I::text LIKE $1)',
       v_column.relation,v_column.attname) INTO v_has_rows USING '%'||v_id||'%';
     IF v_has_rows THEN
       RAISE EXCEPTION 'R10_V2_DISPOSITION_RESIDUAL_JSON: %.%',v_column.relation,v_column.attname;
     END IF;
   END LOOP;
 END LOOP;
END $postflight$;
`;
}

if (require.main === module) {
  const file = path.resolve(__dirname, 'sql/r10_v2_test_data_disposition_20261211.candidate.sql');
  fs.writeFileSync(file, build());
}
module.exports = { roots, protectedTables, targets, build };
