'use strict';
// Synthetic transport inputs below are unit fixtures, never a native capture or
// an assertion that SQL006/WI70 was applied to any real database.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), os = require('node:os'), crypto = require('node:crypto'), vm = require('node:vm');
const ts = require('typescript');
const { validateRehearsalDocuments, readRehearsalCohort, rehearsalCohortNames } = require('./lab/fresh-install-20261211/rehearsal-cohort.cjs');
const ROOT = path.resolve(__dirname, '..'), SCOPE = 'ISOLATED_NATIVE_REHEARSAL';
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const canonical = value => Array.isArray(value) ? value.map(canonical)
  : value && typeof value === 'object' ? Object.fromEntries(Object.keys(value).sort().map(k => [k, canonical(value[k])])) : value;
const bytes = value => Buffer.from(JSON.stringify(value));
const identity = row => `${row.schema}.${row.name}(${row.identity_arguments})`;
function qualifiedProfileBaseline(manifest) {
  const directory = path.join(ROOT, `scripts/lab/fresh-install-20261211/ci/run-${manifest.nativeRun}/proofs`);
  const read = name => fs.readFileSync(path.join(directory, name));
  const qualification = JSON.parse(read('qualification.json')), provenance = JSON.parse(read('candidate-object-provenance.json'));
  return { runId: manifest.nativeRun, sourceSha: manifest.nativeSourceCommit,
    qualificationSha256: sha(read('qualification.json')),
    qualificationPath: `scripts/lab/fresh-install-20261211/ci/run-${manifest.nativeRun}/proofs/qualification.json`,
    captureSha256: provenance.input_capture_sha256, sourceSqlSha256: sha(read('isolated-candidate-application.sql')),
    manifestSha256: sha(read('candidate-object-provenance.json')), status: qualification.status,
    applicationFunctions: 797, applicationRelations: 170, sourcePurpose: 'QUALIFIED_NATIVE_797_PREIMAGE_NOT_CURRENT_HOSTED_LAB' };
}
function fixture(retention = false) {
  const profile = retention === 'profile', r10 = retention === 'r10';
  const profileManifestPath = 'scripts/lab/profile-retired-final-20261213/manifest.json';
  const rawProfile = profile || r10 ? fs.readFileSync(path.join(ROOT, profileManifestPath)) : null;
  const r10ManifestPath = 'scripts/lab/r10-retention-followup-20261213/manifest.json';
  const rawR10 = r10 ? fs.readFileSync(path.join(ROOT, r10ManifestPath)) : null;
  const nativeR10 = r10 ? JSON.parse(rawR10).nativePreimage : null;
  const qualifiedBaseline = r10 ? {
    ...qualifiedProfileBaseline({ nativeRun: nativeR10.runId, nativeSourceCommit: nativeR10.sourceSha }),
    applicationFunctions: 795, sourcePurpose: 'QUALIFIED_NATIVE_795_PREIMAGE_NOT_CURRENT_HOSTED_LAB',
  } : profile ? qualifiedProfileBaseline(JSON.parse(rawProfile)) : null;
  const retentionManifestPath = 'scripts/lab/need-retention-20261213/manifest.json';
  const rawRetention = retention ? fs.readFileSync(path.join(ROOT, retentionManifestPath)) : null;
  const functionCount = r10 ? 797 : profile ? 795 : retention ? JSON.parse(rawRetention).afterFunctionCount : 771;
  const relationCount = retention ? 170 : 169;
  const prefix = r10 ? 'USKOCI_ISOLATED_R10_FOLLOWUP_REHEARSAL' : profile ? 'USKOCI_ISOLATED_PROFILE_RETIRED_REHEARSAL'
    : retention ? 'USKOCI_ISOLATED_NEED_RETENTION_REHEARSAL' : 'USKOCI_ISOLATED_WI70_REHEARSAL';
  const source = path.join(__dirname, 'lab/fresh-install-20261211/source');
  const baselineReviewBytes = fs.readFileSync(path.join(source, 'reviewed-source.json'));
  const baseline = JSON.parse(baselineReviewBytes), original = JSON.parse(fs.readFileSync(path.join(source, 'runtime-http-cohort.json')));
  const rows = Array.from({ length: functionCount }, (_, n) => ({ ...original.functions[0], name: 'unit_capture_' + n }));
  const capture = { data: { format_version: 3, unit: 'R01_BOOTSTRAP_METADATA_ONLY', transaction_read_only: 'on',
    normalization: { search_path: 'pg_catalog' }, server_version_num: 170011, catalog_sections: { function_inventory: rows } } };
  const captureBytes = bytes(capture), captureSha256 = sha(captureBytes);
  const manifest = { unit: 'R01_BOOTSTRAP_OBJECT_PROVENANCE', qualification_scope: SCOPE, input_capture_sha256: captureSha256,
    sections: { function_inventory: { row_count: functionCount, objects: rows.map(row => ({ identity: identity(row), sha256: sha(bytes(canonical(row))) })) },
      application_relations: { row_count: relationCount } } };
  const cohort = { schemaVersion: 'USKOCI_FRESH_HTTP_COHORT_V1', scope: SCOPE, captureSha256,
    functions: rows.slice(0, r10 ? 73 : 65), syntheticFixture: original.syntheticFixture };
  const runtime = { sourceSha: 'a'.repeat(40), stackId: 'unit-owned-stack' };
  const receipt = { status: r10 ? 'ISOLATED_NATIVE_R10_FOLLOWUP_REHEARSAL_PASS' : profile ? 'ISOLATED_NATIVE_PROFILE_RETIRED_REHEARSAL_PASS'
    : retention ? 'ISOLATED_NATIVE_NEED_RETENTION_REHEARSAL_PASS' : 'ISOLATED_NATIVE_SQL006_WI70_REHEARSAL_PASS', scope: SCOPE, sourceSha: runtime.sourceSha,
    expectedFunctionCount: functionCount, actualFunctionCount: functionCount, expectedRelationCount: relationCount,
    packageHashes: retention ? { [retentionManifestPath]: sha(rawRetention) } : { 'unit.sql': 'f'.repeat(64) },
    finalReadback: { sourceDigest: 'a'.repeat(64), erasureDigest: 'b'.repeat(64), schemaDigest: 'c'.repeat(64), retentionAiSourceReady: false, bindingsUnbound: true } };
  if (profile || r10) { receipt.packageHashes[profileManifestPath] = sha(rawProfile); receipt.qualifiedBaseline = qualifiedBaseline; }
  if (r10) receipt.packageHashes[r10ManifestPath] = sha(rawR10);
  const documents = { 'capture.json': captureBytes, 'manifest.json': bytes(manifest), 'cohort.json': bytes(cohort), 'receipt.json': bytes(receipt) };
  const review = { schemaVersion: prefix + '_REVIEW_V1', scope: SCOPE,
    sourceSha: runtime.sourceSha, stackId: runtime.stackId, captureSha256,
    hostedMutation: false, legalOrSourceCertificate: false, packageHashes: receipt.packageHashes,
    httpInvocationBarrier: 'AFTER_SQL_REPLAY_CAPTURE_AND_COHORT_ADMISSION',
    fullCatalogAuthority: 'NATIVE_REPLAY_EXPECTED_POSTIMAGE_THEN_REAL_POST_COMMIT_CAPTURE',
    postCommitParity: { status: 'PASS', scope: SCOPE, sourceSha: runtime.sourceSha,
      actualSha256: 'd'.repeat(64), expectedSha256: 'd'.repeat(64) },
    baselineSourceReviewSha256: sha(baselineReviewBytes),
    baselineQualification: { runId: 49133361544, sourceSha: '040b41c134343aca09efed868e5496822efc9362',
      captureSha256: baseline.captureSha256, sourceSqlSha256: baseline.files['current-application.sql'] },
    files: Object.fromEntries(Object.entries(documents).map(([name, raw]) => [name, sha(raw)])) };
  if (profile || r10) review.qualifiedBaseline = qualifiedBaseline;
  const reviewBytes = bytes(review), descriptor = { schemaVersion: prefix + '_INPUT_V1', scope: SCOPE,
    sourceSha: runtime.sourceSha, stackId: runtime.stackId, directory: r10 ? 'r10-followup-candidate' : profile ? 'profile-retired-candidate' : retention ? 'need-retention-candidate' : 'wi70-candidate', reviewSha256: sha(reviewBytes) };
  return { input: { descriptor, reviewBytes, documents, baselineReviewBytes }, runtime };
}
function repin(value, name, change) {
  const parsed = JSON.parse(value.input.documents[name]); change(parsed); value.input.documents[name] = bytes(parsed);
  const review = JSON.parse(value.input.reviewBytes); review.files[name] = sha(value.input.documents[name]);
  value.input.reviewBytes = bytes(review); value.input.descriptor.reviewSha256 = sha(value.input.reviewBytes);
}

