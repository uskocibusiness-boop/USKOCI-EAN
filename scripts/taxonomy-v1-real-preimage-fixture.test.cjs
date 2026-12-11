'use strict';

// Local fixture stage for the larger R10 cutover. It installs captured SQL bodies
// and replays taxonomy, Worker, WI62 relation/trigger, R10 definition and
// retired availability-function changes in one forward/rollback order.
// The captured R10 inventory reconstructs its hashes from executed changed
// functions, but this reduced relation catalog cannot call the live closure
// digest: its snapshot has no full DDL and PGlite has no PostGIS geometry types.
// This proves exact definitions, ACLs and rollback shape, not promotion.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const snapshotDir = path.join(root, 'supabase/schema/current');
const manifest = JSON.parse(fs.readFileSync(path.join(snapshotDir, 'manifest.json'), 'utf8'));
const routinePreimage = require('../supabase/schema/current/r10-digest-routine-preimage-20261211.json');
const structurePreimage = require('../supabase/schema/current/r10-digest-structure-preimage-20261211.json');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const semantic = read('scripts/sql/taxonomy_risk_triage_semantic_cleanup_20261210.candidate.sql');
const retirement = read('scripts/sql/taxonomy_v1_triage_retirement_20261211.candidate.sql');
const taxonomyRollback = read('scripts/sql/taxonomy_v1_triage_retirement_20261211.rollback.sql');
const worker = read('scripts/sql/worker_v2_review_activation_integrated_20261211.candidate.sql');
const workerRollback = read('scripts/sql/worker_v2_review_activation_integrated_20261211.rollback.sql');
const availabilityRpc = read('scripts/sql/worker_legacy_availability_rpc_retirement_20261211.candidate.sql');
const availabilityRpcRollback = read('scripts/sql/worker_legacy_availability_rpc_retirement_20261211.rollback.sql');
const availabilityFuture = read('scripts/sql/worker_availability_future_helper_retirement_20261211.candidate.sql');
const availabilityFutureRollback = read('scripts/sql/worker_availability_future_helper_retirement_20261211.rollback.sql');
const grammar = read('scripts/sql/taxonomy_legacy_grammar_retirement_20261211.candidate.sql');
const grammarRollback = read('scripts/sql/taxonomy_legacy_grammar_retirement_20261211.rollback.sql');
const capabilityTier = read('scripts/sql/taxonomy_legacy_capability_tier_retirement_20261211.candidate.sql');
const capabilityTierRollback = read('scripts/sql/taxonomy_legacy_capability_tier_retirement_20261211.rollback.sql');
const wi62 = read('scripts/sql/wi62_taxonomy_pending_retirement_20261210.candidate.sql');
const wi62Rollback = read('scripts/sql/wi62_taxonomy_pending_retirement_20261210.rollback.sql');
const r10Current = read('scripts/sql/r10_current_taxonomy_retirement_digest.fixture.sql');
const r10Wi62 = read('scripts/sql/r10_wi62_taxonomy_retirement_digest.fixture.sql');
const md5 = source => crypto.createHash('md5').update(source).digest('hex');
const signatures = [
  'private.taxonomy_catalog_snapshot_v2()',
  'private.taxonomy_risk_triage_v1(text)',
  'private.taxonomy_preview_v1(text)',
  'private.taxonomy_register_low_risk_v1(text,text,boolean)',
  'private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)',
  'private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)',
  'private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)',
  'public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)',
  'public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)',
  'public.rpc_taxonomy_commit_admission_service(uuid)',
  'public.rpc_taxonomy_approve_admission(uuid,text,text)',
  'private.taxonomy_existing_ai_category_preview_v1(text,text,text[])',
  'private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])',
  'public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])',
  'private.taxonomy_worker_scoped_capability_preview_v1(text,text)',
  'public.rpc_taxonomy_worker_scoped_preview_service(text,text)',
  'private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)',
  'public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)',
  'private.taxonomy_validate_capture_v2(jsonb,text,jsonb)',
  'private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)',
];
const rows = signatures.map(signature => {
  const [schema, name] = signature.slice(0, signature.indexOf('(')).split('.');
  const entry = manifest.entries.find(item => item.schema === schema && item.name === name);
  assert.ok(entry, `missing captured body: ${signature}`);
  const definition = fs.readFileSync(path.join(snapshotDir, entry.file), 'utf8');
  assert.equal(md5(definition), entry.md5, `captured file drift: ${signature}`);
  return { signature, definition, acl: entry.aclRaw, md5: entry.md5 };
});
const retired = [...retirement.matchAll(/^DROP FUNCTION ([^;]+) RESTRICT;$/gm)].map(match => match[1]);
const unfencedSemantic = semantic.replace(/DO \$source_only\$ BEGIN RAISE EXCEPTION '[^']+'; END \$source_only\$;/, '');
const semanticDdl = unfencedSemantic.replace(/\r?\nBEGIN;\r?\n/, '\n').replace(/\r?\nCOMMIT;\s*$/, '\n');
const retirementDdl = retirement.slice(retirement.indexOf('CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_complete_receipt_v1'))
  .replace(/\r?\nCOMMIT;\s*$/, '\n');
const withoutFenceOrTransaction = sql => sql.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/, '')
  .replace(/\r?\nBEGIN;\r?\n/, '\n').replace(/\r?\nCOMMIT;\s*$/, '\n');
