"""Qualified native797 -> reviewed agreement812 on the existing owned PG17 runner.

The six existing SQL files remain unchanged. A separately derived, hash-bound
catalog delta supplies expectations; native observations can never replace it.
The existing ten business cases run first and roll back to797. Only then does
the full-catalog replay commit812 for the existing HTTP/Auth qualification.
"""
from __future__ import annotations

import hashlib
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
PACKAGE = 'scripts/lab/r10-agreement-content-20261214'
WI70 = 'scripts/lab/export-parts-20261213/native-rehearsal'
CAPTURE = 'scripts/bootstrap/capture-metadata.sql'
RETENTION = 'scripts/lab/need-retention-20261213/manifest.json'
ARCHIVE = 'scripts/lab/fresh-install-20261211/ci/run-49202158145/proofs'
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
SCENARIO = 'agreement-content-candidate'
STATUS = 'ISOLATED_NATIVE_AGREEMENT_CONTENT_REHEARSAL_PASS'
SCHEMA = 'USKOCI_ISOLATED_AGREEMENT_CONTENT_REHEARSAL_V1'
REVIEW_SHA = '7832db9dacf55f85a59d7619a10b6b68723a8c81d466451725b49701b9d2aeca'
DELTA_SHA = '202e31aa699bbf062b64757e3c68838e6732e2a9644a8dec554c2d1200752783'
SOURCE = 'd093c99a04555ca22a532c7984c8885554993b80'
RUN = 49202158145
ORDER = ('schema.sql', 'cancellation-clock.sql', 'new-functions.sql',
         'integrations.sql', 'export.sql', 'grants.sql')
PHASES = ('AGREEMENT_BASELINE', 'AGREEMENT_FORWARD',
          'AGREEMENT_SAVEPOINT_RESTORED', 'AGREEMENT_FINAL')
NEW_VERSIONED_COLUMNS = frozenset((
    'private.retention_jobs.agreement_id', 'private.retention_jobs.group_id',
    'public.agreement_execution.cancelled_at', 'public.agreement_execution.cancelled_at_source'))
PG17_ATTRIBUTE_FIELDS = frozenset(('attacl', 'attlen', 'attnum', 'attname', 'attalign', 'attbyval',
    'attndims', 'attrelid', 'atttypid', 'atthasdef', 'atttypmod', 'attislocal', 'attnotnull',
    'attoptions', 'attstorage', 'attcacheoff', 'attidentity', 'attinhcount', 'attcollation',
    'attgenerated', 'attisdropped', 'attfdwoptions', 'atthasmissing', 'attmissingval',
    'attstattarget', 'attcompression'))
PARITY_FIELDS = ('sections', 'sequence_options_sha256', 'captured_view_definition_sha256',
                 'application_event_triggers_sha256', 'pre_request')
ARCHIVE_PINS = {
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
}
SEMANTIC_CASES = (
    'source authority, ACL and exact calendar rule',
    'private and group text photo voice content completes through existing Storage owner',
    'shared group waits for every completed Agreement and latest anniversary',
    'account-wide holds protect content while unrelated AI hold does not',
    'immutable evidence protects precise assets without first100 starvation',
    'pending Storage outcomes do not starve later enqueue or dispatch',
    'hundred closing-peer parents cannot hide an independent eligible subject',
    'Storage unknown outcome, stale attempt, absence and retired path fences',
    'active peer closure blocks, confirmed CLOSED peer does not block another owner',
    'canonical cancellation migration and writer clock do not admit a new deletion period',
)


class Refused(RuntimeError):
    pass


def require(condition, code):
    if not condition:
        raise Refused('AGREEMENT_CONTENT_NATIVE_' + code)


def sha(value):
    return hashlib.sha256(value).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False)


def text(path):
    return Path(path).read_bytes().decode('utf-8')


def previous():
    name = 'agreement_content_existing_native_helpers'
    if name not in sys.modules:
        spec = importlib.util.spec_from_file_location(name, ROOT / WI70 / 'harness.py')
        module = importlib.util.module_from_spec(spec)
        sys.modules[name] = module
        spec.loader.exec_module(module)
    return sys.modules[name]


def normalize_capture(capture):
    return previous().normalize_capture(capture)


def pinned(path, expected):
    raw = Path(path).read_bytes()
    require(re.fullmatch('[a-f0-9]{64}', expected or '') and sha(raw) == expected,
            'PINNED_SOURCE_CHANGED_' + Path(path).name)
    return raw


def git_blob(raw):
    return hashlib.sha1(b'blob ' + str(len(raw)).encode('ascii') + b'\0' + raw).hexdigest()


