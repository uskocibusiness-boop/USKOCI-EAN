'use strict';
// Private transport for the one SQL006 + WI70 native candidate. The canonical
// LAB capture/review/cohort is immutable. This is not a general source override.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const ROOT = path.resolve(__dirname, '../../..');
const SCOPE = 'ISOLATED_NATIVE_REHEARSAL';
const FILES = ['capture.json', 'cohort.json', 'manifest.json', 'receipt.json'];
const HASH = /^[a-f0-9]{64}$/;
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const demand = (condition, code) => { if (!condition) throw new Error(code); };
const canonical = value => Array.isArray(value) ? value.map(canonical)
  : value && typeof value === 'object' ? Object.fromEntries(Object.keys(value).sort().map(key => [key, canonical(value[key])])) : value;
const identity = row => `${row.schema}.${row.name}(${row.identity_arguments})`;

const RETENTION_MANIFEST = 'scripts/lab/need-retention-20261213/manifest.json';
const PROFILE_MANIFEST = 'scripts/lab/profile-retired-final-20261213/manifest.json';

const R10_MANIFEST = 'scripts/lab/r10-retention-followup-20261213/manifest.json';
const R10_SCENARIO = 'r10-followup-candidate';
const AGREEMENT_SCENARIO = 'agreement-content-candidate';
const AGREEMENT_REVIEW = 'scripts/lab/r10-agreement-content-20261214/review-input.json';
const AGREEMENT_DELTA = 'scripts/lab/r10-agreement-content-20261214/native-rehearsal/expected-catalog-delta.json';
const AGREEMENT_DELTA_SHA = '202e31aa699bbf062b64757e3c68838e6732e2a9644a8dec554c2d1200752783';
const R10_SIGNATURES = [
  'private.closure_erasure_program_digest_v5()', 'private.closure_source_digest_v5()',
  'private.guard_retention_ai_child()', 'private.retention_ai_candidate(uuid)',
  'private.retention_ai_source_ready()', 'private.retention_execution_binding()',
  'private.retention_legal_consent_binding()', 'private.retention_legal_consent_maintenance(integer)',
  'private.retention_maintenance(integer)', 'public.rpc_accept_legal_bundle(text)',
  'public.rpc_get_retention_execution_status()',
].sort();

