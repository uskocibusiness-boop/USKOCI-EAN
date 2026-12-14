"""One reviewed812 ->850 rehearsal followed by a genuinely empty850 install.

This is a narrow extension of the existing owned runner. The same three new
business suites use their existing797 fixture bootstrap; no historic812 suite
runs again. The second stack executes only the consolidated final application
SQL, canonical reference seed and the same Storage bucket configuration.
"""
from __future__ import annotations
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
PACKAGE = 'scripts/lab/r10-operational-retention-20261214'
SCENARIO = 'operational-retention-candidate'
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
STATUS = 'ISOLATED_OPERATIONAL_RETENTION_850_CLEAN_INSTALL_SQL_HTTP_AUTH_CONFIG_PASS'
REHEARSAL_STATUS = 'ISOLATED_NATIVE_OPERATIONAL_RETENTION_REHEARSAL_PASS'
CAPTURE = ROOT / 'scripts/bootstrap/capture-metadata.sql'
RETENTION = 'scripts/lab/need-retention-20261213/manifest.json'
PHASE_NAMES = ['OPERATIONAL_BASELINE812', 'OPERATIONAL_FORWARD850',
               'OPERATIONAL_SAVEPOINT_RESTORED812', 'OPERATIONAL_FINAL850']
SEMANTICS = [
  {
    "key": "unfinished",
    "package": "scripts/lab/r10-unfinished-upload-20261214",
    "proofEnv": "USKOCI_UNFINISHED_UPLOAD_PROOF",
    "pre": 812,
    "post": 827,
    "rollback": [
      812,
      797
    ],
    "client": [
      [
        "client-projections.cjs",
        "USKOCI_UNFINISHED_UPLOAD_PROJECTIONS_PROOF",
        2
      ]
    ],
    "names": [
      "exact24h authority, private ACL, closed source and actual V5 status projections",
      "six PROCESSING forms become terminal receipts and fresh keys remain usable",
      "six STAGED forms require positive Storage absence and reject every late producer",
      "finite canonical admission clock preserves younger uploads and every READY form",
      "scoped holds, immutable evidence and shared facts protect only their own upload",
      "blocked policy and unknown Storage outcomes retry without reviving an original command",
      "one hundred protected uploads cannot hide an independent due receipt",
      "pending unfinished Storage work blocks closure until verified minimization",
      "actual active peer closure blocks while a CLOSED peer cannot strand another owner",
      "Need and Agreement cleanup owners cannot steal an unfinished retirement in either order"
    ]
  },
  {
    "key": "agreement-core",
    "package": "scripts/lab/r10-agreement-core-20261214",
    "proofEnv": "USKOCI_AGREEMENT_CORE_PROOF",
    "pre": 827,
    "post": 844,
    "rollback": [
      827,
      812,
      797
    ],
    "client": [
      [
        "client-projections.cjs",
        "USKOCI_AGREEMENT_CORE_PROJECTIONS_PROOF",
        4
      ],
      [
        "application-projections.cjs",
        "USKOCI_AGREEMENT_CORE_PROJECTIONS_PROOF",
        3
      ]
    ],
    "names": [
      "exact three-year authority, full private ACL, closed source and ordinary positive prices",
      "finite current-version COMPLETED clock and UTC calendar anniversary are the only admission",
      "actual complete minimization preserves a live sibling, ratings, receipts and original client projections",
      "concrete holds and live cases protect the shared source without preserving resolved content forever",
      "stale attempts, source drift, policy changes and forged row authority cannot mutate source",
      "one hundred actual row changes resume with a new attempt and retain stable public history",
      "one hundred held parents cannot hide a later independent completed Agreement",
      "MESSAGE and CORE coexist, AF-D22 remains valid and a CLOSED owner remains eligible"
    ]
  },
  {
    "key": "operational",
    "package": "scripts/lab/r10-operational-retention-20261214",
    "proofEnv": "USKOCI_OPERATIONAL_RETENTION_PROOF",
    "pre": 844,
    "post": 850,
    "rollback": [
      844,
      827,
      812,
      797
    ],
    "client": [
      [
        "client-projections.cjs",
        "USKOCI_OPERATIONAL_RETENTION_PROJECTIONS_PROOF",
        2
      ]
    ],
    "names": [
      "exact approved subtype bindings, private ACL and original disabled enabled partial V7 status",
      "server-created thirty-day events expire while real Need and export recovery receipts survive",
      "pending export actions, account holds and active closure preserve their exact technical logs",
      "real terminal push transport is minimized without altering in-app content or allowing a normal resend",
      "expired message single-target receipt keeps its original hash and returns only a terminal replay",
      "real WORKER opportunity producer passes the corrected CHECK while target device deadline and replay fences remain",
      "ninety-day block access history expires without losing current block state command replay or live safety evidence",
      "ninety-day operator access alone may leave immutable history while grants cases and concrete holds remain",
      "a protected old prefix cannot hide a later independent due event and deletion is idempotent"
    ]
  }
]
CONFIG_FILES = ('approved-policy-input.json', 'forward.review.sql', 'manifest.json',
                'preflight.sql', 'readback.sql', 'retire-unused.review.sql')