const workerDdl = withoutFenceOrTransaction(worker);
const workerRollbackDdl = withoutFenceOrTransaction(workerRollback);
const availabilityRpcDdl = withoutFenceOrTransaction(availabilityRpc);
const availabilityRpcRollbackDdl = withoutFenceOrTransaction(availabilityRpcRollback);
const availabilityFutureDdl = withoutFenceOrTransaction(availabilityFuture);
const availabilityFutureRollbackDdl = withoutFenceOrTransaction(availabilityFutureRollback);
const grammarDdl = withoutFenceOrTransaction(grammar);
const grammarRollbackDdl = withoutFenceOrTransaction(grammarRollback);
const capabilityTierDdl = withoutFenceOrTransaction(capabilityTier);
const capabilityTierRollbackDdl = withoutFenceOrTransaction(capabilityTierRollback);
const retirementFullDdl = withoutFenceOrTransaction(retirement);
const taxonomyRollbackDdl = withoutFenceOrTransaction(taxonomyRollback);
const postMd5 = new Map([
  ['private.taxonomy_catalog_snapshot_v2()', '2da320be09d2d64d6cace898db035967'],
  ['private.taxonomy_risk_triage_v1(text)', '93a9cc569b82380081a44ab1a21ef55e'],
  ['private.taxonomy_validate_capture_v2(jsonb,text,jsonb)', 'd97efd18e450f9983838162586d18923'],
  ['private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)', '18841c7815d7fe6d5dd045d20f24fe64'],
  ['private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)', '7c1e67c8f2411914d2881fcd523f1f01'],
  ['public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)', '9bb570b0ae665cea68632eccd6d0c516'],
]);
const workerFiles = [
  ['private.data_export_worker_candidate_v5(jsonb)', 'private.data_export_worker_candidate_v5__27b8d16c4e993446.sql'],
  ['private.worker_ai_source(uuid)', 'private.worker_ai_source__fb621adc7cf28b31.sql'],
  ['private.worker_ai_initial(uuid)', 'private.worker_ai_initial__d5eb6a31064585a6.sql'],
  ['private.worker_ai_document(uuid)', 'private.worker_ai_document__e4e2601047e90602.sql'],
  ['public.rpc_read_worker_ai_taxonomy(uuid)', 'public.rpc_read_worker_ai_taxonomy__4b71e4c95e2c59d9.sql'],
  ['private.worker_ai_service_mode_context_v1(uuid,uuid)', 'private.worker_ai_service_mode_context_v1__6a538c502ed8e737.sql'],
  ['private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)', 'private.taxonomy_review_candidate_projection_v2__bb83432f7d52dae0.sql'],
  ['public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)', 'public.rpc_prepare_worker_ai_review_taxonomy__dd9797ee820e200c.sql'],
  ['public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)', 'public.rpc_prepare_worker_ai_review_taxonomy_confirmed__82fdb3d56680ef9b.sql'],
  ['private.complete_worker_profile_v1(uuid,uuid,text)', 'private.complete_worker_profile_v1__8a0e79778ffb80b8.sql'],
  ['public.rpc_save_worker_ai_review(uuid,text,uuid)', 'public.rpc_save_worker_ai_review__d848990f935b2315.sql'],
  ['public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text)', 'public.rpc_worker_service_from_application__2d69dc39d42e8fb6.sql'],
  ['private.worker_remote_review_ready_v1(jsonb)', 'private.worker_remote_review_ready_v1__e33117382d84e797.sql'],
];
const workerRows = workerFiles.map(([signature, file]) => {
  const entry = manifest.entries.find(item => item.file === file);
  assert.ok(entry, `missing Worker snapshot: ${signature}`);
  const definition = fs.readFileSync(path.join(snapshotDir, file), 'utf8');
  assert.equal(md5(definition), entry.md5, `Worker captured file drift: ${signature}`);
  return { signature, definition, acl: entry.aclRaw, md5: entry.md5 };
});
const availabilityFiles = [
  ['private.worker_availability_document(uuid)', 'private.worker_availability_document__f7594cb36955b430.sql'],
  ['public.rpc_get_worker_availability()', 'public.rpc_get_worker_availability__ed08497b370d167b.sql'],
  ['public.rpc_save_worker_availability(text,jsonb)', 'public.rpc_save_worker_availability__f0e93c67c7d13eeb.sql'],
  ['private.availability_is_future(text,timestamptz,timestamptz,timestamptz)',
    'private.availability_is_future__8c601e2d4be60fbe.sql'],
  ['private.worker_dispatch_time_admitted(uuid,uuid)', 'private.worker_dispatch_time_admitted__738ad3b7262860bb.sql'],
  ['private.worker_need_time_tier_v1(uuid,uuid)', 'private.worker_need_time_tier_v1__5c94d45b5d343bd7.sql'],
];
const availabilityRows = availabilityFiles.map(([signature, file]) => {
  const entry = manifest.entries.find(item => item.file === file);
  assert.ok(entry, `missing availability snapshot: ${signature}`);
  const definition = fs.readFileSync(path.join(snapshotDir, file), 'utf8');
  assert.equal(md5(definition), entry.md5, `availability captured file drift: ${signature}`);
  return { signature, definition, acl: entry.aclRaw, md5: entry.md5 };
});
const grammarRows = [
  ['private.taxonomy_natural_task_preview_v1(text)', 'private.taxonomy_natural_task_preview_v1__c51f418581cdd251.sql'],
  ['private.taxonomy_ai_claim_review_v1(text,jsonb)', 'private.taxonomy_ai_claim_review_v1__096de1edab5e0a2b.sql'],
].map(([signature, file]) => {
  const entry = manifest.entries.find(item => item.file === file);
  assert.ok(entry, `missing grammar snapshot: ${signature}`);
  const definition = fs.readFileSync(path.join(snapshotDir, file), 'utf8');
  assert.equal(md5(definition), entry.md5, `grammar captured file drift: ${signature}`);
  return { signature, definition, acl: entry.aclRaw, md5: entry.md5 };
});
const capabilityTierRows = [
  ['private.taxonomy_capability_tier_v1(uuid,integer,uuid)', 'private.taxonomy_capability_tier_v1__7c70a23737209a77.sql'],
  ['private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)', 'private.taxonomy_capability_tier_inherited_v1__719f24edc44cc1ec.sql'],
].map(([signature, file]) => {
  const entry = manifest.entries.find(item => item.file === file);
  assert.ok(entry, `missing capability tier snapshot: ${signature}`);
  const definition = fs.readFileSync(path.join(snapshotDir, file), 'utf8');
  assert.equal(md5(definition), entry.md5, `capability tier captured file drift: ${signature}`);
  return { signature, definition, acl: entry.aclRaw, md5: entry.md5 };
});
const r10Files = [
  ['private.closure_source_digest_v5()', 'private.closure_source_digest_v5__0302598a6c3a0e57.sql'],
  ['private.closure_erasure_program_digest_v5()', 'private.closure_erasure_program_digest_v5__ecfeca44824413de.sql'],
];
const r10Rows = r10Files.map(([signature, file]) => {
  const entry = manifest.entries.find(item => item.file === file);
  assert.ok(entry, `missing R10 snapshot: ${signature}`);
  const definition = fs.readFileSync(path.join(snapshotDir, file), 'utf8');
  assert.equal(md5(definition), entry.md5, `R10 captured file drift: ${signature}`);
  return { signature, definition, acl: entry.aclRaw, md5: entry.md5 };
});
const wi62Names = [
  'closure_redaction_relations_v5', 'closure_redaction_scope_v5', 'closure_redaction_patch_v5',
  'closure_taxonomy_inventory_v1', 'closure_taxonomy_patch_v1',
  'taxonomy_pending_saved_event_v1', 'taxonomy_reconcile_pending_reviews_v1',
  'closure_taxonomy_owner_immutable_v1', 'closure_guard_owned_write',
];
const wi62Rows = wi62Names.map(name => {
  const entry = manifest.entries.find(item => item.schema === 'private' && item.name === name);
  assert.ok(entry, `missing WI62 snapshot: ${name}`);
  const definition = fs.readFileSync(path.join(snapshotDir, entry.file), 'utf8');
  assert.equal(md5(definition), entry.md5, `WI62 captured file drift: ${name}`);
  const signature = entry.identity.replace(/\b[a-z][a-z_0-9]* (?=(?:uuid|text|jsonb|integer|bigint|boolean|timestamp with time zone))/g, '');
  return { signature, definition, acl: entry.aclRaw, md5: entry.md5 };
});
const wi62ForwardDdl = wi62.slice(wi62.indexOf('drop trigger taxonomy_pending_need_save_v1'),
  wi62.indexOf('do $postflight$ begin'));
