'use strict';

// Capture configuration inputs from the caller's already committed native850
// runtime. This neither loads a database nor activates policy/source state.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { capture } = require('../../need-retention-20261213/fixtures/derive-catalog.cjs');
const { statements } = require('../../need-retention-20261213/fixtures/database.cjs');
const root = path.resolve(__dirname, '../../../..');
const parent = path.resolve(__dirname, '..');
const { sourceInputs } = require('../native-rehearsal/source-inputs.cjs');
const APP = new Set(['public', 'private', 'rls_private']);
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const md5 = bytes => crypto.createHash('md5').update(bytes).digest('hex');
const gitBlob = bytes => crypto.createHash('sha1').update('blob ' + Buffer.byteLength(bytes) + '\0').update(bytes).digest('hex');
const SIGNATURES = Object.freeze([
  'private.audit_marketplace(uuid,text,text,uuid,integer,jsonb)',
  'private.closure_binding_v5()', 'private.closure_erasure_binding_v5()',
  'private.data_export_dataset_catalog()', 'private.data_export_policy_binding()',
  'private.data_export_projection_sha_v5()', 'private.retention_ai_source_ready()',
  'private.retention_execution_binding()', 'private.retention_need_binding()',
  'private.retention_legal_consent_binding()', 'private.retention_agreement_binding()',
  'private.retention_upload_binding()', 'private.retention_core_binding()', 'private.retention_operational_binding(text)',
  'public.rpc_request_data_export(text)',
]);

function reviewedBodies() {
  const inputs = sourceInputs();
  const all = new Map();
  const load = (source, replacement) => {
    for (const sql of statements(source).filter(s => /^CREATE OR REPLACE (FUNCTION|PROCEDURE) /.test(s))) {
      const name = sql.match(/^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) ([^(]+)/)?.[1];
      const body = sql.match(/\bAS (\$(?:function|procedure)\$)([\s\S]*?)\1/)?.[2];
      assert.ok(name && body !== undefined, 'complete reviewed routine body');
      const previous = all.get(name) || [];
      if (replacement) {
        assert.ok(previous.length <= 1, 'successor must not replace an ambiguous overloaded name');
        all.set(name, [md5(body)]);
      } else all.set(name, [...previous, md5(body)]);
    }
  };
  load(inputs.frozen812.sql, false);
  assert.equal([...all.values()].flat().length, 812, 'actual qualified owner812 source');
  const files = {};
  for (const relative of inputs.ORDER) {
    const source = inputs.sources[relative];
    assert.equal(sha(source.sql), source.sha256);
    assert.equal(gitBlob(source.sql), source.gitBlob);
    files[relative] = source.sha256;
    load(source.sql, true);
  }
  assert.equal(inputs.ORDER.length, 18);
  assert.equal([...all.values()].flat().length, 850);
  return { packages: inputs.packages.map(({packagePath,reviewSha256,reviewGitBlob}) =>
      ({packagePath,reviewSha256,reviewGitBlob})), files,
    qualified812: { sourceSha: inputs.frozen812.sourceSha, runId: inputs.frozen812.runId,
      sqlSha256: inputs.frozen812.sqlSha256, provenanceSha256: inputs.frozen812.provenanceSha256 },
    bodies: [...all].flatMap(([name, hashes]) => hashes.map(hash => name + ':' + hash)).sort() };
}

