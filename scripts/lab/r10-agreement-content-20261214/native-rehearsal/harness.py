"""Owned PG17 integration of the reviewed Agreement content successor.

Installs the actual qualified797 archive once, runs the same ten business
scenarios over the reviewed persistent Client, restores797, then admits the
real812 catalog before one SAVEPOINT rollback/replay/COMMIT. There is no
precomputed PG18 postimage or inverse-DROP physical restoration claim.
"""
from __future__ import annotations

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
PACKAGE = 'scripts/lab/r10-agreement-content-20261214'
WI70 = 'scripts/lab/export-parts-20261213/native-rehearsal'
CAPTURE = 'scripts/bootstrap/capture-metadata.sql'
RETENTION = 'scripts/lab/need-retention-20261213/manifest.json'
PROFILE = 'scripts/lab/profile-retired-final-20261213/manifest.json'
R10 = 'scripts/lab/r10-retention-followup-20261213/manifest.json'
ARCHIVE = 'scripts/lab/fresh-install-20261211/ci/run-49202158145/proofs'
SCOPED = PACKAGE + '/ci/run-49219749468'
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
SCENARIO = 'r10-agreement-content-candidate'
STATUS = 'ISOLATED_NATIVE_R10_AGREEMENT_CONTENT_REHEARSAL_PASS'
BASELINE_SOURCE = 'd093c99a04555ca22a532c7984c8885554993b80'
BASELINE_RUN = 49202158145
BASELINE_SQL = 'f754f81f4fe84d7c9daa6e57f1695fd88892a60a923e283ff6938945dc067cfe'
BASELINE_PROVENANCE = 'f7bc4c137883bad0dfb86f487844d08e4a3f4fcd20305d13fd924581a67f5703'
PHASES = ('AGREEMENT_BASELINE797', 'AGREEMENT_FORWARD812',
          'AGREEMENT_SAVEPOINT_RESTORED797', 'AGREEMENT_FINAL812')
PARITY_FIELDS = ('sections', 'sequence_options_sha256', 'captured_view_definition_sha256',
                 'application_event_triggers_sha256', 'pre_request')
SQL_FILES = ('schema.sql', 'cancellation-clock.sql', 'new-functions.sql',
             'integrations.sql', 'export.sql', 'grants.sql')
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
    'canonical cancellation migration and writer clock do not admit a new deletion period')
ARCHIVE_GIT_PINS = {
    "candidate-object-provenance.json": "16c5529bb6b62c8dbe5ecb931582040034cc4171",
    "candidate-generation-coverage.json": "c4a607baf7367af01f96f73590e5fe7b3d05c515",
    "candidate-reference-manifest.json": "638a9c8038fdfbfe0e579716878b77030f87ce32",
    "candidate-post-commit-parity.json": "7ae04b3afd86b9aea71b921e6897b7bc5b7cf59d",
    "candidate-sql-rehearsal.json": "4aec402b66a9c4d33164a8d54cbc9bbe5c3dd110",
    "qualification.json": "3916173746d36b63112a75e10d5a4d2f22dda633",
    "candidate-current-runtime-readback.json": "7c92268d1ca8c4369d752b3d01359d863f9a72f8",
    "application-parity-after-http.json": "000bc001415bd8e8cd83f5c8a3b943a8b98987d8",
    "application-parity-after-auth.json": "000bc001415bd8e8cd83f5c8a3b943a8b98987d8",
    "candidate-cohort-lineage.json": "62b67b77fe70852d0e736f16856d74badb00d475",
    "isolated-candidate-application.sql": "34b18689f4cb3e6ddb8de5ff09f698ee912d45b1",
    "isolated-candidate-reference.sql": "5e3d6758b7ec294f011a83186c13102a76c44059",
    "candidate-buckets.json": "dd93752c4202ba5c2e6dd518ea76c34481ffe330"
}
PACKAGE_GIT_PINS = {
    "review-input.json": "fe3ca632627a7bde8d48b02f8249ff5ffdf64e41",
    "fixture.cjs": "cf071dfae385f7dc36d5be01f4a906ff44bfb892",
    "behavior.test.cjs": "9fa6136a0e23c333fbb04ebf32cdae274079213f",
    "client-projections.cjs": "e839cc5860ac55d9477dee911d5228a36a3d8ef7",
    "native-db.cjs": "d02efc2488d24cf0300adb1942847bf266de00ae",
    "native-db/package.json": "d3d0088b35967a788c904b6f5dfae82c9bb89ed0",
    "native-db/package-lock.json": "8bf534fd5241ee39731d4ba2631dba826c2d307d",
    "native-rehearsal/catalog_contract.py": "0d12e2e55a6a2fcf668a4b7321df922ac5144eec",
    "native-rehearsal/session-helpers.sql": "e28f097473947473800f76106a6417e5d83ef7fc",
    "native-rehearsal/phase-run.cjs": "aae0a6dfe81001eb370baa6f617a285f38f3cacc",
    "native-rehearsal/physical-replay.test.cjs": "9eaf9c3a0bae8919b81fa900b51fed9c7b44811e",
    "schema.sql": "85cac9fa20f618ddcaedd16bab28be77650111d9",
    "cancellation-clock.sql": "22916b842f7d941b264a0dfa24e30e9cecce6b72",
    "new-functions.sql": "b9a5727899517a6b0945a64ec508ddddd695dc62",
    "integrations.sql": "5432233e89999ff90148ea493746a778d620906d",
    "grants.sql": "d4a5b2e2cdb7ca538fe029bbe02907156badd56b",
    "export.sql": "b1e33bc85a14aed8a3dd8cec3f5d95e68e722618"
}
_EXPECTED = None


class Refused(RuntimeError):
    pass


def require(condition, code):
    if not condition:
        raise Refused('R10_AGREEMENT_NATIVE_' + code)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def git_blob(raw):
    return hashlib.sha1(b'blob ' + str(len(raw)).encode('ascii') + b'\0' + raw).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False)