function qualifiedR10Contract() {
  const directory = path.join(ROOT, 'scripts/lab/r10-retention-followup-20261213');
  const raw = fs.readFileSync(path.join(ROOT, R10_MANIFEST)), manifest = JSON.parse(raw);
  const native = manifest.nativePreimage;
  demand(sha(raw) === '5204a1dbee15fc65f16d0c229c0ddba3ee1b83f2f2de380dacda40c16e8e400a'
    && manifest.schemaVersion === 'USKOCI_R10_RETENTION_FOLLOWUP_V1'
    && manifest.beforeFunctionCount === 795 && manifest.afterFunctionCount === 797 && manifest.relationCount === 170
    && manifest.all795RoutineMetadataPinned === true && manifest.selectedRelationCount === 17 && manifest.noRelationalDdl === true
    && manifest.sourceAttestationWritten === false && manifest.policyWritten === false
    && manifest.readinessAdvanced === false && manifest.businessDataChangedByApply === false
    && manifest.changed.length === 9 && manifest.added.length === 2
    && JSON.stringify([...manifest.changed, ...manifest.added].map(row => row.signature).sort()) === JSON.stringify(R10_SIGNATURES)
    && native.runId === 49173065999 && native.sourceSha === '637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98'
    && native.archive === 'scripts/lab/fresh-install-20261211/ci/run-49173065999/proofs'
    && native.applicationSha256 === '45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68'
    && native.provenanceSha256 === '081733e77b09f43b8b26d83b66ac26531f1ff044510cbf94e64adf05859a1f2d'
    && native.qualificationSha256 === '50a2b0d5a1cb014451062b0dbab9913cf96533e08694da3bbb8236cc9b0497c7'
    && manifest.files['preimage.json'] === 'bdbb2429897c831776e34794b9b78f400e79301d6dca70ed8b73ceb8cd19195f'
    && manifest.files['expected-catalog-delta.json'] === 'fc965c44410edee673d8f8ba1d033f3bb68e7ee1f82f4f66ea098e7760da979c'
    && manifest.files['forward.review.sql'] === '2d84cfc5ff536703fbbe71f7cd94460280c88312f85818f7b3d0a067376d9466'
    && manifest.files['rollback.sql'] === '76a9800cc177dc35a84d22a36c7445a23bbaadb64dcf16eb5df4ead0b3253932'
    && manifest.files['definitions.sql'] === '556538ee504de5e496e69d2879eb7964bc8b0f5bae928a0cddbae8fdc6f9817a'
    && Object.entries(manifest.files).every(([name, expected]) => path.basename(name) === name && HASH.test(expected)
      && sha(fs.readFileSync(path.join(directory, name))) === expected), 'LOCAL_CANDIDATE_R10_PACKAGE_INVALID');
  const archive = (name, expected) => {
    const relative = native.archive + '/' + name, bytes = fs.readFileSync(path.join(ROOT, relative));
    demand(sha(bytes) === expected, 'LOCAL_CANDIDATE_R10_ARCHIVE_CHANGED');
    return { relative, bytes, value: name.endsWith('.json') ? JSON.parse(bytes) : null };
  };
  const qualification = archive('qualification.json', native.qualificationSha256);
  const provenance = archive('candidate-object-provenance.json', native.provenanceSha256);
  const application = archive('isolated-candidate-application.sql', native.applicationSha256);
  const receipt = archive('candidate-sql-rehearsal.json', '80cb9c1e1e02d48fd39a0bdb88efa9fc286798c52d302cb65ac290cd431bb8fc');
  const reference = archive('candidate-reference-manifest.json', '2785a9f309aec1fff8749dd061fadc35f97626a6a8bda0e00e8874a100c686e5');
  archive('isolated-candidate-reference.sql', 'b0a64b34bfc98c4c3271e88b9d2263f39182b4afb385f96d09b47cf3d9240670');
  const profileManifestSha256 = sha(fs.readFileSync(path.join(ROOT, PROFILE_MANIFEST)));
  const retentionManifestSha256 = sha(fs.readFileSync(path.join(ROOT, RETENTION_MANIFEST)));
  demand(qualification.value.status === 'ISOLATED_PROFILE_RETIRED_CANDIDATE_SQL_HTTP_AUTH_PASS'
    && qualification.value.scenario === 'profile-retired-candidate' && qualification.value.scope === SCOPE
    && qualification.value.sourceSha === native.sourceSha && qualification.value.sourceSqlSha256 === sha(application.bytes)
    && qualification.value.captureSha256 === provenance.value.input_capture_sha256
    && qualification.value.applicationCatalogAfterHttp === 'NORMALIZED_OBJECT_PARITY_PASS'
    && qualification.value.applicationCatalogAfterAuth === 'NORMALIZED_OBJECT_PARITY_PASS'
    && provenance.value.sql_sha256 === sha(application.bytes)
    && provenance.value.sections.function_inventory.row_count === 795
    && provenance.value.sections.application_relations.row_count === 170
    && receipt.value.status === 'ISOLATED_NATIVE_PROFILE_RETIRED_REHEARSAL_PASS'
    && receipt.value.scope === SCOPE && receipt.value.sourceSha === native.sourceSha
    && receipt.value.expectedFunctionCount === 795 && receipt.value.actualFunctionCount === 795
    && receipt.value.expectedRelationCount === 170 && receipt.value.finalReadback.retentionAiSourceReady === false
    && receipt.value.finalReadback.bindingsUnbound === true
    && receipt.value.packageHashes[PROFILE_MANIFEST] === profileManifestSha256
    && receipt.value.packageHashes[RETENTION_MANIFEST] === retentionManifestSha256
    && reference.value.captureSha256 === provenance.value.input_capture_sha256
    && reference.value.sqlSha256 === 'b0a64b34bfc98c4c3271e88b9d2263f39182b4afb385f96d09b47cf3d9240670'
    && reference.value.closureRelations === 127
    && reference.value.retentionSuccessor.manifestSha256 === retentionManifestSha256,
  'LOCAL_CANDIDATE_R10_QUALIFIED_795_REQUIRED');
  return { scenario: R10_SCENARIO, directory: R10_SCENARIO,
    input: 'USKOCI_ISOLATED_R10_FOLLOWUP_REHEARSAL_INPUT_V1', review: 'USKOCI_ISOLATED_R10_FOLLOWUP_REHEARSAL_REVIEW_V1',
    ref: 'refs/heads/work/r10-followup-native-20261214', status: 'ISOLATED_NATIVE_R10_FOLLOWUP_REHEARSAL_PASS',
    functions: 797, relations: 170, cohortFunctions: 73, manifestSha256: sha(raw), profileManifestSha256, retentionManifestSha256,
    qualifiedBaseline: { runId: native.runId, sourceSha: native.sourceSha,
      qualificationSha256: sha(qualification.bytes), qualificationPath: qualification.relative,
      captureSha256: provenance.value.input_capture_sha256, sourceSqlSha256: sha(application.bytes),
      manifestSha256: sha(provenance.bytes), status: qualification.value.status,
      applicationFunctions: 795, applicationRelations: 170,
      sourcePurpose: 'QUALIFIED_NATIVE_795_PREIMAGE_NOT_CURRENT_HOSTED_LAB' } };
}

function rehearsalCohortNames(scenario) {
  demand(['wi70-candidate', 'need-retention-candidate', 'profile-retired-candidate', R10_SCENARIO, AGREEMENT_SCENARIO].includes(scenario),
    'LOCAL_CANDIDATE_COHORT_SCENARIO_INVALID');
  const { exportCohortNames } = require('../final-runtime-20261211/lifecycle/local-http-export.cjs');
  return [...new Set([...exportCohortNames(),
    ...([R10_SCENARIO, AGREEMENT_SCENARIO].includes(scenario) ? R10_SIGNATURES.map(value => value.slice(0, value.indexOf('('))) : []),
    ...(scenario === AGREEMENT_SCENARIO ? qualifiedAgreementContract().agreementNames : [])])].sort();
}