test('candidate transport requires a real captured postimage lineage distinct from the unchanged LAB source', () => {
  const value = fixture(); const result = validateRehearsalDocuments(value.input, value.runtime);
  assert.equal(result.cohort.functions.length, 65); assert.equal(result.review.scope, SCOPE);
  for (const change of [x => { x.runtime.stackId = 'another-stack'; }, x => { x.runtime.sourceSha = 'b'.repeat(40); },
    x => { x.input.descriptor.directory = '../source'; }, x => { x.input.descriptor.scope = 'HOSTED_LAB'; },
    x => { x.input.documents['capture.json'] = Buffer.from('{}'); }, x => { x.input.baselineReviewBytes = Buffer.from('{}'); }]) {
    const invalid = fixture(); change(invalid); assert.throws(() => validateRehearsalDocuments(invalid.input, invalid.runtime), /LOCAL_CANDIDATE_/);
  }
});

test('repinning a cohort file cannot substitute owners, ACLs, definitions, settings or extra overloads', () => {
  for (const change of [row => { row.owner = 'authenticated'; }, row => { row.acl = '{=X/postgres}'; },
    row => { row.pinned_definition_md5 = '0'.repeat(32); }, row => { row.settings = ['search_path=public']; },
    row => { row.security_definer = !row.security_definer; }, row => { row.identity_arguments += ', p_other text'; }]) {
    const invalid = fixture(); repin(invalid, 'cohort.json', doc => change(doc.functions[0]));
    assert.throws(() => validateRehearsalDocuments(invalid.input, invalid.runtime), /FULL_FUNCTION_METADATA_MISMATCH/);
  }
  const invalid = fixture(); repin(invalid, 'manifest.json', doc => { doc.sections.function_inventory.objects[770].sha256 = '0'.repeat(64); });
  assert.throws(() => validateRehearsalDocuments(invalid.input, invalid.runtime), /FULL_FUNCTION_METADATA_MISMATCH/);
});

