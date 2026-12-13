"""Reviewed terminal-task retention replay on the existing owned PG17 runner.

The qualified SQL006/WI70 rehearsal supplies the exact 771 preimage. Only the
hosted target check and outer transaction are adapted; policy/source readiness,
business DDL, ownership and mutation guards are unchanged. A derived catalog
delta is an expectation, never native evidence. Every state is compared to the
real catalog before a separate post-COMMIT readback admits HTTP behavior.
"""
from __future__ import annotations

import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
PACKAGE = 'scripts/lab/need-retention-20261213'
WI70 = 'scripts/lab/export-parts-20261213/native-rehearsal'
CAPTURE = 'scripts/bootstrap/capture-metadata.sql'
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
STATUS = 'ISOLATED_NATIVE_NEED_RETENTION_REHEARSAL_PASS'
QUALIFIED_SQL = 'e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a'
PHASES = ('RETENTION_BASELINE', 'RETENTION_FORWARD', 'RETENTION_MANUAL_ROLLBACK',
          'RETENTION_SAVEPOINT_RESTORED', 'RETENTION_FINAL')
REPLAY_SIGNATURES = (
    'private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)',
    'private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)')
REPLAY_INPUT_STATUS = 'EXACT_TWO_SIGNATURE_ROWTYPE_OID_REPLAY_INPUTS_PASS'


class Refused(RuntimeError):
    pass


def require(condition, code):
    if not condition:
        raise Refused(code)


def sha(value):
    return hashlib.sha256(value).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False)


def text(path):
    return Path(path).read_bytes().decode('utf-8')


def load_wi70():
    name = 'need_retention_qualified_wi70'
    if name not in sys.modules:
        spec = importlib.util.spec_from_file_location(name, ROOT / WI70 / 'harness.py')
        module = importlib.util.module_from_spec(spec)
        sys.modules[name] = module
        spec.loader.exec_module(module)
    return sys.modules[name]


def normalize_capture(value):
    return load_wi70().normalize_capture(value)


def verified_inputs():
    directory = ROOT / PACKAGE
    raw = (directory / 'manifest.json').read_bytes()
    manifest = json.loads(raw)
    require(manifest.get('scope') == 'DERIVED_FROM_771_ISOLATED_NATIVE_PASS_NOT_CURRENT_HOSTED_LAB'
            and manifest.get('qualifiedPreimageSource') == '94ed81c4868635859351848aff3795fa0bfbac73'
            and manifest.get('qualifiedApplicationSha256') == QUALIFIED_SQL
            and manifest.get('beforeFunctionCount') == 771 and manifest.get('beforeRelationCount') == 169
            and manifest.get('afterFunctionCount') == 771 + len(manifest['added'])
            and manifest.get('afterRelationCount') == 170 and manifest.get('readinessActivated') is False
            and manifest.get('bindingsWritten') is False, 'NEED_RETENTION_NATIVE_REVIEWED_PACKAGE_REQUIRED')
    hashes = {PACKAGE + '/manifest.json': sha(raw)}
    for name, expected in manifest['files'].items():
        require(Path(name).name == name and re.fullmatch('[a-f0-9]{64}', expected or '')
                and sha((directory / name).read_bytes()) == expected,
                'NEED_RETENTION_NATIVE_PACKAGE_MEMBER_CHANGED')
        hashes[PACKAGE + '/' + name] = expected
    delta_bytes = (directory / 'expected-catalog-delta.json').read_bytes()
    delta = json.loads(delta_bytes)
    provenance = ROOT / 'scripts/lab/fresh-install-20261211/ci/run-49140327354/candidate-object-provenance.json'
    require(delta.get('retentionManifestSha256') == sha(raw)
            and delta.get('qualifiedApplicationSha256') == QUALIFIED_SQL
            and delta.get('qualifiedProvenanceSha256') == sha(provenance.read_bytes()),
            'NEED_RETENTION_NATIVE_EXPECTED_DELTA_STALE')
    hashes[PACKAGE + '/expected-catalog-delta.json'] = sha(delta_bytes)
    for name in ('fixtures/catalog-projector.cjs', 'native-rehearsal/harness.py',
                 'native-rehearsal/session-helpers.sql', 'fixtures/scenario-setup.sql',
                 'fixtures/policy.sql', 'fixtures/behavior.sql',
                 'native-rehearsal/storage-behavior.sql', 'native-rehearsal/local-http-need-retention.cjs'):
        hashes[PACKAGE + '/' + name] = sha((directory / name).read_bytes())
    return {'manifest': manifest, 'packageHashes': hashes, 'delta': delta}


