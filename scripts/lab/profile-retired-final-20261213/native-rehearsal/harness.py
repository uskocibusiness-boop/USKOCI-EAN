"""SQL004 replay on the existing fresh runner's owned PG17 stack.

The exact qualified 797 installer/reference are installed once by that runner.
Only the reviewed 797 -> 795 delta runs here; older migration rehearsals and
behavior fixtures are not rerun. No hosted marker or copied OID seal is used.
"""
from __future__ import annotations

import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
PACKAGE = 'scripts/lab/profile-retired-final-20261213'
WI70 = 'scripts/lab/export-parts-20261213/native-rehearsal'
CAPTURE = 'scripts/bootstrap/capture-metadata.sql'
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
STATUS = 'ISOLATED_NATIVE_PROFILE_RETIRED_REHEARSAL_PASS'
SOURCE = 'c8e85d42f4def03667911eb7592825275b86f94b'
RUN = 49159911907
PHASES = ('PROFILE_BASELINE', 'PROFILE_FORWARD', 'PROFILE_SAVEPOINT_RESTORED', 'PROFILE_FINAL')
PARITY_FIELDS = ('sections', 'sequence_options_sha256', 'captured_view_definition_sha256',
                 'application_event_triggers_sha256', 'pre_request')


class Refused(RuntimeError):
    pass


def require(value, code):
    if not value:
        raise Refused(code)


def sha(value):
    return hashlib.sha256(value).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False)


def text(path):
    return Path(path).read_bytes().decode('utf-8')


def previous():
    name = 'profile_existing_native_helpers'
    if name not in sys.modules:
        spec = importlib.util.spec_from_file_location(name, ROOT / WI70 / 'harness.py')
        module = importlib.util.module_from_spec(spec)
        sys.modules[name] = module
        spec.loader.exec_module(module)
    return sys.modules[name]


def normalize_capture(capture):
    return previous().normalize_capture(capture)


def verified_inputs(root=ROOT):
    root = Path(root)
    directory = root / PACKAGE
    raw = (directory / 'manifest.json').read_bytes()
    manifest = json.loads(raw)
    require(manifest.get('scope') == 'SQL004_RETIRED_PROFILE_FOUR_COLUMNS'
            and manifest.get('beforeFunctionCount') == 797 and manifest.get('afterFunctionCount') == 795
            and manifest.get('relationCount') == 170 and manifest.get('added') == []
            and manifest.get('readinessActivated') is False and manifest.get('bindingsWritten') is False
            and manifest.get('newRuntimeObjects') == []
            and manifest.get('finalIntegrationAdmission') == 'QUALIFIED_797_SQL_HTTP_AUTH_SOURCE',
            'PROFILE_NATIVE_QUALIFIED_PACKAGE_REQUIRED')
    require(manifest.get('nativeRun') == RUN and manifest.get('nativeSourceCommit') == SOURCE,
            'PROFILE_NATIVE_QUALIFIED_SOURCE_REQUIRED')
    hashes = {PACKAGE + '/manifest.json': sha(raw)}
    for name, pin in manifest['files'].items():
        require(Path(name).name == name and re.fullmatch('[a-f0-9]{64}', pin or '')
                and sha((directory / name).read_bytes()) == pin,
                'PROFILE_NATIVE_PACKAGE_MEMBER_CHANGED')
        hashes[PACKAGE + '/' + name] = pin
    require(sha((directory / 'preimage.json').read_bytes()) == manifest['preimageSha256'],
            'PROFILE_NATIVE_PREIMAGE_CHANGED')
    hashes[PACKAGE + '/preimage.json'] = manifest['preimageSha256']
    sources = {}
    for relative, pin in manifest['sources'].items():
        require(not Path(relative).is_absolute() and '..' not in Path(relative).parts
                and relative.startswith(f'scripts/lab/fresh-install-20261211/ci/run-{RUN}/proofs/')
                and re.fullmatch('[a-f0-9]{64}', pin or ''), 'PROFILE_NATIVE_SOURCE_PATH_INVALID')
        path = root / relative
        require(path.is_file() and sha(path.read_bytes()) == pin, 'PROFILE_NATIVE_ARCHIVE_SOURCE_CHANGED')
        require(path.name not in sources, 'PROFILE_NATIVE_AMBIGUOUS_ARCHIVE_SOURCE')
        sources[path.name] = path
        hashes[relative] = pin
    for relative in ('native-rehearsal/harness.py', 'native-rehearsal/session-helpers.sql'):
        hashes[PACKAGE + '/' + relative] = sha((directory / relative).read_bytes())
    for relative in (WI70 + '/harness.py', WI70 + '/session-helpers.sql', CAPTURE,
                     'scripts/lab/need-retention-20261213/manifest.json'):
        hashes[relative] = sha((root / relative).read_bytes())
    return {'manifest': manifest, 'packageHashes': hashes, 'sources': sources,
            'delta': json.loads((directory / 'expected-catalog-delta.json').read_bytes())}


