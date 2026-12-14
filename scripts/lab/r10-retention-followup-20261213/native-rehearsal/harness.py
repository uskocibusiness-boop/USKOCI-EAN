"""One qualified795 -> reviewed R10 successor on the existing owned PG17 runner.

The historical 795 archive is an immutable installer input, not a hosted LAB
claim. The existing catalog projector supplies the complete expected successor.
All target substitution is local and hash checked; production SQL is untouched.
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
PACKAGE = 'scripts/lab/r10-retention-followup-20261213'
WI70 = 'scripts/lab/export-parts-20261213/native-rehearsal'
CAPTURE = 'scripts/bootstrap/capture-metadata.sql'
PROFILE = 'scripts/lab/profile-retired-final-20261213/manifest.json'
RETENTION = 'scripts/lab/need-retention-20261213/manifest.json'
AI = 'scripts/lab/ai-security-retention-20261213'
CONSENT = 'scripts/lab/legal-consent-retention-20261213'
ARCHIVE = 'scripts/lab/fresh-install-20261211/ci/run-49173065999/proofs'
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
SCENARIO = 'r10-followup-candidate'
STATUS = 'ISOLATED_NATIVE_R10_FOLLOWUP_REHEARSAL_PASS'
MANIFEST_SHA = '5204a1dbee15fc65f16d0c229c0ddba3ee1b83f2f2de380dacda40c16e8e400a'
SOURCE = '637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98'
RUN = 49173065999
PHASES = ('R10_BASELINE', 'R10_FORWARD', 'R10_ROLLBACK_RESTORED',
          'R10_SAVEPOINT_RESTORED', 'R10_FINAL')
PARITY_FIELDS = ('sections', 'sequence_options_sha256', 'captured_view_definition_sha256',
                 'application_event_triggers_sha256', 'pre_request')
ARCHIVE_PINS = {
    'isolated-candidate-application.sql': '45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68',
    'candidate-object-provenance.json': '081733e77b09f43b8b26d83b66ac26531f1ff044510cbf94e64adf05859a1f2d',
    'candidate-generation-coverage.json': 'ff24d47f20f573efc01080ed91d7a5943a266b4fe332a89774d83cd4847a09f6',
    'isolated-candidate-reference.sql': 'b0a64b34bfc98c4c3271e88b9d2263f39182b4afb385f96d09b47cf3d9240670',
    'candidate-reference-manifest.json': '2785a9f309aec1fff8749dd061fadc35f97626a6a8bda0e00e8874a100c686e5',
    'candidate-buckets.json': 'e8d9a72ede0ded9275eaf5139a605a00aa93b5e738e39195767d9207d4810b38',
    'candidate-post-commit-parity.json': '48f9526ecfceca22b05360a1c616724ff3a18799c0c84ee589cf6eca7207c975',
    'candidate-sql-rehearsal.json': '80cb9c1e1e02d48fd39a0bdb88efa9fc286798c52d302cb65ac290cd431bb8fc',
    'qualification.json': '50a2b0d5a1cb014451062b0dbab9913cf96533e08694da3bbb8236cc9b0497c7',
    'candidate-current-runtime-readback.json': '87439c714c82fbfa8cabe67d77efc324939938b9f1379294322f0d846275470a',
    'application-parity-after-http.json': '0bec88ee2b6ee492a91def4b0fe8ada5367254bedf590815e4153ead252e2638',
    'application-parity-after-auth.json': '0bec88ee2b6ee492a91def4b0fe8ada5367254bedf590815e4153ead252e2638',
}
OUTPUT_PINS = {
    'definitions.sql': '556538ee504de5e496e69d2879eb7964bc8b0f5bae928a0cddbae8fdc6f9817a',
    'forward.review.sql': '2d84cfc5ff536703fbbe71f7cd94460280c88312f85818f7b3d0a067376d9466',
    'rollback.sql': '76a9800cc177dc35a84d22a36c7445a23bbaadb64dcf16eb5df4ead0b3253932',
    'preimage.json': 'bdbb2429897c831776e34794b9b78f400e79301d6dca70ed8b73ceb8cd19195f',
    'expected-catalog-delta.json': 'fc965c44410edee673d8f8ba1d033f3bb68e7ee1f82f4f66ea098e7760da979c',
}
CHANGED = frozenset((
    'private.guard_retention_ai_child()', 'private.retention_ai_candidate(uuid)',
    'private.retention_ai_source_ready()', 'private.retention_execution_binding()',
    'private.retention_maintenance(integer)', 'public.rpc_get_retention_execution_status()',
    'public.rpc_accept_legal_bundle(text)', 'private.closure_source_digest_v5()',
    'private.closure_erasure_program_digest_v5()'))
ADDED = frozenset(('private.retention_legal_consent_binding()',
                   'private.retention_legal_consent_maintenance(integer)'))
SEMANTIC_CASES = (
    'AI_ORDINARY', 'AI_AGED_REVIEW', 'AI_AGED_BLOCK', 'AI_PERIOD_AND_OWNER',
    'AI_HOLD_RECOVERY', 'AI_DURABLE_AND_SOURCE', 'CONSENT_DUE',
    'CONSENT_CLOSED_WRITER', 'CONSENT_CALENDAR', 'CONSENT_HOLD',
    'CONSENT_CANONICAL_CLOCK', 'CONSENT_ATOMIC_RETRY', 'CONSENT_STRICT_ADMISSION')


class Refused(RuntimeError):
    pass


def require(condition, code):
    if not condition:
        raise Refused('R10_FOLLOWUP_NATIVE_' + code)


def sha(value):
    return hashlib.sha256(value).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False)


def text(path):
    return Path(path).read_bytes().decode('utf-8')


def previous():
    name = 'r10_followup_existing_native_helpers'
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
            'PINNED_SOURCE_CHANGED')
    return raw


def verified_inputs(root=ROOT):
    root = Path(root)
    directory = root / PACKAGE
    raw = (directory / 'manifest.json').read_bytes()
    require(sha(raw) == MANIFEST_SHA, 'REVIEWED_MANIFEST_CHANGED')
    manifest = json.loads(raw)
    require(manifest.get('schemaVersion') == 'USKOCI_R10_RETENTION_FOLLOWUP_V1'
            and manifest.get('status') == 'SOURCE_CANDIDATE_NOT_APPLIED'
            and (manifest.get('beforeFunctionCount'), manifest.get('afterFunctionCount'),
                 manifest.get('relationCount')) == (795, 797, 170)
            and manifest.get('noRelationalDdl') is True
            and manifest.get('all795RoutineMetadataPinned') is True
            and manifest.get('selectedRelationCount') == 17
            and all(manifest.get(key) is False for key in (
                'sourceAttestationWritten', 'policyWritten', 'readinessAdvanced', 'businessDataChangedByApply')),
            'REVIEWED_PACKAGE_REQUIRED')
    require({row['signature'] for row in manifest.get('changed', [])} == CHANGED
            and len(manifest['changed']) == 9
            and {row['signature'] for row in manifest.get('added', [])} == ADDED
            and len(manifest['added']) == 2, 'EXACT_NINE_PLUS_TWO_REQUIRED')
    require(manifest.get('nativePreimage') == {
        'runId': RUN, 'sourceSha': SOURCE, 'archive': ARCHIVE,
        'applicationSha256': ARCHIVE_PINS['isolated-candidate-application.sql'],
        'provenanceSha256': ARCHIVE_PINS['candidate-object-provenance.json'],
        'qualificationSha256': ARCHIVE_PINS['qualification.json']},
        'QUALIFIED795_PACKAGE_LINEAGE_REQUIRED')
    required_files = {'definitions.sql', 'preflight.sql', 'forward.review.sql', 'rollback.sql',
        'readback.sql', 'preimage.json', 'expected-catalog-delta.json', 'harvest.cjs',
        'build.py', 'catalog-projector.cjs'}
    require(set(manifest.get('files', {})) == required_files, 'PACKAGE_FILE_SET_CHANGED')
    hashes = {PACKAGE + '/manifest.json': sha(raw)}
    for name, expected in manifest['files'].items():
        pinned(directory / name, expected)
        require(name not in OUTPUT_PINS or OUTPUT_PINS[name] == expected,
                'REVIEWED_OUTPUT_CHANGED')
        hashes[PACKAGE + '/' + name] = expected
    fixed = {
        AI + '/manifest.json': '13129d3af1bc86f334d88439a652c9050df0f7a6894d225ec50d50bef873fd25',
        AI + '/definitions.sql': 'b502019bb417dc226f77a8412be290f2aa6025029c8c926893da082036e3d95f',
        CONSENT + '/component.json': '4a75ae95e715089a239b6be6e5e96eb3ca328e765440c99ed65d7c95668ec6c7',
        PROFILE: '920c15c243fad6cc28c61ecb5e54687888516730093ae57b9049a8df3b9aebcb',
        RETENTION: 'c105c603f2b2a12f855eb665c6d1b37abb9f6eeb165acefd05cf3e5366819068',
        CAPTURE: '1e4ae594882e3c9897dd2b8d1bc0e962ca5108261ca0b9008d9c05512c2fc29b',
    }
    require(manifest.get('components') == {
        'aiManifestSha256': fixed[AI + '/manifest.json'],
        'consentComponentSha256': fixed[CONSENT + '/component.json']},
        'COMPONENT_LINEAGE_CHANGED')
    component = json.loads(pinned(root / CONSENT / 'component.json', fixed[CONSENT + '/component.json']))
    for name, expected in component['files'].items():
        require(Path(name).name == name, 'COMPONENT_PATH_INVALID')
        fixed[CONSENT + '/' + name] = expected
    for relative, expected in fixed.items():
        pinned(root / relative, expected)
        hashes[relative] = expected
    sources = {}
    for name, expected in ARCHIVE_PINS.items():
        relative = ARCHIVE + '/' + name
        pinned(root / relative, expected)
        sources[name] = root / relative
        hashes[relative] = expected
    for relative in (
        WI70 + '/harness.py', WI70 + '/session-helpers.sql',
        PACKAGE + '/native-rehearsal/harness.py',
        PACKAGE + '/native-rehearsal/session-helpers.sql',
        PACKAGE + '/native-rehearsal/behavior.sql',
        'scripts/lab/need-retention-20261213/fixtures/policy.sql',
        'scripts/lab/need-retention-20261213/fixtures/scenario-setup.sql',
        AI + '/runtime.test.cjs', CONSENT + '/runtime.test.cjs', CONSENT + '/fixture.cjs',
    ):
        hashes[relative] = sha((root / relative).read_bytes())
    return {'manifest': manifest, 'packageHashes': hashes, 'sources': sources,
            'preimage': json.loads((directory / 'preimage.json').read_bytes()),
            'delta': json.loads((directory / 'expected-catalog-delta.json').read_bytes())}


def qualified_baseline(root=ROOT):
    inputs = verified_inputs(root)
    paths = inputs['sources']
    read = lambda name: json.loads(paths[name].read_bytes())
    manifest, coverage, qualification = (read(name) for name in (
        'candidate-object-provenance.json', 'candidate-generation-coverage.json', 'qualification.json'))
    sql_sha = ARCHIVE_PINS['isolated-candidate-application.sql']
    require(qualification.get('status') == 'ISOLATED_PROFILE_RETIRED_CANDIDATE_SQL_HTTP_AUTH_PASS'
            and qualification.get('scenario') == 'profile-retired-candidate'
            and qualification.get('sourceSha') == SOURCE and qualification.get('scope') == SCOPE
            and qualification.get('sourceSqlSha256') == sql_sha
            and qualification.get('captureSha256') == manifest.get('input_capture_sha256')
            and qualification.get('applicationCatalogAfterHttp') == 'NORMALIZED_OBJECT_PARITY_PASS'
            and qualification.get('applicationCatalogAfterAuth') == 'NORMALIZED_OBJECT_PARITY_PASS',
            '795_SQL_HTTP_AUTH_PASS_REQUIRED')
    require(manifest.get('unit') == 'R01_BOOTSTRAP_OBJECT_PROVENANCE'
            and manifest.get('qualification_scope') == SCOPE and manifest.get('sql_sha256') == sql_sha
            and manifest['sections']['function_inventory']['row_count'] == 795
            and manifest['sections']['application_relations']['row_count'] == 170
            and coverage.get('input_capture_sha256') == manifest['input_capture_sha256']
            and coverage.get('output_sql_sha256') == sql_sha
            and not coverage['publication_risks']['blocking'], '795_PROVENANCE_REQUIRED')
    parity, receipt, reference, buckets, runtime = (read(name) for name in (
        'candidate-post-commit-parity.json', 'candidate-sql-rehearsal.json',
        'candidate-reference-manifest.json', 'candidate-buckets.json', 'candidate-current-runtime-readback.json'))
    require(parity.get('status') == 'PASS' and parity.get('scope') == SCOPE
            and parity.get('sourceSha') == SOURCE
            and parity.get('actualSha256') == parity.get('expectedSha256')
            and re.fullmatch('[a-f0-9]{64}', parity.get('actualSha256', '')),
            '795_POST_COMMIT_PARITY_REQUIRED')
    for name in ('application-parity-after-http.json', 'application-parity-after-auth.json'):
        proof = read(name)
        require(proof.get('status') == 'PASS' and proof.get('compared') == list(PARITY_FIELDS)
                and proof.get('differences') == [], '795_COMPLETE_LIFECYCLE_PARITY_REQUIRED')
    require(receipt.get('status') == 'ISOLATED_NATIVE_PROFILE_RETIRED_REHEARSAL_PASS'
            and receipt.get('scope') == SCOPE and receipt.get('sourceSha') == SOURCE
            and receipt.get('expectedFunctionCount') == receipt.get('actualFunctionCount') == 795
            and receipt.get('expectedRelationCount') == 170
            and all(receipt.get('packageHashes', {}).get(relative) == inputs['packageHashes'][relative]
                    for relative in (PROFILE, RETENTION)), '795_REPLAY_RECEIPT_REQUIRED')
    require(reference.get('schemaVersion') == 'USKOCI_CURRENT_REFERENCE_SEED_V1'
            and reference.get('captureSha256') == manifest['input_capture_sha256']
            and reference.get('sqlSha256') == ARCHIVE_PINS['isolated-candidate-reference.sql']
            and reference.get('counts', {}).get('closure_dataset_catalog_v5') == 15
            and reference.get('closureRelations') == 127
            and reference.get('retentionSuccessor', {}).get('manifestSha256') == inputs['packageHashes'][RETENTION],
            '795_REFERENCE_REQUIRED')
    require(buckets.get('status') == 'PASS' and buckets.get('buckets') == receipt.get('finalStorageBuckets')
            and runtime.get('retentionAiSourceReady') is False and runtime.get('bindingsUnbound') is True
            and all(runtime.get(key) == receipt.get('finalReadback', {}).get(key)
                    for key in ('schemaDigest', 'sourceDigest', 'erasureDigest')),
            '795_CLOSED_RUNTIME_REQUIRED')
    qualified = {
        'runId': RUN, 'sourceSha': SOURCE,
        'qualificationSha256': ARCHIVE_PINS['qualification.json'],
        'qualificationPath': ARCHIVE + '/qualification.json',
        'captureSha256': manifest['input_capture_sha256'], 'sourceSqlSha256': sql_sha,
        'manifestSha256': ARCHIVE_PINS['candidate-object-provenance.json'],
        'status': qualification['status'], 'applicationFunctions': 795, 'applicationRelations': 170,
        'sourcePurpose': 'QUALIFIED_NATIVE_795_PREIMAGE_NOT_CURRENT_HOSTED_LAB'}
    return {**inputs, 'manifest': manifest, 'coverage': coverage, 'qualification': qualified,
        'sqlPath': paths['isolated-candidate-application.sql'],
        'referencePath': paths['isolated-candidate-reference.sql'],
        'referenceManifest': reference, 'buckets': buckets['buckets'],
        'runtime': {key: value for key, value in runtime.items() if key not in ('digestComparison', 'qualification')}}


def expected_states(installed):
    verified_inputs()
    before = normalize_capture(installed)
    # Reuse the already reviewed and tested complete projector. Raw metadata
    # travels over stdin/stdout, never a caller-selected source path or shell.
    script = """