PRIVATE_DOCUMENTS = ('capture.json', 'cohort.json', 'manifest.json', 'receipt.json',
                     'delta.json', 'phases.json', 'clean-install.json')


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False).encode('utf-8')


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def load_module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def owned_public_database_identity(runner, api):
    # CLI 3.6.0 has a public managed factory password, identical to the
    # role/database name. Defaults.ts 940853120e7d14f01da18ae1bb10eed45863756b
    # and Credentials.ts 391deb478520f1d8775bed3f57a0ffd2aadddcd5 define it;
    # stack-config.ts 501554accb47173e583485413094156f212b3a20 does not
    # pass db.password into the experimental database creation contract.
    # Only this exact identity in this already verified owned Docker transport
    # is public metadata. All custom passwords, API keys and full URLs remain
    # secret; this does not change any role, credential or service connection.
    runtime, owner = runner.runtime or {}, runner.owner or {}
    if not (runner.scenario == SCENARIO
            and runtime.get('schemaVersion') == owner.get('schemaVersion') == api.SCHEMA
            and owner.get('runtime') == 'docker'
            and runtime.get('sourceSha') == owner.get('sourceSha') == runner.source_sha
            and runtime.get('stackId') == owner.get('stackId')
            and isinstance(owner.get('stackId'), str) and bool(owner['stackId'])
            and owner.get('projectRoot') == str(runner.project)
            and owner.get('supabaseHome') == str(runner.home)):
        return None
    database = api.local_url(runtime.get('databaseUrl'), True)
    if api.unquote(database.password) != 'postgres':
        return None
    transport = api.read_json(runner.private / 'docker-psql.json')
    observed = api.read_json(runner.proofs / 'runtime.json')
    if not (transport.get('schemaVersion') == api.docker_psql.SCHEMA
            and transport.get('sourceSha') == observed.get('sourceSha') == runner.source_sha
            and transport.get('stackId') == observed.get('stackId') == owner['stackId']
            and transport.get('containerId') == owner.get('databaseContainerId')
            and re.fullmatch('[a-f0-9]{64}', owner.get('databaseContainerId', '')) is not None
            and transport.get('daemonId') == owner.get('dockerDaemonId')
            and isinstance(owner.get('dockerDaemonId'), str) and bool(owner['dockerDaemonId'])
            and transport.get('externalHost') == database.hostname
            and transport.get('externalPort') == database.port
            and transport.get('stackRoot') == str(runner.home / 'stacks' / owner['stackId'] / 'data')
            and observed.get('runtime') == 'docker' and observed.get('cliVersion') == '3.6.0'):
        return None
    return 'postgres'


def safe_public(runner, raw, api):
    text = raw.decode('utf-8')
    public_identity = (owned_public_database_identity(runner, api)
                       if 'postgres' in runner.secrets and 'postgres' in text else None)
    api.require(not any(secret in text for secret in runner.secrets
                        if isinstance(secret, str) and len(secret) > 5
                        and secret != public_identity),
                'FRESH_OPERATIONAL_PUBLIC_SECRET_REJECTED')
    patterns = (r'\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
                r'\bsb_(?:secret|publishable)_[A-Za-z0-9_-]+',
                r'postgres(?:ql)?://[^\s"\']+', r'https?://[^\s/@]+:[^\s/@]+@',
                r'\$2[aby]\$\d\d\$[./A-Za-z0-9]+')
    api.require(not any(re.search(pattern, text) for pattern in patterns),
                'FRESH_OPERATIONAL_PUBLIC_CREDENTIAL_PATTERN_REJECTED')
    return raw


def publish_existing(runner, path, api):
    path = Path(path)
    try:
        safe_public(runner, path.read_bytes(), api)
    except Exception:
        # A test writes its original proof before the parent can inspect it.
        # Keep a rejected original private instead of uploading secret material.
        private = runner.private / (path.name + '.rejected')
        shutil.move(str(path), private)
        private.chmod(0o600)
        raise
    path.chmod(0o644)


def original_output(runner, stage, public_name, api):
    path = runner.private / (stage + '.stdout')
    if path.exists():
        raw = safe_public(runner, path.read_bytes(), api)
        (runner.proofs / public_name).write_bytes(raw)
        return raw.decode('utf-8')
    return ''


def native_call(runner, stage, arguments, api, env=None, public_name=None):
    try:
        output = runner.agreement_native_node(stage, arguments, env)
    except Exception:
        if public_name:
            original_output(runner, stage, public_name, api)
        failure = runner.proofs / (stage + '-failure.json')
        if failure.exists():
            publish_existing(runner, failure, api)
            print(failure.read_text(), flush=True)
        raise
    if public_name:
        output = original_output(runner, stage, public_name, api)
    return output


def exact_tap(text, count, api):
    values = {}
    for label, value in re.findall(r'^# (tests|pass|fail|cancelled|skipped|todo) ([0-9]+)\s*$', text, re.M):
        api.require(label not in values, 'FRESH_OPERATIONAL_DUPLICATE_TAP_COUNTER')
        values[label] = int(value)
    api.require(values == {'tests': count, 'pass': count, 'fail': 0, 'cancelled': 0, 'skipped': 0, 'todo': 0},
                'FRESH_OPERATIONAL_ORIGINAL_TAP_COUNTS_REQUIRED')
    return values


def input_contract(runner, api):
    program = r"""
const m=require('./scripts/lab/r10-operational-retention-20261214/native-rehearsal/source-inputs.cjs');
const i=m.sourceInputs(),withoutSql=rows=>Object.fromEntries(Object.entries(rows).map(([k,v])=>[k,{sha256:v.sha256,gitBlob:v.gitBlob}]));
process.stdout.write(JSON.stringify({packages:i.packages,ORDER:i.ORDER,sources:withoutSql(i.sources),
 frozenORDER:i.frozenORDER,frozenSources:withoutSql(i.frozenSources),packageHashes:i.packageHashes,
 frozen812:Object.fromEntries(Object.entries(i.frozen812).filter(([k])=>k!=='sql')),
 newRoutines:i.newRoutines,changedRoutines:i.changedRoutines}));
"""
    value = json.loads(runner.command('operational-source-inputs', ['node', '-e', program], timeout=60))
    api.require([p['review']['postimage']['applicationRoutines'] for p in value['packages']] == [827, 844, 850]
                and len(value['ORDER']) == 18 and len(value['frozenORDER']) == 6
                and len(value['newRoutines']) == 38 and len(value['changedRoutines']) == 55,
                'FRESH_OPERATIONAL_EXACT_SOURCE_CHAIN_REQUIRED')
    return value


def validate_native(provenance, runner, api):
    api.require(provenance.get('schemaVersion') == 'USKOCI_NATIVE_PG17_TRANSPORT_V1'
                and provenance.get('sourceSha') == runner.source_sha
                and provenance.get('stackId') == runner.owner['stackId']
                and provenance.get('containerId') == runner.owner['databaseContainerId']
                and provenance.get('daemonId') == runner.owner['dockerDaemonId']
                and provenance.get('engine') == 'PostgreSQL 17 (native)'
                and provenance.get('driver') == 'pg' and provenance.get('driverVersion') == '8.23.1'
                and provenance.get('serverVersionNum', 0) // 10000 == 17
                and provenance.get('database') == provenance.get('role') == 'postgres'
                and provenance.get('roleIsSuperuser') is False
                and provenance.get('serverPort') == 5432
                and provenance.get('singlePersistentClient') is True
                and type(provenance.get('backendPid')) is int and provenance['backendPid'] > 0
                and provenance['backendPid'] == provenance.get('clientBackendPid'),
                'FRESH_OPERATIONAL_ACTUAL_OWNED_PG17_REQUIRED')