def verified_inputs(root=ROOT):
    root = Path(root)
    review_raw = pinned(root / PACKAGE / 'review-input.json', REVIEW_SHA)
    review = json.loads(review_raw)
    require(review.get('schemaVersion') == 1
            and review.get('status') == 'SOURCE_PREPARED_NOT_RUNTIME_QUALIFIED'
            and review.get('scope') == 'PROVEN_COMPLETED_AGREEMENT_CONTENT_ONLY'
            and review.get('expected') == {
                'beforeFunctions': 797, 'afterFunctions': 812, 'beforeRelations': 170,
                'afterRelations': 170, 'changedFunctions': 27, 'newFunctions': 15,
                'sourceDigestSignatures': 253, 'sourceReadyAfterProbe': False,
                'hostedCalls': 0, 'nativeExecuted': False}
            and review.get('activation', {}).get('approvedPolicyRulesChanged') is False
            and review.get('activation', {}).get('cancellationPeriodAdmitted') is False,
            'EXACT_REVIEWED_PACKAGE_REQUIRED')
    preimage = review.get('preimage', {})
    require(preimage.get('nativeRunId') == str(RUN) and preimage.get('sourceSha') == SOURCE
            and preimage.get('archivePath') == ARCHIVE
            and preimage.get('sqlSha256') == ARCHIVE_PINS['isolated-candidate-application.sql']
            and preimage.get('provenanceSha256') == ARCHIVE_PINS['candidate-object-provenance.json'],
            'QUALIFIED797_LINEAGE_REQUIRED')
    hashes = {PACKAGE + '/review-input.json': REVIEW_SHA}
    require(set(review.get('sqlGitBlobs', {})) == set(ORDER), 'EXACT_SIX_SQL_FILES_REQUIRED')
    sql = {}
    for name in ORDER:
        relative = PACKAGE + '/' + name
        raw = (root / relative).read_bytes()
        require(git_blob(raw) == review['sqlGitBlobs'][name], 'REVIEWED_SQL_CHANGED_' + name)
        sql[name] = raw.decode('utf-8')
        hashes[relative] = sha(raw)
    delta_path = PACKAGE + '/native-rehearsal/expected-catalog-delta.json'
    delta = json.loads(pinned(root / delta_path, DELTA_SHA))
    require(delta.get('status') == 'DERIVED_EXPECTATION_NOT_NATIVE_PROOF'
            and delta.get('reviewSha256') == REVIEW_SHA
            and delta.get('qualifiedApplicationSha256') == preimage['sqlSha256']
            and delta.get('qualifiedProvenanceSha256') == preimage['provenanceSha256']
            and delta.get('sourceSha256') == {name: hashes[PACKAGE + '/' + name] for name in ORDER},
            'BOUNDED_SOURCE_DERIVATION_REQUIRED')
    hashes[delta_path] = DELTA_SHA
    for relative, expected in {
        CAPTURE: '1e4ae594882e3c9897dd2b8d1bc0e962ca5108261ca0b9008d9c05512c2fc29b',
        RETENTION: 'c105c603f2b2a12f855eb665c6d1b37abb9f6eeb165acefd05cf3e5366819068',
        'scripts/lab/r10-retention-followup-20261213/manifest.json': '5204a1dbee15fc65f16d0c229c0ddba3ee1b83f2f2de380dacda40c16e8e400a',
        'scripts/lab/profile-retired-final-20261213/manifest.json': '920c15c243fad6cc28c61ecb5e54687888516730093ae57b9049a8df3b9aebcb',
    }.items():
        pinned(root / relative, expected); hashes[relative] = expected
    sources = {}
    for name, expected in ARCHIVE_PINS.items():
        relative = ARCHIVE + '/' + name
        pinned(root / relative, expected); hashes[relative] = expected
        sources[name] = root / relative
    require(git_blob(sources['qualification.json'].read_bytes()) == preimage.get('qualificationGitBlob')
            and git_blob(sources['isolated-candidate-application.sql'].read_bytes()) == preimage.get('sqlGitBlob'),
            'ARCHIVAL_GIT_IDENTITIES_CHANGED')
    for relative in (
        WI70 + '/harness.py', WI70 + '/session-helpers.sql',
        PACKAGE + '/native-rehearsal/harness.py', PACKAGE + '/native-rehearsal/session-helpers.sql',
        PACKAGE + '/native-rehearsal/source-inputs.cjs', PACKAGE + '/native-rehearsal/derive-catalog.cjs',
        PACKAGE + '/native-rehearsal/catalog-projector.cjs', PACKAGE + '/fixture.cjs',
        PACKAGE + '/native-rehearsal/http-content.cjs',
        PACKAGE + '/native-db.cjs', PACKAGE + '/native-db/package.json', PACKAGE + '/native-db/package-lock.json',
        PACKAGE + '/behavior.test.cjs', PACKAGE + '/client-projections.cjs',
        'scripts/lab/legal-consent-retention-20261213/fixture.cjs',
        'scripts/lab/need-retention-20261213/fixtures/derive-catalog.cjs',
        'scripts/lab/need-retention-20261213/fixtures/catalog-projector.cjs',
        'scripts/lab/need-retention-20261213/fixtures/policy.sql',
        'scripts/lab/need-retention-20261213/fixtures/scenario-setup.sql',
        'scripts/lab/fresh-install-20261211/rehearsal-cohort.cjs',
        'scripts/lab/final-runtime-20261211/lifecycle/local-http-export.cjs',
    ):
        hashes[relative] = sha((root / relative).read_bytes())
    return {'review': review, 'packageHashes': hashes, 'sources': sources, 'delta': delta, 'sql': sql}