async function captureConfigurationSnapshot(db, { outputDir, sourceSha }) {
  assert.ok(db && db.nativeProvenance, 'actual native transport provenance is required; no PGlite substitute');
  const native = db.nativeProvenance;
  assert.equal(native.schemaVersion, 'USKOCI_NATIVE_PG17_TRANSPORT_V1');
  assert.equal(Math.floor(native.serverVersionNum / 10000), 17);
  assert.equal(native.singlePersistentClient, true);
  assert.equal(native.role, 'postgres');
  assert.equal(native.roleIsSuperuser, false);
  assert.match(sourceSha, /^[0-9a-f]{40}$/);
  assert.equal(native.sourceSha, sourceSha);
  assert.ok(path.isAbsolute(outputDir), 'explicit absolute capture output directory is required');
  const expected = reviewedBodies();

  // The wrapper pins one read-only snapshot and pg_catalog formatting. No DDL,
  // policy, user fixtures or source attestation is introduced by this helper.
  const identity = (await db.query("SELECT current_setting('server_version_num')::integer version, " +
    "current_database() database, current_user role, pg_backend_pid() pid, " +
    "current_setting('TimeZone') zone")).rows[0];
  assert.equal(identity.version, native.serverVersionNum);
  assert.equal(identity.database, 'postgres');assert.equal(identity.role, 'postgres');
  assert.equal(identity.pid, native.backendPid);assert.equal(identity.zone, 'UTC');
  const original = await capture(db);
  assert.equal(original.transaction_read_only, 'on');
  assert.equal(original.normalization.search_path, 'pg_catalog');
  const routines = original.catalog_sections.function_inventory.filter(row => APP.has(row.schema));
  const relations = original.catalog_sections.application_relations.filter(row => APP.has(row.schema));
  assert.equal(routines.length, 850);assert.equal(relations.length, 170);
  const bodies = (await db.query("SELECT n.nspname||'.'||p.proname||':'||md5(p.prosrc) value " +
    "FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace " +
    "WHERE n.nspname IN ('public','private','rls_private') ORDER BY 1")).rows.map(row => row.value);
  assert.deepEqual(bodies, expected.bodies, 'every850 routine body matches qualified812 plus the exact reviewed827/844/850 successors');
  const pins = (await db.query("SELECT s.signature,pg_get_function_identity_arguments(p.oid) \"identityArguments\", " +
    "pg_get_functiondef(p.oid) definition,md5(p.prosrc) \"bodyMd5\",pg_get_userbyid(p.proowner) owner, " +
    "p.prosecdef \"securityDefiner\",p.proisstrict strict,p.provolatile volatility, " +
    "l.lanname language,p.proconfig config,p.proacl::text \"aclText\" " +
    "FROM unnest($1::text[]) s(signature) JOIN pg_proc p ON p.oid=to_regprocedure(s.signature) " +
    "JOIN pg_language l ON l.oid=p.prolang ORDER BY signature", [SIGNATURES])).rows;
  assert.equal(pins.length, 15);
  for (const pin of pins) { pin.definitionSha256 = sha(pin.definition);delete pin.definition; }
  const observed = (await db.query("SELECT private.data_export_dataset_catalog() catalog, " +
    "private.data_export_projection_sha_v5() projection, " +
    "(SELECT jsonb_agg(to_jsonb(c) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 c) \"closureCatalog\", " +
    "private.retention_ai_source_ready() \"sourceReady\", " +
    "jsonb_build_array(private.data_export_policy_binding(),private.retention_execution_binding(), " +
    "private.retention_need_binding(),private.retention_legal_consent_binding(),private.retention_agreement_binding(), " +
    "private.retention_upload_binding(),private.retention_core_binding(), " +
    "private.retention_operational_binding('TECHNICAL_LOGS_30D'), " +
    "private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D'), " +
    "private.retention_operational_binding('SECURITY_LOGS_90D'), " +
    "private.closure_binding_v5(),private.closure_erasure_binding_v5()) bindings, " +
    "(SELECT count(*) FROM private.retention_policy_sets)::integer \"policyRows\", " +
    "(SELECT count(*) FROM private.retention_policy_rules)::integer \"ruleRows\", " +
    "(SELECT count(*) FROM private.closure_source_v5)::integer \"sourceRows\", " +
    "(SELECT count(*) FROM private.closure_erasure_source_v5)::integer \"erasureRows\"")).rows[0];
  assert.match(observed.projection, /^[0-9a-f]{64}$/);
  assert.equal(observed.sourceReady, false);assert.deepEqual(observed.bindings, Array(12).fill(null));
  for (const key of ['policyRows', 'ruleRows', 'sourceRows', 'erasureRows']) assert.equal(observed[key], 0, key);
  assert.equal(observed.catalog.length, 78);assert.equal(observed.closureCatalog.length, 15);
  assert.equal(observed.closureCatalog.reduce((sum, row) => sum + row.relations.length, 0), 127);
  const sourceCapture = { schemaVersion: 'USKOCI_R10_OPERATIONAL_CONFIGURATION_NATIVE_CAPTURE_V1',
    scope: 'NATIVE_850_CONFIGURATION_INPUT_ONLY', sourceSha, nativeProvenance: native,
    reviewedPackages: expected.packages, qualified812: expected.qualified812, reviewedSqlSha256: expected.files,
    capture: original, bodies, pins, observed,
    boundaries: { hostedCalls: 0, policyActivation: false, sourceAttestation: false,
      fullNativeQualificationAsserted: false, publicLaunchAsserted: false } };
  const captureBytes = JSON.stringify(sourceCapture, null, 2) + '\n';
  const contract = {
    schemaVersion: 'USKOCI_R10_OPERATIONAL_CONFIGURATION_SOURCE_CONTRACT_V1',
    runtimeSourceCommit: sourceSha, nativeCaptureArtifact: 'native-source-capture.json',
    nativeCaptureSha256: sha(captureBytes), applicationRoutines: 850, applicationRelations: 170,
    bodyCensusSha256: sha(bodies.join('\n')),
    bodyCensusEncoding: 'Sorted schema.name:md5(prosrc), joined by one LF, no trailing LF',
    projectionSha256: observed.projection, datasetCatalog: observed.catalog,
    closureCatalog: observed.closureCatalog, routines: pins,
    extraction: { kind: 'ACTUAL_NATIVE_PG17_CONFIGURATION_CAPTURE', serverVersionNum: identity.version,
      every850BodyMatchesReviewedSource: true, all15PinsCaptured: true, all12BindingsNull: true,
      sourceReadiness: false, sourceAttestationRows: 0, erasureAttestationRows: 0,
      qualifiedNativeRunNotInferred: true, hostedCalls: 0 },
  };
  fs.mkdirSync(outputDir, { recursive: true });
  for (const name of ['native-source-capture.json', 'source-contract.json']) {
    assert.ok(!fs.existsSync(path.join(outputDir, name)), 'capture output already exists: ' + name);
  }
  fs.writeFileSync(path.join(outputDir, 'native-source-capture.json'), captureBytes, { flag: 'wx' });
  fs.writeFileSync(path.join(outputDir, 'source-contract.json'), JSON.stringify(contract, null, 2) + '\n', { flag: 'wx' });
  return { contract, sourceCapture, nativeCaptureSha256: sha(captureBytes), outputDir };
}