def rollback_counts(proof, api):
    counts = []
    node = proof
    while node:
        if 'finalSourceReady' in node:
            api.require(node['finalSourceReady'] is False, 'FRESH_OPERATIONAL_FIXTURE_SOURCE_NOT_RESTORED')
        if 'rollback' in node:
            row = node['rollback']
        elif 'functions' in node:
            row = node
        else:
            api.require(False, 'FRESH_OPERATIONAL_ROLLBACK_RECEIPT_SHAPE')
        api.require(row.get('fullCatalogRestored') is True and row.get('relations') == 170
                    and row.get('tables') == 160, 'FRESH_OPERATIONAL_FULL_FIXTURE_RESTORE_REQUIRED')
        counts.append(row['functions'])
        node = node.get('ancestorRollback')
    return counts


def qualify_semantics(runner, installed, api, ancestor):
    original_rows = runner.json_query('operational-business-baseline', ancestor.data_snapshot_query(installed))
    summaries = []
    for spec in SEMANTICS:
        key, package = spec['key'], ROOT / spec['package']
        stage = key + '-native-behavior'
        proof_path = runner.proofs / (stage + '.json')
        api.require(not proof_path.exists(), 'FRESH_OPERATIONAL_NEW_SEMANTIC_PROOF_REQUIRED')
        try:
            tap = native_call(runner, stage, ['--test', '--test-reporter=tap', package / 'behavior.test.cjs'],
                              api, {spec['proofEnv']: str(proof_path)}, stage + '.tap')
        finally:
            if proof_path.exists():
                publish_existing(runner, proof_path, api)
        api.require(proof_path.exists(), 'FRESH_OPERATIONAL_SEMANTIC_PROOF_MISSING')
        proof = api.read_json(proof_path)
        api.require(proof.get('status') == 'PASS' and proof.get('sourceSha') == runner.source_sha
                    and proof.get('nativeExecuted') is True and proof.get('hostedCalls') == 0
                    and proof.get('noHostedCalls') is True and proof.get('engine') == 'PostgreSQL 17 (native)',
                    'FRESH_OPERATIONAL_NATIVE_BUSINESS_PROOF_REQUIRED')
        validate_native(proof.get('nativeDatabase', {}), runner, api)
        api.require(proof.get('before') == {'functions': spec['pre'], 'relations': 170, 'tables': 160}
                    and proof.get('after') == {'functions': spec['post'], 'relations': 170, 'tables': 160}
                    and [c.get('name') for c in proof.get('cases', [])] == spec['names']
                    and all(c.get('status') == 'PASS' for c in proof['cases'])
                    and rollback_counts(proof, api) == spec['rollback'],
                    'FRESH_OPERATIONAL_EXACT_NEW_BUSINESS_CASES_REQUIRED')
        counts = exact_tap(tap, len(spec['names']), api)
        after_rows = runner.json_query(key + '-business-rollback', ancestor.data_snapshot_query(installed))
        after_catalog = runner.json_query(key + '-catalog-rollback', api.source_text(CAPTURE))
        api.require(after_rows == original_rows and ancestor.normalize_capture(after_catalog) == ancestor.normalize_capture(installed),
                    'FRESH_OPERATIONAL_NATIVE_SEMANTIC_ROLLBACK_MISMATCH')
        clients = []
        for filename, env_key, expected in spec['client']:
            client_stage = key + '-' + filename.removesuffix('.cjs')
            client = runner.command(client_stage, ['node', '--test', '--test-reporter=tap', str(package / filename)],
                env=dict(runner.env, **{env_key: str(proof_path)}), timeout=180)
            (runner.proofs / (client_stage + '.tap')).write_bytes(safe_public(runner, client.encode('utf-8'), api))
            clients.append({'path': str((package / filename).relative_to(ROOT)), 'tap': exact_tap(client, expected, api)})
        summaries.append({'package': spec['package'], 'status': 'PASS', 'nativeCases': len(spec['names']),
                          'proofSha256': sha(proof_path.read_bytes()), 'tap': counts, 'clients': clients,
                          'all166TableRowsRestored': True, 'full797CatalogRestored': True,
                          'sequenceValuesCompared': False, 'nativeDatabase': proof['nativeDatabase']})
    summary = {'schemaVersion': 'USKOCI_OPERATIONAL_NATIVE_SEMANTICS_V1', 'status': 'PASS',
               'sourceSha': runner.source_sha, 'scope': SCOPE, 'engine': 'PostgreSQL 17 (native)',
               'totalNewBusinessCases': 27, 'historical812BusinessCasesRerun': 0,
               'originalClientProjectionTests': 11, 'packages': summaries,
               'allTableRowsRestoredSha256': sha(canonical(original_rows)), 'hostedCalls': 0,
               'physicalStorageDeletionClaim': False}
    api.write_json(runner.proofs / 'operational-native-semantic-summary.json', summary)
    return summary