def project_states(before):
    verified_inputs()
    code = """const fs=require('node:fs');
const p=require('./scripts/lab/need-retention-20261213/fixtures/catalog-projector.cjs');
const before=JSON.parse(fs.readFileSync(0,'utf8'));
const delta=JSON.parse(fs.readFileSync('./scripts/lab/need-retention-20261213/expected-catalog-delta.json'));
process.stdout.write(JSON.stringify({RETENTION_BASELINE:before,
 RETENTION_AFTER:p.projectExpectedCapture(before,delta),
 RETENTION_MANUAL:p.manualRollbackExpectedCapture(before,delta)}));"""
    result = subprocess.run(['node', '-e', code], input=canonical(before), cwd=ROOT,
                            text=True, capture_output=True, timeout=90)
    require(result.returncode == 0, 'NEED_RETENTION_NATIVE_EXPECTED_PROJECTION_REFUSED')
    result = json.loads(result.stdout)
    # The projector preserves every unrelated native field, including PostGIS.
    return {key: normalize_capture(value) if 'captured_at' in value else value for key, value in result.items()}


def expected_states(installed):
    before = load_wi70().expected_states(installed)['WI70_AFTER']
    return project_states(before)


def adapt(source, direction, expected_sha):
    previous = load_wi70()
    require(direction in ('forward', 'rollback') and sha(source.encode('utf-8')) == expected_sha,
            'NEED_RETENTION_NATIVE_ADAPT_SOURCE_CHANGED')
    target = (" IF current_user<>'postgres' OR current_database()<>'postgres'\n"
              " OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1\n"
              " OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'\n"
              "  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'NEED_RETENTION_WRONG_TARGET';END IF;\n")
    count = 2
    require(source.count(target) == count, 'NEED_RETENTION_NATIVE_UNKNOWN_TARGET_TRANSFORM')
    result = previous.transaction_body(source).replace(target, ' PERFORM pg_temp.wi70_target();\n')
    require('FROM uskoci_lab.environment_marker' not in result,
            'NEED_RETENTION_NATIVE_UNKNOWN_HOSTED_GUARD')
    return result


def seal_input_helpers(expected):
    """Expose the exact reviewed hash inputs in temporary read-only functions.

    Only one known outer UTF8/SHA256/hex envelope is removed. The SQL expression
    inside it, every FROM/WHERE clause, and all original production functions
    remain untouched. Each observed input must rehash to its actual seal.
    """
    previous = load_wi70()
    routines = {'schema_digest': 'closure_schema_digest_v5_139',
                'erasure_digest': 'closure_erasure_program_digest_v5',
                'source_digest': 'closure_source_digest_v5'}
    prefix = 'encode(extensions.digest(convert_to('
    suffix = ",'UTF8'),'sha256'),'hex')"
    helpers, pins = [], {}
    for key, name in routines.items():
        rows = [row for row in expected['function_definitions']
                if row['schema'] == 'private' and row['name'] == name]
        require(len(rows) == 1, 'NEED_RETENTION_SEAL_INPUT_DEFINITION_AMBIGUOUS')
        definition = rows[0]['definition']
        require('\n RETURNS text\n LANGUAGE sql\n' in definition,
                'NEED_RETENTION_SEAL_INPUT_LANGUAGE_CHANGED')
        body = previous.function_body(definition)
        require(body.count(prefix) == body.count(suffix) == 1,
                'NEED_RETENTION_SEAL_INPUT_ENVELOPE_CHANGED')
        query = previous.exact_replace(previous.exact_replace(body, prefix, ''), suffix, '')
        pins['private.' + name + '()'] = hashlib.md5(body.encode('utf-8')).hexdigest()
        helpers.append('CREATE FUNCTION pg_temp.retention_' + key + '_input() RETURNS text\n'
                       'LANGUAGE sql STABLE SET search_path=pg_catalog AS $raw_seal_input$'
                       + query + '$raw_seal_input$;\n')
    source = text(HERE / 'session-helpers.sql')
    source = previous.exact_replace(source, '__RETENTION_SEAL_INPUT_HELPERS__', '\n'.join(helpers))
    return previous.exact_replace(source, '__RETENTION_SEAL_BODY_PINS__', previous.quote(canonical(pins)))