def text(path):
    return Path(path).read_bytes().decode('utf-8')


def load_module(name, path):
    if name not in sys.modules:
        spec = importlib.util.spec_from_file_location(name, path)
        module = importlib.util.module_from_spec(spec)
        sys.modules[name] = module
        spec.loader.exec_module(module)
    return sys.modules[name]


def previous():
    return load_module('agreement_existing_wi70_native', ROOT / WI70 / 'harness.py')


def contract():
    return load_module('agreement_native_catalog_contract', HERE / 'catalog_contract.py')


def normalize_capture(value):
    return contract().normalize_capture(value)


def write_json(path, value, private=False):
    path = Path(path)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    path.chmod(0o600 if private else 0o644)


def pinned(root, relative, expected):
    path = root / relative
    require(path.is_file() and not path.is_symlink() and git_blob(path.read_bytes()) == expected,
            'EXACT_REVIEWED_GIT_SOURCE_REQUIRED')
    return path


def verified_inputs(root=ROOT):
    root = Path(root)
    hashes, paths = {}, {}
    for name, expected in ARCHIVE_GIT_PINS.items():
        path = pinned(root, ARCHIVE + '/' + name, expected)
        paths[name] = path
        hashes[ARCHIVE + '/' + name] = sha(path.read_bytes())
    for name, expected in PACKAGE_GIT_PINS.items():
        path = pinned(root, PACKAGE + '/' + name, expected)
        hashes[PACKAGE + '/' + name] = sha(path.read_bytes())
    review = json.loads((root / PACKAGE / 'review-input.json').read_bytes())
    require(review.get('schemaVersion') == 1 and review.get('expected', {}).get('beforeFunctions') == 797
            and review['expected'].get('afterFunctions') == 812
            and review['expected'].get('beforeRelations') == review['expected'].get('afterRelations') == 170
            and review['expected'].get('changedFunctions') == 27 and review['expected'].get('newFunctions') == 15
            and review.get('sqlGitBlobs') == {name: PACKAGE_GIT_PINS[name] for name in SQL_FILES},
            'REVIEWED_PACKAGE_SHAPE_CHANGED')
    require(hashes[ARCHIVE + '/isolated-candidate-application.sql'] == BASELINE_SQL
            and hashes[ARCHIVE + '/candidate-object-provenance.json'] == BASELINE_PROVENANCE,
            'QUALIFIED797_SHA256_CHANGED')
    fixed = {
        'scripts/bootstrap/generate.py': '5884cad8097c10b7335f47a59ad4574febd89073',
        'scripts/bootstrap/test_generate.py': '578a26de8e87f1e16c4e2f72e7e1430efa6acab3',
        SCOPED + '/proofs/qualification.json': '6ba835d24cc0f72055d725db0ddd0d431ecb6844',
        SCOPED + '/proofs/agreement-content-runtime.json': 'd475137c959a11adf65a89a450400818bbd85f92',
        SCOPED + '/source-archive-manifest.json': 'dbc419bbbe2f050b18fe4db3dec8069b5a1ad437',
        'supabase/functions/uskoci-account-closure-worker/retention.ts': 'b018022a7ccaa0ccca3eaaba4b644bd7c4a60890',
        'scripts/need-retention-storage-edge.test.cjs': 'b3c6d4108f9b59e0968c435e1b1bd44ee91d1da0',
        'src/contracts/retentionPolicy.ts': 'a3f4d9169296742475e5641830211a90d4363d48',
        'src/data/retentionPolicyClientService.ts': '05806c11569dff69cce87357abfaf80b5dcfff31',
        'scripts/need-retention-client.test.cjs': '2ce3d706a77fd2f3c230870b9f35f08506dc2dc9',
    }
    for relative, expected in fixed.items():
        hashes[relative] = sha(pinned(root, relative, expected).read_bytes())
    scoped = json.loads((root / SCOPED / 'proofs/qualification.json').read_bytes())
    scoped_behavior = json.loads((root / SCOPED / 'proofs/agreement-content-runtime.json').read_bytes())
    require(scoped.get('status') == 'AGREEMENT_CONTENT_SQL_CLIENT_EDGE_TYPESCRIPT_PASS_NOT_NATIVE_OR_HOSTED'
            and scoped.get('sourceSha') == '8519b5af052011f11a08b28c0489614a2e7adeba'
            and str(scoped.get('runId')) == '49219749468'
            and scoped.get('nativeExecutedByThisJob') is False
            and scoped.get('hostedExecuted') is False
            and all(scoped.get('steps', {}).get(name) == 'success' for name in
                    ('admission', 'dependencies', 'sql_tests', 'client_tests', 'edge_tests',
                     'retention_contract_tests', 'typescript', 'strict_check'))
            and scoped.get('runtimeProofSha256') == hashes[SCOPED + '/proofs/agreement-content-runtime.json']
            and scoped_behavior.get('status') == 'PASS'
            and tuple(row['name'] for row in scoped_behavior.get('cases', [])) == SEMANTIC_CASES
            and all(row.get('status') == 'PASS' for row in scoped_behavior['cases']),
            'ACTUAL_SCOPED_PASS_REQUIRED')
    baseline_receipt = json.loads(paths['candidate-sql-rehearsal.json'].read_bytes())
    for relative in (CAPTURE, RETENTION, PROFILE, R10):
        actual = sha((root / relative).read_bytes())
        require(actual == baseline_receipt.get('packageHashes', {}).get(relative),
                'QUALIFIED_COMMON_SOURCE_CHANGED')
        hashes[relative] = actual
    for relative in (
        WI70 + '/harness.py', WI70 + '/session-helpers.sql',
        PACKAGE + '/native-rehearsal/harness.py',
        PACKAGE + '/native-rehearsal/local-http-agreement-retention.cjs',
        'scripts/lab/fresh-install-20261211/run.py',
        'scripts/lab/fresh-install-20261211/docker_psql.py',
        'scripts/lab/fresh-install-20261211/rehearsal-cohort.cjs',
        'scripts/lab/final-runtime-20261211/lifecycle/local-http-media.cjs',
        'scripts/lab/final-runtime-20261211/lifecycle/local-http-export.cjs',
        'scripts/lab/need-retention-20261213/fixtures/derive-catalog.cjs',
        'scripts/lab/need-retention-20261213/fixtures/database.cjs',
        'scripts/lab/need-retention-20261213/fixtures/catalog-projector.cjs',
        'scripts/lab/need-retention-20261213/fixtures/policy.sql',
        'scripts/lab/need-retention-20261213/fixtures/scenario-setup.sql',
        'scripts/lab/legal-consent-retention-20261213/fixture.cjs',
    ):
        path = root / relative
        require(path.is_file() and not path.is_symlink(), 'SOURCE_DEPENDENCY_REQUIRED')
        hashes[relative] = sha(path.read_bytes())
    return {'review': review, 'packageHashes': hashes, 'sources': paths}