def qualified_baseline(root=ROOT):
    root = Path(root)
    inputs = verified_inputs(root)
    paths = inputs['sources']
    required = {'isolated-candidate-application.sql', 'candidate-object-provenance.json',
        'candidate-generation-coverage.json', 'isolated-candidate-reference.sql',
        'candidate-reference-manifest.json', 'candidate-buckets.json', 'candidate-post-commit-parity.json',
        'candidate-sql-rehearsal.json', 'qualification.json', 'candidate-current-runtime-readback.json',
        'application-parity-after-http.json', 'application-parity-after-auth.json'}
    require(required <= paths.keys(), 'PROFILE_NATIVE_COMPLETE_797_ARCHIVE_REQUIRED')
    read = lambda name: json.loads(paths[name].read_bytes())
    manifest, coverage, qualification = (read(name) for name in
        ('candidate-object-provenance.json', 'candidate-generation-coverage.json', 'qualification.json'))
    sql_sha = sha(paths['isolated-candidate-application.sql'].read_bytes())
    require(qualification.get('status') == 'ISOLATED_NEED_RETENTION_CANDIDATE_SQL_HTTP_AUTH_PASS'
            and qualification.get('scenario') == 'need-retention-candidate'
            and qualification.get('sourceSha') == SOURCE and qualification.get('scope') == SCOPE
            and qualification.get('sourceSqlSha256') == sql_sha
            and qualification.get('captureSha256') == manifest.get('input_capture_sha256')
            and qualification.get('applicationCatalogAfterHttp') == 'NORMALIZED_OBJECT_PARITY_PASS'
            and qualification.get('applicationCatalogAfterAuth') == 'NORMALIZED_OBJECT_PARITY_PASS',
            'PROFILE_NATIVE_797_SQL_HTTP_AUTH_PASS_REQUIRED')
    require(manifest.get('unit') == 'R01_BOOTSTRAP_OBJECT_PROVENANCE'
            and manifest.get('qualification_scope') == SCOPE and manifest.get('sql_sha256') == sql_sha
            and manifest['sections']['function_inventory']['row_count'] == 797
            and manifest['sections']['application_relations']['row_count'] == 170
            and coverage.get('input_capture_sha256') == manifest['input_capture_sha256']
            and coverage.get('output_sql_sha256') == sql_sha
            and not coverage['publication_risks']['blocking'], 'PROFILE_NATIVE_797_PROVENANCE_REQUIRED')
    parity, receipt, reference, buckets, runtime = (read(name) for name in
        ('candidate-post-commit-parity.json', 'candidate-sql-rehearsal.json',
         'candidate-reference-manifest.json', 'candidate-buckets.json', 'candidate-current-runtime-readback.json'))
    require(parity.get('status') == 'PASS' and parity.get('scope') == SCOPE and parity.get('sourceSha') == SOURCE
            and parity.get('actualSha256') == parity.get('expectedSha256')
            and re.fullmatch('[a-f0-9]{64}', parity.get('actualSha256', '')),
            'PROFILE_NATIVE_797_POST_COMMIT_PARITY_REQUIRED')
    for name in ('application-parity-after-http.json', 'application-parity-after-auth.json'):
        proof = read(name)
        require(proof.get('status') == 'PASS' and proof.get('compared') == list(PARITY_FIELDS)
                and proof.get('differences') == [], 'PROFILE_NATIVE_797_COMPLETE_LIFECYCLE_PARITY_REQUIRED')
    retention_path = 'scripts/lab/need-retention-20261213/manifest.json'
    retention_sha = sha((Path(root) / retention_path).read_bytes())
    require(receipt.get('status') == 'ISOLATED_NATIVE_NEED_RETENTION_REHEARSAL_PASS'
            and receipt.get('scope') == SCOPE and receipt.get('sourceSha') == SOURCE
            and receipt.get('expectedFunctionCount') == receipt.get('actualFunctionCount') == 797
            and receipt.get('expectedRelationCount') == 170
            and receipt.get('packageHashes', {}).get(retention_path) == retention_sha,
            'PROFILE_NATIVE_797_REPLAY_RECEIPT_REQUIRED')
    require(reference.get('schemaVersion') == 'USKOCI_CURRENT_REFERENCE_SEED_V1'
            and reference.get('captureSha256') == manifest['input_capture_sha256']
            and reference.get('sqlSha256') == sha(paths['isolated-candidate-reference.sql'].read_bytes())
            and reference.get('counts', {}).get('closure_dataset_catalog_v5') == 15
            and reference.get('closureRelations') == 127
            and reference.get('retentionSuccessor', {}).get('manifestSha256') == retention_sha,
            'PROFILE_NATIVE_797_REFERENCE_REQUIRED')
    require(buckets.get('status') == 'PASS' and buckets.get('buckets') == receipt.get('finalStorageBuckets')
            and runtime.get('retentionAiSourceReady') is False and runtime.get('bindingsUnbound') is True
            and all(runtime.get(k) == receipt.get('finalReadback', {}).get(k)
                    for k in ('schemaDigest', 'sourceDigest', 'erasureDigest')),
            'PROFILE_NATIVE_797_CLOSED_RUNTIME_REQUIRED')
    qualified = {'runId': RUN, 'sourceSha': SOURCE,
        'qualificationSha256': sha(paths['qualification.json'].read_bytes()),
        'qualificationPath': str(paths['qualification.json'].relative_to(root)),
        'captureSha256': manifest['input_capture_sha256'], 'sourceSqlSha256': sql_sha,
        'manifestSha256': sha(paths['candidate-object-provenance.json'].read_bytes()),
        'status': qualification['status'], 'applicationFunctions': 797, 'applicationRelations': 170,
        'sourcePurpose': 'QUALIFIED_NATIVE_797_PREIMAGE_NOT_CURRENT_HOSTED_LAB'}
    return {**inputs, 'manifest': manifest, 'coverage': coverage, 'qualification': qualified,
        'sqlPath': paths['isolated-candidate-application.sql'], 'referencePath': paths['isolated-candidate-reference.sql'],
        'referenceManifest': reference, 'buckets': buckets['buckets'],
        'runtime': {k: v for k, v in runtime.items() if k not in ('digestComparison', 'qualification')}}