function qualifiedAgreementContract() {
  // Keep the historical source lineage checks; the actual installed preimage
  // for this successor is the later qualified797 d093 archive, not c8 or795.
  const previous = qualifiedR10Contract();
  const directory = path.join(ROOT, 'scripts/lab/r10-agreement-content-20261214/native-rehearsal');
  const { sourceInputs, REVIEW_SHA } = require(path.join(directory, 'source-inputs.cjs'));
  const { validateDelta } = require(path.join(directory, 'catalog-projector.cjs'));
  const input = sourceInputs(), review = input.review, native = review.preimage;
  const deltaBytes = fs.readFileSync(path.join(ROOT, AGREEMENT_DELTA));
  demand(sha(deltaBytes) === AGREEMENT_DELTA_SHA, 'LOCAL_CANDIDATE_AGREEMENT_DELTA_CHANGED');
  const delta = JSON.parse(deltaBytes); validateDelta(delta, review);
  demand(native.nativeRunId === '49202158145'
    && native.sourceSha === 'd093c99a04555ca22a532c7984c8885554993b80'
    && native.archivePath === 'scripts/lab/fresh-install-20261211/ci/run-49202158145/proofs'
    && review.activation.approvedPolicyRulesChanged === false && review.activation.cancellationPeriodAdmitted === false
    && review.expected.beforeFunctions === 797 && review.expected.afterFunctions === 812
    && review.expected.beforeRelations === 170 && review.expected.afterRelations === 170
    && review.expected.changedFunctions === 27 && review.expected.newFunctions === 15
    && JSON.stringify(canonical(delta.sourceSha256)) === JSON.stringify(canonical(Object.fromEntries(
      Object.entries(input.sources).map(([name, value]) => [name, value.sha256])))),
  'LOCAL_CANDIDATE_AGREEMENT_PACKAGE_INVALID');
  const pins = {
    'isolated-candidate-application.sql': 'f754f81f4fe84d7c9daa6e57f1695fd88892a60a923e283ff6938945dc067cfe',
    'candidate-object-provenance.json': 'f7bc4c137883bad0dfb86f487844d08e4a3f4fcd20305d13fd924581a67f5703',
    'candidate-generation-coverage.json': 'd01e28f7b75c7c38604116203610ad96fb504d773058df165626b2b80006d770',
    'isolated-candidate-reference.sql': 'b0a64b34bfc98c4c3271e88b9d2263f39182b4afb385f96d09b47cf3d9240670',
    'candidate-reference-manifest.json': 'c311b62e8994b8942e9276ed9b8193973abdb832ae6eb6cf9256b5d475be28fa',
    'candidate-buckets.json': 'e8d9a72ede0ded9275eaf5139a605a00aa93b5e738e39195767d9207d4810b38',
    'candidate-post-commit-parity.json': '2a6dfb2ad88016ac053412213294b75612e969dc6ae067d7341d943e63741105',
    'candidate-sql-rehearsal.json': '64b2641e78f3d4897f85a14dfc967c38c1e3558f2729665d4229ca14526a5ce5',
    'qualification.json': '84dffbca15f9937626ced3cfa15d7dfd5d5026e9708ddb1b807a6db2cc2cfed1',
    'candidate-current-runtime-readback.json': 'b405ecfc79dfa7c33c8f0c5f62c4503411dec56576451f423fa54aeba88a63f6',
    'application-parity-after-http.json': '0bec88ee2b6ee492a91def4b0fe8ada5367254bedf590815e4153ead252e2638',
    'application-parity-after-auth.json': '0bec88ee2b6ee492a91def4b0fe8ada5367254bedf590815e4153ead252e2638',
  };
  const archive = Object.fromEntries(Object.entries(pins).map(([name, expected]) => {
    const bytes = fs.readFileSync(path.join(ROOT, native.archivePath, name));
    demand(sha(bytes) === expected, 'LOCAL_CANDIDATE_AGREEMENT_NATIVE_ARCHIVE_CHANGED');
    return [name, name.endsWith('.json') ? JSON.parse(bytes) : null];
  }));
  const qualification = archive['qualification.json'], provenance = archive['candidate-object-provenance.json'];
  const coverage = archive['candidate-generation-coverage.json'], receipt = archive['candidate-sql-rehearsal.json'];
  const reference = archive['candidate-reference-manifest.json'], parity = archive['candidate-post-commit-parity.json'];
  const runtime = archive['candidate-current-runtime-readback.json'], buckets = archive['candidate-buckets.json'];
  demand(qualification.status === 'ISOLATED_R10_FOLLOWUP_CANDIDATE_SQL_HTTP_AUTH_PASS'
    && qualification.scenario === R10_SCENARIO && qualification.scope === SCOPE
    && qualification.sourceSha === native.sourceSha && qualification.sourceSqlSha256 === pins['isolated-candidate-application.sql']
    && qualification.captureSha256 === provenance.input_capture_sha256
    && qualification.applicationCatalogAfterHttp === 'NORMALIZED_OBJECT_PARITY_PASS'
    && qualification.applicationCatalogAfterAuth === 'NORMALIZED_OBJECT_PARITY_PASS'
    && provenance.unit === 'R01_BOOTSTRAP_OBJECT_PROVENANCE' && provenance.qualification_scope === SCOPE
    && provenance.sql_sha256 === pins['isolated-candidate-application.sql']
    && provenance.sections.function_inventory.row_count === 797 && provenance.sections.application_relations.row_count === 170
    && coverage.input_capture_sha256 === provenance.input_capture_sha256
    && coverage.output_sql_sha256 === pins['isolated-candidate-application.sql']
    && Array.isArray(coverage.publication_risks.blocking) && coverage.publication_risks.blocking.length === 0
    && parity.status === 'PASS' && parity.scope === SCOPE && parity.sourceSha === native.sourceSha
    && HASH.test(parity.actualSha256) && parity.actualSha256 === parity.expectedSha256
    && receipt.status === 'ISOLATED_NATIVE_R10_FOLLOWUP_REHEARSAL_PASS' && receipt.scope === SCOPE
    && receipt.sourceSha === native.sourceSha && receipt.expectedFunctionCount === 797 && receipt.actualFunctionCount === 797
    && receipt.expectedRelationCount === 170 && receipt.packageHashes[R10_MANIFEST] === previous.manifestSha256
    && receipt.packageHashes[RETENTION_MANIFEST] === previous.retentionManifestSha256
    && reference.captureSha256 === provenance.input_capture_sha256
    && reference.sqlSha256 === pins['isolated-candidate-reference.sql'] && reference.closureRelations === 127
    && reference.counts.closure_dataset_catalog_v5 === 15
    && reference.retentionSuccessor.manifestSha256 === previous.retentionManifestSha256
    && buckets.status === 'PASS' && JSON.stringify(canonical(buckets.buckets)) === JSON.stringify(canonical(receipt.finalStorageBuckets))
    && runtime.retentionAiSourceReady === false && runtime.bindingsUnbound === true
    && ['schemaDigest', 'sourceDigest', 'erasureDigest'].every(key => runtime[key] === receipt.finalReadback[key]),
  'LOCAL_CANDIDATE_AGREEMENT_QUALIFIED_797_REQUIRED');
  for (const name of ['application-parity-after-http.json', 'application-parity-after-auth.json']) {
    const proof = archive[name];
    demand(proof.status === 'PASS' && proof.differences.length === 0
      && JSON.stringify(proof.compared) === JSON.stringify(['sections', 'sequence_options_sha256',
        'captured_view_definition_sha256', 'application_event_triggers_sha256', 'pre_request']),
    'LOCAL_CANDIDATE_AGREEMENT_BASELINE_LIFECYCLE_PARITY_REQUIRED');
  }
  const packageHashes = {
    [AGREEMENT_REVIEW]: REVIEW_SHA, [AGREEMENT_DELTA]: AGREEMENT_DELTA_SHA,
    [R10_MANIFEST]: previous.manifestSha256, [PROFILE_MANIFEST]: previous.profileManifestSha256,
    [RETENTION_MANIFEST]: previous.retentionManifestSha256,
    ...Object.fromEntries(Object.entries(input.sources).map(([name, value]) => [path.posix.dirname(AGREEMENT_REVIEW) + '/' + name, value.sha256])),
    ...Object.fromEntries(Object.entries(pins).map(([name, expected]) => [native.archivePath + '/' + name, expected])),
  };
  return { scenario: AGREEMENT_SCENARIO, directory: AGREEMENT_SCENARIO,
    input: 'USKOCI_ISOLATED_AGREEMENT_CONTENT_REHEARSAL_INPUT_V1', review: 'USKOCI_ISOLATED_AGREEMENT_CONTENT_REHEARSAL_REVIEW_V1',
    ref: 'refs/heads/work/codex-integral-resume-20261212', marker: 'Qualify isolated Agreement content 20261214',
    status: 'ISOLATED_NATIVE_AGREEMENT_CONTENT_REHEARSAL_PASS', functions: 812, relations: 170, tables: 160,
    cohortFunctions: 103, manifestSha256: REVIEW_SHA, deltaSha256: AGREEMENT_DELTA_SHA,
    r10ManifestSha256: previous.manifestSha256, profileManifestSha256: previous.profileManifestSha256,
    retentionManifestSha256: previous.retentionManifestSha256, packageHashes,
    agreementNames: [...review.modifiedFunctions, ...review.newSignatures.map(value => value.slice(0, value.indexOf('(')))].sort(),
    qualifiedBaseline: { runId: Number(native.nativeRunId), sourceSha: native.sourceSha,
      qualificationSha256: pins['qualification.json'], qualificationPath: native.archivePath + '/qualification.json',
      captureSha256: provenance.input_capture_sha256, sourceSqlSha256: pins['isolated-candidate-application.sql'],
      manifestSha256: pins['candidate-object-provenance.json'], status: qualification.status,
      applicationFunctions: 797, applicationRelations: 170,
      sourcePurpose: 'QUALIFIED_NATIVE_797_PREIMAGE_NOT_CURRENT_HOSTED_LAB' } };
}