test('partial replay, count drift, absent seals and an enabled readiness gate never admit candidate HTTP', () => {
  for (const change of [doc => { doc.status = 'PENDING'; }, doc => { doc.actualFunctionCount = 773; },
    doc => { doc.finalReadback.retentionAiSourceReady = true; }, doc => { doc.finalReadback.bindingsUnbound = false; },
    doc => { doc.finalReadback.sourceDigest = ''; }, doc => { doc.scope = 'HOSTED_LAB'; }]) {
    const invalid = fixture(); repin(invalid, 'receipt.json', change);
    assert.throws(() => validateRehearsalDocuments(invalid.input, invalid.runtime), /SQL_REPLAY_RECEIPT_MISMATCH/);
  }
});

test('private candidate transport refuses any other CI scope and unowned or symlinked files', () => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'uskoci-candidate-unit-')); fs.chmodSync(directory, 0o700);
  try {
    const file = path.join(directory, 'runtime.json'); fs.writeFileSync(file, '{}', { mode: 0o600 });
    const runtime = { schemaVersion: 'USKOCI_ISOLATED_LOCAL_RUNTIME_V1', sourceSha: 'a'.repeat(40), stackId: 'unit-stack' };
    const env = { GITHUB_ACTIONS: 'true', GITHUB_REF: 'refs/heads/work/wi70-native-rehearsal-20261213',
      GITHUB_SHA: runtime.sourceSha, USKOCI_LOCAL_PSQL: path.join(directory, 'psql') };
    for (const changed of [{}, { ...env, GITHUB_REF: 'refs/heads/work/codex-integral-resume-20261212' }, { ...env, GITHUB_SHA: 'b'.repeat(40) }])
      assert.throws(() => readRehearsalCohort(runtime, file, changed), /REVIEWED_CI_ONLY/);
    if (process.platform === 'win32') {
      // The native transport runs in Linux CI. Windows chmod cannot establish
      // its POSIX private directory contract, so it must refuse before reading
      // any owner/transport file; deeper guards remain exercised on Linux.
      assert.throws(() => readRehearsalCohort(runtime, file, env), /PRIVATE_DIRECTORY_REQUIRED/);
      return;
    }
    const owner = { ...runtime, runtime: 'docker', scenario: 'wi70-candidate', databaseContainerId: 'c'.repeat(64), dockerDaemonId: 'unit-daemon', supabaseHome: directory + '/home' };
    const transport = { schemaVersion: 'USKOCI_OWN_DOCKER_PSQL_V1', sourceSha: runtime.sourceSha, stackId: 'foreign-stack',
      containerId: owner.databaseContainerId, daemonId: owner.dockerDaemonId, supabaseHome: owner.supabaseHome, dockerHost: 'unix:///var/run/docker.sock' };
    fs.writeFileSync(path.join(directory, 'owner.json'), JSON.stringify(owner), { mode: 0o600 });
    fs.writeFileSync(path.join(directory, 'docker-psql.json'), JSON.stringify(transport), { mode: 0o600 });
    assert.throws(() => readRehearsalCohort(runtime, file, env), /OWN_STACK_TRANSPORT_REQUIRED/);
    fs.chmodSync(path.join(directory, 'owner.json'), 0o644);
    assert.throws(() => readRehearsalCohort(runtime, file, env), /PRIVATE_FILE_REQUIRED/);
    fs.renameSync(path.join(directory, 'owner.json'), path.join(directory, 'elsewhere.json'));
    fs.symlinkSync(path.join(directory, 'elsewhere.json'), path.join(directory, 'owner.json'));
    assert.throws(() => readRehearsalCohort(runtime, file, env), /PRIVATE_FILE_REQUIRED/);
  } finally { fs.rmSync(directory, { recursive: true, force: true }); }
});

