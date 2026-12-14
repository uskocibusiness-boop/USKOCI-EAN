'use strict';

// Scoped native850 configuration proof. All fixture/configuration writes remain
// inside one READ COMMITTED transaction and are rolled back. The exact generated
// statement bodies and locks run; their outer COMMIT/ROLLBACK envelopes do not.
// This is neither the full native runtime qualification nor hosted activation.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFileSync } = require('node:child_process');
const { statements } = require('../../need-retention-20261213/fixtures/database.cjs');
const root = path.resolve(__dirname, '../../../..');
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');

function transactionBody(source) {
  const parts = statements(source);
  assert.ok(['BEGIN ISOLATION LEVEL READ COMMITTED;', 'BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;'].includes(parts[0]));
  assert.ok(['COMMIT;', 'ROLLBACK;'].includes(parts.at(-1)));
  return parts.slice(1, -1).join('\n');
}

async function qualifyConfiguration(db, { sourceDir, generatedDir }) {
  assert.ok(db.nativeProvenance, 'actual native PG17 transport is required');
  assert.ok(path.isAbsolute(sourceDir) && path.isAbsolute(generatedDir), 'explicit absolute native input/output directories are required');
  const python = process.env.USKOCI_OPERATIONAL_CONFIG_PYTHON;
  assert.equal(typeof python, 'string', 'the owned runner must supply its actual Python executable');
  assert.ok(path.isAbsolute(python) && path.resolve(python) === python, 'the runner Python executable must be an explicit absolute path');
  assert.ok(fs.statSync(python).isFile(), 'the runner Python executable must resolve to a regular file');
  fs.accessSync(python, fs.constants.X_OK);
  execFileSync(python, [path.join(__dirname, 'build.py'), '--source-dir', sourceDir,
    '--output-dir', generatedDir, '--check'], { cwd: root, stdio: 'pipe' });
  const read = name => fs.readFileSync(path.join(generatedDir, name), 'utf8');
  const manifest = JSON.parse(read('manifest.json'));
  const input = JSON.parse(read('approved-policy-input.json'));
  const contract = JSON.parse(fs.readFileSync(path.join(sourceDir, 'source-contract.json')));
  const captured = JSON.parse(fs.readFileSync(path.join(sourceDir, 'native-source-capture.json')));
  const adapters = JSON.parse(fs.readFileSync(path.join(__dirname, 'execution-adapters.json')));
  const adapter = adapters.agreementMessages;
  for (const [name,value] of Object.entries(adapters)) assert.deepEqual(input.execution[name],value);
  for (const key of ['sourceSha', 'serverVersionNum', 'containerId', 'stackId', 'daemonId', 'postmasterStartedAtText']) {
    assert.equal(db.nativeProvenance[key], captured.nativeProvenance[key], 'same captured owned native runtime: ' + key);
  }
  for (const [name, hash] of Object.entries(manifest.files)) assert.equal(sha(read(name)), hash);
  const sql = Object.fromEntries(Object.keys(manifest.files).map(name => [name, transactionBody(read(name))]));
  assert.match(read('forward.review.sql'), /BEGIN ISOLATION LEVEL READ COMMITTED;/);
  assert.match(read('retire-unused.review.sql'), /LOCK TABLE public\.data_export_requests IN ACCESS EXCLUSIVE MODE;/);
  const proof = { schemaVersion: 'USKOCI_R10_OPERATIONAL_CONFIGURATION_PROOF_V1', status: 'RUNNING',
    scope: 'SCOPED_NATIVE_850_CONFIGURATION_ROLLBACK_ONLY', sourceSha: input.sourceCommit,
    nativeProvenance: db.nativeProvenance, manifestSha256: sha(read('manifest.json')),
    nativeCaptureSha256: contract.nativeCaptureSha256, negativeControls: [], cases: [],
    boundaries: { hostedCalls: 0, generatedTransactionEnvelopesExecuted: false, allFixtureWritesRolledBack: false,
      concurrentMvccQualificationAsserted: false, fullNativeQualificationAsserted: false,
      policyActivation: false, sourceAttestation: false, publicLaunchAsserted: false } };
  const execute = source => db.exec(source);
  const query = async (source, args = []) => (await db.query(source, args)).rows;
  const one = async (source, args = []) => (await query(source, args))[0];
  const readback = result => (Array.isArray(result) ? result : [result]).flatMap(r => r.rows || []).find(r => r.readback)?.readback;
  const metadata = () => query(`SELECT n.nspname||'.'||p.proname name,pg_get_function_identity_arguments(p.oid) args,
    pg_get_functiondef(p.oid) definition,pg_get_userbyid(p.proowner) owner,p.proacl::text acl
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname IN ('public','private','rls_private') ORDER BY 1,2`);
  const state = async () => (await one(`SELECT jsonb_build_object(
    'classes',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.retention_data_classes x),
    'legal',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions x),
    'policies',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.retention_policy_sets x),
    'rules',(SELECT count(*) FROM private.retention_policy_rules),
    'audit',(SELECT count(*) FROM private.marketplace_audit_log),
    'acceptances',(SELECT count(*) FROM public.account_legal_acceptance_events),
    'source',(SELECT count(*) FROM private.closure_source_v5),
    'erasure',(SELECT count(*) FROM private.closure_erasure_source_v5),
    'processors',(SELECT count(*) FROM private.processor_map_sets),
    'providers',(SELECT count(*) FROM private.processor_provider_inventory),
    'requests',(SELECT count(*) FROM public.data_export_requests),
    'jobs',(SELECT count(*) FROM private.retention_jobs)) value`)).value;
  const rejected = async (label, action, expected) => {
    await execute('SAVEPOINT config_negative;');
    let error;
    try {
      await assert.rejects(async () => { try { await action(); } catch (caught) { error = caught; throw caught; } }, expected);
      proof.negativeControls.push({ label, code: error.code, message: error.message, status: 'REJECTED' });
    } finally {
      await execute('ROLLBACK TO SAVEPOINT config_negative; RELEASE SAVEPOINT config_negative;');
    }
  };
  await execute("BEGIN ISOLATION LEVEL READ COMMITTED; SET LOCAL search_path=pg_catalog; SET LOCAL timezone='UTC';");
  let original, originalMetadata;
  try {
    original = await state(); originalMetadata = await metadata();
    assert.equal(originalMetadata.length, 850);
    assert.deepEqual([original.policies.length, original.rules, original.source, original.erasure,
      original.requests, original.jobs, original.acceptances], [0, 0, 0, 0, 0, 0, 0]);
    await execute(`CREATE SCHEMA IF NOT EXISTS uskoci_lab;
      CREATE TABLE IF NOT EXISTS uskoci_lab.environment_marker(project_ref text,purpose text);`);
    const markers = await query('SELECT * FROM uskoci_lab.environment_marker');
    if (markers.length === 0) await execute("INSERT INTO uskoci_lab.environment_marker VALUES('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');");
    else assert.deepEqual(markers, [{ project_ref: input.projectRef, purpose: 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION' }]);
    const observedLegal = JSON.parse(fs.readFileSync(path.join(root,
      'docs/plan/proofs/remote-owner-source-reconciliation-20261213/readback-normalized.json'))).legalDocuments;
    if (original.legal.length === 0) for (const document of input.documents) {
      const recorded = observedLegal.find(d => d.kind === document.documentKind);
      assert.equal(recorded.contentSha256, document.contentSha256);
      await query(`INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,public_url,
        published_at,effective_at,is_active) VALUES($1,$2,$3,$4,$5,$6,$7,true)`,
      [document.id, document.documentKind, document.versionLabel, document.contentSha256, document.publicUrl,
        recorded.publishedAt, recorded.effectiveAt]);
    }
    if (original.classes.length === 0) for (const rule of input.rules) await query(
      'INSERT INTO private.retention_data_classes(code,description,required,active,updated_at) VALUES($1,$2,true,true,statement_timestamp())',
      [rule.code, rule.description]);
    const legalBefore = await query('SELECT * FROM private.legal_document_versions ORDER BY id');
    const classesBefore = await query('SELECT * FROM private.retention_data_classes ORDER BY code');
    await execute(sql['preflight.sql']);
    await rejected('wrong target marker', async () => {
      await execute("UPDATE uskoci_lab.environment_marker SET project_ref='wrong';");
      await execute(sql['preflight.sql']);
    }, /R10_CONFIG_WRONG_TARGET/);
    await rejected('wrong R53 privacy bytes', async () => {
      await execute("UPDATE private.legal_document_versions SET content_sha256=repeat('a',64) WHERE document_kind='PRIVACY';");
      await execute(sql['preflight.sql']);
    }, /R10_CONFIG_APPROVED_LEGAL_SOURCE_REQUIRED/);
    await rejected('operational parameterized binding pin detects STRICT drift with unchanged body', async () => {
      await execute('ALTER FUNCTION private.retention_operational_binding(text) STRICT;');
      await execute(sql['preflight.sql']);
    }, /R10_CONFIG_FUNCTION_METADATA_DRIFT/);
    await rejected('operational parameterized binding pin detects unexpected anon grant', async () => {
      await execute('GRANT EXECUTE ON FUNCTION private.retention_operational_binding(text) TO anon;');
      await execute(sql['preflight.sql']);
    }, /R10_CONFIG_FUNCTION_METADATA_DRIFT/);
    await rejected('canonical class description drift', async () => {
      await execute("UPDATE private.retention_data_classes SET description='different' WHERE code='AGREEMENT_MESSAGES';");
      await execute(sql['preflight.sql']);
    }, /R10_CONFIG_REFERENCE_INVENTORY_DRIFT/);
    proof.cases.push({ name: 'exact native850 source and R53 authority admission', status: 'PASS' });

    const published = readback(await execute(sql['forward.review.sql']));
    assert.equal(published.transactionIsolation, 'read committed');
    assert.deepEqual([published.classCount, published.policyCount, published.ruleCount], [15, 1, 15]);
    assert.deepEqual([published.exportBinding, published.aiBinding, published.needBinding, published.legalConsentBinding,
      published.agreementMessagesBinding, published.unfinishedUploadBinding, published.agreementCoreBinding,
      published.technicalLogsBinding, published.notificationTechnicalBinding, published.securityLogsBinding,
      published.legacyClosureBinding, published.erasureBinding, published.sourceReady],
    [true, true, true, true, true, true, true, true, true, true, false, false, false]);
    const values = await one(`SELECT private.retention_agreement_binding() agreement,
      private.retention_upload_binding() upload, private.retention_core_binding() core,
      private.retention_operational_binding('TECHNICAL_LOGS_30D') technical,
      private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') notification,
      private.retention_operational_binding('SECURITY_LOGS_90D') security,
      private.claim_retention_job(NULL) generic_claim, private.claim_agreement_retention_job(NULL) agreement_claim,
      private.claim_upload_retention_job(NULL) upload_claim, private.claim_core_retention_job(NULL) core_claim,
      private.retention_operational_maintenance(1) operational_maintenance,
      private.data_export_policy_binding()->'delivery'->>'projectionSha256' projection`);
    assert.equal(values.agreement.dataset, 'AGREEMENT_MESSAGES');
    assert.equal(values.agreement.calendarYears, 1); assert.equal(values.agreement.calendarZone, 'UTC');
    assert.equal(values.agreement.policyId, input.policyId);
    assert.deepEqual(values.generic_claim, { kind: 'NOT_READY', code: 'SOURCE_NOT_READY' });
    assert.deepEqual(values.agreement_claim, { kind: 'NOT_READY', code: 'SOURCE_NOT_READY' });
    assert.deepEqual(values.upload_claim, { kind: 'NOT_READY', code: 'SOURCE_NOT_READY' });
    assert.deepEqual(values.core_claim, { kind: 'NOT_READY', code: 'SOURCE_NOT_READY' });
    assert.deepEqual(values.operational_maintenance, { state: 'NOT_READY', code: 'SOURCE_NOT_READY', mutatedRows: 0 });
    assert.equal(values.upload.retentionSeconds, 86400);assert.equal(values.core.calendarYears, 3);
    assert.equal(values.core.calendarZone, 'UTC');assert.equal(values.technical.retentionSeconds, 2592000);
    assert.equal(values.notification.retentionSeconds, 2592000);assert.equal(values.security.retentionSeconds, 7776000);
    assert.equal(values.projection, contract.projectionSha256);
    assert.deepEqual((await one('SELECT retention_execution->\'agreementMessages\' value FROM private.retention_policy_sets')).value, adapter);
    await execute(sql['readback.sql']);
    assert.deepEqual(await query('SELECT * FROM private.retention_data_classes ORDER BY code'), classesBefore);
    assert.deepEqual(await query('SELECT * FROM private.legal_document_versions ORDER BY id'), legalBefore);
    assert.deepEqual(await metadata(), originalMetadata);
    proof.cases.push({ name: 'actual policy gives all nine dataset bindings and export while executors remain SOURCE_NOT_READY', status: 'PASS', readback: published, values });

    await rejected('duplicate configuration publication', () => execute(sql['forward.review.sql']), /R10_CONFIG_EMPTY_POLICY_REQUIRED/);
    const beforeRetention = (await one('SELECT retention_execution value FROM private.retention_policy_sets')).value;
    for (const [label, changedAdapter] of [
      ['different calendar period', { ...adapter, calendarYears: 2 }],
      ['different calendar zone', { ...adapter, calendarZone: 'Europe/Belgrade' }],
      ['cancelled Agreement trigger', { ...adapter, trigger: 'CANONICAL_CANCELLED_AGREEMENT' }],
      ['mutual termination trigger', { ...adapter, trigger: 'MUTUALLY_TERMINATED_AGREEMENT' }],
      ['missing agreement adapter', null],
      ['additional unapproved seconds field', { ...adapter, retentionSeconds: 31536000 }],
    ]) await rejected(label + ' despite valid metadata hash', async () => {
      const changed = JSON.parse(JSON.stringify(beforeRetention)); delete changed.contentSha256; delete changed.agreementMessages;
      if (changedAdapter !== null) changed.agreementMessages = changedAdapter;
      await query('UPDATE private.retention_policy_sets SET retention_execution=$1::jsonb', [JSON.stringify(changed)]);
      await execute(`UPDATE private.retention_policy_sets SET retention_execution=retention_execution||
        jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(retention_execution::text,'UTF8'),'sha256'),'hex'));`);
      assert.equal((await one(`SELECT retention_execution->>'contentSha256'=
        encode(extensions.digest(convert_to((retention_execution-'contentSha256')::text,'UTF8'),'sha256'),'hex') valid
        FROM private.retention_policy_sets`)).valid, true);
      assert.equal((await one('SELECT private.retention_agreement_binding() value')).value, null);
      await execute(sql['readback.sql']);
    }, /R10_CONFIG_POLICY_DRIFT/);
    for (const [key,field,changedValue,binding] of [
      ['unfinishedUpload','scope','INCLUDING_READY',"private.retention_upload_binding()"],
      ['agreementCore','calendarYears',4,"private.retention_core_binding()"],
      ['technicalLogs','scope','ALL_AUDIT_EVENTS',"private.retention_operational_binding('TECHNICAL_LOGS_30D')"],
      ['notificationTechnical','retentionSeconds',2678400,"private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D')"],
      ['securityLogs','retentionSeconds',86400,"private.retention_operational_binding('SECURITY_LOGS_90D')"],
    ]) await rejected(key + ' unapproved scope or period despite valid metadata hash', async () => {
      const changed=JSON.parse(JSON.stringify(beforeRetention));delete changed.contentSha256;
      changed[key]={...changed[key],[field]:changedValue};
      await query('UPDATE private.retention_policy_sets SET retention_execution=$1::jsonb',[JSON.stringify(changed)]);
      await execute(`UPDATE private.retention_policy_sets SET retention_execution=retention_execution||
        jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(retention_execution::text,'UTF8'),'sha256'),'hex'));`);
      assert.equal((await one(`SELECT retention_execution->>'contentSha256'=
        encode(extensions.digest(convert_to((retention_execution-'contentSha256')::text,'UTF8'),'sha256'),'hex') valid
        FROM private.retention_policy_sets`)).valid,true);
      assert.equal((await one('SELECT '+binding+' value')).value,null);
      await execute(sql['readback.sql']);
    },/R10_CONFIG_POLICY_DRIFT/);
    assert.deepEqual((await one('SELECT private.retention_agreement_binding() value')).value, values.agreement);
    proof.cases.push({ name: 'exact approved periods and scopes reject eleven validly hashed semantic changes', status: 'PASS' });

    await rejected('stale797 export projection despite valid metadata hash', async () => {
      const prior = JSON.parse(fs.readFileSync(path.join(__dirname, '../../r10-approved-config-20261213/approved-policy-input.json')));
      await query(`UPDATE private.retention_policy_sets SET export_delivery=jsonb_set(export_delivery-'contentSha256',
        '{projectionSha256}',to_jsonb($1::text))`, [prior.execution.export.projectionSha256]);
      await execute(`UPDATE private.retention_policy_sets SET export_delivery=export_delivery||
        jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(export_delivery::text,'UTF8'),'sha256'),'hex'));`);
      assert.equal((await one('SELECT private.data_export_policy_binding() value')).value, null);
      await execute(sql['readback.sql']);
    }, /R10_CONFIG_POLICY_DRIFT/);
    await execute('SAVEPOINT real_export_request;');
    await execute(fs.readFileSync(path.join(root, 'scripts/lab/need-retention-20261213/fixtures/scenario-setup.sql'), 'utf8'));
    await query('SELECT pg_temp.o10_account($1::uuid)', ['00000000-0000-4000-8000-000000009512']);
    const status = (await one('SELECT public.rpc_get_retention_execution_status() value')).value;
    assert.equal(status.engineVersion,'R10_RETENTION_V7');assert.equal(status.executionAdmitted,false);
    assert.equal(status.datasets.length,9);assert.ok(status.datasets.every(d=>d.ready===false));
    const receipt = (await one("SELECT public.rpc_request_data_export('R10_OPERATIONAL_CONFIG_REAL_REQUEST_20261214') value")).value;
    assert.equal(receipt.status, 'REQUESTED'); assert.equal(receipt.idempotentReplay, false);
    await rejected('actual accepted export request prohibits unused retirement', () => execute(sql['retire-unused.review.sql']), /R10_CONFIG_ALREADY_USED_REQUIRES_SUCCESSOR/);
    await execute('ROLLBACK TO SAVEPOINT real_export_request; RELEASE SAVEPOINT real_export_request;');
    const retired = readback(await execute(sql['retire-unused.review.sql']));
    assert.equal(retired.transactionIsolation, 'read committed');
    assert.deepEqual([retired.classCount, retired.policyCount, retired.ruleCount, retired.activePolicies], [15, 1, 15, 0]);
    assert.deepEqual([retired.exportBinding, retired.aiBinding, retired.needBinding, retired.legalConsentBinding,
      retired.agreementMessagesBinding, retired.unfinishedUploadBinding, retired.agreementCoreBinding,
      retired.technicalLogsBinding, retired.notificationTechnicalBinding, retired.securityLogsBinding,
      retired.legacyClosureBinding, retired.erasureBinding, retired.sourceReady], Array(13).fill(false));
    const audit = await query(`SELECT event_type,count(*)::integer count FROM private.marketplace_audit_log
      WHERE entity_id=$1 GROUP BY event_type ORDER BY event_type`, [input.policyId]);
    assert.deepEqual(audit, [{ event_type: 'RETENTION_POLICY_PUBLISHED', count: 1 }, { event_type: 'RETENTION_POLICY_RETIRED_UNUSED', count: 1 }]);
    assert.deepEqual(await query('SELECT * FROM private.retention_data_classes ORDER BY code'), classesBefore);
    assert.deepEqual(await query('SELECT * FROM private.legal_document_versions ORDER BY id'), legalBefore);
    assert.deepEqual(await metadata(), originalMetadata);
    proof.cases.push({ name: 'stale projection and actual request rejected; unused retirement preserves audit and reference history', status: 'PASS', readback: retired, audit, originalV7Status: status });
  } finally { await execute('ROLLBACK;'); }
  // A second snapshot proves that no fixture policy, accepted request or audit
  // survived and all850 installed routines still have their original metadata.
  await execute("BEGIN READ ONLY; SET LOCAL search_path=pg_catalog; SET LOCAL timezone='UTC';");
  try {
    assert.deepEqual(await state(), original);
    assert.deepEqual(await metadata(), originalMetadata);
  } finally { await execute('ROLLBACK;'); }
  proof.boundaries.allFixtureWritesRolledBack = true;
  assert.equal(proof.negativeControls.length, 19);
  assert.equal(proof.cases.length, 4);
  proof.status = 'PASS_SCOPED_NATIVE_850_CONFIGURATION';
  return proof;
}

if (require.main === module) test('native850 R53 configuration and nine exact periodic dataset bindings', async () => {
  const { createNativeDatabase } = require('../../r10-agreement-content-20261214/native-db.cjs');
  const db = await createNativeDatabase();
  try {
    const proof = await qualifyConfiguration(db, {
      sourceDir: process.env.USKOCI_OPERATIONAL_CONFIG_CAPTURE_DIR,
      generatedDir: process.env.USKOCI_OPERATIONAL_CONFIG_GENERATED_DIR,
    });
    const output = process.env.USKOCI_OPERATIONAL_CONFIG_PROOF;
    assert.ok(output && path.isAbsolute(output), 'explicit absolute scoped native proof destination is required');
    fs.writeFileSync(output, JSON.stringify(proof, null, 2) + '\n', { flag: 'wx' });
  } finally { await db.close(); }
});

module.exports = { qualifyConfiguration, transactionBody };