const fs=require('node:fs'),path=require('node:path');
const root=process.argv[1],folder=path.join(root,'scripts/lab/r10-retention-followup-20261213');
const read=name=>JSON.parse(fs.readFileSync(path.join(folder,name)));
const project=require(path.join(folder,'catalog-projector.cjs')).projectExpectedCapture;
process.stdout.write(JSON.stringify(project(JSON.parse(fs.readFileSync(0,'utf8')),read('preimage.json'),read('expected-catalog-delta.json'))));
"""
    result = subprocess.run(['node', '-e', script, str(ROOT)], input=canonical(before),
                            cwd=ROOT, capture_output=True, text=True, timeout=60)
    require(result.returncode == 0, 'REVIEWED_PROJECTOR_REFUSED')
    try:
        after = json.loads(result.stdout)
    except (ValueError, TypeError) as error:
        raise Refused('R10_FOLLOWUP_NATIVE_PROJECTOR_OUTPUT_INVALID') from error
    require(len(after['catalog_sections']['application_relations']) == 170
            and sum(row['schema'] in ('public', 'private', 'rls_private')
                    for row in after['catalog_sections']['function_inventory']) == 797,
            'EXPECTED_SHAPE_CHANGED')
    return {'R10_BASELINE': before, 'R10_AFTER': after}


def adapt(source, pin):
    require(sha(source.encode('utf-8')) == pin, 'TRANSACTION_SOURCE_CHANGED')
    target = (
        " IF current_user<>'postgres' OR current_database()<>'postgres'\n"
        " OR current_setting('server_version_num')::integer/10000<>17\n"
        " OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1\n"
        " OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'\n"
        " AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')\n"
        " THEN RAISE EXCEPTION 'R10_FOLLOWUP_WRONG_TARGET';END IF;\n")
    require(source.count(target) == 2, 'UNKNOWN_TARGET_TRANSFORM')
    begin = 'BEGIN ISOLATION LEVEL READ COMMITTED;\n'
    end = 'COMMIT;\n'
    require(source.startswith(begin) and source.endswith(end)
            and len(re.findall(r'^BEGIN ISOLATION LEVEL READ COMMITTED;$', source, re.M)) == 1
            and len(re.findall(r'^COMMIT;$', source, re.M)) == 1,
            'TRANSACTION_SHAPE_CHANGED')
    result = source[len(begin):-len(end)].replace(target, ' PERFORM pg_temp.wi70_target();\n')
    require('uskoci_lab.environment_marker' not in result
            and result.count('R10_FOLLOWUP_REQUIRES_UNBOUND_SOURCE') == 2
            and result.count('R10_FOLLOWUP_ACTIVE_PRIVACY_WORK') == 2
            and result.count('R10_FOLLOWUP_BODY_CHECKS_REQUIRED') == 2,
            'ORIGINAL_ADMISSION_GUARD_LOST')
    return result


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
    forward = adapt(text(ROOT / PACKAGE / 'forward.review.sql'), inputs['manifest']['files']['forward.review.sql'])
    rollback = adapt(text(ROOT / PACKAGE / 'rollback.sql'), inputs['manifest']['files']['rollback.sql'])
    phase = lambda name: 'SELECT pg_temp.r10_phase(' + helper.quote(name) + ');\n'
    sql = '\n'.join([
        "BEGIN ISOLATION LEVEL READ COMMITTED; SET LOCAL search_path=pg_catalog; SET LOCAL timezone='UTC'; SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='120s';",
        shared, text(HERE / 'session-helpers.sql'), insert,
        "CREATE TEMP TABLE r10_physical_before ON COMMIT DROP AS SELECT pg_temp.r10_physical() value;",
        "INSERT INTO pg_temp.wi70_seals VALUES('R10_BASELINE',pg_temp.r10_seal());",
        phase('R10_BASELINE'), 'SAVEPOINT r10_exact_preimage;', forward,
        "INSERT INTO pg_temp.wi70_seals VALUES('R10_AFTER',pg_temp.r10_seal());",
        phase('R10_FORWARD'),
        "SELECT pg_temp.r10_seal()::text AS r10_forward_seals\n\\gset",
        'DROP TABLE pg_temp.r10_followup_before;', rollback,
        "SET LOCAL check_function_bodies=on;",
        phase('R10_ROLLBACK_RESTORED'),
        'ROLLBACK TO SAVEPOINT r10_exact_preimage;',
        phase('R10_SAVEPOINT_RESTORED'), forward,
        "INSERT INTO pg_temp.wi70_seals VALUES('R10_AFTER',:'r10_forward_seals'::jsonb);",
        phase('R10_FINAL'), 'COMMIT;'])
    return sql, states


def validate_installed(installed, installed_manifest, baseline):
    require(all(installed_manifest.get(key) == baseline['manifest'].get(key) for key in PARITY_FIELDS),
            'INSTALLED795_PARITY_REQUIRED')
    require(installed.get('unit') == 'R01_BOOTSTRAP_METADATA_ONLY' and installed.get('format_version') == 3
            and installed.get('server_version_num', 0) // 10000 == 17
            and installed.get('transaction_read_only') == 'on' and installed.get('database_name') == 'postgres',
            'REAL_CAPTURE_REQUIRED')
    bootstrap = str(ROOT / 'scripts/bootstrap')
    if bootstrap not in sys.path:
        sys.path.insert(0, bootstrap)
    generator = previous().load_module('r10_followup_baseline_generator', Path(bootstrap) / 'generate.py')
    with tempfile.TemporaryDirectory(prefix='uskoci-r10-followup-baseline-') as directory:
        path = Path(directory) / 'capture.json'
        path.write_bytes(canonical({'data': installed}).encode('utf-8'))
        path.chmod(0o600)
        try:
            _, observed, _ = generator.build(path, sha(path.read_bytes()), qualification_scope=SCOPE)
        except Exception as error:
            raise Refused('R10_FOLLOWUP_NATIVE_CAPTURE_REBUILD_REFUSED') from error
    require(all(observed.get(key) == baseline['manifest'].get(key) for key in PARITY_FIELDS),
            'CAPTURE_PARITY_MISMATCH')


def phase_receipt(row, buckets):
    name = row.get('phase')
    count = 797 if name in ('R10_FORWARD', 'R10_FINAL') else 795
    require(name in PHASES and row.get('scope') == SCOPE
            and row.get('applicationFunctions') == count and row.get('applicationRelations') == 170
            and row.get('readiness') is False and row.get('bindingsUnbound') is True
            and row.get('checkFunctionBodies') == 'on'
            and all(isinstance(row.get(key), str) and re.fullmatch('[a-f0-9]{64}', row[key])
                    for key in ('metadataSha256', 'functionDefinitionsSha256', 'physicalSha256'))
            and isinstance(row.get('seals'), dict)
            and set(row['seals']) == {'source_digest', 'schema_digest', 'erasure_digest', 'export_projection_digest'}
            and all(isinstance(value, str) and re.fullmatch('[a-f0-9]{64}', value)
                    for value in row['seals'].values())
            and row.get('buckets') == buckets, 'PHASE_CONTRACT_MISMATCH')
    return {key: row[key] for key in ('phase', 'scope', 'applicationFunctions', 'applicationRelations',
        'metadataSha256', 'functionDefinitionsSha256', 'physicalSha256', 'seals', 'readiness',
        'bindingsUnbound', 'checkFunctionBodies', 'buckets')}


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


def build_behavior_sql():
    helper = previous()
    source = text(HERE / 'behavior.sql')
    owned = text(ROOT / WI70 / 'session-helpers.sql').split('CREATE TEMP TABLE wi70_expected', 1)[0]
    source = helper.exact_replace(source, '__OWNED_TARGET__', owned)
    for marker, relative in (
        ('__POLICY_SETUP__', 'scripts/lab/need-retention-20261213/fixtures/policy.sql'),
        ('__SCENARIO_SETUP__', 'scripts/lab/need-retention-20261213/fixtures/scenario-setup.sql'),
    ):
        source = helper.exact_replace(source, marker, text(ROOT / relative))
    return source


def qualify_semantics(runner):
    source = build_behavior_sql()
    path = Path(runner.private) / 'r10-followup-native-behavior.sql'
    path.write_bytes(source.encode('utf-8'))
    path.chmod(0o600)
    try:
        stdout = runner.database('r10-followup-native-behavior', source, bootstrap=True)
    except Exception:
        failed = Path(runner.private) / 'r10-followup-native-behavior.stdout'
        rows = json_lines(text(failed)) if failed.is_file() else []
        completed = [row for row in rows if row.get('r10Semantic') is True
                     and row.get('case') in SEMANTIC_CASES and row.get('status') == 'PASS']
        (Path(runner.proofs) / 'r10-followup-native-behavior-failed.json').write_text(json.dumps({
            'status': 'NATIVE_SEMANTIC_PROBE_FAILED', 'sourceSha': runner.source_sha,
            'completedCases': completed, 'sqlSha256': sha(source.encode('utf-8')),
            'rollbackOutcome': 'SESSION_EXIT_ROLLBACK_REQUIRED_NOT_A_PASS',
            'hostedDeployment': False}, indent=2) + '\n')
        raise
    rows = [row for row in json_lines(stdout) if row.get('r10Semantic') is True]
    require(tuple(row.get('case') for row in rows) == SEMANTIC_CASES
            and all(row == {'r10Semantic': True, 'case': row['case'], 'status': 'PASS'} for row in rows),
            'SEMANTIC_RECEIPT_MISMATCH')
    proof = {
        'status': 'PG17_R10_SEMANTIC_CASES_PASS', 'sourceSha': runner.source_sha,
        'scope': 'OWNED_PG17_ROLLBACK_ONLY_RELATIONAL_BEHAVIOR',
        'cases': rows, 'sqlSha256': sha(source.encode('utf-8')),
        'businessFunctionStubs': False, 'permanentPolicyOrSourceActivation': False,
        'seams': ['Synthetic Auth rows; Auth metadata outcome followed by real closure completion/finalization',
                  'Time-only historical fixture after real CLOSED or real abandonment transition',
                  'Exact final source-seal-only readiness fixture restored by transaction rollback'],
        'limits': {'concurrentSessions': False, 'thisProbeGoTrueHttp': False, 'hostedDeployment': False}}
    (Path(runner.proofs) / 'r10-followup-native-behavior.json').write_text(json.dumps(proof, indent=2) + '\n')
    return proof


def qualify_candidate(runner, installed, installed_manifest):
    require(runner.scenario == SCENARIO, 'SCENARIO_REQUIRED')
    helper = previous()
    ownership = helper.assert_owned_runner(runner)
    inputs, baseline = verified_inputs(), qualified_baseline()
    validate_installed(installed, installed_manifest, baseline)
    source, states = build_sql(installed, inputs)
    path = Path(runner.private) / 'r10-followup-native-rehearsal.sql'
    path.write_bytes(source.encode('utf-8'))
    path.chmod(0o600)
    try:
        stdout = runner.database('r10-followup-native-rehearsal', source, bootstrap=True)
    except Exception:
        failed = Path(runner.private) / 'r10-followup-native-rehearsal.stdout'
        rows = []
        for row in (json_lines(text(failed)) if failed.is_file() else []):
            try:
                if row.get('phase') == PHASES[len(rows)]:
                    rows.append(phase_receipt(row, baseline['buckets']))
            except (KeyError, IndexError, TypeError, Refused):
                continue
        (Path(runner.proofs) / 'r10-followup-native-phases-failed.json').write_text(json.dumps({
            'status': 'ISOLATED_NATIVE_R10_FOLLOWUP_REHEARSAL_FAILED', 'sourceSha': runner.source_sha,
            'completedPhases': rows, 'rehearsalSqlSha256': sha(source.encode('utf-8')),
            'commitOutcome': 'UNCONFIRMED_NO_NATIVE_PASS', 'hostedDeployment': False}, indent=2) + '\n')
        raise
    phases = [phase_receipt(row, baseline['buckets']) for row in json_lines(stdout)
              if row.get('phase') in PHASES]
    require(tuple(row['phase'] for row in phases) == PHASES, 'PHASE_SEQUENCE_MISMATCH')
    for a, b in ((0, 2), (0, 3), (1, 4)):
        require(all(phases[a][key] == phases[b][key] for key in
                    ('metadataSha256', 'functionDefinitionsSha256', 'physicalSha256', 'seals')),
                'EXACT_REPLAY_RESTORE_MISMATCH')
    require(len({row['physicalSha256'] for row in phases}) == 1,
            'UNEXPECTED_RELATIONAL_PHYSICAL_CHANGE')
    committed = runner.json_query('r10-followup-post-commit-capture', text(ROOT / CAPTURE))
    require(normalize_capture(committed) == states['R10_AFTER'], 'POST_COMMIT_FULL_METADATA_MISMATCH')
    behavior = qualify_semantics(runner)
    restored = runner.json_query('r10-followup-post-behavior-capture', text(ROOT / CAPTURE))
    require(normalize_capture(restored) == states['R10_AFTER'], 'BEHAVIOR_SOURCE_NOT_RESTORED')
    final = runner.json_query('r10-followup-final-runtime',
        text(ROOT / 'scripts/lab/fresh-install-20261211/source/current-runtime-readback.sql'))
    require(final.get('retentionAiSourceReady') is False and final.get('bindingsUnbound') is True
            and all(final.get(key) == phases[-1]['seals'][name] for key, name in (
                ('sourceDigest', 'source_digest'), ('schemaDigest', 'schema_digest'),
                ('erasureDigest', 'erasure_digest'))), 'FINAL_RUNTIME_NOT_RESTORED')
    return {
        'status': STATUS, 'scope': SCOPE, 'sourceSha': runner.source_sha,
        'ownedDatabase': ownership, 'packageHashes': inputs['packageHashes'],
        'qualifiedBaseline': baseline['qualification'], 'rehearsalSqlSha256': sha(source.encode('utf-8')),
        'phases': phases, 'expectedFunctionCount': 797, 'actualFunctionCount': 797,
        'expectedRelationCount': 170, 'finalReadback': final, 'finalStorageBuckets': phases[-1]['buckets'],
        'finalExportProjectionDigest': phases[-1]['seals']['export_projection_digest'],
        'semanticCases': len(behavior['cases']), 'semanticProof': 'r10-followup-native-behavior.json',
        'metadataParity': 'FULL_EXPECTED_POSTIMAGE_AT_EVERY_PHASE_AND_AFTER_COMMIT_AND_BEHAVIOR',
        'rollback': 'EXACT_ALL795_ROUTINE_METADATA_DEFINITIONS_ACL_AND_LOCAL_SEALS',
        'physicalRestore': 'NO_RELATIONAL_CHANGE_EXACT_PG_ATTRIBUTE_AT_EVERY_PHASE',
        'functionValidation': 'ALL_REVIEWED_DEFINITIONS_WITH_BODY_CHECKS_ON',
        'boundaries': {'hostedDeployment': False, 'labSnapshotUpdated': False,
            'readinessAdvanced': False, 'policyActivated': False, 'physicalDevice': False}}