def replay_receipt_valid(first, final):
    proof = final.get('sealReplay') or {}
    delta = proof.get('rawOidDelta') or {}
    changes = delta.get('functions') or []
    return (proof.get('status') == REPLAY_INPUT_STATUS
        and proof.get('firstForwardSeals') == first.get('seals')
        and proof.get('finalReplaySeals') == final.get('seals')
        and proof.get('normalizedInputSha256') == first.get('seals')
        and delta.get('type') == 'private.retention_storage_actions'
        and re.fullmatch('[1-9][0-9]{0,9}', delta.get('before', '')) is not None
        and re.fullmatch('[1-9][0-9]{0,9}', delta.get('after', '')) is not None
        and delta.get('before') != delta.get('after')
        and tuple(row.get('signature') for row in changes) == REPLAY_SIGNATURES
        and tuple(row.get('argumentIndex') for row in changes) == (1, 0))


def build_sql(before, inputs):
    previous = load_wi70()
    states = project_states(before)
    # Reuse the already reviewed owned-target, metadata and seal helpers only.
    helper = text(ROOT / WI70 / 'session-helpers.sql')
    helper = helper[:helper.index('CREATE FUNCTION pg_temp.wi70_physical()')]
    helper = previous.exact_replace(helper, '__CAPTURE_QUERY__', previous.capture_query(text(ROOT / CAPTURE)))
    helper = previous.exact_replace(helper, '__NORMALIZE_FIELDS__', ','.join(previous.quote(k) for k in previous.OBSERVATION_FIELDS))
    helper += seal_input_helpers(states['RETENTION_AFTER'])
    bucket_path = ROOT / 'scripts/lab/fresh-install-20261211/source/storage-buckets.json'
    buckets = json.loads(text(bucket_path))
    next(row for row in buckets if row['id'] == 'data-export-artifacts')['allowedMimeTypes'] = ['application/octet-stream']
    inserted = '\n'.join('INSERT INTO pg_temp.wi70_expected VALUES('
        + previous.quote(stage) + ',' + previous.quote(canonical(value)) + '::jsonb,'
        + previous.quote(canonical(buckets)) + '::jsonb);' for stage, value in states.items())
    pieces = {name: adapt(text(ROOT / PACKAGE / (name + '.sql')), name,
                         inputs['packageHashes'][PACKAGE + '/' + name + '.sql']) for name in ('forward', 'rollback')}
    signatures = [row['signature'] for row in inputs['manifest']['changed'] + inputs['manifest']['added']]
    require(len(signatures) == len(set(signatures)), 'NEED_RETENTION_NATIVE_DUPLICATE_ROUTINE_PIN')
    compile_all = ("SET LOCAL check_function_bodies=on;\nDO $compile$ DECLARE signature text; BEGIN\n"
        " FOREACH signature IN ARRAY ARRAY[" + ','.join(previous.quote(value) for value in signatures) + "] LOOP\n"
        " EXECUTE pg_get_functiondef(to_regprocedure(signature)); END LOOP; END $compile$;\n")
    phase = lambda name: 'SELECT pg_temp.retention_phase(' + previous.quote(name) + ');\n'
    output = ["BEGIN;\nSET LOCAL search_path=pg_catalog;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n",
        helper, inserted,
        "INSERT INTO pg_temp.wi70_seals VALUES('RETENTION_BASELINE',pg_temp.wi70_seal());\n",
        "CREATE TEMP TABLE retention_physical_before ON COMMIT DROP AS SELECT pg_temp.retention_physical() value;\n",
        phase('RETENTION_BASELINE'), "SAVEPOINT retention_exact_preimage;\n", pieces['forward'], compile_all,
        "INSERT INTO pg_temp.wi70_seals VALUES('RETENTION_AFTER',pg_temp.wi70_seal());\n", phase('RETENTION_FORWARD'),
        # Private psql state preserves exact metadata inputs through the
        # savepoint rollback. These contain no user rows or credentials and
        # are not emitted into the public phase receipts.
        "SELECT pg_temp.retention_seal_observation()::text AS retention_forward_inputs\n\\gset\n",
        pieces['rollback'], "SET LOCAL check_function_bodies=on;\n", phase('RETENTION_MANUAL_ROLLBACK'),
        "ROLLBACK TO SAVEPOINT retention_exact_preimage;\n",
        "DO $restore$ BEGIN IF pg_temp.retention_physical() IS DISTINCT FROM (SELECT value FROM pg_temp.retention_physical_before)"
        " THEN RAISE EXCEPTION 'NEED_RETENTION_NATIVE_PHYSICAL_RESTORE_MISMATCH'; END IF; END $restore$;\n",
        phase('RETENTION_SAVEPOINT_RESTORED'),
        pieces['forward'], compile_all,
        "SELECT pg_temp.retention_admit_final_replay(:'retention_forward_inputs'::jsonb);\n",
        phase('RETENTION_FINAL'), 'COMMIT;\n']
    return '\n'.join(output), states


