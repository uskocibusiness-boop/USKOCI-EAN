'use strict';

// Source extraction only. An actual successful R10 native run and its retained
// artifacts must exist first. This does not activate policy/source on hosted LAB
// and does not claim a separate fresh797 installer replay.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { parseArgs } = require('node:util');
const root = path.resolve(__dirname, '../../../..');
const { statements } = require(path.join(root, 'scripts/lab/need-retention-20261213/fixtures/database.cjs'));
const { prepareDatabase } = require(path.join(root, 'scripts/lab/legal-consent-retention-20261213/fixture.cjs'));
const { capture } = require(path.join(root, 'scripts/lab/need-retention-20261213/fixtures/derive-catalog.cjs'));
const { digest, identity } = require(path.join(root, 'scripts/lab/need-retention-20261213/fixtures/catalog-projector.cjs'));
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const APP = new Set(['public', 'private', 'rls_private']);
const SCOPE = 'ISOLATED_NATIVE_REHEARSAL';
const COMMON = 'scripts/lab/r10-retention-followup-20261213/manifest.json';
const COMMON_SHA = '5204a1dbee15fc65f16d0c229c0ddba3ee1b83f2f2de380dacda40c16e8e400a';
const REFERENCE_SHA = 'b0a64b34bfc98c4c3271e88b9d2263f39182b4afb385f96d09b47cf3d9240670';
const SIGNATURES = [
  'private.data_export_dataset_catalog()', 'private.data_export_projection_sha_v5()',
  'private.data_export_policy_binding()', 'private.retention_execution_binding()',
  'private.retention_need_binding()', 'private.retention_legal_consent_binding()',
  'private.retention_ai_source_ready()', 'private.closure_binding_v5()',
  'private.closure_erasure_binding_v5()', 'private.audit_marketplace(uuid,text,text,uuid,integer,jsonb)',
  'public.rpc_request_data_export(text)',
];

function relativeFile(value) {
  assert.equal(typeof value, 'string', 'repository-relative source path required');
  assert.ok(value && !path.isAbsolute(value) && !value.includes('\\')
    && value.split('/').every(part => part && part !== '.' && part !== '..'), 'repository-relative source path required');
  return value;
}