function qualifiedProfileContract() {
  const raw = fs.readFileSync(path.join(ROOT, PROFILE_MANIFEST)), manifest = JSON.parse(raw);
  demand(manifest.scope === 'SQL004_RETIRED_PROFILE_FOUR_COLUMNS'
    && manifest.beforeFunctionCount === 797 && manifest.afterFunctionCount === 795 && manifest.relationCount === 170
    && manifest.added.length === 0 && manifest.newRuntimeObjects.length === 0
    && manifest.readinessActivated === false && manifest.bindingsWritten === false
    && manifest.finalIntegrationAdmission === 'QUALIFIED_797_SQL_HTTP_AUTH_SOURCE'
    && manifest.nativeSourceCommit === 'c8e85d42f4def03667911eb7592825275b86f94b'
    && manifest.nativeRun === 49159911907, 'LOCAL_CANDIDATE_PROFILE_PACKAGE_INVALID');
  const archive = name => {
    const relative = `scripts/lab/fresh-install-20261211/ci/run-${manifest.nativeRun}/proofs/${name}`;
    const bytes = fs.readFileSync(path.join(ROOT, relative));
    demand(HASH.test(manifest.sources[relative]) && sha(bytes) === manifest.sources[relative],
      'LOCAL_CANDIDATE_PROFILE_ARCHIVE_CHANGED');
    return { relative, bytes, value: name.endsWith('.json') ? JSON.parse(bytes) : null };
  };
  const qualification = archive('qualification.json'), provenance = archive('candidate-object-provenance.json');
  const application = archive('isolated-candidate-application.sql'), receipt = archive('candidate-sql-rehearsal.json');
  const retentionManifestSha256 = sha(fs.readFileSync(path.join(ROOT, RETENTION_MANIFEST)));
  demand(qualification.value.status === 'ISOLATED_NEED_RETENTION_CANDIDATE_SQL_HTTP_AUTH_PASS'
    && qualification.value.scenario === 'need-retention-candidate' && qualification.value.scope === SCOPE
    && qualification.value.sourceSha === manifest.nativeSourceCommit
    && qualification.value.sourceSqlSha256 === sha(application.bytes)
    && qualification.value.captureSha256 === provenance.value.input_capture_sha256
    && qualification.value.applicationCatalogAfterHttp === 'NORMALIZED_OBJECT_PARITY_PASS'
    && qualification.value.applicationCatalogAfterAuth === 'NORMALIZED_OBJECT_PARITY_PASS'
    && provenance.value.sql_sha256 === sha(application.bytes)
    && provenance.value.sections.function_inventory.row_count === 797
    && provenance.value.sections.application_relations.row_count === 170
    && receipt.value.status === 'ISOLATED_NATIVE_NEED_RETENTION_REHEARSAL_PASS'
    && receipt.value.sourceSha === manifest.nativeSourceCommit
    && receipt.value.packageHashes[RETENTION_MANIFEST] === retentionManifestSha256,
  'LOCAL_CANDIDATE_PROFILE_QUALIFIED_797_REQUIRED');
  return { scenario: 'profile-retired-candidate', directory: 'profile-retired-candidate',
    input: 'USKOCI_ISOLATED_PROFILE_RETIRED_REHEARSAL_INPUT_V1', review: 'USKOCI_ISOLATED_PROFILE_RETIRED_REHEARSAL_REVIEW_V1',
    ref: 'refs/heads/work/profile-retired-native-20261213', status: 'ISOLATED_NATIVE_PROFILE_RETIRED_REHEARSAL_PASS',
    functions: 795, relations: 170, manifestSha256: sha(raw), retentionManifestSha256,
    qualifiedBaseline: { runId: manifest.nativeRun, sourceSha: manifest.nativeSourceCommit,
      qualificationSha256: sha(qualification.bytes), qualificationPath: qualification.relative,
      captureSha256: provenance.value.input_capture_sha256, sourceSqlSha256: sha(application.bytes),
      manifestSha256: sha(provenance.bytes), status: qualification.value.status,
      applicationFunctions: 797, applicationRelations: 170,
      sourcePurpose: 'QUALIFIED_NATIVE_797_PREIMAGE_NOT_CURRENT_HOSTED_LAB' } };
}
function candidateContract(descriptor) {
  if (descriptor?.schemaVersion === 'USKOCI_ISOLATED_AGREEMENT_CONTENT_REHEARSAL_INPUT_V1') return qualifiedAgreementContract();
  if (descriptor?.schemaVersion === 'USKOCI_ISOLATED_R10_FOLLOWUP_REHEARSAL_INPUT_V1') return qualifiedR10Contract();
  if (descriptor?.schemaVersion === 'USKOCI_ISOLATED_PROFILE_RETIRED_REHEARSAL_INPUT_V1') return qualifiedProfileContract();
  if (descriptor?.schemaVersion === 'USKOCI_ISOLATED_NEED_RETENTION_REHEARSAL_INPUT_V1') {
    const raw = fs.readFileSync(path.join(ROOT, RETENTION_MANIFEST)), manifest = JSON.parse(raw);
    demand(manifest.scope === 'DERIVED_FROM_771_ISOLATED_NATIVE_PASS_NOT_CURRENT_HOSTED_LAB'
      && manifest.beforeFunctionCount === 771 && manifest.beforeRelationCount === 169
      && manifest.afterFunctionCount === 771 + manifest.added.length && manifest.afterRelationCount === 170
      && manifest.readinessActivated === false && manifest.bindingsWritten === false,
    'LOCAL_CANDIDATE_RETENTION_PACKAGE_INVALID');
    return { scenario: 'need-retention-candidate', directory: 'need-retention-candidate',
      input: 'USKOCI_ISOLATED_NEED_RETENTION_REHEARSAL_INPUT_V1', review: 'USKOCI_ISOLATED_NEED_RETENTION_REHEARSAL_REVIEW_V1',
      ref: 'refs/heads/work/retention-native-20261213', status: 'ISOLATED_NATIVE_NEED_RETENTION_REHEARSAL_PASS',
      functions: manifest.afterFunctionCount, relations: manifest.afterRelationCount, manifestSha256: sha(raw) };
  }
  return { scenario: 'wi70-candidate', directory: 'wi70-candidate', input: 'USKOCI_ISOLATED_WI70_REHEARSAL_INPUT_V1',
    review: 'USKOCI_ISOLATED_WI70_REHEARSAL_REVIEW_V1', ref: 'refs/heads/work/wi70-native-rehearsal-20261213',
    status: 'ISOLATED_NATIVE_SQL006_WI70_REHEARSAL_PASS', functions: 771, relations: 169 };
}