def configure(runner, api):
    package = ROOT / PACKAGE / 'approved-config'
    source, generated = runner.private / 'operational-config-source', runner.private / 'operational-config-generated'
    proof_path = runner.proofs / 'operational-configuration.json'
    api.require(not source.exists() and not generated.exists() and not proof_path.exists(),
                'FRESH_OPERATIONAL_NEW_CONFIG_DESTINATIONS')
    output = native_call(runner, 'operational-configuration-capture', [package / 'capture.cjs', '--output-dir', source], api)
    observed = json.loads(output)
    api.require(observed == {'status': 'NATIVE_850_CONFIGURATION_INPUT_CAPTURED', 'sourceSha': runner.source_sha,
                'nativeCaptureSha256': observed.get('nativeCaptureSha256'), 'routines': 850, 'pins': 15,
                'sourceReadiness': False, 'hostedCalls': 0}
                and re.fullmatch('[a-f0-9]{64}', observed.get('nativeCaptureSha256', '')),
                'FRESH_OPERATIONAL_ACTUAL_CONFIG_CAPTURE_REQUIRED')
    api.write_json(runner.proofs / 'operational-configuration-capture.json', observed)
    shutil.copyfile(source / 'source-contract.json', runner.proofs / 'operational-configuration-source-contract.json')
    runner.command('operational-configuration-build', [sys.executable, str(package / 'build.py'),
        '--source-dir', str(source), '--output-dir', str(generated)], timeout=180)
    tap = native_call(runner, 'operational-configuration-test',
        ['--test', '--test-reporter=tap', package / 'configuration.test.cjs'], api,
        {'USKOCI_OPERATIONAL_CONFIG_CAPTURE_DIR': str(source),
         'USKOCI_OPERATIONAL_CONFIG_GENERATED_DIR': str(generated),
         'USKOCI_OPERATIONAL_CONFIG_PROOF': str(proof_path),
         'USKOCI_OPERATIONAL_CONFIG_PYTHON': str(Path(sys.executable).resolve())},
        'operational-configuration.tap')
    exact_tap(tap, 1, api)
    publish_existing(runner, proof_path, api)
    proof = api.read_json(proof_path)
    api.require(proof.get('status') == 'PASS_SCOPED_NATIVE_850_CONFIGURATION'
                and proof.get('scope') == 'SCOPED_NATIVE_850_CONFIGURATION_ROLLBACK_ONLY'
                and proof.get('sourceSha') == runner.source_sha
                and proof.get('boundaries', {}).get('allFixtureWritesRolledBack') is True
                and len(proof.get('cases', [])) == 4 and len(proof.get('negativeControls', [])) == 19,
                'FRESH_OPERATIONAL_CONFIG_ROLLBACK_REQUIRED')
    validate_native(proof.get('nativeProvenance', {}), runner, api)
    runner.command('operational-configuration-strict-check', [sys.executable, str(package / 'build.py'),
        '--source-dir', str(source), '--output-dir', str(generated), '--check'], timeout=180)
    destination = runner.proofs / 'operational-configuration-generated'
    destination.mkdir()
    for name in CONFIG_FILES:
        raw = safe_public(runner, (generated / name).read_bytes(), api)
        (destination / name).write_bytes(raw)
    return proof


def validate_phase(proof, runner, expected_path, api):
    api.require(proof.get('schemaVersion') == 'USKOCI_OPERATIONAL_NATIVE_REHEARSAL_V1'
                and proof.get('status') == 'PASS' and proof.get('scope') == SCOPE
                and proof.get('sourceSha') == runner.source_sha
                and proof.get('committed') is True and proof.get('hostedCalls') == 0
                and proof.get('preCommitFullCatalogChecks') is True and proof.get('savepointPreimageRestored') is True,
                'FRESH_OPERATIONAL_COMMITTED_FOUR_PHASES_REQUIRED')
    validate_native(proof.get('nativeDatabase', {}), runner, api)
    phases = proof.get('phases', [])
    api.require([p.get('phase') for p in phases] == PHASE_NAMES
                and [p.get('applicationRoutines') for p in phases] == [812, 850, 812, 850]
                and all(p.get('applicationRelations') == 170 and p.get('applicationTables') == 160
                        and p.get('readiness') is False and p.get('bindingsUnbound') is True for p in phases),
                'FRESH_OPERATIONAL_EXACT_FOUR_PHASES_REQUIRED')
    api.require(sha(canonical(api.read_json(expected_path))) == proof.get('expectedPostimageSha256')
                == phases[1]['metadataSha256'] == phases[3]['metadataSha256']
                and phases[0]['metadataSha256'] == phases[2]['metadataSha256']
                and phases[0]['physicalSha256'] == phases[2]['physicalSha256'],
                'FRESH_OPERATIONAL_EXPECTED_POSTIMAGE_AND_RAW_RESTORE_REQUIRED')
    physical = proof.get('physicalReplay', {})
    api.require(physical.get('status') == 'PASS'
                and physical.get('scope') == 'TWO_REVIEWED_NEW_COLUMNS_RESERVED_PG_ATTVER_ONLY'
                and physical.get('rawSavepointExact') is True
                and physical.get('rawForwardReplayExact') is False
                and physical.get('original812AttributesOtherwiseExact') is True
                and physical.get('allOther850AttributesExact') is True
                and physical.get('normalizedHashes', {}).get('forward850') == physical.get('normalizedHashes', {}).get('replay850')
                and physical.get('rawHashes') == dict(baseline812=phases[0]['physicalSha256'],
                    forward850=phases[1]['physicalSha256'], restored812=phases[2]['physicalSha256'],
                    replay850=phases[3]['physicalSha256']),
                'FRESH_OPERATIONAL_BOUNDED_PHYSICAL_REPLAY_REQUIRED')
    return phases