test('candidate export and closure Edge entrypoints register handlers without startup RPC, Storage or timers', () => {
  const cache = new Map(); let requests = 0, timers = 0, handlers = 0;
  const rejectNetwork = () => { requests++; throw new Error('UNIT_STARTUP_NETWORK_FORBIDDEN'); };
  const context = vm.createContext({ Deno: { serve(fn) { assert.equal(typeof fn, 'function'); handlers++; }, env: { get: () => undefined } },
    fetch: rejectNetwork, setTimeout() { timers++; throw new Error('UNIT_STARTUP_TIMER_FORBIDDEN'); },
    setInterval() { timers++; throw new Error('UNIT_STARTUP_TIMER_FORBIDDEN'); }, Uint8Array, Map, Set, Date, URL, Request, Response,
    TextEncoder, TextDecoder, AbortController, AbortSignal, crypto: crypto.webcrypto, atob, btoa });
  function load(file) {
    if (cache.has(file)) return cache.get(file).exports;
    assert.ok(file.startsWith(path.join(ROOT, 'supabase/functions') + path.sep));
    const module = { exports: {} }; cache.set(file, module);
    const code = ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText;
    const run = vm.runInContext('(function(require,module,exports){' + code + '\n})', context, { filename: file });
    run(specifier => { assert.ok(specifier.startsWith('.')); return load(path.resolve(path.dirname(file), specifier)); }, module, module.exports);
    return module.exports;
  }
  for (const name of ['uskoci-data-export-worker', 'uskoci-data-export-download', 'uskoci-account-closure-worker'])
    load(path.join(ROOT, 'supabase/functions', name, 'index.ts'));
  assert.equal(handlers, 3); assert.equal(requests, 0); assert.equal(timers, 0);
});


test('retention successor requires its own source-bound replay and refuses a WI70 descriptor or stale package', () => {
  const value = fixture(true), result = validateRehearsalDocuments(value.input, value.runtime);
  assert.equal(result.contract.scenario, 'need-retention-candidate');
  assert.equal(result.receipt.actualFunctionCount, result.contract.functions);
  for (const change of [
    x => { x.input.descriptor.schemaVersion = 'USKOCI_ISOLATED_WI70_REHEARSAL_INPUT_V1'; },
    x => { x.input.descriptor.directory = 'wi70-candidate'; },
    x => repin(x, 'receipt.json', receipt => { receipt.expectedFunctionCount = 771; }),
    x => repin(x, 'receipt.json', receipt => { receipt.packageHashes['scripts/lab/need-retention-20261213/manifest.json'] = '0'.repeat(64); }),
  ]) {
    const invalid = fixture(true); change(invalid);
    assert.throws(() => validateRehearsalDocuments(invalid.input, invalid.runtime), /LOCAL_CANDIDATE_/);
  }
});