def row_identity(section, row):
    if section in ('function_inventory', 'function_definitions'):
        return f"{row['schema']}.{row['name']}({row['identity_arguments']})"
    if section in ('triggers', 'constraints', 'indexes', 'policies'):
        return f"{row['schema']}.{row['relation']}.{row['name']}"
    return f"{row['schema']}.{row['name']}"


def replace_rows(rows, section, changes):
    values = {row_identity(section, row): row for row in rows}
    require(len(values) == len(rows), 'PROFILE_NATIVE_DUPLICATE_METADATA')
    for key, before, after in changes:
        require(values.get(key) == before, 'PROFILE_NATIVE_METADATA_PREIMAGE_MISMATCH')
        if after is None:
            del values[key]
        else:
            values[key] = copy.deepcopy(after)
    return [values[key] for key in sorted(values)]


def expected_states(installed):
    delta = verified_inputs()['delta']
    before = normalize_capture(installed)
    out = copy.deepcopy(before)
    catalog = out['catalog_sections']
    require(delta.get('status') == 'DERIVED_EXPECTATION_NOT_NATIVE_PROOF'
            and delta.get('beforeFunctionCount') == 797 and delta.get('afterFunctionCount') == 795
            and len(delta.get('functions', [])) == 5
            and out['function_inventory'] == catalog['function_inventory'], 'PROFILE_NATIVE_DELTA_REQUIRED')
    changes = [(r['identity'], r['before'], r['after']) for r in delta['functions']]
    catalog['function_inventory'] = replace_rows(catalog['function_inventory'], 'function_inventory', changes)
    out['function_inventory'] = copy.deepcopy(catalog['function_inventory'])
    definitions = {row_identity('function_definitions', row): row for row in out['function_definitions']}
    for change in delta['functions']:
        old = definitions.get(change['identity'])
        require(old is not None and old['definition'] == change['beforeDefinition'],
                'PROFILE_NATIVE_DEFINITION_PREIMAGE_MISMATCH')
        if change['after'] is None:
            del definitions[change['identity']]
        else:
            old['definition'] = change['afterDefinition']
    out['function_definitions'] = [definitions[key] for key in sorted(definitions)]
    relation = delta['relation']
    catalog['application_relations'] = replace_rows(catalog['application_relations'], 'application_relations',
        [('public.app_profiles', relation['before'], relation['after'])])
    for section, images in delta['sections'].items():
        current = [r for r in catalog[section] if r['schema'] == 'public' and r.get('relation') == 'app_profiles']
        require(current == images['before'], 'PROFILE_NATIVE_PROFILE_SECTION_PREIMAGE_MISMATCH')
        keep = {row_identity(section, row): row for row in images['after']}
        changes = [(row_identity(section, row), row, keep.pop(row_identity(section, row), None)) for row in current]
        require(not keep, 'PROFILE_NATIVE_UNEXPECTED_NEW_PROFILE_OBJECT')
        catalog[section] = replace_rows(catalog[section], section, changes)
    require(sum(row['schema'] in ('public', 'private', 'rls_private') for row in catalog['function_inventory']) == 795
            and len(catalog['application_relations']) == 170, 'PROFILE_NATIVE_EXPECTED_COUNTS_MISMATCH')
    return {'PROFILE_BASELINE': before, 'PROFILE_AFTER': out}