const wi62RollbackDdl = wi62Rollback.slice(wi62Rollback.indexOf('create table private.work_taxonomy_pending_control_v1'),
  wi62Rollback.indexOf('do $postflight$ begin'));
const wi62Preflight = wi62.slice(wi62.indexOf('do $preflight$ begin'),wi62.indexOf('end $preflight$;')+'end $preflight$;'.length);
const wi62RollbackPreflight = wi62Rollback.slice(wi62Rollback.indexOf('do $preflight$ begin'),
  wi62Rollback.indexOf('end $preflight$;')+'end $preflight$;'.length);
const r10PostMd5 = {
  current: ['f175e498d73f575cb7049ce3596ddb38', '01e693496bb99aac389b356ee547e8df'],
  wi62: ['f290de02aeb811cb26ffe6196f1e333b', '24bd95224ca8271551dab7810cf12f9f'],
};
const r10Definitions = sql => [...sql.matchAll(/CREATE OR REPLACE FUNCTION private\.closure_(?:source|erasure_program)_digest_v5\(\)[\s\S]*?\$function\$;/g)]
  .map(match => match[0]);
const resolvedHintsViewDdl = taxonomyRollback.match(
  /CREATE VIEW private\.work_taxonomy_turn_hints_resolved_v1[\s\S]*?GRANT ALL ON private\.work_taxonomy_turn_hints_resolved_v1 TO postgres;/,
)?.[0];
assert.ok(resolvedHintsViewDdl, 'captured V1 reader restoration');
const resolvedHintsViewPreimage = {
  body_md5: 'f17fec7b4c7e4c411abd0c6eef8b2432',
  options: '{security_invoker=true}', acl: '{postgres=arwdDxtm/postgres}', owner: 'postgres',
};

async function resolvedHintsViewState(db) {
  return (await db.query(`SELECT md5(pg_get_viewdef(c.oid,true)) body_md5,
    c.reloptions::text options,c.relacl::text acl,c.relowner::regrole::text owner
    FROM pg_class c WHERE c.oid=to_regclass('private.work_taxonomy_turn_hints_resolved_v1')`)).rows[0] ?? null;
}

async function restoreResolvedHintsView(db) {
  await db.exec(resolvedHintsViewDdl);
  assert.deepEqual(await resolvedHintsViewState(db), resolvedHintsViewPreimage,
    'exact captured V1 reader definition, invoker security, owner and ACL');
}

async function fixture() {
  const db = new PGlite();
  await db.exec(`CREATE SCHEMA private; CREATE SCHEMA auth;
    CREATE ROLE anon; CREATE ROLE service_role; CREATE ROLE authenticated;
    SET check_function_bodies = off;`);
  // The retired view calls a function with the complete hint row type. Build
  // those columns from the immutable structural readback before installing it.
  for (const name of ['private.work_taxonomy_gemini_turn_hints_v1', 'private.work_taxonomy_control']) {
    const table = structurePreimage.schemaTables.find(row => row.table === name);
    assert.ok(table, `captured V1 reader relation: ${name}`);
    await db.exec(`CREATE TABLE ${name}(${table.columns.map(([column, type, required]) =>
      `${column} ${type}${required ? ' NOT NULL' : ''}`).join(',')});`);
  }
  for (const row of rows) {
    await db.exec(`${row.definition};`);
    await restoreAcl(db, row);
  }
  await restoreResolvedHintsView(db);
  return db;
}

async function restoreAcl(db, row) {
  await db.exec(`REVOKE ALL ON FUNCTION ${row.signature} FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION ${row.signature} TO postgres;`);
  if (row.acl.includes('authenticated=X/'))
    await db.exec(`GRANT EXECUTE ON FUNCTION ${row.signature} TO authenticated;`);
  if (row.acl.includes('service_role=X/'))
    await db.exec(`GRANT EXECUTE ON FUNCTION ${row.signature} TO service_role;`);
}