test('retention successor advances only reviewed body pins and cannot open export ownership or privileges', () => {
  const { exportCohortRequirements, admitExportPartsCohort } = require('./lab/final-runtime-20261211/lifecycle/local-http-export.cjs');
  const successor = { scenario: 'need-retention-candidate',
    manifestSha256: sha(fs.readFileSync(path.join(ROOT, 'scripts/lab/need-retention-20261213/manifest.json'))) };
  const requirements = exportCohortRequirements(successor);
  assert.equal(requirements.length, 29);
  const cohort = { functions: requirements.map(({ signature, ...row }) => ({ ...row,
    identity_arguments: signature.slice(signature.indexOf('(') + 1, -1).split(',').filter(Boolean).map((type, i) => 'p' + i + ' ' + type).join(', ') })) };
  assert.equal(admitExportPartsCohort(cohort, successor), cohort);
  assert.throws(() => admitExportPartsCohort(cohort), /POST_WI70_CAPTURE_REQUIRED/);
  for (const change of [row => { row.owner = 'authenticated'; }, row => { row.acl = '{=X/postgres}'; },
    row => { row.settings = ['search_path=public']; }, row => { row.security_definer = false; },
    row => { row.body_md5 = '0'.repeat(32); }]) {
    const invalid = structuredClone(cohort); change(invalid.functions.find(row => row.security_definer));
    assert.throws(() => admitExportPartsCohort(invalid, successor), /POST_WI70_CAPTURE_REQUIRED/);
  }
  assert.throws(() => exportCohortRequirements({ ...successor, manifestSha256: '0'.repeat(64) }), /SOURCE_MISMATCH/);
});


test('profile795 transport requires its successful full c8 797 predecessor and exact profile receipt', () => {
  const value = fixture('profile'), result = validateRehearsalDocuments(value.input, value.runtime);
  assert.equal(result.contract.scenario, 'profile-retired-candidate');
  assert.equal(result.contract.functions, 795); assert.equal(result.contract.relations, 170);
  assert.equal(result.contract.qualifiedBaseline.runId, 49159911907);
  for (const change of [
    x => { x.input.descriptor.schemaVersion = 'USKOCI_ISOLATED_NEED_RETENTION_REHEARSAL_INPUT_V1'; },
    x => { x.input.descriptor.directory = 'need-retention-candidate'; },
    x => repin(x, 'receipt.json', receipt => { receipt.actualFunctionCount = 797; }),
    x => repin(x, 'receipt.json', receipt => { receipt.qualifiedBaseline.sourceSha = 'e41f87b7a998a1536f6246ceb825155d518673d8'; }),
    x => repin(x, 'receipt.json', receipt => { receipt.packageHashes['scripts/lab/profile-retired-final-20261213/manifest.json'] = '0'.repeat(64); }),
    x => repin(x, 'receipt.json', receipt => { receipt.finalReadback.retentionAiSourceReady = true; }),
    x => repin(x, 'cohort.json', cohort => { cohort.functions[0].acl = '{=X/postgres}'; }),
  ]) {
    const invalid = fixture('profile'); change(invalid);
    assert.throws(() => validateRehearsalDocuments(invalid.input, invalid.runtime), /LOCAL_CANDIDATE_/);
  }
});