def qualified_baseline(root=ROOT):
    inputs = verified_inputs(root)
    paths = inputs['sources']
    read = lambda name: json.loads(paths[name].read_bytes())
    manifest, coverage, qualification = (read(name) for name in (
        'candidate-object-provenance.json', 'candidate-generation-coverage.json', 'qualification.json'))
    sql_sha = ARCHIVE_PINS['isolated-candidate-application.sql']
    require(qualification.get('status') == 'ISOLATED_R10_FOLLOWUP_CANDIDATE_SQL_HTTP_AUTH_PASS'
            and qualification.get('scenario') == 'r10-followup-candidate'
            and qualification.get('sourceSha') == SOURCE and qualification.get('scope') == SCOPE
            and qualification.get('sourceSqlSha256') == sql_sha
            and qualification.get('captureSha256') == manifest.get('input_capture_sha256')
            and qualification.get('applicationCatalogAfterHttp') == 'NORMALIZED_OBJECT_PARITY_PASS'
            and qualification.get('applicationCatalogAfterAuth') == 'NORMALIZED_OBJECT_PARITY_PASS',
            '797_SQL_HTTP_AUTH_PASS_REQUIRED')
    require(manifest.get('unit') == 'R01_BOOTSTRAP_OBJECT_PROVENANCE'
            and manifest.get('qualification_scope') == SCOPE and manifest.get('sql_sha256') == sql_sha
            and manifest['sections']['function_inventory']['row_count'] == 797
            and manifest['sections']['application_relations']['row_count'] == 170
            and coverage.get('input_capture_sha256') == manifest['input_capture_sha256']
            and coverage.get('output_sql_sha256') == sql_sha
            and not coverage['publication_risks']['blocking'], '797_PROVENANCE_REQUIRED')
    parity, receipt, reference, buckets, runtime = (read(name) for name in (
        'candidate-post-commit-parity.json', 'candidate-sql-rehearsal.json',
        'candidate-reference-manifest.json', 'candidate-buckets.json', 'candidate-current-runtime-readback.json'))
    require(parity.get('status') == 'PASS' and parity.get('scope') == SCOPE
            and parity.get('sourceSha') == SOURCE
            and parity.get('actualSha256') == parity.get('expectedSha256')
            and re.fullmatch('[a-f0-9]{64}', parity.get('actualSha256', '')),
            '797_POST_COMMIT_PARITY_REQUIRED')
    for name in ('application-parity-after-http.json', 'application-parity-after-auth.json'):
        proof = read(name)
        require(proof.get('status') == 'PASS' and proof.get('compared') == list(PARITY_FIELDS)
                and proof.get('differences') == [], '797_COMPLETE_LIFECYCLE_PARITY_REQUIRED')
    require(receipt.get('status') == 'ISOLATED_NATIVE_R10_FOLLOWUP_REHEARSAL_PASS'
            and receipt.get('scope') == SCOPE and receipt.get('sourceSha') == SOURCE
            and receipt.get('expectedFunctionCount') == receipt.get('actualFunctionCount') == 797
            and receipt.get('expectedRelationCount') == 170
            and receipt.get('packageHashes', {}).get(RETENTION) == inputs['packageHashes'][RETENTION],
            '797_REPLAY_RECEIPT_REQUIRED')
    require(reference.get('schemaVersion') == 'USKOCI_CURRENT_REFERENCE_SEED_V1'
            and reference.get('captureSha256') == manifest['input_capture_sha256']
            and reference.get('sqlSha256') == ARCHIVE_PINS['isolated-candidate-reference.sql']
            and reference.get('counts', {}).get('closure_dataset_catalog_v5') == 15
            and reference.get('closureRelations') == 127
            and reference.get('retentionSuccessor', {}).get('manifestSha256') == inputs['packageHashes'][RETENTION],
            '797_REFERENCE_REQUIRED')
    require(buckets.get('status') == 'PASS' and buckets.get('buckets') == receipt.get('finalStorageBuckets')
            and runtime.get('retentionAiSourceReady') is False and runtime.get('bindingsUnbound') is True
            and all(runtime.get(key) == receipt.get('finalReadback', {}).get(key)
                    for key in ('schemaDigest', 'sourceDigest', 'erasureDigest')), '797_CLOSED_RUNTIME_REQUIRED')
    qualified = {
        'runId': RUN, 'sourceSha': SOURCE, 'qualificationSha256': ARCHIVE_PINS['qualification.json'],
        'qualificationPath': ARCHIVE + '/qualification.json',
        'captureSha256': manifest['input_capture_sha256'], 'sourceSqlSha256': sql_sha,
        'manifestSha256': ARCHIVE_PINS['candidate-object-provenance.json'],
        'status': qualification['status'], 'applicationFunctions': 797, 'applicationRelations': 170,
        'sourcePurpose': 'QUALIFIED_NATIVE_797_PREIMAGE_NOT_CURRENT_HOSTED_LAB'}
    return {**inputs, 'manifest': manifest, 'coverage': coverage, 'qualification': qualified,
        'sqlPath': paths['isolated-candidate-application.sql'],
        'referencePath': paths['isolated-candidate-reference.sql'],
        'referenceManifest': reference, 'buckets': buckets['buckets'],
        'runtime': {key: value for key, value in runtime.items() if key not in ('digestComparison', 'qualification')}}