def qualified_baseline(root=ROOT):
    inputs = verified_inputs(root)
    paths = inputs['sources']
    read = lambda name: json.loads(paths[name].read_bytes())
    manifest, coverage, qualification = (read(name) for name in (
        'candidate-object-provenance.json', 'candidate-generation-coverage.json', 'qualification.json'))
    require(qualification.get('status') == 'ISOLATED_R10_FOLLOWUP_CANDIDATE_SQL_HTTP_AUTH_PASS'
            and qualification.get('scenario') == 'r10-followup-candidate'
            and qualification.get('sourceSha') == BASELINE_SOURCE and qualification.get('scope') == SCOPE
            and qualification.get('sourceSqlSha256') == BASELINE_SQL
            and qualification.get('captureSha256') == manifest.get('input_capture_sha256')
            and qualification.get('applicationCatalogAfterHttp') == 'NORMALIZED_OBJECT_PARITY_PASS'
            and qualification.get('applicationCatalogAfterAuth') == 'NORMALIZED_OBJECT_PARITY_PASS',
            'QUALIFIED797_SQL_HTTP_AUTH_REQUIRED')
    require(manifest.get('unit') == 'R01_BOOTSTRAP_OBJECT_PROVENANCE'
            and manifest.get('qualification_scope') == SCOPE and manifest.get('sql_sha256') == BASELINE_SQL
            and manifest['sections']['function_inventory']['row_count'] == 797
            and manifest['sections']['application_relations']['row_count'] == 170
            and coverage.get('input_capture_sha256') == manifest['input_capture_sha256']
            and coverage.get('output_sql_sha256') == BASELINE_SQL
            and not coverage['publication_risks']['blocking'], 'QUALIFIED797_PROVENANCE_REQUIRED')
    parity, receipt, reference, buckets, runtime = (read(name) for name in (
        'candidate-post-commit-parity.json', 'candidate-sql-rehearsal.json',
        'candidate-reference-manifest.json', 'candidate-buckets.json', 'candidate-current-runtime-readback.json'))
    require(parity.get('status') == 'PASS' and parity.get('scope') == SCOPE
            and parity.get('sourceSha') == BASELINE_SOURCE
            and parity.get('actualSha256') == parity.get('expectedSha256')
            and not parity.get('changedTopLevelKeys')
            and re.fullmatch('[a-f0-9]{64}', parity.get('actualSha256', '')),
            'QUALIFIED797_POST_COMMIT_PARITY_REQUIRED')
    for name in ('application-parity-after-http.json', 'application-parity-after-auth.json'):
        proof = read(name)
        require(proof.get('status') == 'PASS' and proof.get('compared') == list(PARITY_FIELDS)
                and proof.get('differences') == [], 'QUALIFIED797_LIFECYCLE_PARITY_REQUIRED')
    require(receipt.get('status') == 'ISOLATED_NATIVE_R10_FOLLOWUP_REHEARSAL_PASS'
            and receipt.get('scope') == SCOPE and receipt.get('sourceSha') == BASELINE_SOURCE
            and receipt.get('expectedFunctionCount') == receipt.get('actualFunctionCount') == 797
            and receipt.get('expectedRelationCount') == 170 and receipt.get('semanticCases') == 13,
            'QUALIFIED797_REPLAY_RECEIPT_REQUIRED')
    require(reference.get('schemaVersion') == 'USKOCI_CURRENT_REFERENCE_SEED_V1'
            and reference.get('captureSha256') == manifest['input_capture_sha256']
            and reference.get('sqlSha256') == inputs['packageHashes'][ARCHIVE + '/isolated-candidate-reference.sql']
            and reference.get('counts', {}).get('closure_dataset_catalog_v5') == 15
            and reference.get('closureRelations') == 127
            and reference.get('retentionSuccessor', {}).get('manifestSha256') == inputs['packageHashes'][RETENTION],
            'QUALIFIED797_REFERENCE_REQUIRED')
    require(buckets.get('status') == 'PASS' and buckets.get('buckets') == receipt.get('finalStorageBuckets')
            and runtime.get('retentionAiSourceReady') is False and runtime.get('bindingsUnbound') is True
            and all(runtime.get(key) == receipt.get('finalReadback', {}).get(key)
                    for key in ('schemaDigest', 'sourceDigest', 'erasureDigest')),
            'QUALIFIED797_CLOSED_RUNTIME_REQUIRED')
    qualified = {
        'runId': BASELINE_RUN, 'sourceSha': BASELINE_SOURCE,
        'qualificationSha256': inputs['packageHashes'][ARCHIVE + '/qualification.json'],
        'qualificationPath': ARCHIVE + '/qualification.json',
        'captureSha256': manifest['input_capture_sha256'], 'sourceSqlSha256': BASELINE_SQL,
        'manifestSha256': BASELINE_PROVENANCE, 'status': qualification['status'],
        'applicationRoutines': 797, 'applicationFunctions': 796, 'applicationProcedures': 1,
        'applicationRelations': 170,
        'sourcePurpose': 'QUALIFIED_NATIVE_797_PREIMAGE_NOT_CURRENT_HOSTED_LAB'}
    return {**inputs, 'manifest': manifest, 'coverage': coverage, 'qualification': qualified,
        'sqlPath': paths['isolated-candidate-application.sql'],
        'referencePath': paths['isolated-candidate-reference.sql'],
        'referenceManifest': reference, 'buckets': buckets['buckets'],
        'runtime': {key: value for key, value in runtime.items() if key not in ('digestComparison', 'qualification')}}