async function captureConfiguration(db, options) {
  assert.ok(db && db.nativeProvenance, 'actual native transport provenance is required; no PGlite substitute');
  await db.exec("BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY; SET LOCAL search_path=pg_catalog; " +
    "SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='120s';");
  try { return await captureConfigurationSnapshot(db, options); }
  finally { await db.exec('ROLLBACK;'); }
}

if (require.main === module) {
  const { parseArgs } = require('node:util');
  const { createNativeDatabase } = require('../../r10-agreement-content-20261214/native-db.cjs');
  const { values } = parseArgs({ options: { 'output-dir': { type: 'string' } }, strict: true, allowPositionals: false });
  (async () => {
    const db = await createNativeDatabase();
    try {
      const result = await captureConfiguration(db, { outputDir: values['output-dir'], sourceSha: db.nativeProvenance.sourceSha });
      console.log(JSON.stringify({ status: 'NATIVE_850_CONFIGURATION_INPUT_CAPTURED',
        sourceSha: result.contract.runtimeSourceCommit, nativeCaptureSha256: result.nativeCaptureSha256,
        routines: 850, pins: 15, sourceReadiness: false, hostedCalls: 0 }));
    } finally { await db.close(); }
  })().catch(error => { console.error(error.message);process.exitCode = 1; });
}

module.exports = { captureConfiguration, SIGNATURES };