def expected_states(installed):
    verified_inputs()
    before = normalize_capture(installed)
    script = """
const fs=require('node:fs'),path=require('node:path');
const folder=path.join(process.argv[1],'scripts/lab/r10-agreement-content-20261214/native-rehearsal');
const input=require(path.join(folder,'source-inputs.cjs')).sourceInputs();
const delta=JSON.parse(fs.readFileSync(path.join(folder,'expected-catalog-delta.json')));
const project=require(path.join(folder,'catalog-projector.cjs')).projectExpectedCapture;
process.stdout.write(JSON.stringify(project(JSON.parse(fs.readFileSync(0,'utf8')),delta,input.review,input.provenance)));
"""
    result = subprocess.run(['node', '-e', script, str(ROOT)], input=canonical(before),
                            cwd=ROOT, capture_output=True, text=True, timeout=60)
    require(result.returncode == 0, 'REVIEWED_PROJECTOR_REFUSED')
    try:
        after = json.loads(result.stdout)
    except (ValueError, TypeError) as error:
        raise Refused('AGREEMENT_CONTENT_NATIVE_PROJECTOR_OUTPUT_INVALID') from error
    require(len(after['catalog_sections']['application_relations']) == 170
            and sum(row['schema'] in ('public', 'private', 'rls_private')
                    for row in after['catalog_sections']['function_inventory']) == 812,
            'EXPECTED_SHAPE_CHANGED')
    return {'AGREEMENT_BASELINE': before, 'AGREEMENT_AFTER': after}


def build_sql(installed, inputs):
    helper = previous()
    states = expected_states(installed)
    shared = text(ROOT / WI70 / 'session-helpers.sql').split('CREATE FUNCTION pg_temp.wi70_physical()', 1)[0]
    shared = helper.exact_replace(shared, '__CAPTURE_QUERY__', helper.capture_query(text(ROOT / CAPTURE)))
    shared = helper.exact_replace(shared, '__NORMALIZE_FIELDS__', ','.join(helper.quote(key) for key in helper.OBSERVATION_FIELDS))
    buckets = qualified_baseline()['buckets']
    insert = '\n'.join('INSERT INTO pg_temp.wi70_expected VALUES(' + helper.quote(stage) + ','
        + helper.quote(canonical(value)) + '::jsonb,' + helper.quote(canonical(buckets)) + '::jsonb);'
        for stage, value in states.items())
    forward = '\n'.join(inputs['sql'][name] for name in ORDER)
    phase = lambda name: 'SELECT pg_temp.agreement_phase(' + helper.quote(name) + ');\n'
    return '\n'.join([
        "BEGIN ISOLATION LEVEL READ COMMITTED; SET LOCAL search_path=pg_catalog; SET LOCAL timezone='UTC'; SET LOCAL check_function_bodies=on; SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='120s';",
        shared, text(HERE / 'session-helpers.sql'), insert,
        "CREATE TEMP TABLE agreement_physical_before ON COMMIT DROP AS SELECT pg_temp.agreement_physical() value;",
        "INSERT INTO pg_temp.wi70_seals VALUES('AGREEMENT_BASELINE',pg_temp.agreement_seal());",
        phase('AGREEMENT_BASELINE'), 'SAVEPOINT agreement_exact_preimage;', forward,
        "INSERT INTO pg_temp.wi70_seals VALUES('AGREEMENT_AFTER',pg_temp.agreement_seal());",
        phase('AGREEMENT_FORWARD'),
        "SELECT pg_temp.agreement_seal()::text AS agreement_forward_seals\n\\gset",
        'ROLLBACK TO SAVEPOINT agreement_exact_preimage;', phase('AGREEMENT_SAVEPOINT_RESTORED'),
        forward, "INSERT INTO pg_temp.wi70_seals VALUES('AGREEMENT_AFTER',:'agreement_forward_seals'::jsonb);",
        phase('AGREEMENT_FINAL'), 'COMMIT;']), states