async function state(db, expectedRows = rows) {
  return Promise.all(expectedRows.map(async row => {
    const result = await db.query(`SELECT md5(pg_get_functiondef(p.oid)) body_md5,
      p.proacl::text acl, p.proowner::regrole::text owner
      FROM pg_proc p WHERE p.oid=to_regprocedure($1)`, [row.signature]);
    return [row.signature, result.rows[0] ?? null];
  }));
}

async function installWorker(db) {
  await db.exec(`CREATE TABLE private.work_taxonomy_categories(state text,node_kind text,label text);
    INSERT INTO private.work_taxonomy_categories VALUES('ESTABLISHED','ROOT','USKOČI');`);
  for (const row of workerRows) {
    await db.exec(`${row.definition};`);
    await restoreAcl(db, row);
  }
}

async function installAvailability(db) {
  for (const row of availabilityRows) {
    await db.exec(`${row.definition};`);
    await restoreAcl(db, row);
  }
}

async function installGrammar(db) {
  for (const row of grammarRows) {
    await db.exec(`${row.definition};`);
    await restoreAcl(db, row);
  }
}

async function installCapabilityTier(db) {
  for (const row of capabilityTierRows) {
    await db.exec(`${row.definition};`);
    await restoreAcl(db, row);
  }
}

async function installR10(db) {
  await db.exec(`CREATE FUNCTION private.data_export_policy_binding() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.closure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.closure_erasure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.retention_execution_binding() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.retention_ai_source_ready() RETURNS boolean LANGUAGE sql AS $$SELECT false$$;`);
  for (const row of r10Rows) {
    await db.exec(`${row.definition};`);
    await restoreAcl(db, row);
  }
}

async function installWi62Pending(db) {
  for (const row of wi62Rows) {
    await db.exec(`${row.definition};`);
    await restoreAcl(db, row);
  }
  await db.exec(`CREATE TABLE private.ai_task_review_commands(id uuid, state text);
    CREATE TABLE private.worker_ai_saves(id uuid);
    CREATE TABLE private.closure_dataset_catalog_v5(data_class text primary key, relations text[] not null);
    INSERT INTO private.closure_dataset_catalog_v5 VALUES
      ('COMMAND_LEDGERS',ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_pending_reviews_v1',
        'private.work_taxonomy_gemini_turn_hints_v1']::text[]);`);
  const tableDdl = wi62RollbackDdl.slice(0, wi62RollbackDdl.indexOf('update private.closure_dataset_catalog_v5'));
  await db.exec(tableDdl);
  await db.exec(`CREATE TRIGGER taxonomy_pending_need_save_v1 AFTER INSERT OR UPDATE OF state ON private.ai_task_review_commands
    FOR EACH ROW EXECUTE FUNCTION private.taxonomy_pending_saved_event_v1();
    CREATE TRIGGER taxonomy_pending_worker_save_v1 AFTER INSERT ON private.worker_ai_saves
    FOR EACH ROW EXECUTE FUNCTION private.taxonomy_pending_saved_event_v1();`);
}

async function wi62Structure(db) {
  const result = await db.query(`SELECT
    (SELECT count(*)::int FROM pg_class WHERE oid IN (to_regclass('private.work_taxonomy_pending_control_v1'),
      to_regclass('private.work_taxonomy_pending_reviews_v1'))) tables,
    (SELECT count(*)::int FROM pg_trigger WHERE NOT tgisinternal AND tgname IN
      ('taxonomy_pending_need_save_v1','taxonomy_pending_worker_save_v1','closure_f01_immutable','closure_f01_owned')) triggers,
    (SELECT count(*)::int FROM private.closure_dataset_catalog_v5 WHERE
      'private.work_taxonomy_pending_reviews_v1'=ANY(relations)) catalog_rows,
    (SELECT count(*)::int FROM pg_class WHERE oid IN (to_regclass('private.work_taxonomy_pending_control_v1'),
      to_regclass('private.work_taxonomy_pending_reviews_v1')) AND relrowsecurity) rls_tables`);
  return result.rows[0];
}

async function wi62Metadata(db) {
  const result = await db.query(`SELECT jsonb_build_object(
    'relations',(SELECT jsonb_agg(jsonb_build_array(c.relname,c.relacl::text,c.relrowsecurity,c.relforcerowsecurity)
      ORDER BY c.relname) FROM pg_class c WHERE c.oid IN
      (to_regclass('private.work_taxonomy_pending_control_v1'),to_regclass('private.work_taxonomy_pending_reviews_v1'))),
    'columns',(SELECT jsonb_agg(jsonb_build_array(c.relname,a.attname,format_type(a.atttypid,a.atttypmod),a.attnotnull)
      ORDER BY c.relname,a.attnum) FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid WHERE c.oid IN
      (to_regclass('private.work_taxonomy_pending_control_v1'),to_regclass('private.work_taxonomy_pending_reviews_v1'))
      AND a.attnum>0 AND NOT a.attisdropped),
    'constraints',(SELECT jsonb_agg(jsonb_build_array(c.relname,x.conname,pg_get_constraintdef(x.oid))
      ORDER BY c.relname,x.conname) FROM pg_constraint x JOIN pg_class c ON c.oid=x.conrelid WHERE c.oid IN
      (to_regclass('private.work_taxonomy_pending_control_v1'),to_regclass('private.work_taxonomy_pending_reviews_v1'))),
    'triggers',(SELECT jsonb_agg(jsonb_build_array(t.tgname,pg_get_triggerdef(t.oid)) ORDER BY t.tgname)
      FROM pg_trigger t WHERE NOT t.tgisinternal AND t.tgname IN
      ('taxonomy_pending_need_save_v1','taxonomy_pending_worker_save_v1','closure_f01_immutable','closure_f01_owned')),
    'indexes',(SELECT jsonb_agg(pg_get_indexdef(i.indexrelid) ORDER BY c.relname)
      FROM pg_index i JOIN pg_class c ON c.oid=i.indexrelid WHERE i.indrelid IN
      (to_regclass('private.work_taxonomy_pending_control_v1'),to_regclass('private.work_taxonomy_pending_reviews_v1'))),
    'catalog',(SELECT relations FROM private.closure_dataset_catalog_v5 WHERE data_class='COMMAND_LEDGERS')
  ) metadata`);
  return result.rows[0].metadata;
}