def clean_install(runner, candidate, candidate_current, capture_sha, reference_sql, reference_manifest, buckets, api):
    from generate import build
    directory = runner.proofs / 'derivation-stack'
    directory.mkdir()
    # Copy the exact public first-stack observations before common runner paths
    # acquire the independent clean-stack identity. Raw credentials stay private.
    names = ('runtime.json', 'database-transport.json', 'database-container-readback.json',
             'platform-before.json', 'platform-admitted.json', 'empty-vault-version-preparation.json',
             'application-parity.json', 'installed-object-provenance.json',
             'reference-seed-0.json', 'buckets.json', 'current-runtime-readback.json')
    for name in names:
        source = runner.proofs / name
        if source.exists():
            (directory / name).write_bytes(source.read_bytes())
    derivation = {'stackId': runner.owner['stackId'], 'containerId': runner.owner['databaseContainerId'],
                  'daemonId': runner.owner['dockerDaemonId'], 'captureSha256': capture_sha,
                  'provenanceSha256': sha((runner.proofs / 'candidate-object-provenance.json').read_bytes()),
                  'runtimeReadback': candidate_current}
    destroyed = runner.destroy_owned_runtime('derivation-stack-cleanup.json')
    api.require(destroyed == {'status': 'OWN_ISOLATED_STACK_DESTROYED', 'sourceSha': runner.source_sha,
                             'stackId': derivation['stackId']}, 'FRESH_OPERATIONAL_FIRST_STACK_NOT_DESTROYED')
    runner.owner = {key: value for key, value in runner.owner.items()
                    if key not in ('stackId', 'databaseContainerId', 'dockerDaemonId')}
    runner.owner['stackName'] += '-clean'
    runner.owner['startAttempted'] = False
    api.write_json(runner.private / 'owner.json', runner.owner, True)
    for name in ('runtime.json', 'agreement-native-db.json', 'docker-psql.json'):
        (runner.private / name).unlink(missing_ok=True)
    runner.runtime, runner.psql, runner.admin_psql = None, None, None
    runner.start_owned_runtime()
    api.require(runner.owner['stackId'] != derivation['stackId']
                and runner.owner['databaseContainerId'] != derivation['containerId'],
                'FRESH_OPERATIONAL_NEW_EMPTY_STACK_REQUIRED')
    runner.extensions(candidate)
    initial = api.read_json(runner.proofs / 'platform-before.json')
    api.require(initial.get('applicationRoutines') == initial.get('applicationRelations') == 0,
                'FRESH_OPERATIONAL_CLEAN_TARGET_NOT_EMPTY')
    sql_path = runner.proofs / 'isolated-candidate-application.sql'
    application = sql_path.read_bytes()
    api.require(sha(application) == candidate['sql_sha256'], 'FRESH_OPERATIONAL_EXECUTED_SQL_HASH_MISMATCH')
    runner.database('clean-application-install', application.decode('utf-8'), bootstrap=True)
    api.require(sql_path.read_bytes() == application, 'FRESH_OPERATIONAL_SQL_CHANGED_DURING_INSTALL')
    data = runner.json_query('clean-application-capture', api.source_text(CAPTURE))
    captured = runner.private / 'clean-installed-capture.json'
    api.write_json(captured, {'data': data}, True)
    clean_capture_sha = sha(captured.read_bytes())
    _, actual, coverage = build(captured, clean_capture_sha, qualification_scope=SCOPE)
    api.require(not coverage['publication_risks']['blocking'], 'FRESH_OPERATIONAL_CLEAN_PUBLICATION_BLOCKED')
    comparison = api.parity(candidate, actual)
    api.require(comparison['status'] == 'PASS', 'FRESH_OPERATIONAL_CLEAN_FULL_OBJECT_PARITY_MISMATCH')
    api.require(actual['sections']['function_inventory']['row_count'] == 850
                and actual['sections']['application_relations']['row_count'] == 170
                and len([r for r in data['catalog_sections']['application_relations'] if r['kind'] in ('r', 'p')]) == 160,
                'FRESH_OPERATIONAL_CLEAN_CENSUS_MISMATCH')
    api.write_json(runner.proofs / 'clean-installed-object-provenance.json', actual)
    api.write_json(runner.proofs / 'application-parity.json', comparison)
    # This rebuilt manifest describes the observed clean objects; its generated
    # SQL hash is not represented as a second SQL execution.
    api.write_json(runner.proofs / 'installed-object-provenance.json', actual)
    reference = runner.json_query('clean-reference-seed', reference_sql, bootstrap=True)
    api.require(reference.get('status') == 'FRESH_REFERENCE_PARITY_PASS',
                'FRESH_OPERATIONAL_CLEAN_REFERENCE_PARITY_REQUIRED')
    api.write_json(runner.proofs / 'clean-reference-seed.json', reference)
    runner.storage(buckets)
    current = runner.json_query('clean-current-runtime-readback', runner.runtime_readback_sql())
    api.require(current.get('retentionAiSourceReady') is False and current.get('bindingsUnbound') is True
                and all(re.fullmatch('[a-f0-9]{64}', current.get(k, ''))
                        for k in ('sourceDigest', 'erasureDigest', 'schemaDigest')),
                'FRESH_OPERATIONAL_CLEAN_SOURCE_MUST_REMAIN_CLOSED')
    # Complete object parity above permits runtime-owned OID seals to differ.
    # All stable behavioral fields still match; no copied seal is accepted.
    api.require(all(current.get(k) == v for k, v in candidate_current.items()
                    if k not in ('sourceDigest', 'erasureDigest', 'schemaDigest')),
                'FRESH_OPERATIONAL_CLEAN_RUNTIME_CONTRACT_MISMATCH')
    api.write_json(runner.proofs / 'current-runtime-readback.json', current)
    proof = {'schemaVersion': 'USKOCI_OPERATIONAL_CLEAN_INSTALL_PARITY_V1',
             'status': 'CLEAN_INSTALL_FULL_OBJECT_PARITY_PASS', 'scope': SCOPE, 'sourceSha': runner.source_sha,
             'executedApplicationSqlSha256': sha(application),
             'applicationRoutines': 850, 'applicationFunctions': 849, 'applicationProcedures': 1,
             'applicationRelations': 170, 'applicationTables': 160,
             'derivation': derivation,
             'clean': {'stackId': runner.owner['stackId'], 'containerId': runner.owner['databaseContainerId'],
                       'daemonId': runner.owner['dockerDaemonId'], 'captureSha256': clean_capture_sha,
                       'provenanceSha256': sha((runner.proofs / 'clean-installed-object-provenance.json').read_bytes()),
                       'runtimeReadback': current},
             'firstStackCleanup': destroyed, 'parity': comparison,
             'cleanPlatformBeforeSha256': sha((runner.proofs / 'platform-before.json').read_bytes()),
             'referenceSqlSha256': sha(reference_sql.encode('utf-8')),
             'referenceManifestSha256': sha((runner.proofs / 'candidate-reference-manifest.json').read_bytes()),
             'bucketsSha256': sha((runner.proofs / 'candidate-buckets.json').read_bytes()),
             'historicalSqlFilesApplied': 0, 'executedOnlyFinalApplicationAndReferences': True,
             'cleanSourceReady': False, 'cleanBindingsUnbound': True}
    api.write_json(runner.proofs / 'clean-install-parity.json', proof)
    return proof, data, actual, current, captured