def validate_installed(installed, installed_manifest, baseline):
    require(all(installed_manifest.get(key) == baseline['manifest'].get(key) for key in PARITY_FIELDS),
            'INSTALLED797_PARITY_REQUIRED')
    require(installed.get('unit') == 'R01_BOOTSTRAP_METADATA_ONLY' and installed.get('format_version') == 3
            and installed.get('server_version_num', 0) // 10000 == 17
            and installed.get('transaction_read_only') == 'on' and installed.get('database_name') == 'postgres',
            'REAL_CAPTURE_REQUIRED')
    bootstrap = str(ROOT / 'scripts/bootstrap')
    if bootstrap not in sys.path:
        sys.path.insert(0, bootstrap)
    generator = previous().load_module('agreement_content_baseline_generator', Path(bootstrap) / 'generate.py')
    with tempfile.TemporaryDirectory(prefix='uskoci-agreement-baseline-') as directory:
        path = Path(directory) / 'capture.json'
        path.write_bytes(canonical({'data': installed}).encode('utf-8')); path.chmod(0o600)
        try:
            _, observed, _ = generator.build(path, sha(path.read_bytes()), qualification_scope=SCOPE)
        except Exception as error:
            raise Refused('AGREEMENT_CONTENT_NATIVE_CAPTURE_REBUILD_REFUSED') from error
    require(all(observed.get(key) == baseline['manifest'].get(key) for key in PARITY_FIELDS),
            'CAPTURE_PARITY_MISMATCH')


def phase_receipt(row, buckets):
    name = row.get('phase')
    count = 812 if name in ('AGREEMENT_FORWARD', 'AGREEMENT_FINAL') else 797
    require(name in PHASES and row.get('scope') == SCOPE
            and row.get('applicationFunctions') == count and row.get('applicationRelations') == 170
            and row.get('applicationTables') == 160
            and row.get('readiness') is False and row.get('bindingsUnbound') is True
            and row.get('checkFunctionBodies') == 'on'
            and all(isinstance(row.get(key), str) and re.fullmatch('[a-f0-9]{64}', row[key])
                    for key in ('metadataSha256', 'functionDefinitionsSha256', 'physicalSha256'))
            and isinstance(row.get('seals'), dict)
            and set(row['seals']) == {'source_digest', 'schema_digest', 'erasure_digest', 'export_projection_digest'}
            and all(isinstance(value, str) and re.fullmatch('[a-f0-9]{64}', value) for value in row['seals'].values())
            and row.get('buckets') == buckets, 'PHASE_CONTRACT_MISMATCH')
    result = {key: row[key] for key in ('phase', 'scope', 'applicationFunctions', 'applicationRelations', 'applicationTables',
        'metadataSha256', 'functionDefinitionsSha256', 'physicalSha256', 'seals', 'readiness',
        'bindingsUnbound', 'checkFunctionBodies', 'buckets')}
    # Catalog-only diagnostic hashes; never substitute them for exact parity.
    for key in ('physicalLayoutSha256', 'physicalFieldsSha256', 'physicalReplaySha256',
                'newColumnVersions', 'compositeTypeMismatch', 'attributeVersionEncoding'):
        if key in row:
            result[key] = row[key]
    return result