def validate_installed(installed, installed_manifest, baseline):
    require(all(installed_manifest.get(key) == baseline['manifest'].get(key) for key in PARITY_FIELDS),
            'INSTALLED797_PARITY_REQUIRED')
    require(installed.get('unit') == 'R01_BOOTSTRAP_METADATA_ONLY' and installed.get('format_version') == 3
            and installed.get('server_version_num', 0) // 10000 == 17
            and installed.get('transaction_read_only') == 'on' and installed.get('database_name') == 'postgres',
            'REAL_PG17_CAPTURE_REQUIRED')
    bootstrap = str(ROOT / 'scripts/bootstrap')
    if bootstrap not in sys.path:
        sys.path.insert(0, bootstrap)
    generator = load_module('agreement_native_baseline_generator', Path(bootstrap) / 'generate.py')
    with tempfile.TemporaryDirectory(prefix='uskoci-agreement-baseline-') as directory:
        path = Path(directory) / 'capture.json'
        path.write_bytes(canonical({'data': installed}).encode('utf-8'))
        path.chmod(0o600)
        try:
            _, observed, _ = generator.build(path, sha(path.read_bytes()), qualification_scope=SCOPE)
        except Exception as error:
            raise Refused('R10_AGREEMENT_NATIVE_CAPTURE_REBUILD_REFUSED') from error
    require(all(observed.get(key) == baseline['manifest'].get(key) for key in PARITY_FIELDS),
            'BASELINE_CAPTURE_PARITY_MISMATCH')


def owned_namespace(runner):
    ownership = previous().assert_owned_runner(runner)
    transport = load_module('agreement_owned_docker_psql', ROOT / 'scripts/lab/fresh-install-20261211/docker_psql.py')
    config = json.loads((Path(runner.private) / 'docker-psql.json').read_bytes())
    selected = json.loads(transport.docker_output(config, [
        'inspect', '--format', '{"Id":{{json .Id}},"Pid":{{json .State.Pid}},"Running":{{json .State.Running}}}',
        config['containerId']]))
    require(selected.get('Id') == config['containerId'] and selected.get('Running') is True
            and type(selected.get('Pid')) is int and selected['Pid'] > 0, 'OWNED_CONTAINER_PID_REQUIRED')
    sudo = shutil.which('sudo', path=runner.env.get('PATH'))
    nsenter = shutil.which('nsenter', path=runner.env.get('PATH'))
    node = shutil.which('node', path=runner.env.get('PATH'))
    readlink = shutil.which('readlink', path=runner.env.get('PATH'))
    require(all((sudo, nsenter, node, readlink)), 'OWNED_NATIVE_EXECUTABLES_REQUIRED')
    namespace = runner.command('agreement-native-namespace-readback',
        [sudo, '-n', readlink, '/proc/' + str(selected['Pid']) + '/ns/net'], timeout=30).strip()
    require(re.fullmatch(r'net:\[\d+\]', namespace), 'OWNED_NETWORK_NAMESPACE_REQUIRED')
    return {'ownership': ownership, 'config': config, 'pid': selected['Pid'], 'networkNamespace': namespace,
            'sudo': str(Path(sudo).resolve()), 'nsenter': str(Path(nsenter).resolve()),
            'node': str(Path(node).resolve())}


def descriptor(runner, namespace):
    identity = runner.json_query('agreement-native-server-identity', """BEGIN READ ONLY;
SET LOCAL timezone='UTC';
SELECT jsonb_build_object('serverVersionNum',current_setting('server_version_num')::integer,
'postmasterStartedAtText',pg_postmaster_start_time()::text); ROLLBACK;""")
    require(identity.get('serverVersionNum', 0) // 10000 == 17
            and re.fullmatch(r'\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(?:\.\d{1,6})?\+00',
                             identity.get('postmasterStartedAtText', '')), 'OWNED_PG17_IDENTITY_REQUIRED')
    config = namespace['config']
    value = {'schemaVersion': 'USKOCI_AGREEMENT_NATIVE_DB_V1',
        'databaseUrl': runner.runtime['databaseUrl'], 'sourceSha': runner.source_sha,
        'stackId': runner.owner['stackId'], 'containerId': config['containerId'],
        'daemonId': config['daemonId'], 'ownerFile': str(Path(runner.private) / 'owner.json'),
        'dockerConfigFile': str(Path(runner.private) / 'docker-psql.json'),
        'internalHost': '127.0.0.1', 'internalPort': 5432,
        'networkNamespace': namespace['networkNamespace'], **identity}
    output = Path(runner.private) / 'agreement-native-db.json'
    write_json(output, value, True)
    return output