function admitNative({ archiveDir, archiveCommit, runMetadata }) {
  relativeFile(archiveDir);relativeFile(runMetadata);
  assert.match(archiveCommit, /^[0-9a-f]{40}$/, 'actual containing archive commit required');
  const files = {};
  const bytesAt = relative => {
    relativeFile(relative);
    const bytes = fs.readFileSync(path.join(root, relative));
    files[relative] = sha(bytes);
    return bytes;
  };
  const run = JSON.parse(bytesAt(runMetadata));
  assert.ok(Number.isSafeInteger(run.id) && run.id > 0, 'actual Actions run ID required');
  assert.equal(run.status, 'completed');assert.equal(run.conclusion, 'success');
  assert.equal(run.workflow_id, 450437101);assert.equal(run.event, 'push');
  assert.equal(run.head_branch, 'work/r10-followup-native-20261214');
  assert.match(run.head_sha, /^[0-9a-f]{40}$/);
  assert.equal(archiveDir, 'scripts/lab/fresh-install-20261211/ci/run-' + run.id + '/proofs');
  const raw = name => bytesAt(archiveDir + '/' + name);
  const json = name => JSON.parse(raw(name));
  const bytes = raw('isolated-candidate-application.sql');
  const provenance = json('candidate-object-provenance.json');
  const coverage = json('candidate-generation-coverage.json');
  const qualification = json('qualification.json');
  const lineage = json('candidate-cohort-lineage.json');
  const receipt = json('candidate-sql-rehearsal.json');
  const parity = json('candidate-post-commit-parity.json');
  const reference = json('candidate-reference-manifest.json');
  const referenceBytes = raw('isolated-candidate-reference.sql');
  const runtime = json('candidate-current-runtime-readback.json');
  const buckets = json('candidate-buckets.json');
  const behavior = json('r10-followup-native-behavior.json');
  const postHttp = json('application-parity-after-http.json');
  const postAuth = json('application-parity-after-auth.json');
  assert.equal(qualification.status, 'ISOLATED_R10_FOLLOWUP_CANDIDATE_SQL_HTTP_AUTH_PASS');
  assert.equal(qualification.scenario, 'r10-followup-candidate');assert.equal(qualification.scope, SCOPE);
  assert.equal(qualification.sourceSha, run.head_sha);
  assert.equal(qualification.freshInstall, 'ONE_QUALIFIED_795_THEN_R10_FOLLOWUP_REPLAY_NOT_HOSTED_CURRENT_SCHEMA');
  assert.equal(qualification.qualified795Preimage.runId, 49173065999);
  assert.equal(qualification.qualified795Preimage.sourceSha, '637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98');
  assert.equal(provenance.unit, 'R01_BOOTSTRAP_OBJECT_PROVENANCE');
  assert.equal(provenance.qualification_scope, SCOPE);
  assert.equal(provenance.sections.function_inventory.row_count, 797);
  assert.equal(provenance.sections.application_relations.row_count, 170);
  assert.equal(provenance.sql_sha256, sha(bytes));
  assert.equal(qualification.sourceSqlSha256, sha(bytes));
  assert.equal(qualification.captureSha256, provenance.input_capture_sha256);
  assert.equal(coverage.unit, 'R01_BOOTSTRAP_GENERATION_COVERAGE');
  assert.equal(coverage.qualification_scope, SCOPE);
  assert.equal(coverage.input_capture_sha256, provenance.input_capture_sha256);
  assert.equal(coverage.output_sql_sha256, sha(bytes));
  assert.deepEqual(coverage.publication_risks.blocking, []);
  assert.equal(lineage.sourceSha, run.head_sha);assert.equal(lineage.scope, SCOPE);
  assert.equal(lineage.generatedSqlSha256, sha(bytes));
  assert.equal(lineage.captureSha256, provenance.input_capture_sha256);
  assert.equal(lineage.files['manifest.json'], files[archiveDir + '/candidate-object-provenance.json']);
  assert.equal(lineage.files['receipt.json'], files[archiveDir + '/candidate-sql-rehearsal.json']);
  assert.equal(sha(bytesAt(COMMON)), COMMON_SHA);
  assert.equal(lineage.packageHashes[COMMON], COMMON_SHA);
  assert.equal(receipt.packageHashes[COMMON], COMMON_SHA);
  assert.equal(receipt.status, 'ISOLATED_NATIVE_R10_FOLLOWUP_REHEARSAL_PASS');
  assert.equal(receipt.sourceSha, run.head_sha);assert.equal(receipt.scope, SCOPE);
  assert.equal(receipt.expectedFunctionCount, 797);assert.equal(receipt.actualFunctionCount, 797);
  assert.equal(receipt.expectedRelationCount, 170);
  assert.equal(receipt.metadataParity, 'FULL_EXPECTED_POSTIMAGE_AT_EVERY_PHASE_AND_AFTER_COMMIT_AND_BEHAVIOR');
  assert.equal(receipt.semanticCases, 13);
  assert.equal(receipt.boundaries.hostedDeployment, false);
  assert.equal(receipt.boundaries.readinessAdvanced, false);
  assert.equal(receipt.boundaries.policyActivated, false);
  assert.equal(parity.status, 'PASS');assert.equal(parity.scope, SCOPE);
  assert.equal(parity.sourceSha, run.head_sha);
  assert.match(parity.actualSha256, /^[0-9a-f]{64}$/);
  assert.equal(parity.actualSha256, parity.expectedSha256);
  assert.deepEqual(parity.changedTopLevelKeys, []);
  for (const value of [postHttp, postAuth]) {
    assert.equal(value.status, 'PASS');assert.deepEqual(value.differences, []);
    assert.ok(Array.isArray(value.compared) && value.compared.includes('sections'));
  }
  assert.equal(qualification.applicationCatalogAfterHttp, 'NORMALIZED_OBJECT_PARITY_PASS');
  assert.equal(qualification.applicationCatalogAfterAuth, 'NORMALIZED_OBJECT_PARITY_PASS');
  assert.equal(reference.schemaVersion, 'USKOCI_CURRENT_REFERENCE_SEED_V1');
  assert.equal(reference.captureSha256, provenance.input_capture_sha256);
  assert.equal(reference.sqlSha256, sha(referenceBytes));assert.equal(sha(referenceBytes), REFERENCE_SHA);
  assert.equal(reference.closureRelations, 127);
  assert.equal(buckets.status, 'PASS');assert.deepEqual(buckets.buckets, receipt.finalStorageBuckets);
  assert.equal(runtime.retentionAiSourceReady, false);assert.equal(runtime.bindingsUnbound, true);
  assert.equal(receipt.finalReadback.retentionAiSourceReady, false);assert.equal(receipt.finalReadback.bindingsUnbound, true);
  for (const key of ['schemaDigest', 'sourceDigest', 'erasureDigest']) {
    assert.match(runtime[key], /^[0-9a-f]{64}$/);
    assert.equal(runtime[key], receipt.finalReadback[key]);
    assert.equal(runtime[key], qualification.runtimeReadback[key]);
    assert.equal(runtime[key], qualification.runtimeReadbackAfterHttp[key]);
    assert.equal(runtime[key], qualification.runtimeReadbackAfterAuth[key]);
  }
  assert.equal(behavior.status, 'PG17_R10_SEMANTIC_CASES_PASS');
  assert.equal(behavior.sourceSha, run.head_sha);assert.equal(behavior.cases.length, 13);
  assert.equal(new Set(behavior.cases.map(row => row.case)).size, 13);
  assert.ok(behavior.cases.every(row => row.r10Semantic === true && row.status === 'PASS'));
  assert.equal(behavior.businessFunctionStubs, false);
  assert.equal(behavior.permanentPolicyOrSourceActivation, false);
  assert.match(receipt.finalExportProjectionDigest, /^[0-9a-f]{64}$/);
  const sql = bytes.toString('utf8');
  const defs = statements(sql).filter(s => /^CREATE OR REPLACE (FUNCTION|PROCEDURE) /.test(s));
  assert.equal(defs.length, 797);
  const expectedBodies = defs.map(s => {
    const name = s.match(/^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) ([^(]+)/);
    const body = s.match(/\bAS (\$(?:function|procedure)\$)([\s\S]*?)\1/);
    assert.ok(name && body, 'complete native routine definition required');
    return name[1] + ':' + md5(body[2]);
  }).sort();
  return { run, archiveDir, archiveCommit, bytes, sql, defs, expectedBodies,
    provenance, receipt, reference, files };
}