def validate_replay_physical(phases):
    """Admit only fresh engine LSNs on the four reviewed ADD COLUMN objects.

    Complete raw baseline restoration is mandatory. Every other physical
    property and every other option remains in the exact replay image.
    This is a proof comparison only, never a database/catalog mutation.
    """
    require(tuple(row.get('phase') for row in phases) == PHASES, 'PHASE_SEQUENCE_MISMATCH')
    for row in phases:
        hashes = row.get('physicalFieldsSha256', {})
        require(row.get('compositeTypeMismatch') == 'error'
                and row.get('attributeVersionEncoding') == 'UNSIGNED_DECIMAL_WAL_LSN'
                and all(isinstance(row.get(key), str) and re.fullmatch('[a-f0-9]{64}', row[key])
                    for key in ('physicalSha256', 'physicalReplaySha256', 'physicalLayoutSha256'))
                and isinstance(hashes, dict) and set(hashes) == PG17_ATTRIBUTE_FIELDS
                and all(isinstance(value, str) and re.fullmatch('[a-f0-9]{64}', value) for value in hashes.values()),
                'PHYSICAL_REPLAY_WITNESS_REQUIRED')
    for a, b in ((0, 2), (1, 3)):
        require(all(phases[a][key] == phases[b][key] for key in
                    ('metadataSha256', 'functionDefinitionsSha256', 'seals')),
                'EXACT_REPLAY_RESTORE_MISMATCH')
    require(phases[0]['physicalSha256'] == phases[2]['physicalSha256']
            and phases[0]['physicalReplaySha256'] == phases[2]['physicalReplaySha256'] == phases[0]['physicalSha256']
            and phases[0].get('newColumnVersions') == phases[2].get('newColumnVersions') == {},
            'EXACT_RAW_SAVEPOINT_RESTORE_REQUIRED')
    forward, replay = phases[1], phases[3]
    require(forward['physicalReplaySha256'] == replay['physicalReplaySha256']
            and forward.get('physicalLayoutSha256') == replay.get('physicalLayoutSha256')
            and set(forward.get('newColumnVersions', {})) == set(replay.get('newColumnVersions', {})) == NEW_VERSIONED_COLUMNS,
            'EXACT_DECLARED_PHYSICAL_REPLAY_REQUIRED')
    fields = forward.get('physicalFieldsSha256', {})
    other = replay.get('physicalFieldsSha256', {})
    require(set(fields) == set(other) == PG17_ATTRIBUTE_FIELDS
            and all(fields[key] == other[key] for key in fields if key != 'attoptions'),
            'UNDECLARED_PHYSICAL_FIELD_DRIFT')
    versions = []
    def lsn(value):
        require(isinstance(value, str) and re.fullmatch('[1-9][0-9]{0,19}', value)
                and int(value) <= 18446744073709551615,
                'ATTRIBUTE_VERSION_LSN_REQUIRED')
        return int(value)
    for identity in sorted(NEW_VERSIONED_COLUMNS):
        before, after = forward['newColumnVersions'][identity], replay['newColumnVersions'][identity]
        require(0 < lsn(before) < lsn(after), 'ATTRIBUTE_VERSION_MUST_ADVANCE')
        versions.append({'column': identity, 'forward': before, 'replay': after})
    return {'status': 'PASS', 'rawBaselineRestored': True,
        'rawForwardSha256': forward['physicalSha256'], 'rawReplaySha256': replay['physicalSha256'],
        'normalizedForwardReplaySha256': forward['physicalReplaySha256'],
        'onlyDeclaredNewAttributeVersionsMayDiffer': versions,
        'allOtherPhysicalFieldsAndOptionsExact': True, 'compositeTypeMismatch': 'error',
        'attributeVersionEncoding': 'UNSIGNED_DECIMAL_WAL_LSN',
        'upstreamCommit': 'bcbcbd5a23c6740a55d024a5e24c003fc1f2891a'}


def json_lines(stdout):
    rows = []
    for line in stdout.splitlines():
        try:
            value = json.loads(line)
            if isinstance(value, dict):
                rows.append(value)
        except ValueError:
            continue
    return rows


def data_snapshot_query(installed):
    """Return only counts/digests, covering references and synthetic row rollback.

    Sequence values are intentionally excluded: PostgreSQL nextval is not
    transactional. Every application table and the exercised managed tables
    must instead retain its exact row set after the business suite rolls back.
    """
    relations = [(r['schema'], r['name']) for r in installed['catalog_sections']['application_relations']
                 if r['kind'] in ('r', 'p')]
    require(len(relations) == 160, 'EXACT_APPLICATION_TABLES_REQUIRED')
    relations += [('auth', 'users'), ('auth', 'sessions'), ('auth', 'identities'),
                  ('storage', 'objects'), ('storage', 'buckets'), ('cron', 'job')]
    terms = []
    for schema, name in sorted(relations):
        require(all(re.fullmatch('[a-z_][a-z0-9_]*', value) for value in (schema, name)),
                'SNAPSHOT_IDENTIFIER_INVALID')
        terms.append("SELECT '" + schema + '.' + name + "' relation,count(*) rows,"
            "encode(sha256(convert_to(coalesce(jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)::text),'[]'::jsonb)::text,'UTF8')),'hex') sha256"
            ' FROM "' + schema + '"."' + name + '" t')
    return "BEGIN READ ONLY; SET LOCAL timezone='UTC'; SELECT jsonb_object_agg(relation,jsonb_build_object('rows',rows,'sha256',sha256) ORDER BY relation) FROM (" + '\nUNION ALL\n'.join(terms) + ') snapshot; ROLLBACK;'