async function assertClosedGates(db) {
  const result = await db.query(`SELECT private.data_export_policy_binding() IS NULL AS export_closed,
    private.closure_binding_v5() IS NULL AS closure_closed,
    private.closure_erasure_binding_v5() IS NULL AS erasure_closed,
    private.retention_execution_binding() IS NULL AS retention_closed,
    private.retention_ai_source_ready() IS FALSE AS readiness_closed`);
  assert.ok(Object.values(result.rows[0]).every(Boolean), 'all five R10 gates remain closed');
}

// Tie the executed function bodies to the full captured R10 source inventory.
// Unchanged functions retain their read-only DEV prosrc hashes; every function
// touched by this fixture is read back from the same PGlite transaction.
const canonicalSignature = signature => signature.replace(/,\s+/g, ',')
  .replace(/\btimestamptz\b/g, 'timestamp with time zone');
const jsonDigest = async (db, value) => (await db.query(
  "SELECT encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') digest",
  [JSON.stringify(value)])).rows[0].digest;

async function liveRoutineCatalog(db, touched) {
  const catalog = new Map(routinePreimage.routines.map(row =>
    [canonicalSignature(row.signature), { ...row }]));
  const result = await db.query(`SELECT x.signature, md5(p.prosrc) source
    FROM unnest($1::text[]) x(signature)
    LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)`, [touched]);
  for (const row of result.rows) {
    const signature = canonicalSignature(row.signature);
    assert.ok(catalog.has(signature), `uncaptured R10 routine: ${signature}`);
    if (row.source === null) catalog.delete(signature);
    else catalog.get(signature).source = row.source;
  }
  return catalog;
}

function linkedSourceDigest(catalog, schemaDigest, erasureDigest, expectedCount) {
  const ordered = routinePreimage.sourceSignatureOrder.filter(signature =>
    catalog.has(canonicalSignature(signature)));
  assert.equal(ordered.length, expectedCount, 'R10 source selector');
  const payload = [schemaDigest, erasureDigest, routinePreimage.agreementInvalidationSurface,
    routinePreimage.agreementVoiceSurface, ordered.map(signature =>
      `${signature}:${catalog.get(canonicalSignature(signature)).source}`).join('\n')].join(':');
  return crypto.createHash('sha256').update(payload).digest('hex');
}

async function linkedErasureDigest(db, catalog, postStructure) {
  const body = (await db.query(`SELECT p.prosrc body FROM pg_proc p
    WHERE p.oid=to_regprocedure('private.closure_erasure_program_digest_v5()')`)).rows[0].body;
  const extra = body.match(/with extra_required as \(select signature,to_regprocedure\(signature\) oid from unnest\(array\[([\s\S]*?)\]::text\[\]\) signature\)/i);
  const mainStart = body.indexOf("unnest('{"), mainEnd = body.indexOf("}'::text[]) x", mainStart);
  const taxonomyStart = body.indexOf('unnest(ARRAY[', mainEnd);
  const taxonomyEnd = body.indexOf(']::text[]) x', taxonomyStart);
  assert.ok(extra && mainStart >= 0 && mainEnd > mainStart &&
    taxonomyStart > mainEnd && taxonomyEnd > taxonomyStart, 'complete live R10 erasure selectors');
  const quoted = segment => [...segment.matchAll(/'([^']+)'/g)].map(match => match[1]);
  const main = (await db.query('SELECT unnest($1::text[]) signature',
    [body.slice(mainStart + 8, mainEnd + 1)])).rows.map(row => row.signature);
  const selected = new Set([...quoted(extra[1]), ...main,
    ...quoted(body.slice(taxonomyStart + 13, taxonomyEnd)),
    ...routinePreimage.redactionTriggerFunctions.filter(signature =>
      catalog.has(canonicalSignature(signature)))].map(canonicalSignature));
  assert.deepEqual([...selected].filter(signature => !catalog.has(signature)), [],
    'all R10 erasure dependencies survive the cutover');
  const functions = routinePreimage.routines.filter(row =>
    selected.has(canonicalSignature(row.signature))).map(row =>
    catalog.get(canonicalSignature(row.signature)));
  return jsonDigest(db, {
    functions,
    tables: postStructure.erasureTables,
    datasetCatalog: postStructure.datasetCatalog,
    rowPolicies: postStructure.rowPolicies,
    triggerState: postStructure.triggerState,
  });
}