def launch_node(runner, name, arguments, extra_env, namespace, db_descriptor, timeout=300):
    current = owned_namespace(runner)
    require(all(current[key] == namespace[key] for key in ('pid', 'networkNamespace'))
            and current['config'] == namespace['config'], 'OWNED_NAMESPACE_CHANGED_BEFORE_NODE')
    child_env = {'PATH': runner.env.get('PATH', '/usr/bin:/bin'), 'LANG': 'C.UTF-8',
        'GITHUB_SHA': runner.source_sha, 'USKOCI_AGREEMENT_NATIVE_DB_DESCRIPTOR': str(db_descriptor)}
    require(set(extra_env) <= {'USKOCI_AGREEMENT_CONTENT_PROOF', 'USKOCI_AGREEMENT_NATIVE_PHASE_INPUT'},
            'NATIVE_CHILD_ENVIRONMENT_CHANGED')
    child_env.update({key: str(value) for key, value in extra_env.items()})
    args = [namespace['sudo'], '-n', namespace['nsenter'], '--target', str(namespace['pid']),
        '--net', '--setuid', str(os.getuid()), '--setgid', str(os.getgid()), '--', '/usr/bin/env', '-i']
    args.extend(key + '=' + value for key, value in child_env.items())
    args.extend([namespace['node'], *map(str, arguments)])
    try:
        return runner.command(name, args, env={'PATH': child_env['PATH'], 'LANG': 'C.UTF-8'}, timeout=timeout)
    except Exception:
        # Runner.command already redacts this public artifact. Print it only
        # after the same additional secret admission used for original TAP.
        failure = Path(runner.proofs) / (name + '-failure.json')
        if failure.is_file():
            diagnostic = text(failure)
            if public_output_safe(runner, diagnostic):
                print('NATIVE_STAGE_FAILURE ' + diagnostic, flush=True)
        raise
    finally:
        after = owned_namespace(runner)
        require(all(after[key] == namespace[key] for key in ('pid', 'networkNamespace'))
                and after['config'] == namespace['config'], 'OWNED_NAMESPACE_CHANGED_AFTER_NODE')


def public_output_safe(runner, value):
    return (not any(secret in value for secret in runner.secrets if isinstance(secret, str) and len(secret) > 5)
            and re.search(r'(?:gh[pousr]_|github_pat_|sb_secret_|sbp_|-----BEGIN [A-Z ]*PRIVATE KEY|'
                          r'\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)', value) is None)


def public_tap(runner, name, stdout, count):
    # Preserve and print original safe TAP before admission, including failure.
    require(public_output_safe(runner, stdout), 'PUBLIC_TAP_SECRET_SCAN_REFUSED')
    (Path(runner.proofs) / (name + '.tap')).write_text(stdout, encoding='utf-8')
    print('ORIGINAL_NATIVE_TAP_BEGIN ' + name, flush=True)
    print(stdout, end='' if stdout.endswith('\n') else '\n', flush=True)
    print('ORIGINAL_NATIVE_TAP_END ' + name, flush=True)
    expected = {'tests': count, 'pass': count, 'fail': 0, 'cancelled': 0, 'skipped': 0, 'todo': 0}
    actual = {}
    for key in expected:
        values = re.findall(r'^# ' + key + r' (\d+)\s*$', stdout, re.M)
        require(len(values) == 1, 'EXACT_NATIVE_TAP_COUNTERS_REQUIRED')
        actual[key] = int(values[0])
    require(actual == expected, 'NATIVE_BUSINESS_TAP_NOT_PASS')
    return actual


def qualify_semantics(runner, namespace, db_descriptor):
    proof_path = Path(runner.proofs) / 'agreement-content-native-behavior.json'
    name = 'agreement-content-native-behavior'
    try:
        stdout = launch_node(runner, name,
            ['--test', '--test-reporter=tap', ROOT / PACKAGE / 'behavior.test.cjs'],
            {'USKOCI_AGREEMENT_CONTENT_PROOF': proof_path}, namespace, db_descriptor, timeout=600)
    except Exception:
        failed = Path(runner.private) / (name + '.stdout')
        if failed.is_file():
            try:
                public_tap(runner, name, text(failed), len(SEMANTIC_CASES))
            except Refused:
                pass
        raise
    counters = public_tap(runner, name, stdout, len(SEMANTIC_CASES))
    require(proof_path.is_file(), 'ORIGINAL_NATIVE_BEHAVIOR_PROOF_REQUIRED')
    proof = json.loads(proof_path.read_bytes())
    native = proof.get('nativeDatabase', {})
    require(proof.get('status') == 'PASS' and proof.get('sourceSha') == runner.source_sha
            and proof.get('nativeExecuted') is True and proof.get('engine') == 'PostgreSQL 17 (native)'
            and proof.get('hostedCalls') == 0 and proof.get('noHostedCalls') is True
            and proof.get('sourceReady') is False
            and tuple(row.get('name') for row in proof.get('cases', [])) == SEMANTIC_CASES
            and all(row.get('status') == 'PASS' for row in proof['cases'])
            and proof.get('before', {}).get('functions') == 797
            and proof.get('after', {}).get('functions') == 812
            and proof.get('rollback', {}).get('functions') == 797
            and proof['rollback'].get('fullCatalogRestored') is True
            and all(proof[key].get('relations') == 170 for key in ('before', 'after', 'rollback'))
            and native.get('sourceSha') == runner.source_sha and native.get('stackId') == runner.owner['stackId']
            and native.get('networkNamespace') == namespace['networkNamespace']
            and native.get('containerId') == namespace['config']['containerId']
            and native.get('singlePersistentClient') is True and native.get('roleIsSuperuser') is False
            and native.get('captureSearchPath') == 'pg_catalog'
            and native.get('serverVersionNum', 0) // 10000 == 17,
            'NATIVE_TEN_CASES_OR_RESTORATION_REQUIRED')
    context = proof.get('nativeStorageMetadataContext', {})
    expected_context = {
        'schemaVersion': 'USKOCI_NATIVE_STORAGE_METADATA_CONTEXT_V1', 'storageVersion': '1.106.5',
        'upstreamCommit': '790c44ae050de273bd01a28822396d19e7cbb79b',
        'guardMigrationGitBlob': '15119ffe63c55a398482ade2bd0bd28091003ef6',
        'backendScopeGitBlob': '11f148240973279ba79970dee5e54f7fcb7b7374',
        'originalGuardVerified': True, 'originalTriggerEnabled': True,
        'setting': 'storage.allow_delete_query', 'admittedValue': 'true',
        'transactionLocal': True, 'savepointBounded': True, 'roleChanged': False,
        'triggersDisabled': False, 'metadataOnly': True, 'physicalStorageClaim': False,
        'unsetAndEmptyBothDeny': True}
    require(all(context.get(key) == value for key, value in expected_context.items())
            and all(re.fullmatch('[a-f0-9]{64}', context.get(key, '')) for key in
                    ('guardDefinitionSha256', 'triggerDefinitionSha256'))
            and all(type(context.get(key)) is int for key in
                    ('contextEntries', 'completedDeletes', 'rejectedDeletes', 'scopeRestorations'))
            and context['completedDeletes'] > 0 and context['rejectedDeletes'] >= 1
            and context['contextEntries'] == context['scopeRestorations']
                == context['completedDeletes'] + context['rejectedDeletes']
            and proof['cases'][7].get('nativePlatformDeleteDenied') is True,
            'EXACT_NATIVE_STORAGE_METADATA_CONTEXT_AND_RESTORATION_REQUIRED')
    # Exercise the existing client decoders against this run's four native RPC
    # pages and its original restored V4 status, not the prior PG18 proof.
    client_name = 'agreement-native-client-projections'
    client_stdout = runner.command(client_name, [namespace['node'], '--test', '--test-reporter=tap',
        str(ROOT / PACKAGE / 'client-projections.cjs')],
        env={**runner.env, 'USKOCI_AGREEMENT_PROJECTIONS_PROOF': str(proof_path)}, timeout=180)
    client_counters = public_tap(runner, client_name, client_stdout, 3)
    write_json(Path(runner.proofs) / 'agreement-native-semantic-summary.json',
        {'status': 'PASS', 'sourceSha': runner.source_sha, 'stackId': runner.owner['stackId'],
         'business': counters, 'originalRpcClient': client_counters,
         'businessProofSha256': sha(proof_path.read_bytes()),
         'sameTenBusinessScenarios': True, 'businessExpectationsUnchanged': True,
         'nativeStorageMetadataContext': context, 'hostedCalls': 0})
    return proof