def qualify_semantics(runner, installed):
    before = runner.json_query('agreement-before-business-data', data_snapshot_query(installed))
    path = Path(runner.proofs) / 'agreement-content-native-behavior.json'
    proof = runner.agreement_native_behavior(path)
    require(isinstance(proof, dict) and proof.get('status') == 'PASS'
            and proof.get('engine') == 'PostgreSQL 17 (native)'
            and proof.get('sourceSha') == runner.source_sha
            and proof.get('nativeRequested') is True and proof.get('nativeExecuted') is True
            and proof.get('hostedCalls') == 0 and proof.get('noHostedCalls') is True,
            'ACTUAL_NATIVE_BEHAVIOR_REQUIRED')
    provenance = proof.get('nativeProvenance', {})
    require(provenance.get('schemaVersion') == 'USKOCI_NATIVE_PG17_TRANSPORT_V1'
            and provenance.get('sourceSha') == runner.source_sha
            and provenance.get('containerId') == runner.owner['databaseContainerId']
            and provenance.get('daemonId') == runner.owner['dockerDaemonId']
            and provenance.get('stackId') == runner.owner['stackId']
            and provenance.get('driver') == 'pg' and provenance.get('driverVersion') == '8.23.1'
            and provenance.get('serverVersionNum', 0) // 10000 == 17
            and provenance.get('singlePersistentClient') is True
            and provenance.get('database') == provenance.get('role') == 'postgres'
            and provenance.get('roleIsSuperuser') is False
            and provenance.get('serverPort') == 5432
            and isinstance(provenance.get('backendPid'), int) and provenance['backendPid'] > 0
            and provenance.get('backendPid') == provenance.get('clientBackendPid'),
            'SAME_OWNED_NATIVE_CLIENT_REQUIRED')
    require(proof.get('before') == {'functions': 797, 'relations': 170, 'tables': 160}
            and proof.get('after') == {'functions': 812, 'relations': 170, 'tables': 160}
            and proof.get('rollback') == {'functions': 797, 'relations': 170, 'tables': 160, 'fullCatalogRestored': True}
            and proof.get('sourceReady') is False
            and tuple(case.get('name') for case in proof.get('cases', [])) == SEMANTIC_CASES
            and all(case.get('status') == 'PASS' for case in proof['cases']), 'EXACT_TEN_NATIVE_CASES_REQUIRED')
    storage = proof.get('storageMetadataFixture', {})
    require(storage.get('nativeProviderContext') is True and storage.get('physicalStorageExecuted') is False
            and storage.get('transactionLocalOnly') is True
            and storage.get('providerContextCalls', 0) > 0
            and storage.get('providerContextCalls') == storage.get('contextRestorations')
            and storage.get('observedManagedGuard', {}).get('enabledObjectGuards') == 1
            and storage['observedManagedGuard'].get('providerFlagPresent') is True
            and proof['cases'][7].get('managedStorageApiGateDenied') is True
            and proof['cases'][7].get('providerContextApplicationGuardDenied') is True,
            'NATIVE_STORAGE_PROVIDER_SEAM_AND_BOTH_GUARDS_REQUIRED')
    status = proof.get('retentionStatus', {})
    require(status.get('engineVersion') == 'R10_RETENTION_V4' and status.get('executionAdmitted') is False
            and len(status.get('datasets', [])) == 4
            and all(row.get('ready') is False for row in status['datasets']), 'BEHAVIOR_SOURCE_NOT_CLOSED')
    after = runner.json_query('agreement-after-business-data', data_snapshot_query(installed))
    restored = runner.json_query('agreement-after-business-capture', text(ROOT / CAPTURE))
    require(before == after and normalize_capture(restored) == normalize_capture(installed),
            'BEHAVIOR_TRANSACTION_NOT_FULLY_RESTORED')
    rollback = {'schemaVersion': SCHEMA, 'status': 'PASS', 'sourceSha': runner.source_sha,
        'scope': 'OWNED_PG17_TRANSACTION_ROLLBACK', 'applicationTables': 160, 'managedTables': 6,
        'beforeSha256': sha(canonical(before).encode('utf-8')),
        'afterSha256': sha(canonical(after).encode('utf-8')),
        'fullApplicationMetadataRestored': True, 'allTableRowsRestored': True,
        'syntheticReferenceRowsRetained': False, 'sequenceValuesCompared': False}
    (Path(runner.proofs) / 'agreement-content-native-behavior-rollback.json').write_text(json.dumps(rollback, indent=2) + '\n')
    return proof, rollback