function validateRehearsalDocuments(input, runtime) {
  const { descriptor, reviewBytes, documents, baselineReviewBytes } = input;
  const contract = candidateContract(descriptor);
  demand(descriptor?.schemaVersion === contract.input && descriptor.scope === SCOPE
    && descriptor.directory === contract.directory && descriptor.sourceSha === runtime.sourceSha
    && descriptor.stackId === runtime.stackId && HASH.test(descriptor.reviewSha256)
    && sha(reviewBytes) === descriptor.reviewSha256, 'LOCAL_CANDIDATE_DESCRIPTOR_MISMATCH');
  const review = JSON.parse(reviewBytes);
  demand(review.schemaVersion === contract.review && review.scope === SCOPE
    && review.sourceSha === runtime.sourceSha && review.stackId === runtime.stackId
    && review.hostedMutation === false && review.legalOrSourceCertificate === false
    && review.httpInvocationBarrier === 'AFTER_SQL_REPLAY_CAPTURE_AND_COHORT_ADMISSION'
    && review.fullCatalogAuthority === 'NATIVE_REPLAY_EXPECTED_POSTIMAGE_THEN_REAL_POST_COMMIT_CAPTURE'
    && review.postCommitParity?.status === 'PASS' && review.postCommitParity.scope === SCOPE
    && review.postCommitParity.sourceSha === runtime.sourceSha && HASH.test(review.postCommitParity.actualSha256)
    && review.postCommitParity.actualSha256 === review.postCommitParity.expectedSha256
    && review.baselineSourceReviewSha256 === sha(baselineReviewBytes)
    && JSON.stringify(Object.keys(review.files ?? {}).sort()) === JSON.stringify(FILES)
    && FILES.every(name => HASH.test(review.files[name]) && sha(documents[name]) === review.files[name]),
  'LOCAL_CANDIDATE_REVIEW_OR_FILE_MISMATCH');
  const baseline = JSON.parse(baselineReviewBytes), capture = JSON.parse(documents['capture.json']).data;
  const manifest = JSON.parse(documents['manifest.json']), cohort = JSON.parse(documents['cohort.json']);
  const receipt = JSON.parse(documents['receipt.json']);
  demand(baseline.schemaVersion === 'USKOCI_FRESH_SOURCE_REVIEW_V2'
    && review.baselineQualification?.runId === 49133361544
    && review.baselineQualification.sourceSha === '040b41c134343aca09efed868e5496822efc9362'
    && review.baselineQualification.captureSha256 === baseline.captureSha256
    && review.baselineQualification.sourceSqlSha256 === baseline.files['current-application.sql'],
  'LOCAL_CANDIDATE_QUALIFIED_BASELINE_MISMATCH');
  demand(review.captureSha256 === review.files['capture.json']
    && capture?.format_version === 3 && capture.unit === 'R01_BOOTSTRAP_METADATA_ONLY'
    && capture.transaction_read_only === 'on' && capture.normalization?.search_path === 'pg_catalog'
    && Math.floor(capture.server_version_num / 10000) === 17
    && manifest.unit === 'R01_BOOTSTRAP_OBJECT_PROVENANCE' && manifest.qualification_scope === SCOPE
    && manifest.input_capture_sha256 === review.captureSha256
    && manifest.sections?.function_inventory?.row_count === contract.functions
    && manifest.sections?.application_relations?.row_count === contract.relations
    && cohort.schemaVersion === 'USKOCI_FRESH_HTTP_COHORT_V1' && cohort.scope === SCOPE
    && cohort.captureSha256 === review.captureSha256 && Array.isArray(cohort.functions) && cohort.functions.length === (contract.cohortFunctions ?? 65),
  'LOCAL_CANDIDATE_CAPTURE_PROVENANCE_MISMATCH');
  const actual = capture.catalog_sections?.function_inventory?.filter(row => ['public', 'private', 'rls_private'].includes(row.schema));
  const objects = new Map(manifest.sections.function_inventory.objects.map(row => [row.identity, row.sha256]));
  const captured = new Map(actual?.map(row => [identity(row), row]));
  demand(actual?.length === contract.functions && objects.size === contract.functions && captured.size === contract.functions
    && actual.every(row => objects.get(identity(row)) === sha(JSON.stringify(canonical(row))))
    && new Set(cohort.functions.map(identity)).size === cohort.functions.length
    && cohort.functions.every(row => objects.get(identity(row)) === sha(JSON.stringify(canonical(row)))
      && JSON.stringify(canonical(row)) === JSON.stringify(canonical(captured.get(identity(row))))),
  'LOCAL_CANDIDATE_FULL_FUNCTION_METADATA_MISMATCH');
  demand(/^OWN_ACCOUNT_V5_[0-9]+$/.test(cohort.syntheticFixture?.projectionVersion)
    && HASH.test(cohort.syntheticFixture.expectedSourceSha256)
    && HASH.test(cohort.syntheticFixture.policyTemplateSha256) && HASH.test(cohort.syntheticFixture.technicalTemplateSha256),
  'LOCAL_CANDIDATE_FIXTURE_CONTRACT_INVALID');
  demand(receipt.status === contract.status && receipt.scope === SCOPE
    && receipt.sourceSha === runtime.sourceSha && receipt.expectedFunctionCount === contract.functions && receipt.actualFunctionCount === contract.functions
    && receipt.expectedRelationCount === contract.relations && receipt.finalReadback?.retentionAiSourceReady === false
    && receipt.finalReadback.bindingsUnbound === true
    && ['sourceDigest', 'erasureDigest', 'schemaDigest'].every(key => HASH.test(receipt.finalReadback[key]))
    && JSON.stringify(canonical(receipt.packageHashes)) === JSON.stringify(canonical(review.packageHashes)),
  'LOCAL_CANDIDATE_SQL_REPLAY_RECEIPT_MISMATCH');
  if (contract.scenario === 'need-retention-candidate') demand(
    receipt.packageHashes[RETENTION_MANIFEST] === contract.manifestSha256,
    'LOCAL_CANDIDATE_RETENTION_PACKAGE_MISMATCH');
  if (contract.scenario === 'profile-retired-candidate') demand(
    receipt.packageHashes[PROFILE_MANIFEST] === contract.manifestSha256
    && receipt.packageHashes[RETENTION_MANIFEST] === contract.retentionManifestSha256
    && JSON.stringify(canonical(receipt.qualifiedBaseline)) === JSON.stringify(canonical(contract.qualifiedBaseline))
    && JSON.stringify(canonical(review.qualifiedBaseline)) === JSON.stringify(canonical(contract.qualifiedBaseline)),
    'LOCAL_CANDIDATE_PROFILE_PACKAGE_OR_BASELINE_MISMATCH');
  if (contract.scenario === R10_SCENARIO) demand(
    receipt.packageHashes[R10_MANIFEST] === contract.manifestSha256
    && receipt.packageHashes[PROFILE_MANIFEST] === contract.profileManifestSha256
    && receipt.packageHashes[RETENTION_MANIFEST] === contract.retentionManifestSha256
    && JSON.stringify(canonical(receipt.qualifiedBaseline)) === JSON.stringify(canonical(contract.qualifiedBaseline))
    && JSON.stringify(canonical(review.qualifiedBaseline)) === JSON.stringify(canonical(contract.qualifiedBaseline)),
    'LOCAL_CANDIDATE_R10_PACKAGE_OR_BASELINE_MISMATCH');
  if (contract.scenario === AGREEMENT_SCENARIO) demand(
    Object.entries(contract.packageHashes).every(([relative, expected]) => receipt.packageHashes[relative] === expected)
    && receipt.schemaVersion === 'USKOCI_ISOLATED_AGREEMENT_CONTENT_REHEARSAL_V1'
    && receipt.actualRelationCount === contract.relations && receipt.expectedTableCount === contract.tables
    && receipt.semanticCases === 10 && receipt.semanticProof === 'agreement-content-native-behavior.json'
    && receipt.syntheticReferenceRowsRetained === false
    && receipt.metadataParity === 'FULL_REVIEWED_POSTIMAGE_VS_INDEPENDENT_POST_COMMIT_CAPTURE'
    && JSON.stringify(canonical(receipt.qualifiedBaseline)) === JSON.stringify(canonical(contract.qualifiedBaseline))
    && JSON.stringify(canonical(review.qualifiedBaseline)) === JSON.stringify(canonical(contract.qualifiedBaseline)),
    'LOCAL_CANDIDATE_AGREEMENT_PACKAGE_OR_BASELINE_MISMATCH');
  return { cohort, review, receipt, contract };
}