def qualify_behavior(runner, expected_runtime):
    # The identical portable relational scenarios run with native PG17 and
    # real PostGIS, managed Auth tables and every original application guard.
    # Only the explicitly synthetic clock/source inputs are used, then fully
    # rolled back before any real HTTP identities or Storage objects are made.
    target = text(ROOT / WI70 / 'session-helpers.sql').split('CREATE TEMP TABLE wi70_expected', 1)[0]
    source = '\n'.join([
        "BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL statement_timeout='120s';",
        target, text(ROOT / PACKAGE / 'fixtures/scenario-setup.sql'),
        text(ROOT / PACKAGE / 'fixtures/policy.sql'), 'SELECT pg_temp.o10_enable_source();',
        text(ROOT / PACKAGE / 'fixtures/behavior.sql'), 'SELECT pg_temp.o10_restore_source();',
        "SELECT jsonb_build_object('status','O10_ORIGINAL_SOURCE_RESTORED',"
        "'ready',private.retention_ai_source_ready(),'sourceDigest',private.closure_source_digest_v5(),"
        "'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5());",
        'ROLLBACK;'])
    rows = [json.loads(line) for line in runner.database('need-retention-native-behavior', source,
             bootstrap=True).splitlines() if line.startswith('{')]
    results = [row for row in rows if row.get('status') == 'O10_RETENTION_BEHAVIOR_PASS']
    restored = [row for row in rows if row.get('status') == 'O10_ORIGINAL_SOURCE_RESTORED']
    required_cases = {'immediate-purpose-private-copies', 'thirty-day-canonical-terminal-delete',
        'hold-after-claim', 'policy-after-claim', 'source-after-claim', 'storage-pending-retains-parents',
        'security-message-scope-and-bounded-fairness', 'security-message-ninety-day-expiry',
        'shared-reference-preserves-other-task', 'immutable-multi-task-export-generation'}
    require(len(results) == len(restored) == 1 and results[0].get('checks') == len(required_cases)
            and {row.get('name') for row in results[0].get('results', [])} == required_cases
            and restored[0].get('ready') is False
            and all(restored[0].get(key) == expected_runtime.get(key)
                    for key in ('sourceDigest', 'schemaDigest', 'erasureDigest')),
            'NEED_RETENTION_NATIVE_BEHAVIOR_NOT_CONFIRMED')
    after = runner.json_query('need-retention-after-behavior',
        text(ROOT / 'scripts/lab/fresh-install-20261211/source/current-runtime-readback.sql'))
    require(after == expected_runtime, 'NEED_RETENTION_NATIVE_BEHAVIOR_ROLLBACK_MISMATCH')
    absent = runner.json_query('need-retention-fixture-rollback', "BEGIN READ ONLY; SELECT jsonb_build_object("
        "'users',(SELECT count(*) FROM auth.users),'objects',(SELECT count(*) FROM storage.objects),"
        "'jobs',(SELECT count(*) FROM private.retention_jobs),'actions',(SELECT count(*) FROM private.retention_storage_actions),"
        "'policies',(SELECT count(*) FROM private.retention_policy_sets)); ROLLBACK;")
    require(set(absent) == {'users', 'objects', 'jobs', 'actions', 'policies'}
            and all(value == 0 for value in absent.values()), 'NEED_RETENTION_NATIVE_FIXTURE_RESIDUE')
    proof = {'scope': SCOPE, 'sourceSha': runner.source_sha, 'sourceSqlSha256': sha(source.encode('utf-8')),
             'behavior': results[0], 'sourceRestore': restored[0], 'fixtureRollback': absent,
             'platform': 'ACTUAL_OWNED_POSTGRES17_POSTGIS_MANAGED_AUTH_STORAGE_NO_PLATFORM_MOCKS',
             'storageAbsence': 'NOT_CLAIMED_BY_SQL_SCENARIOS_HTTP_PROOF_REQUIRED',
             'hostedDeployment': False, 'policyActivated': False}
    (Path(runner.proofs) / 'need-retention-native-behavior.json').write_text(
        json.dumps(proof, ensure_ascii=False, indent=2) + '\n')
    return proof