def phase_receipt(row, buckets):
    name = row.get('phase')
    count = 797 if name in (PHASES[0], PHASES[2]) else 812
    require(name in PHASES and row.get('scope') == SCOPE
            and row.get('applicationRoutines') == count and row.get('applicationFunctions') == count - 1
            and row.get('applicationProcedures') == 1 and row.get('applicationRelations') == 170
            and row.get('readiness') is False and row.get('bindingsUnbound') is True
            and row.get('checkFunctionBodies') == 'on'
            and all(re.fullmatch('[a-f0-9]{64}', row.get(key, '')) for key in
                    ('metadataSha256', 'functionDefinitionsSha256', 'physicalSha256'))
            and set(row.get('seals', {})) == {'source_digest', 'schema_digest', 'erasure_digest', 'export_projection_digest'}
            and all(re.fullmatch('[a-f0-9]{64}', value) for value in row['seals'].values())
            and row.get('buckets') == buckets, 'PHASE_CONTRACT_MISMATCH')
    return row


def validate_physical_replay(phase_proof, phases):
    replay = phase_proof.get('physicalReplay', {})
    expected = {
        'schemaVersion': 'USKOCI_NATIVE_PG17_ATTRIBUTE_VERSION_REPLAY_V1', 'status': 'PASS',
        'postgresVersionNum': 170012, 'upstreamCommit': '702b3dc86d35bcc08c8e23cffa3c4d9fe9d32c85',
        'normalization': 'ONLY_PG_ATTVER_IN_FOUR_REVIEWED_ADDED_COLUMNS',
        'normalizedEncoding': 'SHA256_CANONICAL_JSON_SORTED_KEYS_UTF8_ARRAY_ORDER_PRESERVED',
        'rawPhysicalEncoding': 'SHA256_POSTGRES_JSONB_TEXT_UTF8',
        'rawPhysicalExact': False, 'baselineColumnsAbsent': True, 'originalPhysicalAttributesExact': True,
        'allOtherPhysicalFieldsExact': True, 'allowedDifferenceCount': 4}
    require(all(replay.get(key) == value for key, value in expected.items())
            and phase_proof.get('nativeDatabase', {}).get('serverVersionNum') == 170012,
            'PINNED_PG17_ATTRIBUTE_VERSION_REPLAY_REQUIRED')
    for key in ('rawForwardPhysicalSha256', 'rawReplayPhysicalSha256',
                'normalizedForwardPhysicalSha256', 'normalizedReplayPhysicalSha256'):
        require(re.fullmatch('[a-f0-9]{64}', replay.get(key, '')) is not None, 'PHYSICAL_REPLAY_HASH_REQUIRED')
    require(replay['rawForwardPhysicalSha256'] == phases[1]['physicalSha256']
            and replay['rawReplayPhysicalSha256'] == phases[3]['physicalSha256']
            and replay['rawForwardPhysicalSha256'] != replay['rawReplayPhysicalSha256']
            and replay['normalizedForwardPhysicalSha256'] == replay['normalizedReplayPhysicalSha256'],
            'RAW_AND_BOUNDED_PHYSICAL_REPLAY_HASH_CONTRACT')
    columns = replay.get('columns', [])
    identities = [('private.retention_jobs', 'agreement_id', 22, 2950),
                  ('private.retention_jobs', 'group_id', 23, 2950),
                  ('public.agreement_execution', 'cancelled_at', 12, 1184),
                  ('public.agreement_execution', 'cancelled_at_source', 13, 25)]
    require([(x.get('relation'), x.get('column'), x.get('attnum'), x.get('typeOid')) for x in columns]
            == identities, 'EXACT_FOUR_REVIEWED_PHYSICAL_COLUMNS_REQUIRED')
    diagnostic = phase_proof.get('physicalDifference', {})
    require(diagnostic.get('schemaVersion') == 'USKOCI_NATIVE_PHYSICAL_DIFFERENCE_V1'
            and diagnostic.get('scope') == 'APPLICATION_PG_ATTRIBUTE_METADATA_ONLY'
            and diagnostic.get('leftPhase') == PHASES[1] and diagnostic.get('rightPhase') == PHASES[3]
            and diagnostic.get('leftPhysicalSha256') == phases[1]['physicalSha256']
            and diagnostic.get('rightPhysicalSha256') == phases[3]['physicalSha256']
            and diagnostic.get('leftRelationCount') == diagnostic.get('rightRelationCount') == 170
            and diagnostic.get('changedRelationCount') == 2 and diagnostic.get('differenceCount') == 4
            and len(diagnostic.get('differences', [])) == 4, 'EXACT_ORIGINAL_PHYSICAL_DIFFERENCE_REQUIRED')
    for column, observed in zip(columns, diagnostic['differences']):
        versions = []
        for key in ('forwardVersionDecimal', 'replayVersionDecimal'):
            value = column.get(key, '')
            require(isinstance(value, str) and re.fullmatch('[1-9][0-9]{0,19}', value) is not None
                    and 0 < int(value) <= 2**64 - 1, 'CANONICAL_UINT64_ATTRIBUTE_VERSION_REQUIRED')
            versions.append(int(value))
        require(versions[1] > versions[0], 'ATTRIBUTE_VERSION_MUST_ADVANCE')
        require(all(re.fullmatch('[a-f0-9]{64}', column.get(key, '')) for key in
                    ('forwardAttoptionsSha256', 'replayAttoptionsSha256', 'otherAttoptionsSha256')),
                'ORIGINAL_ATTRIBUTE_OPTION_HASHES_REQUIRED')
        require(observed.get('relation') == column['relation'] and observed.get('attnum') == column['attnum']
                and observed.get('field') == 'attoptions', 'UNREVIEWED_PHYSICAL_DIFFERENCE')
        sides = [observed.get('before', {}), observed.get('after', {})]
        require(sides[0].get('optionCount') == sides[1].get('optionCount')
                and type(sides[0].get('optionCount')) is int and sides[0]['optionCount'] >= 1,
                'ATTRIBUTE_OPTION_CARDINALITY_CHANGED')
        for side, number, decimal, hash_key in zip(sides, versions,
                (column['forwardVersionDecimal'], column['replayVersionDecimal']),
                ('forwardAttoptionsSha256', 'replayAttoptionsSha256')):
            require(side.get('present') is True and side.get('valueType') == 'array'
                    and side.get('encoding') == 'JSON.stringify UTF8'
                    and side.get('sha256') == column[hash_key]
                    and side.get('otherOptionCount') == side['optionCount'] - 1
                    and side.get('reservedAttributeVersions') == [{'option': 'pg_attver', 'decimal': decimal,
                        'walLsnHex': format(number >> 32, 'X') + '/' + format(number & 0xffffffff, 'X')}],
                    'ORIGINAL_RESERVED_ATTRIBUTE_VERSION_DIAGNOSTIC_MISMATCH')
        if sides[0]['otherOptionCount'] == 0:
            require(column['otherAttoptionsSha256'] == sha(b'[]'), 'EMPTY_OTHER_ATTRIBUTE_OPTIONS_HASH_MISMATCH')
    return replay