async function harvest(options) {
  const native = admitNative(options);
  const { db } = await prepareDatabase(true, { combined: true });
  try {
    await db.exec('SET search_path=pg_catalog;');
    const captured = await capture(db);
    const allRoutines = captured.catalog_sections.function_inventory.filter(row => APP.has(row.schema));
    const expected = new Map(native.provenance.sections.function_inventory.objects.map(row => [row.identity, row.sha256]));
    assert.equal(allRoutines.length, 797);assert.equal(expected.size, 797);
    assert.deepEqual(allRoutines.map(row => identity('function_inventory', row)).sort(), [...expected.keys()].sort());
    for (const row of allRoutines) assert.equal(digest(row), expected.get(identity('function_inventory', row)),
      'all797 exact native routine metadata: ' + row.schema + '.' + row.name);
    const bodies = (await db.query("SELECT n.nspname||'.'||p.proname||':'||md5(p.prosrc) value " +
      "FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace " +
      "WHERE n.nspname IN ('public','private','rls_private') ORDER BY 1")).rows.map(row => row.value);
    assert.deepEqual(bodies, native.expectedBodies, 'all797 exact native source bodies');
    const pins = (await db.query("SELECT s.signature,pg_get_function_identity_arguments(p.oid) \"identityArguments\"," +
      "pg_get_functiondef(p.oid) definition,md5(p.prosrc) \"bodyMd5\",pg_get_userbyid(p.proowner) owner," +
      "p.prosecdef \"securityDefiner\",p.proisstrict strict,p.provolatile volatility," +
      "l.lanname language,p.proconfig config,p.proacl::text \"aclText\" " +
      "FROM unnest($1::text[]) s(signature) JOIN pg_proc p ON p.oid=to_regprocedure(s.signature) " +
      "JOIN pg_language l ON l.oid=p.prolang ORDER BY signature", [SIGNATURES])).rows;
    assert.equal(pins.length, 11);
    for (const pin of pins) {
      const name = pin.signature.split('(')[0];
      const candidates = native.defs.filter(s => s.startsWith('CREATE OR REPLACE FUNCTION ' + name + '('));
      assert.equal(candidates.length, 1, name);
      assert.equal(pin.definition, candidates[0].slice(0, -1) + '\n', name + ': exact native pg_get_functiondef bytes');
      const [schema, simple] = name.split('.');
      const rows = native.sql.split('\n').filter(s => s.startsWith("('FUNCTION','\"" + schema + "\".\"" + simple + "\"("));
      assert.equal(rows.length, 1, name);
      const acl = rows[0].match(/\)','(\{[^']*\})','([^']*)','([^']*)','([^']*)'\)/);
      assert.ok(acl, name);assert.equal(pin.aclText, acl[1]);assert.equal(pin.identityArguments, acl[4]);
      pin.definitionSha256 = sha(pin.definition);delete pin.definition;
    }
    const row = (await db.query("SELECT private.data_export_dataset_catalog() catalog," +
      "private.data_export_projection_sha_v5() projection," +
      "(SELECT jsonb_agg(to_jsonb(c) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 c) \"closureCatalog\"," +
      "current_setting('server_version_num') \"localPostgresVersion\",private.retention_ai_source_ready() \"sourceReady\"," +
      "jsonb_build_array(private.data_export_policy_binding(),private.retention_execution_binding()," +
      "private.retention_need_binding(),private.retention_legal_consent_binding()," +
      "private.closure_binding_v5(),private.closure_erasure_binding_v5()) bindings," +
      "(SELECT count(*) FROM private.closure_source_v5) \"sourceRows\"," +
      "(SELECT count(*) FROM private.closure_erasure_source_v5) \"erasureRows\"," +
      "(SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace " +
      "WHERE n.nspname IN ('public','private','rls_private') AND c.relkind IN ('r','p','v','m','S','f')) \"relationCount\"")).rows[0];
    assert.equal(row.projection, native.receipt.finalExportProjectionDigest);
    assert.equal(row.sourceReady, false);assert.deepEqual(row.bindings, Array(6).fill(null));
    assert.equal(Number(row.sourceRows), 0);assert.equal(Number(row.erasureRows), 0);
    assert.equal(Number(row.relationCount), 170);
    assert.equal(row.catalog.length, 78);assert.equal(row.closureCatalog.length, 15);
    assert.equal(row.closureCatalog.reduce((total, item) => total + item.relations.length, 0), 127);
    const output = {
      schemaVersion: 'USKOCI_R10_CONFIGURATION_SOURCE_CONTRACT_V1',
      runtimeSourceCommit: native.run.head_sha, archiveCommit: native.archiveCommit,
      qualifiedRun: String(native.run.id),
      artifact: native.archiveDir + '/isolated-candidate-application.sql', artifactSha256: sha(native.bytes),
      applicationRoutines: 797, applicationRelations: 170,
      bodyCensusSha256: sha(bodies.join('\n')),
      bodyCensusEncoding: 'Sorted schema.name:md5(prosrc), joined by one LF, no trailing LF',
      projectionSha256: row.projection, datasetCatalog: row.catalog, closureCatalog: row.closureCatalog, routines: pins,
      nativeEvidence: {
        qualificationStatus: 'ISOLATED_R10_FOLLOWUP_CANDIDATE_SQL_HTTP_AUTH_PASS',
        workflowRun: { id: native.run.id, sourceCommit: native.run.head_sha, workflowId: native.run.workflow_id,
          status: native.run.status, conclusion: native.run.conclusion, path: options.runMetadata },
        files: native.files,
      },
      extraction: {
        type: 'FULL_797_LOCAL_LOAD_VERIFIED_AGAINST_QUALIFIED_NATIVE_R10_BYTES',
        localPostgresVersion: row.localPostgresVersion,
        all797RoutineMetadataExactNative: true, fullDefinitionsExactNativeBytes: true,
        aclExactNativeSource: true, all6BindingsNull: true, sourceReadiness: false,
        sourceAttestationRows: 0, erasureAttestationRows: 0, noHostedCalls: true,
        separateFresh797Replay: false,
        note: 'Actual native proof installed795 then replayed R10; this extraction checks the existing relational loader against those final797 bytes.',
      },
    };
    const contractBytes = JSON.stringify(output, null, 2) + '\n';
    const proof = {
      status: 'PASS_LOCAL_SOURCE_EXTRACTION_AGAINST_QUALIFIED_NATIVE_R10',
      scope: 'SOURCE_CONTRACT_ONLY_NOT_HOSTED_ACTIVATION',
      sourceContractSha256: sha(contractBytes), runtimeSourceCommit: native.run.head_sha,
      archiveCommit: native.archiveCommit, qualifiedRun: native.run.id,
      routines: 797, fullRoutineMetadataMatches: 797, pins: 11, relations: 170, datasets: 78,
      closureClasses: 15, closureRelations: 127, projection: row.projection,
      localPostgresVersion: row.localPostgresVersion, nativeEvidenceFiles: native.files,
      sourceReadiness: false, bindings: row.bindings, hostedCalls: 0, separateFresh797Replay: false,
    };
    const outputs = [
      [path.join(root, 'scripts/lab/r10-approved-config-20261213/source-contract.json'), contractBytes],
      [path.join(__dirname, 'source-harvest-proof.json'), JSON.stringify(proof, null, 2) + '\n'],
    ];
    for (const [destination, content] of outputs) {
      if (options.check) assert.equal(fs.readFileSync(destination, 'utf8'), content, 'source harvest reproduction');
      else fs.writeFileSync(destination, content);
    }
    console.log(JSON.stringify({ status: proof.status, sourceContractSha256: proof.sourceContractSha256,
      runtimeSourceCommit: output.runtimeSourceCommit, archiveCommit: output.archiveCommit,
      qualifiedRun: output.qualifiedRun, projectionSha256: output.projectionSha256,
      all797RoutineMetadataExactNative: true, pins: 11, sourceReady: false, bindingsNull: true,
      policyInputChanged: false, hostedCalls: 0 }));
    return { output, proof };
  } finally { await db.close(); }
}

if (require.main === module) {
  const { values } = parseArgs({ options: {
    'archive-dir': { type: 'string' }, 'archive-commit': { type: 'string' },
    'run-metadata': { type: 'string' }, check: { type: 'boolean', default: false },
  }, strict: true, allowPositionals: false });
  harvest({ archiveDir: values['archive-dir'], archiveCommit: values['archive-commit'],
    runMetadata: values['run-metadata'], check: values.check })
    .catch(error => { console.error(error.message);process.exitCode = 1; });
}

module.exports = { admitNative, harvest };