test('profile export successor retains all29 ownership pins through WI70 then O10 and refuses stale797 bodies', () => {
  const { exportCohortRequirements, admitExportPartsCohort } = require('./lab/final-runtime-20261211/lifecycle/local-http-export.cjs');
  const successor = { scenario: 'profile-retired-candidate',
    manifestSha256: sha(fs.readFileSync(path.join(ROOT, 'scripts/lab/profile-retired-final-20261213/manifest.json'))),
    retentionManifestSha256: sha(fs.readFileSync(path.join(ROOT, 'scripts/lab/need-retention-20261213/manifest.json'))) };
  const rows = exportCohortRequirements(successor);
  const cohort = rows => ({ functions: rows.map(({ signature, ...row }) => ({ ...row,
    identity_arguments: signature.slice(signature.indexOf('(') + 1, -1).split(',').filter(Boolean).map((type, i) => 'p' + i + ' ' + type).join(', ') })) });
  const current = cohort(rows); assert.equal(rows.length, 29); assert.equal(admitExportPartsCohort(current, successor), current);
  const old = cohort(exportCohortRequirements({ scenario: 'need-retention-candidate', manifestSha256: successor.retentionManifestSha256 }));
  assert.throws(() => admitExportPartsCohort(old, successor), /POST_WI70_CAPTURE_REQUIRED/);
  assert.throws(() => admitExportPartsCohort(current, { scenario: 'need-retention-candidate', manifestSha256: successor.retentionManifestSha256 }), /POST_WI70_CAPTURE_REQUIRED/);
  for (const change of [row => { row.owner = 'authenticated'; }, row => { row.acl = '{=X/postgres}'; },
    row => { row.settings = ['search_path=public']; }, row => { row.security_definer = false; }]) {
    const bad = structuredClone(current); change(bad.functions.find(row => row.security_definer));
    assert.throws(() => admitExportPartsCohort(bad, successor), /POST_WI70_CAPTURE_REQUIRED/);
  }
  assert.throws(() => exportCohortRequirements({ ...successor, manifestSha256: '0'.repeat(64) }), /SOURCE_MISMATCH/);
  assert.throws(() => exportCohortRequirements({ ...successor, retentionManifestSha256: '0'.repeat(64) }), /SOURCE_MISMATCH/);
});


test('R10 successor admits only its exact qualified795 predecessor and a full797 capture with73 selected functions', () => {
  const value = fixture('r10'), result = validateRehearsalDocuments(value.input, value.runtime);
  assert.equal(result.contract.scenario, 'r10-followup-candidate');
  assert.equal(result.contract.functions, 797); assert.equal(result.contract.relations, 170);
  assert.equal(result.cohort.functions.length, 73);
  assert.equal(result.receipt.qualifiedBaseline.runId, 49173065999);
  assert.equal(result.receipt.qualifiedBaseline.applicationFunctions, 795);
  for (const change of [
    x => { x.input.descriptor.schemaVersion = 'USKOCI_ISOLATED_PROFILE_RETIRED_REHEARSAL_INPUT_V1'; },
    x => repin(x, 'receipt.json', receipt => { receipt.actualFunctionCount = 795; }),
    x => repin(x, 'receipt.json', receipt => { receipt.qualifiedBaseline.applicationFunctions = 797; }),
    x => repin(x, 'receipt.json', receipt => { receipt.qualifiedBaseline.sourceSha = 'c8e85d42f4def03667911eb7592825275b86f94b'; }),
    x => repin(x, 'receipt.json', receipt => { receipt.packageHashes['scripts/lab/r10-retention-followup-20261213/manifest.json'] = '0'.repeat(64); }),
    x => repin(x, 'receipt.json', receipt => { receipt.packageHashes['scripts/lab/profile-retired-final-20261213/manifest.json'] = '0'.repeat(64); }),
    x => repin(x, 'receipt.json', receipt => { receipt.packageHashes['scripts/lab/need-retention-20261213/manifest.json'] = '0'.repeat(64); }),
    x => repin(x, 'receipt.json', receipt => { receipt.finalReadback.retentionAiSourceReady = true; }),
    x => repin(x, 'receipt.json', receipt => { receipt.finalReadback.bindingsUnbound = false; }),
    x => repin(x, 'cohort.json', cohort => { cohort.functions.splice(65); }),
    x => repin(x, 'cohort.json', cohort => { cohort.functions[0].owner = 'authenticated'; }),
  ]) {
    const invalid = fixture('r10'); change(invalid);
    assert.throws(() => validateRehearsalDocuments(invalid.input, invalid.runtime), /LOCAL_CANDIDATE_/);
  }
  // A valid73-row capture does not relax the existing65-row scenarios.
  const prior = fixture('profile');
  repin(prior, 'cohort.json', cohort => {
    cohort.functions = JSON.parse(prior.input.documents['capture.json']).data.catalog_sections.function_inventory.slice(0, 73);
  });
  assert.throws(() => validateRehearsalDocuments(prior.input, prior.runtime), /CAPTURE_PROVENANCE_MISMATCH/);
  assert.equal(validateRehearsalDocuments(fixture('profile').input, fixture('profile').runtime).cohort.functions.length, 65);
});