def qualify_candidate(runner, installed, installed_manifest):
    require(runner.scenario == 'need-retention-candidate', 'NEED_RETENTION_NATIVE_SCENARIO_REQUIRED')
    previous = load_wi70()
    ownership = previous.assert_owned_runner(runner)
    inputs = verified_inputs()
    try:
        prerequisite = previous.qualify_candidate(runner, installed, installed_manifest)
    except previous.Refused as error:
        raise Refused(str(error)) from None
    (Path(runner.proofs) / 'prerequisite-sql006-wi70-rehearsal.json').write_text(
        json.dumps(prerequisite, ensure_ascii=False, indent=2) + '\n')
    before = runner.json_query('retention-771-preimage', text(ROOT / CAPTURE))
    require(normalize_capture(before) == previous.expected_states(installed)['WI70_AFTER'],
            'NEED_RETENTION_NATIVE_771_PREIMAGE_MISMATCH')
    source, expected = build_sql(before, inputs)
    private_sql = Path(runner.private) / 'need-retention-native-rehearsal.sql'
    private_sql.write_bytes(source.encode('utf-8'))
    private_sql.chmod(0o600)
    try:
        stdout = runner.database('need-retention-native-rehearsal', source, bootstrap=True)
    except Exception:
        receipts = []
        output = Path(runner.private) / 'need-retention-native-rehearsal.stdout'
        if output.is_file():
            for line in text(output).splitlines():
                try:
                    row = json.loads(line)
                    if row.get('phase') in PHASES and row.get('scope') == SCOPE:
                        receipts.append({key: row.get(key) for key in ('phase', 'scope',
                            'applicationFunctions', 'applicationRelations', 'metadataSha256',
                            'seals', 'sealReplay', 'readiness', 'bindingsUnbound', 'checkFunctionBodies')})
                except (ValueError, TypeError, AttributeError):
                    continue
        failure = {'status': 'ISOLATED_NATIVE_NEED_RETENTION_REHEARSAL_FAILED', 'scope': SCOPE,
            'sourceSha': runner.source_sha, 'completedPhases': receipts,
            'rehearsalSqlSha256': sha(source.encode('utf-8')),
            'commitOutcome': 'UNCONFIRMED_NO_NATIVE_PASS', 'hostedDeployment': False}
        (Path(runner.proofs) / 'need-retention-native-phases-failed.json').write_text(
            json.dumps(failure, ensure_ascii=False, indent=2) + '\n')
        raise
    phases = [json.loads(line) for line in stdout.splitlines() if line.startswith('{')]
    # The unchanged forward SQL emits a source-readback row as well.
    phases = [row for row in phases if row.get('phase') in PHASES]
    require(tuple(row.get('phase') for row in phases) == PHASES,
            'NEED_RETENTION_NATIVE_PHASE_RECEIPT_MISMATCH')
    counts = (771, inputs['manifest']['afterFunctionCount'], 771, 771, inputs['manifest']['afterFunctionCount'])
    require(all(row.get('applicationFunctions') == count
                and row.get('applicationRelations') == (169 if count == 771 else 170)
                and row.get('readiness') is False and row.get('bindingsUnbound') is True
                and row.get('checkFunctionBodies') == 'on' for row, count in zip(phases, counts)),
            'NEED_RETENTION_NATIVE_PHASE_CONTRACT_MISMATCH')
    require(phases[0]['seals'] == phases[2]['seals'] == phases[3]['seals']
            and phases[1]['metadataSha256'] == phases[4]['metadataSha256']
            and phases[1]['seals']['schema_digest'] == phases[4]['seals']['schema_digest']
            and replay_receipt_valid(phases[1], phases[4])
            and phases[0]['physicalSha256'] == phases[3]['physicalSha256'],
            'NEED_RETENTION_NATIVE_REPLAY_RESTORE_MISMATCH')
    final = runner.json_query('need-retention-native-final-runtime',
        text(ROOT / 'scripts/lab/fresh-install-20261211/source/current-runtime-readback.sql'))
    seals = {'source_digest': final.get('sourceDigest'), 'schema_digest': final.get('schemaDigest'),
             'erasure_digest': final.get('erasureDigest')}
    require(seals == phases[-1]['seals'] and final.get('retentionAiSourceReady') is False
            and final.get('bindingsUnbound') is True, 'NEED_RETENTION_NATIVE_COMMITTED_READBACK_MISMATCH')
    behavior = qualify_behavior(runner, final)
    return {'status': STATUS, 'scope': SCOPE, 'sourceSha': runner.source_sha, 'ownedDatabase': ownership,
        'packageHashes': {**prerequisite['packageHashes'], **inputs['packageHashes']},
        'prerequisite': prerequisite, 'rehearsalSqlSha256': sha(source.encode('utf-8')), 'phases': phases,
        'expectedFunctionCount': inputs['manifest']['afterFunctionCount'],
        'actualFunctionCount': phases[-1]['applicationFunctions'], 'expectedRelationCount': 170,
        'finalReadback': final, 'finalStorageBuckets': phases[-1]['buckets'],
        'nativeBehavior': behavior,
        'metadataParity': 'FULL_EXPECTED_POSTIMAGE_AT_EVERY_PHASE',
        'sealReplay': phases[-1]['sealReplay'],
        'physicalRestore': 'EXACT_ORIGINAL_PG_ATTRIBUTE_AFTER_SAVEPOINT',
        'functionValidation': 'ALL_CHANGED_AND_NEW_DEFINITIONS_RECOMPILED_WITH_BODY_CHECKS_ON',
        'boundaries': {'hostedDeployment': False, 'labSnapshotUpdated': False, 'readinessAdvanced': False,
                       'policyActivated': False, 'physicalDevice': False}}