test('real captured taxonomy preimages and privileges survive local retirement rollback and replay', async () => {
  assert.equal(rows.length, 20);
  assert.equal(retired.length, 15);
  assert.deepEqual(new Set(retired).size, 15);
  const db = await fixture();
  try {
    const before = await state(db);
    for (const row of rows) {
      const actual = before.find(([signature]) => signature === row.signature)[1];
      assert.deepEqual(actual, { body_md5: row.md5, acl: row.acl, owner: 'postgres' }, row.signature);
    }
    await assert.rejects(db.exec(semantic), /TAXONOMY_TRIAGE_SOURCE_ONLY_INTEGRATED_V2_REQUIRED/);
    await assert.rejects(db.exec(retirement), /TAXONOMY_V1_TRIAGE_RETIREMENT_SOURCE_ONLY_R10_REQUIRED/);
    await db.exec(`CREATE FUNCTION private.closure_source_digest_v5() RETURNS text LANGUAGE sql AS $$
      SELECT 'rpc_taxonomy_commit_reviewed_batch_service'::text $$;`);
    await db.exec('BEGIN;');
    await db.exec(semanticDdl);
    await assert.rejects(db.exec(retirementDdl), /TAXONOMY_RETIRED_CALLER_REMAINS/);
    await db.exec('ROLLBACK;');
    assert.deepEqual(await state(db), before, 'failed retirement rolls back all prior semantic replacements');
    assert.deepEqual(await resolvedHintsViewState(db), resolvedHintsViewPreimage);
    await db.exec('DROP FUNCTION private.closure_source_digest_v5();');
    for (let cycle = 0; cycle < 2; cycle++) {
      await db.exec('BEGIN;');
      await db.exec(semanticDdl);
      const semanticState = await state(db);
      for (const signature of [...postMd5.keys()].slice(0, 4))
        assert.equal(semanticState.find(([name]) => name === signature)[1].body_md5, postMd5.get(signature), signature);
      await db.exec(retirementDdl);
      await db.exec('COMMIT;');
      assert.equal(await resolvedHintsViewState(db), null, 'V1 reader is retired with its helper');
      const after = await state(db);
      for (const signature of retired)
        assert.equal(after.find(([name]) => name === signature)[1], null, signature);
      for (const row of rows.filter(item => !retired.includes(item.signature))) {
        const actual = after.find(([name]) => name === row.signature)[1];
        assert.equal(actual.body_md5, postMd5.get(row.signature), row.signature);
        assert.equal(actual.acl, row.acl, row.signature);
      }
      await db.exec('BEGIN;');
      for (const row of rows) {
        await db.exec(`${row.definition};`);
        await restoreAcl(db, row);
      }
      await restoreResolvedHintsView(db);
      await db.exec('COMMIT;');
      assert.deepEqual(await state(db), before, `exact source and ACL restoration, cycle ${cycle + 1}`);
    }
  } finally { await db.close(); }
});

test('captured SQL preview wrapper prevents retirement without its own disposition', async () => {
  const db = await fixture();
  try {
    const wrapper = 'public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])';
    const helper = 'private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])';
    const incomplete = retirementDdl.replace(
      'DROP FUNCTION public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[]) RESTRICT;', '');
    assert.notEqual(incomplete, retirementDdl);
    await db.exec('BEGIN;');
    await db.exec(semanticDdl);
    await assert.rejects(db.exec(incomplete), /TAXONOMY_RETIRED_CALLER_REMAINS|dependent objects still exist/);
    await db.exec('ROLLBACK;');
    assert.deepEqual(await resolvedHintsViewState(db), resolvedHintsViewPreimage);
    for (const signature of [wrapper, helper])
      assert.notEqual((await db.query('SELECT to_regprocedure($1) AS oid', [signature])).rows[0].oid, null);
    await db.exec('BEGIN;');
    await db.exec(semanticDdl);
    await db.exec(retirementDdl);
    await db.exec('COMMIT;');
    for (const signature of [wrapper, helper])
      assert.equal((await db.query('SELECT to_regprocedure($1) AS oid', [signature])).rows[0].oid, null);
  } finally { await db.close(); }
});