def adapt(source, pin):
    require(sha(source.encode('utf-8')) == pin, 'PROFILE_NATIVE_FORWARD_SOURCE_CHANGED')
    target = (" IF current_user<>'postgres' OR current_database()<>'postgres'\n"
        " OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1\n"
        " OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'\n"
        " AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')\n"
        " THEN RAISE EXCEPTION 'PROFILE_RETIRE_WRONG_TARGET';END IF;\n")
    require(source.count(target) == 2, 'PROFILE_NATIVE_UNKNOWN_TARGET_TRANSFORM')
    value = previous().transaction_body(source).replace(target, ' PERFORM pg_temp.wi70_target();\n')
    require('uskoci_lab.environment_marker' not in value, 'PROFILE_NATIVE_UNKNOWN_HOSTED_GUARD')
    return value


def build_sql(installed, inputs):
    helper = previous()
    states = expected_states(installed)
    shared = text(ROOT / WI70 / 'session-helpers.sql').split('CREATE FUNCTION pg_temp.wi70_physical()', 1)[0]
    shared = helper.exact_replace(shared, '__CAPTURE_QUERY__', helper.capture_query(text(ROOT / CAPTURE)))
    shared = helper.exact_replace(shared, '__NORMALIZE_FIELDS__', ','.join(helper.quote(k) for k in helper.OBSERVATION_FIELDS))
    buckets = qualified_baseline()['buckets']
    insert = '\n'.join('INSERT INTO pg_temp.wi70_expected VALUES(' + helper.quote(stage) + ','
        + helper.quote(canonical(value)) + '::jsonb,' + helper.quote(canonical(buckets)) + '::jsonb);'
        for stage, value in states.items())
    forward = adapt(text(ROOT / PACKAGE / 'forward.sql'), inputs['manifest']['files']['forward.sql'])
    phase = lambda name: 'SELECT pg_temp.profile_phase(' + helper.quote(name) + ');\n'
    return '\n'.join(["BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='120s';",
        shared, text(HERE / 'session-helpers.sql'), insert,
        "CREATE TEMP TABLE profile_physical_before ON COMMIT DROP AS SELECT pg_temp.profile_physical() value;",
        "INSERT INTO pg_temp.wi70_seals VALUES('PROFILE_BASELINE',pg_temp.profile_seal());",
        phase('PROFILE_BASELINE'), 'SAVEPOINT profile_exact_preimage;', forward,
        "INSERT INTO pg_temp.wi70_seals VALUES('PROFILE_AFTER',pg_temp.profile_seal());", phase('PROFILE_FORWARD'),
        "SELECT pg_temp.profile_seal()::text AS profile_forward_seals\n\\gset",
        'ROLLBACK TO SAVEPOINT profile_exact_preimage;',
        "DO $restore$ BEGIN IF pg_temp.profile_physical() IS DISTINCT FROM (SELECT value FROM pg_temp.profile_physical_before)"
        " THEN RAISE EXCEPTION 'PROFILE_NATIVE_PHYSICAL_RESTORE_MISMATCH';END IF; END $restore$;",
        phase('PROFILE_SAVEPOINT_RESTORED'), forward,
        "INSERT INTO pg_temp.wi70_seals VALUES('PROFILE_AFTER',:'profile_forward_seals'::jsonb);",
        phase('PROFILE_FINAL'), 'COMMIT;']), states