def admit_http(runner, inputs, receipt, phases, delta_path, clean, data, manifest, capture_path, api):
    destination = runner.private / SCENARIO
    destination.mkdir(mode=0o700)
    for name, source in [('capture.json', capture_path), ('delta.json', delta_path)]:
        shutil.copyfile(source, destination / name)
        (destination / name).chmod(0o600)
    definitions = {r['schema'] + '.' + r['name']: r['definition'] for r in data['function_definitions']}
    ready = re.findall(r"closure_source_digest_v5\(\)\s*=\s*'([a-f0-9]{64})'",
                       definitions['private.retention_ai_source_ready'])
    projection = re.findall(r"m->>'projectionVersion' is distinct from '(OWN_ACCOUNT_V5_[0-9]+)'",
                            definitions['private.data_export_policy_binding'])
    api.require(len(ready) == len(projection) == 1, 'FRESH_OPERATIONAL_LOCAL_FIXTURE_LITERAL_REQUIRED')
    program = "process.stdout.write(JSON.stringify(require('./" + PACKAGE + "/native-rehearsal/cohort.cjs').cohortNames()))"
    names = set(json.loads(runner.command('operational-cohort-selection', ['node', '-e', program], timeout=60)))
    routines = sorted([r for r in data['catalog_sections']['function_inventory']
                       if r['schema'] + '.' + r['name'] in names],
                      key=lambda r: r['schema'] + '.' + r['name'] + '(' + r['identity_arguments'] + ')')
    api.require({r['schema'] + '.' + r['name'] for r in routines} == names,
                'FRESH_OPERATIONAL_EXACT_COHORT_NAMES_REQUIRED')
    cohort = {'schemaVersion': 'USKOCI_FRESH_HTTP_COHORT_V1', 'scope': SCOPE,
              'captureSha256': sha(capture_path.read_bytes()), 'functions': routines,
              'syntheticFixture': {'projectionVersion': projection[0], 'expectedSourceSha256': ready[0],
                  'policyTemplateSha256': sha((ROOT / 'scripts/lab/final-runtime-20261211/policy-probe.sql').read_bytes()),
                  'technicalTemplateSha256': sha((ROOT / 'scripts/lab/final-runtime-20261211/lifecycle/technical-fixture.sql').read_bytes()),
                  'scope': 'OWNED_DISPOSABLE_LOCAL_RUNTIME_ONLY; ORIGINAL_SOURCE_RESTORED; NOT_A_HOSTED_CERTIFICATE'}}
    for name, value in [('cohort.json', cohort), ('manifest.json', manifest), ('receipt.json', receipt),
                         ('phases.json', phases), ('clean-install.json', clean)]:
        api.write_json(destination / name, value, True)
    review = {'schemaVersion': 'USKOCI_OPERATIONAL_CLEAN_REHEARSAL_REVIEW_V1', 'scope': SCOPE,
              'sourceSha': runner.source_sha, 'stackId': runner.owner['stackId'],
              'captureSha256': sha(capture_path.read_bytes()),
              'executedApplicationSqlSha256': clean['executedApplicationSqlSha256'],
              'derivationCaptureSha256': clean['derivation']['captureSha256'],
              'baselineQualification': phases['baselineQualification'],
              'files': {name: sha((destination / name).read_bytes()) for name in PRIVATE_DOCUMENTS},
              'packageHashes': inputs['packageHashes'],
              'httpInvocationBarrier': 'AFTER_COMMITTED_REPLAY_AND_INDEPENDENT_CLEAN_INSTALL',
              'hostedMutation': False, 'legalOrSourceCertificate': False}
    api.write_json(destination / 'review.json', review, True)
    descriptor = {'schemaVersion': 'USKOCI_OPERATIONAL_CLEAN_REHEARSAL_INPUT_V1', 'scope': SCOPE,
                  'sourceSha': runner.source_sha, 'stackId': runner.owner['stackId'], 'directory': SCENARIO,
                  'reviewSha256': sha((destination / 'review.json').read_bytes())}
    program = ("const fs=require('node:fs');const m=require('./scripts/lab/fresh-install-20261211/rehearsal-cohort.cjs');"
               "const r=JSON.parse(fs.readFileSync(process.argv[1]));r.rehearsal=JSON.parse(process.argv[2]);"
               "const x=m.readRehearsalCohort(r,process.argv[1]);"
               "process.stdout.write(JSON.stringify({status:'ADMITTED',routines:x.cohort.functions.length}));")
    admission = json.loads(runner.command('operational-clean-cohort-admission',
        ['node', '-e', program, str(runner.private / 'runtime.json'), json.dumps(descriptor)],
        env=dict(runner.env, USKOCI_LOCAL_PSQL=runner.psql), timeout=60))
    api.require(admission == {'status': 'ADMITTED', 'routines': len(routines)}, 'FRESH_OPERATIONAL_HTTP_COHORT_NOT_ADMITTED')
    runner.runtime['rehearsal'] = descriptor
    api.write_json(runner.private / 'runtime.json', runner.runtime, True)
    api.write_json(runner.proofs / 'candidate-cohort-lineage.json',
                   dict(review, descriptor=descriptor, selectedRoutines=len(routines),
                        sourceCapture='INDEPENDENT_CLEAN_INSTALLED_STACK', applicationCatalogParity='FULL_OBJECT_PARITY_PASS'))