test('taxonomy and Worker captured bodies share one atomic forward, rollback and replay order', async () => {
  const db = await fixture();
  try {
    await installWorker(db);
    await installR10(db);
    await assertClosedGates(db);
    assert.equal(r10Definitions(r10Current).length, 2);
    await assert.rejects(db.exec(r10Current), /R10_DIGEST_FIXTURE_ONLY/);
    const all = [...rows, ...workerRows, ...r10Rows];
    const before = await state(db, all);
    for (const row of workerRows) {
      const actual = before.find(([signature]) => signature === row.signature)[1];
      assert.deepEqual(actual, { body_md5: row.md5, acl: row.acl, owner: 'postgres' }, row.signature);
    }
    await assert.rejects(db.exec(worker), /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
    await assert.rejects(db.exec(workerRollback), /WORKER_V2_INTEGRATED_ROLLBACK_SOURCE_ONLY_R10_REQUIRED/);
    for (let cycle = 0; cycle < 2; cycle++) {
      await db.exec('BEGIN;');
      await db.exec(semanticDdl);
      await db.exec(workerDdl);
      for (const definition of r10Definitions(r10Current)) await db.exec(definition);
      await db.exec(retirementFullDdl);
      await db.exec('COMMIT;');
      assert.equal(await resolvedHintsViewState(db), null);
      await assertClosedGates(db);
      const after = await state(db, all);
      for (const signature of [...retired, 'private.worker_remote_review_ready_v1(jsonb)'])
        assert.equal(after.find(([name]) => name === signature)[1], null, signature);
      for (const row of [...rows, ...workerRows].filter(item => !retired.includes(item.signature)
        && item.signature !== 'private.worker_remote_review_ready_v1(jsonb)')) {
        const actual = after.find(([name]) => name === row.signature)[1];
        assert.ok(actual && actual.body_md5 !== row.md5, `changed Worker/V2 body: ${row.signature}`);
        assert.equal(actual.acl, row.acl, row.signature);
      }
      for (const [index, row] of r10Rows.entries()) {
        const actual = after.find(([name]) => name === row.signature)[1];
        assert.equal(actual.body_md5, r10PostMd5.current[index], row.signature);
        assert.equal(actual.acl, row.acl, row.signature);
      }
      const r10Body = await db.query(`SELECT pg_get_functiondef(to_regprocedure($1)) body`, [r10Rows[0].signature]);
      assert.match(r10Body.rows[0].body, /having count\(\*\)=143/);
      await db.exec('BEGIN;');
      await db.exec(workerRollbackDdl);
      for (const row of rows) {
        await db.exec(`${row.definition};`);
        await restoreAcl(db, row);
      }
      await restoreResolvedHintsView(db);
      for (const row of r10Rows) await db.exec(`${row.definition};`);
      await db.exec('COMMIT;');
      await assertClosedGates(db);
      assert.deepEqual(await state(db, all), before, `all captured SQL and ACL restored, cycle ${cycle + 1}`);
    }
  } finally { await db.close(); }
});

test('full WI62 R10 digest definitions compose with four retired taxonomy signatures under closed gates', async () => {
  const db = await fixture();
  try {
    await installR10(db);
    const before = await state(db, r10Rows);
    await assertClosedGates(db);
    assert.equal(r10Definitions(wi62).length, 2);
    assert.equal(r10Definitions(r10Wi62).length, 2);
    await assert.rejects(db.exec(r10Wi62), /R10_DIGEST_FIXTURE_ONLY/);
    for (let cycle = 0; cycle < 2; cycle++) {
      await db.exec('BEGIN;');
      for (const definition of r10Definitions(wi62)) await db.exec(definition);
      const wi62Source = await db.query('SELECT pg_get_functiondef(to_regprocedure($1)) body', [r10Rows[0].signature]);
      assert.match(wi62Source.rows[0].body, /having count\(\*\)=145/);
      for (const definition of r10Definitions(r10Wi62)) await db.exec(definition);
      await db.exec('COMMIT;');
      await assertClosedGates(db);
      const after = await state(db, r10Rows);
      for (const [index, row] of r10Rows.entries()) {
        const actual = after.find(([signature]) => signature === row.signature)[1];
        assert.equal(actual.body_md5, r10PostMd5.wi62[index], row.signature);
        assert.equal(actual.acl, row.acl, row.signature);
      }
      for (const row of r10Rows) {
        const body = (await db.query('SELECT pg_get_functiondef(to_regprocedure($1)) body', [row.signature])).rows[0].body;
        for (const retiredName of ['rpc_taxonomy_approve_admission', 'rpc_taxonomy_commit_reviewed_batch_service',
          'rpc_taxonomy_prepare_admission_service', 'rpc_taxonomy_commit_admission_service',
          'taxonomy_pending_saved_event_v1', 'taxonomy_reconcile_pending_reviews_v1'])
          assert.doesNotMatch(body, new RegExp(retiredName), `${row.signature}: ${retiredName}`);
      }
      const source = (await db.query('SELECT pg_get_functiondef(to_regprocedure($1)) body', [r10Rows[0].signature])).rows[0].body;
      assert.match(source, /having count\(\*\)=141/);
      await db.exec('BEGIN;');
      for (const row of r10Rows) await db.exec(`${row.definition};`);
      await db.exec('COMMIT;');
      await assertClosedGates(db);
      assert.deepEqual(await state(db, r10Rows), before, `WI62 branch restored, cycle ${cycle + 1}`);
    }
  } finally { await db.close(); }
});

test('taxonomy, Worker, WI62, R10 and orphan retirements replay atomically', async () => {
  const db = await fixture();
  try {
    await installWorker(db);
    await installAvailability(db);
    await installGrammar(db);
    await installCapabilityTier(db);
    await installR10(db);
    await installWi62Pending(db);
    await assertClosedGates(db);
    const all = [...rows,...workerRows,...availabilityRows,...grammarRows,...capabilityTierRows,...r10Rows,...wi62Rows];
    const touched = all.map(row => row.signature);
    const postStructure = structuredClone(structurePreimage);
    postStructure.schemaTables = postStructure.schemaTables.filter(row =>
      !['private.work_taxonomy_pending_control_v1',
        'private.work_taxonomy_pending_reviews_v1'].includes(row.table)).map(row => ({
      ...row,
      triggers: row.triggers?.filter(trigger => !(
        (row.table === 'private.ai_task_review_commands' && trigger[0] === 'taxonomy_pending_need_save_v1') ||
        (row.table === 'private.worker_ai_saves' && trigger[0] === 'taxonomy_pending_worker_save_v1'))) ?? null,
    }));
    const removedTables = new Set(['private.work_taxonomy_pending_control_v1',
      'private.work_taxonomy_pending_reviews_v1']);
    const removedTriggers = new Set(['private.ai_task_review_commands|taxonomy_pending_need_save_v1',
      'private.worker_ai_saves|taxonomy_pending_worker_save_v1',
      'private.work_taxonomy_pending_reviews_v1|closure_f01_immutable',
      'private.work_taxonomy_pending_reviews_v1|closure_f01_owned']);
    postStructure.erasureTables = postStructure.erasureTables.filter(row => !removedTables.has(row[0]));
    postStructure.rowPolicies = postStructure.rowPolicies.filter(row => !removedTables.has(row.table));
    postStructure.triggerState = postStructure.triggerState.filter(row =>
      !removedTriggers.has(`${row[0]}|${row[1]}`));
    postStructure.datasetCatalog = postStructure.datasetCatalog.map(row => ({
      ...row, relations: row.relations.filter(relation =>
        relation !== 'private.work_taxonomy_pending_reviews_v1'),
    }));
    assert.equal(await jsonDigest(db,structurePreimage.schemaTables),structurePreimage.schemaDigest);
    const postSchemaDigest = await jsonDigest(db,postStructure.schemaTables);
    assert.equal(postSchemaDigest, 'c5ac9018ef788904ae276755e264add4e7a19524da3d09a89a94dbb779c84c96');
    assert.equal(linkedSourceDigest(await liveRoutineCatalog(db,touched),structurePreimage.schemaDigest,
      structurePreimage.erasureDigest,147),structurePreimage.sourceDigest);
    const before = await state(db,all);
    const metadata = await wi62Metadata(db);
    assert.deepEqual(await wi62Structure(db),{tables:2,triggers:4,catalog_rows:1,rls_tables:2});
    for (const row of wi62Rows) {
      const actual=before.find(([signature])=>signature===row.signature)[1];
      assert.deepEqual(actual,{body_md5:row.md5,acl:row.acl,owner:'postgres'},row.signature);
    }
    for (const row of availabilityRows) {
      const actual=before.find(([signature])=>signature===row.signature)[1];
      assert.deepEqual(actual,{body_md5:row.md5,acl:row.acl,owner:'postgres'},row.signature);
    }
    for (const row of grammarRows) {
      const actual=before.find(([signature])=>signature===row.signature)[1];
      assert.deepEqual(actual,{body_md5:row.md5,acl:row.acl,owner:'postgres'},row.signature);
    }
    for (const row of capabilityTierRows) {
      const actual=before.find(([signature])=>signature===row.signature)[1];
      assert.deepEqual(actual,{body_md5:row.md5,acl:row.acl,owner:'postgres'},row.signature);
    }
    await assert.rejects(db.exec(taxonomyRollback), /TAXONOMY_V1_ROLLBACK_SOURCE_ONLY_R10_REQUIRED/);
    await assert.rejects(db.exec(availabilityRpc), /WORKER_AVAILABILITY_RPC_RETIREMENT_SOURCE_ONLY/);
    await assert.rejects(db.exec(availabilityFuture), /WORKER_AVAILABILITY_FUTURE_RETIREMENT_SOURCE_ONLY/);
    await assert.rejects(db.exec(grammar), /TAXONOMY_GRAMMAR_RETIREMENT_SOURCE_ONLY/);
    await assert.rejects(db.exec(capabilityTier), /TAXONOMY_CAPABILITY_TIER_RETIREMENT_SOURCE_ONLY/);
    for (let cycle=0;cycle<2;cycle++) {
      await db.exec(wi62Preflight);
      await db.exec('BEGIN;');
      await db.exec(semanticDdl);
      await db.exec(workerDdl);
      await db.exec(wi62ForwardDdl);
      for (const definition of r10Definitions(r10Wi62)) await db.exec(definition);
      await db.exec(retirementFullDdl);
      await db.exec(grammarDdl);
      await db.exec(capabilityTierDdl);
      await db.exec(availabilityRpcDdl);
      await db.exec(availabilityFutureDdl);
      await db.exec('COMMIT;');
      await assertClosedGates(db);
      assert.deepEqual(await wi62Structure(db),{tables:0,triggers:0,catalog_rows:0,rls_tables:0});
      for (const signature of [...retired,'private.taxonomy_pending_saved_event_v1()',
        'private.taxonomy_reconcile_pending_reviews_v1(integer)',
        ...availabilityRows.slice(0, 5).map(row => row.signature),
        ...grammarRows.map(row => row.signature),
        ...capabilityTierRows.map(row => row.signature)])
        assert.equal((await db.query('SELECT to_regprocedure($1) oid',[signature])).rows[0].oid,null,signature);
      assert.deepEqual((await state(db, availabilityRows))[5][1],
        {body_md5:availabilityRows[5].md5,acl:availabilityRows[5].acl,owner:'postgres'},
        'current time-tier remains unchanged');
      const after=await state(db,r10Rows);
      for (const [index,row] of r10Rows.entries())
        assert.equal(after[index][1].body_md5,r10PostMd5.wi62[index],row.signature);
      const liveCatalog = await liveRoutineCatalog(db,touched);
      const erasureDigest = await linkedErasureDigest(db,liveCatalog,postStructure);
      assert.equal(erasureDigest,'f7ed71de0bc665fbe6c779dbeddc0ea93e4d40fe5e2776e8eb13fe096d35e9eb');
      assert.equal(linkedSourceDigest(liveCatalog,postSchemaDigest,erasureDigest,141),
      'ddbbead09517353e2e7fff8d41577132eb872728e065f1345afd68008d07f753',
      `executed R10 source postimage, cycle ${cycle+1}`);

      await assert.rejects(db.exec(taxonomyRollbackDdl), /TAXONOMY_V1_ROLLBACK_ORDER_INVALID/);

      await db.exec(wi62RollbackPreflight);
      await db.exec('BEGIN;');
      await db.exec(availabilityFutureRollbackDdl);
      await db.exec(availabilityRpcRollbackDdl);
      await db.exec(grammarRollbackDdl);
      await db.exec(capabilityTierRollbackDdl);
      await db.exec(wi62RollbackDdl);
      await db.exec(workerRollbackDdl);
      await db.exec('SAVEPOINT taxonomy_drift;');
      await db.exec('ALTER FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) SECURITY DEFINER;');
      await assert.rejects(db.exec(taxonomyRollbackDdl), /TAXONOMY_V1_ROLLBACK_POSTIMAGE_MISMATCH/);
      await db.exec('ROLLBACK TO SAVEPOINT taxonomy_drift;');
      await db.exec('SAVEPOINT taxonomy_data;');
      await db.exec("INSERT INTO private.work_taxonomy_categories VALUES('ESTABLISHED','SERVICE','Ostalo');");
      await assert.rejects(db.exec(taxonomyRollbackDdl), /TAXONOMY_V1_ROLLBACK_CATALOG_DATA_INCOMPATIBLE/);
      await db.exec('ROLLBACK TO SAVEPOINT taxonomy_data;');
      await db.exec(taxonomyRollbackDdl);
      await db.exec('COMMIT;');
      assert.deepEqual(await resolvedHintsViewState(db), resolvedHintsViewPreimage);
      await assertClosedGates(db);
      assert.deepEqual(await wi62Structure(db),{tables:2,triggers:4,catalog_rows:1,rls_tables:2});
      assert.deepEqual(await wi62Metadata(db),metadata,`WI62 relation/trigger/ACL shape, cycle ${cycle+1}`);
      assert.deepEqual(await state(db,all),before,`captured SQL and ACL, cycle ${cycle+1}`);
      assert.equal(linkedSourceDigest(await liveRoutineCatalog(db,touched),structurePreimage.schemaDigest,
        structurePreimage.erasureDigest,147),structurePreimage.sourceDigest,
      `full R10 source preimage restored, cycle ${cycle+1}`);
    }
  } finally { await db.close(); }
});