def validate_installed(installed, installed_manifest, baseline):
    require(all(installed_manifest.get(k) == baseline['manifest'].get(k) for k in PARITY_FIELDS),
            'PROFILE_NATIVE_INSTALLED_797_PARITY_REQUIRED')
    require(installed.get('unit') == 'R01_BOOTSTRAP_METADATA_ONLY' and installed.get('format_version') == 3
            and installed.get('server_version_num', 0) // 10000 == 17
            and installed.get('transaction_read_only') == 'on' and installed.get('database_name') == 'postgres',
            'PROFILE_NATIVE_REAL_CAPTURE_REQUIRED')
    # A correct manifest cannot stand in for a different capture or definition.
    bootstrap = str(ROOT / 'scripts/bootstrap')
    if bootstrap not in sys.path:
        sys.path.insert(0, bootstrap)
    generator = previous().load_module('profile_baseline_generator', Path(bootstrap) / 'generate.py')
    with tempfile.TemporaryDirectory(prefix='uskoci-profile-baseline-') as directory:
        path = Path(directory) / 'capture.json'
        path.write_bytes(canonical({'data': installed}).encode('utf-8'))
        path.chmod(0o600)
        try:
            _, observed, _ = generator.build(path, sha(path.read_bytes()), qualification_scope=SCOPE)
        except Exception as error:
            raise Refused('PROFILE_NATIVE_CAPTURE_REBUILD_REFUSED') from error
    require(all(observed.get(k) == baseline['manifest'].get(k) for k in PARITY_FIELDS),
            'PROFILE_NATIVE_CAPTURE_PARITY_MISMATCH')


def phase_receipt(row, buckets):
    phase = row.get('phase')
    require(phase in PHASES and row.get('scope') == SCOPE
            and row.get('applicationFunctions') == (797 if phase in (PHASES[0], PHASES[2]) else 795)
            and row.get('applicationRelations') == 170 and row.get('readiness') is False
            and row.get('bindingsUnbound') is True and row.get('checkFunctionBodies') == 'on'
            and all(isinstance(row.get(k), str) and re.fullmatch('[a-f0-9]{64}', row[k])
                    for k in ('metadataSha256', 'functionDefinitionsSha256', 'physicalSha256'))
            and isinstance(row.get('seals'), dict)
            and set(row['seals']) == {'source_digest', 'schema_digest', 'erasure_digest', 'export_projection_digest'}
            and all(isinstance(v, str) and re.fullmatch('[a-f0-9]{64}', v) for v in row['seals'].values())
            and row.get('buckets') == buckets, 'PROFILE_NATIVE_PHASE_CONTRACT_MISMATCH')
    return {key: row[key] for key in ('phase', 'scope', 'applicationFunctions', 'applicationRelations',
        'metadataSha256', 'functionDefinitionsSha256', 'physicalSha256', 'seals', 'readiness',
        'bindingsUnbound', 'checkFunctionBodies', 'buckets')}