def qualify(runner, review, baseline_manifest, installed, installed_manifest, initial, api):
    api.require(runner.scenario == SCENARIO and runner.runtime is not None
                and runner.owner['sourceSha'] == runner.source_sha
                and runner.owner['stackId'] == runner.runtime['stackId'], 'FRESH_OPERATIONAL_OWNED_RUNTIME_REQUIRED')
    inputs = input_contract(runner, api)
    ancestor = load_module(ROOT / 'scripts/lab/r10-agreement-content-20261214/native-rehearsal/harness.py',
                           'operational_existing812_helpers')
    from generate import build
    from build_reference import build as build_reference
    semantic = qualify_semantics(runner, installed, api, ancestor)
    # The fixture API restored797. Apply exactly the unchanged qualified812
    # source once before admitting the new812->850 phase; do not rerun812 tests.
    frozen = []
    for relative in inputs['frozenORDER']:
        raw = (ROOT / relative).read_bytes()
        api.require(sha(raw) == inputs['frozenSources'][relative]['sha256'], 'FRESH_OPERATIONAL_FROZEN812_SOURCE_DRIFT')
        frozen.append(raw.decode('utf-8'))
    runner.database('operational-bootstrap-qualified812',
        "BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL timezone='UTC'; SET LOCAL check_function_bodies=on;\n"
        + '\n'.join(frozen) + '\nCOMMIT;\n', bootstrap=True)
    baseline812 = runner.json_query('operational-qualified812-capture', api.source_text(CAPTURE))
    baseline812_path = runner.private / 'operational-qualified812-capture.json'
    api.write_json(baseline812_path, {'data': baseline812}, True)
    _, actual812, _ = build(baseline812_path, sha(baseline812_path.read_bytes()), qualification_scope=SCOPE)
    baseline_parity = api.parity(inputs['frozen812']['provenance'], actual812)
    api.write_json(runner.proofs / 'qualified-812-preimage-parity.json',
                   dict(baseline_parity, sourceSha=runner.source_sha,
                        qualification=inputs['frozen812']['qualification'],
                        originalSourceSha=inputs['frozen812']['sourceSha'],
                        originalRunId=inputs['frozen812']['runId'],
                        originalSqlSha256=inputs['frozen812']['sqlSha256']))
    api.require(baseline_parity['status'] == 'PASS', 'FRESH_OPERATIONAL_QUALIFIED812_FULL_PARITY_REQUIRED')
    # Export real Python-generated SQL templates while the exact admitted812
    # catalog is present. This is not a hosted capture or a hosted qualification.
    hosted_path = ROOT / PACKAGE / 'hosted-upgrade/build.py'
    hosted_raw = hosted_path.read_bytes()
    hosted_git = hashlib.sha1(('blob ' + str(len(hosted_raw)) + '\0').encode() + hosted_raw).hexdigest()
    api.require(hosted_git == '4f5d3dc6070beda729aa716dd219727bce9df68d',
                'FRESH_OPERATIONAL_HOSTED_TEMPLATE_HELPER_CHANGED')
    hosted = load_module(hosted_path, 'operational_reviewed_hosted_templates')
    kit = {'schemaVersion': 'USKOCI_OPERATIONAL_HOSTED_SQL_TEMPLATE_KIT_V1',
           'status': 'TEMPLATE_ONLY_NOT_HOSTED_QUALIFICATION', 'sourceSha': runner.source_sha,
           'helperGitBlob': hosted_git, 'parentHelperGitBlob': hosted.PARENT_GIT,
           'baseline812CaptureSha256': sha(baseline812_path.read_bytes()),
           'requestedHostedEngine': {'serverVersionNum': 170011, 'compositeTypeMismatch': None},
           'freshHostedMetadataRequired': True, 'hostedCalls': 0,
           'templates': {'captureQuery': hosted.capture_query(), 'settings': hosted.SETTINGS,
                         'targetBefore': hosted.target(False), 'targetAfter': hosted.target(True),
                         'measureBefore': hosted.measure(False), 'measureAfter': hosted.measure(True),
                         'physicalBefore': hosted.physical_query(False), 'physicalAfter': hosted.physical_after(),
                         'newAttributeGuard': hosted.new_attribute_guard(None, baseline812),
                         'engineGuard': hosted.engine_guard(None, 170011)}}
    kit_raw = (json.dumps(kit, ensure_ascii=False, indent=2) + '\n').encode('utf-8')
    (runner.proofs / 'hosted-sql-template-kit.json').write_bytes(safe_public(runner, kit_raw, api))
    delta_path = runner.private / 'operational-catalog-delta.json'
    derived = json.loads(runner.command('operational-independent-catalog-derivation',
        ['node', str(HERE / 'derive-catalog.cjs'), '--output', str(delta_path)], timeout=300))
    api.require(derived.get('status') == 'DERIVED_EXPECTATION_NOT_NATIVE_PROOF'
                and derived.get('sourceSha') == runner.source_sha and derived.get('sha256') == sha(delta_path.read_bytes())
                and derived.get('changedFunctions') == 93 and derived.get('relations') == 3
                and derived.get('sections') == {'constraints': 8, 'indexes': 11, 'policies': 0, 'triggers': 17}
                and derived.get('nativeQualification') is False,
                'FRESH_OPERATIONAL_INDEPENDENT_SOURCE_DELTA_REQUIRED')
    (runner.proofs / 'operational-expected-catalog-delta.json').write_bytes(safe_public(runner, delta_path.read_bytes(), api))
    api.write_json(runner.proofs / 'operational-catalog-derivation.json', derived)
    phase_path, expected_path = runner.proofs / 'operational-native-phases.json', runner.private / 'operational-expected-postimage.json'
    native_call(runner, 'operational-native-phases',
        [HERE / 'phase-run.cjs', '--catalog-delta', delta_path, '--proof', phase_path, '--expected-postimage', expected_path],
        api, public_name='operational-native-phases.stdout')
    publish_existing(runner, phase_path, api)
    phase = api.read_json(phase_path)
    phases = validate_phase(phase, runner, expected_path, api)
    expected = api.read_json(expected_path)
    actual_data = runner.json_query('operational-post-commit-capture', api.source_text(CAPTURE))
    observed = ancestor.normalize_capture(actual_data)
    postcommit = {'status': 'PASS' if observed == expected else 'FAIL', 'scope': SCOPE, 'sourceSha': runner.source_sha,
                  'expectedSha256': sha(canonical(expected)), 'actualSha256': sha(canonical(observed)),
                  'authority': 'INDEPENDENT_REVIEWED_DELTA_THEN_FULL_POST_COMMIT_NATIVE_CAPTURE',
                  'changedTopLevelKeys': sorted(k for k in set(expected) | set(observed) if expected.get(k) != observed.get(k))}
    api.write_json(runner.proofs / 'candidate-post-commit-parity.json', postcommit)
    api.require(postcommit['status'] == 'PASS', 'FRESH_OPERATIONAL_POST_COMMIT_FULL_CATALOG_MISMATCH')
    captured = runner.private / 'operational-derived-capture.json'
    api.write_json(captured, {'data': actual_data}, True)
    capture_sha = sha(captured.read_bytes())
    application_sql, candidate, coverage = build(captured, capture_sha, qualification_scope=SCOPE)
    api.require(not coverage['publication_risks']['blocking'], 'FRESH_OPERATIONAL_FINAL_SQL_PUBLICATION_BLOCKED')
    (runner.proofs / 'isolated-candidate-application.sql').write_bytes(safe_public(runner, application_sql.encode('utf-8'), api))
    api.write_json(runner.proofs / 'candidate-object-provenance.json', candidate)
    api.write_json(runner.proofs / 'candidate-generation-coverage.json', coverage)
    retention_sha = runner.agreement_baseline['packageHashes'][RETENTION]
    reference_sql, reference_manifest = build_reference(captured, capture_sha,
        retention_manifest=ROOT / RETENTION, retention_manifest_sha256=retention_sha, qualification_scope=SCOPE)
    api.require(reference_manifest.get('closureRelations') == 127
                and reference_sql.encode('utf-8') == runner.agreement_baseline['referencePath'].read_bytes(),
                'FRESH_OPERATIONAL_CANONICAL_REFERENCE_UNCHANGED')
    (runner.proofs / 'isolated-candidate-reference.sql').write_bytes(reference_sql.encode('utf-8'))
    api.write_json(runner.proofs / 'candidate-reference-manifest.json', reference_manifest)
    buckets = runner.json_query('operational-final-buckets',
        "BEGIN READ ONLY; SELECT jsonb_agg(jsonb_build_object('id',id,'name',name,'public',public,'fileSizeLimit',file_size_limit,'allowedMimeTypes',allowed_mime_types) ORDER BY id) FROM storage.buckets; ROLLBACK;")
    api.require(buckets == phases[-1]['buckets'] == runner.agreement_baseline['buckets'], 'FRESH_OPERATIONAL_BUCKETS_UNCHANGED')
    api.write_json(runner.proofs / 'candidate-buckets.json', {'status': 'PASS', 'buckets': buckets})
    current = runner.json_query('operational-final-runtime', runner.runtime_readback_sql())
    api.require(current.get('retentionAiSourceReady') is False and current.get('bindingsUnbound') is True,
                'FRESH_OPERATIONAL_FINAL_SOURCE_MUST_REMAIN_CLOSED')
    for local, remote in [('sourceDigest', 'source_digest'), ('erasureDigest', 'erasure_digest'), ('schemaDigest', 'schema_digest')]:
        api.require(current.get(local) == phases[-1]['seals'][remote], 'FRESH_OPERATIONAL_POST_COMMIT_SEALS_CHANGED')
    api.write_json(runner.proofs / 'candidate-current-runtime-readback.json', current)
    receipt = {'schemaVersion': 'USKOCI_OPERATIONAL_NATIVE_RECEIPT_V1', 'status': REHEARSAL_STATUS,
               'scope': SCOPE, 'sourceSha': runner.source_sha, 'expectedFunctionCount': 850, 'actualFunctionCount': 850,
               'expectedRelationCount': 170, 'actualRelationCount': 170,
               'qualifiedBaseline': phase['baselineQualification'], 'reviewedDelta': phase['reviewedDelta'],
               'phases': phases, 'physicalReplay': phase['physicalReplay'], 'physicalDifference': phase['physicalDifference'],
               'nativeDatabase': phase['nativeDatabase'], 'packageHashes': inputs['packageHashes'],
               'finalReadback': current, 'finalStorageBuckets': buckets, 'finalCaptureSha256': capture_sha,
               'finalExportProjectionDigest': phase['finalExportProjectionDigest'],
               'semanticTests': {'unfinished': 10, 'agreementCore': 8, 'operational': 9, 'total': 27},
               'semanticSummarySha256': sha((runner.proofs / 'operational-native-semantic-summary.json').read_bytes()),
               'historical812BusinessCasesRerun': 0, 'hostedMutation': False,
               'notYetCleanInstalledOrHttpQualified': True}
    api.write_json(runner.proofs / 'candidate-sql-rehearsal.json', receipt)
    clean, clean_data, clean_manifest, clean_current, clean_capture = clean_install(
        runner, candidate, current, capture_sha, reference_sql, reference_manifest, buckets, api)
    runner.capture_scope = SCOPE
    config = configure(runner, api)
    admit_http(runner, inputs, receipt, phase, delta_path, clean, clean_data, clean_manifest, clean_capture, api)
    http, auth, restored, after_auth = runner.qualify_http_auth(candidate, clean_current)
    api.require(http.get('stackId') == auth.get('stackId') == clean['clean']['stackId'],
                'FRESH_OPERATIONAL_HTTP_AUTH_MUST_USE_CLEAN_STACK')
    qualification = {'status': STATUS, 'sourceSha': runner.source_sha, 'scenario': SCENARIO, 'scope': SCOPE,
                     'sourceSqlSha256': candidate['sql_sha256'], 'captureSha256': capture_sha,
                     'candidateCaptureSha256': capture_sha, 'cleanCaptureSha256': clean['clean']['captureSha256'],
                     'candidateProvenanceSha256': clean['derivation']['provenanceSha256'],
                     'cleanProvenanceSha256': clean['clean']['provenanceSha256'],
                     'packageHashes': inputs['packageHashes'],
                     'independentCatalogDeltaSha256': sha(delta_path.read_bytes()),
                     'nativePhasesSha256': sha(phase_path.read_bytes()),
                     'nativeReceiptSha256': sha((runner.proofs / 'candidate-sql-rehearsal.json').read_bytes()),
                     'applicationRoutines': 850, 'applicationFunctions': 849, 'applicationProcedures': 1,
                     'applicationRelations': 170, 'applicationTables': 160,
                     'qualified812Preimage': phase['baselineQualification'],
                     'fixtureBootstrap797': runner.agreement_baseline['qualification'],
                     'freshInstall': 'FINAL_CONSOLIDATED850_AND_CANONICAL_REFERENCE_ONLY_ON_SEPARATE_EMPTY_OWNED_STACK',
                     'cleanInstallParitySha256': sha((runner.proofs / 'clean-install-parity.json').read_bytes()),
                     'derivationStackId': clean['derivation']['stackId'], 'stackId': clean['clean']['stackId'],
                     'applicationCatalogAfterHttp': 'NORMALIZED_OBJECT_PARITY_PASS',
                     'applicationCatalogAfterAuth': 'NORMALIZED_OBJECT_PARITY_PASS',
                     'runtimeReadback': clean_current, 'runtimeReadbackAfterHttp': restored, 'runtimeReadbackAfterAuth': after_auth,
                     'semanticTests': receipt['semanticTests'], 'historical812BusinessCasesRerun': 0,
                     'configuration': {'status': config['status'], 'businessCases': 4, 'negativeControls': 19,
                                       'sourceContractSha256': sha((runner.proofs / 'operational-configuration-source-contract.json').read_bytes()),
                                       'allFixtureWritesRolledBack': True},
                     'httpSteps': len(http['steps']), 'authSteps': len(auth['steps']),
                     'limits': {'hostedDeployment': False, 'physicalDevice': False, 'externalProviders': False,
                                'productionPlatformApproved': False, 'legalPolicyCertified': False}}
    api.require(input_contract(runner, api) == inputs, 'FRESH_OPERATIONAL_SOURCE_CHANGED_DURING_QUALIFICATION')
    api.write_json(runner.proofs / 'qualification.json', qualification)