def expected_states(installed):
    require(_EXPECTED is not None and normalize_capture(installed) == _EXPECTED['AGREEMENT_BASELINE797'],
            'REAL_ADMITTED_POSTIMAGE_REQUIRED')
    return _EXPECTED


def qualify_candidate(runner, installed, installed_manifest):
    global _EXPECTED
    require(runner.scenario == SCENARIO, 'SCENARIO_REQUIRED')
    inputs, baseline = verified_inputs(), qualified_baseline()
    validate_installed(installed, installed_manifest, baseline)
    namespace = owned_namespace(runner)
    db_descriptor = descriptor(runner, namespace)
    behavior = qualify_semantics(runner, namespace, db_descriptor)
    restored = runner.json_query('agreement-after-business-797-capture', text(ROOT / CAPTURE))
    require(normalize_capture(restored) == normalize_capture(installed), 'BUSINESS_DID_NOT_RESTORE797')
    helper = text(HERE / 'session-helpers.sql')
    helper = previous().exact_replace(helper, '__CAPTURE_QUERY__', previous().capture_query(text(ROOT / CAPTURE)))
    helper = previous().exact_replace(helper, '__NORMALIZE_FIELDS__',
                                     ','.join(previous().quote(key) for key in previous().OBSERVATION_FIELDS))
    helper_path = Path(runner.private) / 'agreement-native-session.sql'
    helper_path.write_text(helper, encoding='utf-8')
    helper_path.chmod(0o600)
    baseline_path = Path(runner.private) / 'agreement-native-baseline.json'
    write_json(baseline_path, normalize_capture(installed), True)
    expected_path = Path(runner.private) / 'agreement-native-expected812.json'
    proof_path = Path(runner.proofs) / 'agreement-native-phases.json'
    phase_input = {'schemaVersion': 'USKOCI_AGREEMENT_NATIVE_PHASE_INPUT_V1',
        'sourceSha': runner.source_sha, 'stackId': runner.owner['stackId'],
        'baselineCapturePath': str(baseline_path), 'helpersSqlPath': str(helper_path),
        'expectedCapturePath': str(expected_path), 'proofPath': str(proof_path),
        'pythonExecutable': str(Path(sys.executable).resolve()), 'buckets': baseline['buckets']}
    input_path = Path(runner.private) / 'agreement-native-phase-input.json'
    write_json(input_path, phase_input, True)
    launch_node(runner, 'agreement-native-four-phase', [HERE / 'phase-run.cjs'],
                {'USKOCI_AGREEMENT_NATIVE_PHASE_INPUT': input_path}, namespace, db_descriptor, timeout=600)
    require(proof_path.is_file() and expected_path.is_file(), 'ORIGINAL_PHASE_EVIDENCE_REQUIRED')
    phase_proof = json.loads(proof_path.read_bytes())
    require(phase_proof.get('schemaVersion') == 'USKOCI_AGREEMENT_NATIVE_FOUR_PHASE_EXECUTION_V2'
            and phase_proof.get('status') == 'PASS' and phase_proof.get('committed') is True
            and phase_proof.get('sourceSha') == runner.source_sha
            and phase_proof.get('stackId') == runner.owner['stackId']
            and phase_proof.get('savepointPreimageRestored') is True
            and 'forwardReplayExact' not in phase_proof
            and phase_proof.get('forwardReplayCatalogExact') is True
            and phase_proof.get('forwardReplayPhysicalValidated') is True
            and phase_proof.get('nativeDatabase', {}).get('captureSearchPath') == 'pg_catalog',
            'FOUR_PHASE_EXECUTION_NOT_PASS')
    phases = [phase_receipt(row, baseline['buckets']) for row in phase_proof.get('phases', [])]
    require(tuple(row['phase'] for row in phases) == PHASES, 'EXACT_FOUR_PHASE_SEQUENCE_REQUIRED')
    for a, b in ((0, 2), (1, 3)):
        require(all(phases[a][key] == phases[b][key] for key in
                ('metadataSha256', 'functionDefinitionsSha256', 'catalogSectionSha256', 'seals')),
                'EXACT_LOGICAL_SAVEPOINT_OR_REPLAY_MISMATCH')
    require(phases[0]['physicalSha256'] == phases[2]['physicalSha256'],
            'RAW_EXACT797_SAVEPOINT_PHYSICAL_RESTORE_REQUIRED')
    physical_replay = validate_physical_replay(phase_proof, phases)
    expected = normalize_capture(json.loads(expected_path.read_bytes()))
    sources = {name: text(ROOT / PACKAGE / name) for name in SQL_FILES}
    delta = contract().admit_forward(installed, expected, inputs['review'], sources)
    require(delta == phase_proof.get('reviewedDelta'), 'PRE_COMMIT_REVIEWED_DELTA_CHANGED')
    committed = runner.json_query('agreement-native-post-commit-capture', text(ROOT / CAPTURE))
    require(normalize_capture(committed) == expected, 'INDEPENDENT_POST_COMMIT_CAPTURE_MISMATCH')
    _EXPECTED = {'AGREEMENT_BASELINE797': normalize_capture(installed), 'AGREEMENT_AFTER812': expected}
    final = runner.json_query('agreement-native-final-runtime',
        text(ROOT / 'scripts/lab/fresh-install-20261211/source/current-runtime-readback.sql'))
    require(final.get('retentionAiSourceReady') is False and final.get('bindingsUnbound') is True
            and all(final.get(key) == phases[-1]['seals'][name] for key, name in (
                ('sourceDigest', 'source_digest'), ('schemaDigest', 'schema_digest'),
                ('erasureDigest', 'erasure_digest'))), 'FINAL812_RUNTIME_NOT_CLOSED')
    require(verified_inputs()['packageHashes'] == inputs['packageHashes'], 'SOURCE_CHANGED_DURING_EXECUTION')
    return {
        'status': STATUS, 'scope': SCOPE, 'scenario': SCENARIO, 'sourceSha': runner.source_sha,
        'ownedDatabase': namespace['ownership'], 'nativeTransport': phase_proof['nativeDatabase'],
        'packageHashes': inputs['packageHashes'], 'qualifiedBaseline': baseline['qualification'],
        'qualified797Preimage': baseline['qualification'],
        'freshInstall': 'QUALIFIED797_ARCHIVE_INSTALL_THEN_REVIEWED812_REPLAY',
        'phases': phases, 'reviewedDelta': delta, 'physicalReplay': physical_replay,
        'fourPhaseRehearsal': {'schemaVersion': 'USKOCI_AGREEMENT_NATIVE_FOUR_PHASE_V2',
            'phases': list(PHASES), 'savepointPreimageRestored': True,
            'forwardReplayCatalogExact': True, 'forwardReplayPhysicalValidated': True,
            'rawForwardReplayPhysicalExact': False, 'committedPostimageCaptured': True},
        'expectedFunctionCount': 812, 'actualFunctionCount': 812,
        'censusKind': 'APPLICATION_ROUTINES_INCLUDING_ONE_PROCEDURE',
        'expectedRoutineCount': 812, 'actualRoutineCount': 812,
        'applicationFunctions': 811, 'applicationProcedures': 1, 'expectedRelationCount': 170,
        'finalReadback': final, 'finalStorageBuckets': phases[-1]['buckets'],
        'finalExportProjectionDigest': phases[-1]['seals']['export_projection_digest'],
        'semanticCases': len(behavior['cases']), 'semanticProof': 'agreement-content-native-behavior.json',
        'metadataParity': 'FULL_REVIEWED_NATIVE_DELTA_THEN_EXACT_SAVEPOINT_BOUNDED_PG17_REPLAY_AND_POST_COMMIT_CAPTURE',
        'rollback': 'REAL_SAVEPOINT_RESTORES_ALL797_CATALOG_AND_PHYSICAL_ATTRIBUTES_AND_LOCAL_SEALS',
        'physicalRestore': 'RAW_EXACT797_SAVEPOINT_AND812_REPLAY_WITH_ONLY_FOUR_NEW_COLUMN_PG_ATTVER_ADVANCES',
        'functionValidation': 'ALL42_REVIEWED_BODIES_WITH_BODY_CHECKS_ON',
        'boundaries': {'hostedDeployment': False, 'labSnapshotUpdated': False,
            'readinessAdvanced': False, 'policyActivated': False, 'physicalDevice': False}}