function privateFile(file, directory, mode = 0o600) {
  const resolved = fs.realpathSync(file), stat = fs.statSync(resolved);
  demand(path.dirname(resolved) === directory && !fs.lstatSync(file).isSymbolicLink()
    && stat.isFile() && (stat.mode & 0o777) === mode, 'LOCAL_CANDIDATE_PRIVATE_FILE_REQUIRED');
  return fs.readFileSync(resolved);
}

function readRehearsalCohort(runtime, runtimeFile, env = process.env) {
  if (runtime.rehearsal?.schemaVersion === 'USKOCI_OPERATIONAL_CLEAN_REHEARSAL_INPUT_V1') {
    return require('../r10-operational-retention-20261214/native-rehearsal/cohort.cjs').readOperationalCohort(runtime, runtimeFile, env);
  }
  const contract = candidateContract(runtime.rehearsal);
  demand(env.GITHUB_ACTIONS === 'true' && env.GITHUB_REF === contract.ref
    && env.GITHUB_SHA === runtime.sourceSha, 'LOCAL_CANDIDATE_REVIEWED_CI_ONLY');
  const actual = fs.realpathSync(runtimeFile), directory = path.dirname(actual);
  demand(!directory.startsWith(ROOT + path.sep) && directory !== ROOT
    && (fs.statSync(directory).mode & 0o777) === 0o700, 'LOCAL_CANDIDATE_PRIVATE_DIRECTORY_REQUIRED');
  const owner = JSON.parse(privateFile(path.join(directory, 'owner.json'), directory));
  const transport = JSON.parse(privateFile(path.join(directory, 'docker-psql.json'), directory));
  demand(owner.schemaVersion === runtime.schemaVersion && owner.sourceSha === runtime.sourceSha
    && owner.stackId === runtime.stackId && owner.runtime === 'docker' && owner.scenario === contract.scenario
    && transport.schemaVersion === 'USKOCI_OWN_DOCKER_PSQL_V1' && transport.sourceSha === runtime.sourceSha
    && transport.stackId === runtime.stackId && transport.containerId === owner.databaseContainerId
    && transport.daemonId === owner.dockerDaemonId && transport.supabaseHome === owner.supabaseHome
    && transport.dockerHost === 'unix:///var/run/docker.sock'
    && env.USKOCI_LOCAL_PSQL === path.join(directory, 'psql'), 'LOCAL_CANDIDATE_OWN_STACK_TRANSPORT_REQUIRED');
  privateFile(env.USKOCI_LOCAL_PSQL, directory, 0o700);
  const candidate = path.join(directory, contract.directory);
  demand(fs.realpathSync(candidate) === candidate && !fs.lstatSync(candidate).isSymbolicLink()
    && (fs.statSync(candidate).mode & 0o777) === 0o700, 'LOCAL_CANDIDATE_PRIVATE_DIRECTORY_REQUIRED');
  const documents = Object.fromEntries(FILES.map(name => [name, privateFile(path.join(candidate, name), candidate)]));
  const value = validateRehearsalDocuments({ descriptor: runtime.rehearsal,
    reviewBytes: privateFile(path.join(candidate, 'review.json'), candidate), documents,
    baselineReviewBytes: fs.readFileSync(path.join(__dirname, 'source/reviewed-source.json')) }, runtime);
  const hashes = value.review.packageHashes;
  demand(hashes && typeof hashes === 'object' && Object.keys(hashes).length > 4
    && Object.entries(hashes).every(([relative, expected]) => typeof relative === 'string'
      && !path.isAbsolute(relative) && !relative.split('/').includes('..') && HASH.test(expected)
      && fs.realpathSync(path.join(ROOT, relative)).startsWith(ROOT + path.sep)
      && sha(fs.readFileSync(path.join(ROOT, relative))) === expected), 'LOCAL_CANDIDATE_PACKAGE_SOURCE_MISMATCH');
  const baseline = fs.readFileSync(path.join(__dirname, 'ci/run-49133361544/manifest.json'));
  demand(sha(baseline) === value.review.baselineQualification.manifestSha256, 'LOCAL_CANDIDATE_BASELINE_PROOF_MISMATCH');
  // The full changed/preserved export footprint must also match the reviewed
  // package body/owner/ACL contracts, not merely a self-consistent capture.
  const { admitExportPartsCohort } = require('../final-runtime-20261211/lifecycle/local-http-export.cjs');
  if (contract.scenario === 'need-retention-candidate') value.exportSuccessor = {
    scenario: contract.scenario, manifestSha256: contract.manifestSha256 };
  if (contract.scenario === 'profile-retired-candidate') value.exportSuccessor = {
    scenario: contract.scenario, manifestSha256: contract.manifestSha256,
    retentionManifestSha256: contract.retentionManifestSha256 };
  if (contract.scenario === R10_SCENARIO) value.exportSuccessor = {
    scenario: contract.scenario, manifestSha256: contract.manifestSha256,
    profileManifestSha256: contract.profileManifestSha256, retentionManifestSha256: contract.retentionManifestSha256 };
  if (contract.scenario === AGREEMENT_SCENARIO) value.exportSuccessor = {
    scenario: contract.scenario, manifestSha256: contract.manifestSha256, deltaSha256: contract.deltaSha256,
    r10ManifestSha256: contract.r10ManifestSha256, profileManifestSha256: contract.profileManifestSha256,
    retentionManifestSha256: contract.retentionManifestSha256 };
  admitExportPartsCohort(value.cohort, value.exportSuccessor);
  const canonicalCohort = JSON.parse(fs.readFileSync(path.join(__dirname, 'source/runtime-http-cohort.json')));
  const names = new Set([...canonicalCohort.functions.map(row => row.schema + '.' + row.name), ...rehearsalCohortNames(contract.scenario)]);
  const selected = JSON.parse(documents['capture.json']).data.catalog_sections.function_inventory
    .filter(row => names.has(row.schema + '.' + row.name)).map(identity).sort();
  demand(JSON.stringify(selected) === JSON.stringify(value.cohort.functions.map(identity).sort()),
    'LOCAL_CANDIDATE_EXACT_COHORT_SELECTION_REQUIRED');
  return value;
}

module.exports = { validateRehearsalDocuments, readRehearsalCohort, rehearsalCohortNames, candidateContract };