def qualify_candidate(runner, installed, installed_manifest):
    require(runner.scenario == 'profile-retired-candidate', 'PROFILE_NATIVE_SCENARIO_REQUIRED')
    helper = previous()
    ownership = helper.assert_owned_runner(runner)
    inputs, baseline = verified_inputs(), qualified_baseline()
    validate_installed(installed, installed_manifest, baseline)
    source, _ = build_sql(installed, inputs)
    private = Path(runner.private) / 'profile-retired-native-rehearsal.sql'
    private.write_bytes(source.encode('utf-8'))
    private.chmod(0o600)
    try:
        stdout = runner.database('profile-retired-native-rehearsal', source, bootstrap=True)
    except Exception:
        rows = []
        path = Path(runner.private) / 'profile-retired-native-rehearsal.stdout'
        if path.is_file():
            for line in text(path).splitlines():
                try:
                    row = json.loads(line)
                    if row.get('phase') == PHASES[len(rows)]:
                        rows.append(phase_receipt(row, baseline['buckets']))
                except (ValueError, TypeError, AttributeError, IndexError, Refused):
                    continue
        (Path(runner.proofs) / 'profile-native-phases-failed.json').write_text(json.dumps({
            'status': 'ISOLATED_NATIVE_PROFILE_RETIRED_REHEARSAL_FAILED', 'sourceSha': runner.source_sha,
            'completedPhases': rows, 'rehearsalSqlSha256': sha(source.encode('utf-8')),
            'commitOutcome': 'UNCONFIRMED_NO_NATIVE_PASS', 'hostedDeployment': False}, indent=2) + '\n')
        raise
    phases = [json.loads(line) for line in stdout.splitlines() if line.startswith('{')]
    phases = [phase_receipt(row, baseline['buckets']) for row in phases if row.get('phase') in PHASES]
    require(tuple(row.get('phase') for row in phases) == PHASES, 'PROFILE_NATIVE_PHASE_RECEIPT_MISMATCH')
    for a, b in ((0, 2), (1, 3)):
        require(all(phases[a][k] == phases[b][k] for k in ('metadataSha256', 'functionDefinitionsSha256', 'seals', 'physicalSha256')),
                'PROFILE_NATIVE_EXACT_REPLAY_RESTORE_MISMATCH')
    final = runner.json_query('profile-native-final-runtime',
        text(ROOT / 'scripts/lab/fresh-install-20261211/source/current-runtime-readback.sql'))
    require(final.get('retentionAiSourceReady') is False and final.get('bindingsUnbound') is True
            and all(final.get(key) == phases[-1]['seals'][name] for key, name in
                (('sourceDigest', 'source_digest'), ('schemaDigest', 'schema_digest'), ('erasureDigest', 'erasure_digest'))),
            'PROFILE_NATIVE_COMMITTED_READBACK_MISMATCH')
    return {'status': STATUS, 'scope': SCOPE, 'sourceSha': runner.source_sha, 'ownedDatabase': ownership,
        'packageHashes': inputs['packageHashes'], 'qualifiedBaseline': baseline['qualification'],
        'rehearsalSqlSha256': sha(source.encode('utf-8')), 'phases': phases,
        'expectedFunctionCount': 795, 'actualFunctionCount': 795, 'expectedRelationCount': 170,
        'finalReadback': final, 'finalStorageBuckets': phases[-1]['buckets'],
        'finalExportProjectionDigest': phases[-1]['seals']['export_projection_digest'],
        'metadataParity': 'FULL_EXPECTED_POSTIMAGE_AT_EVERY_PHASE',
        'physicalRestore': 'EXACT_ORIGINAL_PG_ATTRIBUTE_AFTER_SAVEPOINT',
        'functionValidation': 'UNCHANGED_COMPLETE_DEFINITIONS_WITH_BODY_CHECKS_ON',
        'boundaries': {'hostedDeployment': False, 'labSnapshotUpdated': False, 'readinessAdvanced': False,
                       'policyActivated': False, 'physicalDevice': False}}