test('only the explicit R10 scenario adds the eight missing consent and AI contracts to cohort selection', () => {
  const original = rehearsalCohortNames('profile-retired-candidate');
  const expanded = rehearsalCohortNames('r10-followup-candidate');
  assert.deepEqual(expanded.filter(name => !original.includes(name)), [
    'private.guard_retention_ai_child', 'private.retention_ai_candidate', 'private.retention_execution_binding',
    'private.retention_legal_consent_binding', 'private.retention_legal_consent_maintenance', 'private.retention_maintenance',
    'public.rpc_accept_legal_bundle', 'public.rpc_get_retention_execution_status',
  ]);
  assert.deepEqual(rehearsalCohortNames('wi70-candidate'), original);
  assert.deepEqual(rehearsalCohortNames('need-retention-candidate'), original);
  assert.throws(() => rehearsalCohortNames('current-lab'), /COHORT_SCENARIO_INVALID/);
  assert.throws(() => rehearsalCohortNames('r10-followup'), /COHORT_SCENARIO_INVALID/);
});

test('R10 export successor preserves all29 contracts and rejects stale795 or altered body, owner, ACL and settings', () => {
  const { exportCohortRequirements, admitExportPartsCohort } = require('./lab/final-runtime-20261211/lifecycle/local-http-export.cjs');
  const successor = { scenario: 'r10-followup-candidate',
    manifestSha256: sha(fs.readFileSync(path.join(ROOT, 'scripts/lab/r10-retention-followup-20261213/manifest.json'))),
    profileManifestSha256: sha(fs.readFileSync(path.join(ROOT, 'scripts/lab/profile-retired-final-20261213/manifest.json'))),
    retentionManifestSha256: sha(fs.readFileSync(path.join(ROOT, 'scripts/lab/need-retention-20261213/manifest.json'))) };
  const rows = exportCohortRequirements(successor);
  const cohort = rows => ({ functions: rows.map(({ signature, ...row }) => ({ ...row,
    identity_arguments: signature.slice(signature.indexOf('(') + 1, -1).split(',').filter(Boolean).map((type, i) => 'p' + i + ' ' + type).join(', ') })) });
  const current = cohort(rows);
  assert.equal(rows.length, 29); assert.equal(admitExportPartsCohort(current, successor), current);
  const prior = { scenario: 'profile-retired-candidate', manifestSha256: successor.profileManifestSha256,
    retentionManifestSha256: successor.retentionManifestSha256 };
  const previous = exportCohortRequirements(prior);
  assert.deepEqual(rows.filter(row => row.body_md5 !== previous.find(old => old.signature === row.signature).body_md5)
    .map(row => row.signature).sort(), [
      'private.closure_erasure_program_digest_v5()', 'private.closure_source_digest_v5()', 'private.retention_ai_source_ready()',
    ]);
  assert.throws(() => admitExportPartsCohort(cohort(previous), successor), /POST_WI70_CAPTURE_REQUIRED/);
  assert.throws(() => admitExportPartsCohort(current, prior), /POST_WI70_CAPTURE_REQUIRED/);
  for (const change of [
    row => { row.body_md5 = '0'.repeat(32); }, row => { row.owner = 'authenticated'; },
    row => { row.acl = '{=X/postgres}'; }, row => { row.settings = ['search_path=public']; },
    row => { row.security_definer = false; },
  ]) {
    const invalid = structuredClone(current); change(invalid.functions.find(row => row.security_definer));
    assert.throws(() => admitExportPartsCohort(invalid, successor), /POST_WI70_CAPTURE_REQUIRED/);
  }
  for (const key of ['manifestSha256', 'profileManifestSha256', 'retentionManifestSha256']) {
    assert.throws(() => exportCohortRequirements({ ...successor, [key]: '0'.repeat(64) }), /SOURCE_MISMATCH/);
  }
  assert.throws(() => exportCohortRequirements({ ...successor, sourceOverride: true }), /SUCCESSOR_INVALID/);
});