def qualify_candidate(runner, installed, installed_manifest):
    require(runner.scenario == SCENARIO, 'SCENARIO_REQUIRED')
    ownership = previous().assert_owned_runner(runner)
    inputs, baseline = verified_inputs(), qualified_baseline()
    validate_installed(installed, installed_manifest, baseline)
    source, states = build_sql(installed, inputs)
    # Existing fixture requires797. Its outer rollback removes all synthetic
    # reference, source, policy, Auth, content and Storage metadata rows.
    behavior, rollback = qualify_semantics(runner, installed)
    path = Path(runner.private) / 'agreement-content-native-rehearsal.sql'
    path.write_bytes(source.encode('utf-8')); path.chmod(0o600)
    try:
        stdout = runner.database('agreement-content-native-rehearsal', source, bootstrap=True)
    except Exception:
        failed = Path(runner.private) / 'agreement-content-native-rehearsal.stdout'
        rows = []
        for row in (json_lines(text(failed)) if failed.is_file() else []):
            try:
                if row.get('phase') == PHASES[len(rows)]:
                    rows.append(phase_receipt(row, baseline['buckets']))
            except (KeyError, IndexError, TypeError, Refused):
                continue
        (Path(runner.proofs) / 'agreement-content-native-phases-failed.json').write_text(json.dumps({
            'schemaVersion': SCHEMA, 'status': 'ISOLATED_NATIVE_AGREEMENT_CONTENT_REHEARSAL_FAILED',
            'sourceSha': runner.source_sha, 'completedPhases': rows,
            'rehearsalSqlSha256': sha(source.encode('utf-8')),
            'commitOutcome': 'UNCONFIRMED_NO_NATIVE_PASS', 'hostedDeployment': False}, indent=2) + '\n')
        raise
    phases = [phase_receipt(row, baseline['buckets']) for row in json_lines(stdout) if row.get('phase') in PHASES]
    # Preserve the actual phases before any Python admission can fail. A
    # successful SQL exit alone is deliberately not a qualification receipt.
    comparisons = []
    if tuple(row['phase'] for row in phases) == PHASES:
        for a, b in ((0, 2), (1, 3)):
            comparisons.append({'before': phases[a]['phase'], 'after': phases[b]['phase'],
                'differentFields': [key for key in ('metadataSha256', 'functionDefinitionsSha256',
                    'physicalSha256', 'seals') if phases[a][key] != phases[b][key]],
                'differentPhysicalProperties': [key for key, value in phases[a].get('physicalFieldsSha256', {}).items()
                    if phases[b].get('physicalFieldsSha256', {}).get(key) != value]})
    (Path(runner.proofs) / 'agreement-content-native-phase-observation.json').write_text(json.dumps({
        'schemaVersion': SCHEMA, 'status': 'OBSERVED_PHASES_NOT_QUALIFICATION',
        'sourceSha': runner.source_sha, 'phases': phases, 'comparisons': comparisons,
        'rehearsalSqlSha256': sha(source.encode('utf-8')),
        'databaseScriptExit': 0, 'independentPostCommitReadbackCompleted': False,
        'hostedDeployment': False}, indent=2) + '\n')
    require(tuple(row['phase'] for row in phases) == PHASES, 'PHASE_SEQUENCE_MISMATCH')
    physical_replay = validate_replay_physical(phases)
    committed = runner.json_query('agreement-content-post-commit-capture', text(ROOT / CAPTURE))
    require(normalize_capture(committed) == states['AGREEMENT_AFTER'], 'POST_COMMIT_FULL_METADATA_MISMATCH')
    final = runner.json_query('agreement-content-final-runtime',
        text(ROOT / 'scripts/lab/fresh-install-20261211/source/current-runtime-readback.sql'))
    require(final.get('retentionAiSourceReady') is False and final.get('bindingsUnbound') is True
            and all(final.get(key) == phases[-1]['seals'][name] for key, name in (
                ('sourceDigest', 'source_digest'), ('schemaDigest', 'schema_digest'),
                ('erasureDigest', 'erasure_digest'))), 'FINAL_RUNTIME_NOT_CLOSED')
    # Source mutation during the external Node probe or SQL session invalidates
    # the receipt even if a cached expected catalog happens to compare equal.
    require(verified_inputs()['packageHashes'] == inputs['packageHashes'], 'SOURCE_CHANGED_DURING_REHEARSAL')
    return {
        'schemaVersion': SCHEMA, 'status': STATUS, 'scope': SCOPE, 'sourceSha': runner.source_sha,
        'ownedDatabase': ownership, 'packageHashes': inputs['packageHashes'],
        'qualifiedBaseline': baseline['qualification'], 'rehearsalSqlSha256': sha(source.encode('utf-8')),
        'phases': phases, 'expectedFunctionCount': 812, 'actualFunctionCount': 812,
        'expectedRelationCount': 170, 'actualRelationCount': 170, 'expectedTableCount': 160,
        'finalReadback': final, 'finalStorageBuckets': phases[-1]['buckets'],
        'finalExportProjectionDigest': phases[-1]['seals']['export_projection_digest'],
        'semanticCases': len(behavior['cases']), 'semanticProof': 'agreement-content-native-behavior.json',
        'semanticRollbackProof': 'agreement-content-native-behavior-rollback.json',
        'syntheticReferenceRowsRetained': rollback['syntheticReferenceRowsRetained'],
        'metadataParity': 'FULL_REVIEWED_POSTIMAGE_VS_INDEPENDENT_POST_COMMIT_CAPTURE',
        'rollback': 'EXACT_ALL797_METADATA_DEFINITIONS_ACL_AND_LOCAL_SEALS_AFTER_SAVEPOINT',
        'physicalRestore': 'EXACT_RAW_SAVEPOINT_AND_REPLAY_EXCEPT_FOUR_PROVEN_NEW_PG_ATTVER_VALUES',
        'physicalReplay': physical_replay,
        'functionValidation': 'ALL_SIX_REVIEWED_SQL_FILES_WITH_BODY_CHECKS_ON',
        'boundaries': {'hostedDeployment': False, 'labSnapshotUpdated': False,
            'readinessAdvanced': False, 'policyActivated': False, 'physicalDevice': False}}
