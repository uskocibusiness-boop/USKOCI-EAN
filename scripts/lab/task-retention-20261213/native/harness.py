"""O-10 native kvalifikacija na postojećem owned runneru, posle SQL006/WI70.

Hosted ulazi, lažni LAB marker i promena trajnog R10 autoriteta nisu dozvoljeni.
Pinovane SQL bajtove čitamo bez normalizacije CR/LF. Kataloški postimage je
unapred izveden iz pregledanog ugovora, a ne preuzet iz DDL rezultata.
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
import time

HERE = Path(__file__).resolve().parent
PACKAGE = HERE.parent
ROOT = HERE.parents[3]
FRESH = ROOT / 'scripts/lab/fresh-install-20261211'
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
STATUS = 'ISOLATED_NATIVE_O10_RETENTION_PASS'
PHASES = ('O10_BASELINE', 'O10_FORWARD', 'O10_MANUAL_ROLLBACK', 'O10_SAVEPOINT_RESTORED', 'O10_FINAL')
TABLES = ('private.retention_jobs', 'private.retention_scan_cursors', 'public.needs')


class Refused(RuntimeError):
    pass


def require(value, code):
    if not value:
        raise Refused(code)


def read(path):
    return Path(path).read_bytes().decode('utf-8')


def sha(value):
    return hashlib.sha256(value).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False)


def quote(value):
    return "'" + value.replace("'", "''") + "'"


def exact(text, old, new, count=1):
    require(old and text.count(old) == count, 'O10_NATIVE_NEPOZNATA_TRANSFORMACIJA')
    return text.replace(old, new)


def wi70_module(root=ROOT):
    path = Path(root) / 'scripts/lab/export-parts-20261213/native-rehearsal/harness.py'
    spec = importlib.util.spec_from_file_location('o10_wi70_native', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def verified_inputs(root=ROOT):
    root = Path(root)
    inputs = json.loads(read(root / 'scripts/lab/task-retention-20261213/native/inputs.json'))
    require(inputs.get('schemaVersion') == 'O10_NATIVE_PINOVANI_ULAZI_V1', 'O10_NATIVE_ULAZNI_UGOVOR_PROMENJEN')
    for name, expected in inputs['files'].items():
        require(not Path(name).is_absolute() and '..' not in Path(name).parts
                and sha((root / name).read_bytes()) == expected, 'O10_NATIVE_PINOVANI_IZVOR_PROMENJEN')
    package = root / 'scripts/lab/task-retention-20261213'
    manifest = json.loads(read(package / 'manifest.json'))
    require(manifest['schema'] == 'O10_TASK_RETENTION_CANDIDATE_V1'
            and len(manifest['modifiedFunctions']) == 13 and len(manifest['newFunctions']) == 5
            and manifest['relations'] == 51 and manifest['readinessAdvanced'] is False
            and manifest['hostedApplied'] is False and manifest['hostedPreimageCaptured'] is False,
            'O10_NATIVE_OBUHVAT_IZVORA_PROMENJEN')
    hashes = dict(inputs['files'])
    for name, expected in manifest['files'].items():
        require(Path(name).name == name and sha((package / name).read_bytes()) == expected,
                'O10_NATIVE_CLAN_PAKETA_PROMENJEN')
        hashes['scripts/lab/task-retention-20261213/' + name] = expected
    preimage = json.loads(read(package / 'preimage.json'))
    require(sha((root / preimage['source']).read_bytes()) == preimage['source_sha256']
            == 'e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a',
            'O10_NATIVE_RAW_PREIMAGE_PROMENJEN')
    h = wi70_module(root)
    raw_source = read(root / preimage['source'])
    for row in preimage['functions']:
        matches = re.findall(r'CREATE OR REPLACE FUNCTION ' + re.escape(row['name'])
                             + r'\([\s\S]*?AS \$function\$[\s\S]*?\$function\$;', raw_source)
        require(len(matches) == 1 and h.function_body(matches[0]) == h.function_body(row['definition'])
                and h.md5(h.function_body(row['definition'])) == row['body_md5'],
                'O10_NATIVE_PREIMAGE_BAJTOVI_PROMENJENI')
    contract = json.loads(read(package / 'native/catalog-contract.json'))
    require(contract['schemaSha256'] == manifest['files']['schema.sql']
            and contract['definitionsSha256'] == manifest['files']['definitions.sql'],
            'O10_NATIVE_KATALOSKI_UGOVOR_PROMENJEN')
    for name in ('harness.py', 'session-helpers.sql', 'fixture.sql', 'behavior.sql', 'race-setup.sql',
                 'race-executor-a.sql', 'race-executor-b.sql', 'race-readback.sql', 'inputs.json'):
        relative = 'scripts/lab/task-retention-20261213/native/' + name
        hashes[relative] = sha((root / relative).read_bytes())
    return {'manifest': manifest, 'preimage': preimage, 'contract': contract, 'packageHashes': hashes}


def expected_states(baseline, inputs, root=ROOT):
    h = wi70_module(root)
    before = h.normalize_capture(baseline)
    require(sum(row['schema'] in ('public', 'private', 'rls_private')
                for row in before['function_inventory']) == 771, 'O10_NATIVE_POTREBAN_771_PREIMAGE')
    after = copy.deepcopy(before)
    definitions = h.definitions(read(Path(root) / 'scripts/lab/task-retention-20261213/definitions.sql'))
    for name in inputs['manifest']['modifiedFunctions']:
        h.replace_function(after, name, definitions[name])
    template = next(row for row in before['function_inventory'] if row['schema'] == 'private' and row['name'] == 'data_export_snapshot')
    for contract in inputs['contract']['functions']:
        row = {key: copy.deepcopy(value) for key, value in contract.items() if key != 'definition'}
        row['effective_access'] = copy.deepcopy(template['effective_access'])
        for access in row['effective_access']:
            access['execute'] = False
        name = row['schema'] + '.' + row['name']
        require(name in inputs['manifest']['newFunctions']
                and h.function_body(contract['definition']) == h.function_body(definitions[name]),
                'O10_NATIVE_NOVA_RUTINA_VAN_UGOVORA')
        for rows in (after['function_inventory'], after['catalog_sections']['function_inventory']):
            require(not any(r['schema'] == row['schema'] and r['name'] == row['name'] for r in rows),
                    'O10_NATIVE_NOVA_RUTINA_VEC_POSTOJI')
            rows.append(copy.deepcopy(row))
            rows.sort(key=lambda r: (r['schema'], r['name'], r['identity_arguments']))
        after['function_definitions'].append({key: row[key] for key in ('schema', 'name', 'identity_arguments')}
                                             | {'definition': contract['definition']})
    after['function_definitions'].sort(key=lambda r: (r['schema'], r['name'], r['identity_arguments']))
    manual = copy.deepcopy(before)
    for addition in inputs['contract']['columns']:
        table = next(r for r in after['catalog_sections']['application_relations']
                     if (r['schema'], r['name']) == (addition['schema'], addition['relation']))
        require(len(table['columns']) == addition['originalColumnCount'] and table['dropped_column_positions'] == []
                and [c['position'] for c in table['columns']] == list(range(1, addition['originalColumnCount'] + 1)),
                'O10_NATIVE_PREIMAGE_KOLONA_PROMENJEN')
        table['columns'].extend(copy.deepcopy(addition['additions']))
        restored = next(r for r in manual['catalog_sections']['application_relations']
                        if (r['schema'], r['name']) == (addition['schema'], addition['relation']))
        restored['dropped_column_positions'] = [c['position'] for c in addition['additions']]
        if table['name'] == 'retention_jobs':
            next(c for c in table['columns'] if c['name'] == 'conversation_id')['not_null'] = False
        if table['name'] == 'needs':
            original = next(r for r in before['catalog_sections']['application_relations'] if r['schema'] == 'public' and r['name'] == 'needs')
            require(before.get('needs_relation') == original, 'O10_NATIVE_NEEDS_DUPLI_PRESEK_PROMENJEN')
            after['needs_relation'] = copy.deepcopy(table)
            manual['needs_relation'] = copy.deepcopy(restored)
            positions = {c['name']: c['position'] for c in table['columns']}
            access_rows = after['needs_column_select']
            for role in ('anon', 'authenticated', 'authenticator', 'service_role'):
                prior = [r for r in access_rows if r['role'] == role]
                require(len(prior) == addition['originalColumnCount']
                        and len({r['table_select'] for r in prior}) == 1,
                        'O10_NATIVE_NEEDS_PRAVA_PREIMAGE_PROMENJEN')
                access_rows.append({'role': role, 'column': 'retention_terminal_at',
                                    'table_select': prior[0]['table_select'], 'effective_select': prior[0]['table_select']})
            access_rows.sort(key=lambda r: (r['role'], positions[r['column']]))
    for key in ('constraints', 'indexes'):
        rows = after['catalog_sections'][key]
        contracts = inputs['contract'][key]
        identities = {(r['schema'], r['relation'], r['name']) for r in contracts}
        old = [r for r in rows if (r['schema'], r['relation'], r['name']) in identities]
        require([r['name'] for r in old] == (['retention_jobs_dataset_check'] if key == 'constraints' else []),
                'O10_NATIVE_DDL_PREIMAGE_PROMENJEN')
        rows[:] = [r for r in rows if (r['schema'], r['relation'], r['name']) not in identities] + copy.deepcopy(contracts)
        rows.sort(key=lambda r: (r['schema'], r['relation'], r['name']))
    return {'BASELINE': before, 'O10_AFTER': after, 'O10_MANUAL': manual}


def adapt(text, direction, inputs, root=ROOT):
    require(direction in ('forward', 'rollback') and sha(text.encode()) == inputs['manifest']['files'][direction + '.sql'],
            'O10_NATIVE_TRANSFORMISANI_ULAZ_PROMENJEN')
    h = wi70_module(root)
    result = h.transaction_body(text)
    if direction == 'forward':
        target = (" IF current_user<>'postgres' OR current_database()<>'postgres'\n"
            " OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1\n"
            " OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')\n"
            " THEN RAISE EXCEPTION 'O10_WRONG_TARGET';END IF;\n")
        result = exact(result, target, " PERFORM pg_temp.o10_target(); PERFORM pg_temp.o10_assert_metadata('BASELINE');\n")
        result = exact(result, " RAISE EXCEPTION 'O10_HOSTED_771_PREIMAGE_NOT_CAPTURED';\n",
                       " PERFORM pg_temp.o10_assert_seal('BASELINE');\n")
        result = exact(result, 'DO $o10_postflight$ BEGIN\n',
                       "DO $o10_postflight$ BEGIN\n PERFORM pg_temp.o10_assert_metadata('O10_AFTER');\n")
    else:
        result = exact(result, 'DO $o10_rollback$ BEGIN\n',
                       "DO $o10_rollback$ BEGIN\n PERFORM pg_temp.o10_target(); PERFORM pg_temp.o10_assert_metadata('O10_AFTER');\n")
        result += "\nDO $restored$ BEGIN PERFORM pg_temp.o10_assert_metadata('O10_MANUAL'); PERFORM pg_temp.o10_assert_seal('BASELINE'); END $restored$;\n"
    require('FROM uskoci_lab.environment_marker' not in result
            and h.definitions(result) == h.definitions(text), 'O10_NATIVE_POSLOVNI_IZVOR_PROMENJEN')
    return result


def helpers(root=ROOT):
    h = wi70_module(root)
    source = read(Path(root) / 'scripts/lab/export-parts-20261213/native-rehearsal/session-helpers.sql')
    prefix = source[:source.index('CREATE FUNCTION pg_temp.wi70_physical()')]
    prefix = prefix.replace('wi70_', 'o10_').replace('WI70_NATIVE_', 'O10_NATIVE_')
    prefix = exact(prefix, '__CAPTURE_QUERY__', h.capture_query(read(Path(root) / 'scripts/bootstrap/capture-metadata.sql')))
    prefix = exact(prefix, '__NORMALIZE_FIELDS__', ','.join(quote(k) for k in h.OBSERVATION_FIELDS))
    return prefix + '\n' + read(Path(root) / 'scripts/lab/task-retention-20261213/native/session-helpers.sql')


def build_sql(baseline, inputs, root=ROOT):
    root = Path(root)
    states = expected_states(baseline, inputs, root)
    buckets = json.loads(read(root / 'scripts/lab/fresh-install-20261211/source/storage-buckets.json'))
    next(r for r in buckets if r['id'] == 'data-export-artifacts')['allowedMimeTypes'] = ['application/octet-stream']
    inserted = '\n'.join('INSERT INTO pg_temp.o10_expected VALUES(' + quote(stage) + ','
                         + quote(canonical(snapshot)) + '::jsonb,' + quote(canonical(buckets)) + '::jsonb);'
                         for stage, snapshot in states.items())
    forward = adapt(read(root / 'scripts/lab/task-retention-20261213/forward.sql'), 'forward', inputs, root)
    rollback = adapt(read(root / 'scripts/lab/task-retention-20261213/rollback.sql'), 'rollback', inputs, root)
    phase = lambda value: 'SELECT pg_temp.o10_phase(' + quote(value) + ');\n'
    sql = ['-- Isključivo postojeći owned isolated native runtime.\nBEGIN;\nSET LOCAL search_path=pg_catalog;\n',
        "SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='120s';\n", helpers(root), inserted,
        "INSERT INTO pg_temp.o10_seals VALUES('BASELINE',pg_temp.o10_seal());\n",
        "CREATE TEMP TABLE o10_physical_before ON COMMIT DROP AS SELECT pg_temp.o10_physical() value;\n",
        phase('O10_BASELINE'), 'SAVEPOINT o10_exact_preimage;\n', forward,
        "INSERT INTO pg_temp.o10_seals VALUES('O10_AFTER',pg_temp.o10_seal());\n", phase('O10_FORWARD'),
        "SELECT seal::text AS o10_forward_seal FROM pg_temp.o10_seals WHERE stage='O10_AFTER'\n\\gset\n",
        rollback, 'DO $manual$ BEGIN PERFORM pg_temp.o10_manual_physical(); END $manual$;\n', phase('O10_MANUAL_ROLLBACK'),
        'ROLLBACK TO SAVEPOINT o10_exact_preimage;\n',
        "DO $restore$ BEGIN IF pg_temp.o10_physical() IS DISTINCT FROM (SELECT value FROM pg_temp.o10_physical_before) THEN RAISE EXCEPTION 'O10_NATIVE_FIZICKI_RESTORE_NEUSPEO'; END IF; END $restore$;\n",
        phase('O10_SAVEPOINT_RESTORED'), "INSERT INTO pg_temp.o10_seals VALUES('O10_AFTER', :'o10_forward_seal'::jsonb);\n",
        forward, phase('O10_FINAL'), 'COMMIT;\n']
    return '\n'.join(sql), states


def save_json(path, value):
    Path(path).write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n')


def expected_insert(stage, metadata, root=ROOT):
    buckets = json.loads(read(Path(root) / 'scripts/lab/fresh-install-20261211/source/storage-buckets.json'))
    next(r for r in buckets if r['id'] == 'data-export-artifacts')['allowedMimeTypes'] = ['application/octet-stream']
    return ('INSERT INTO pg_temp.o10_expected VALUES(' + quote(stage) + ',' + quote(canonical(metadata))
            + '::jsonb,' + quote(canonical(buckets)) + '::jsonb);\n')


def build_behavior_sql(expected, root=ROOT):
    root = Path(root)
    behavior = exact(read(root / 'scripts/lab/task-retention-20261213/native/behavior.sql'), '__FIXTURE_SQL__',
                     read(root / 'scripts/lab/task-retention-20261213/native/fixture.sql'))
    return ('BEGIN;\nSET LOCAL search_path=pg_catalog;\nSET LOCAL lock_timeout=\'5s\';\nSET LOCAL statement_timeout=\'120s\';\n'
        + helpers(root) + expected_insert('O10_AFTER', expected, root)
        + "DO $before$ BEGIN PERFORM pg_temp.o10_assert_metadata('O10_AFTER');END $before$;\n"
        + "INSERT INTO pg_temp.o10_seals VALUES('O10_AFTER',pg_temp.o10_seal());\n"
        + 'SAVEPOINT o10_behavior_fixture;\n' + behavior
        + "\nROLLBACK TO SAVEPOINT o10_behavior_fixture;\n"
        + "DO $restored$ BEGIN PERFORM pg_temp.o10_assert_metadata('O10_AFTER');PERFORM pg_temp.o10_assert_seal('O10_AFTER');END $restored$;\n"
        + "SELECT jsonb_build_object('status','O10_NATIVE_POSLOVNI_FIXTURE_VRACEN','readiness',private.retention_ai_source_ready(),"
        + "'originalDefinitionRestored',true,'fullCatalogRestored',true,'bindingsUnbound',private.retention_execution_binding() IS NULL,"
        + "'authUsers',(SELECT count(*) FROM auth.users),'retentionJobs',(SELECT count(*) FROM private.retention_jobs));\nROLLBACK;\n")


def qualify_behavior(runner, expected, ddl_proof):
    h = wi70_module();h.assert_owned_runner(runner)
    sql = build_behavior_sql(expected)
    path = Path(runner.private) / 'retention-native-behavior.sql'
    path.write_bytes(sql.encode());path.chmod(0o600)
    stdout = runner.database('retention-native-behavior', sql, bootstrap=True)
    rows = [json.loads(line) for line in stdout.splitlines() if line.strip()]
    require(len(rows) == 2 and rows[0]['status'] == 'O10_NATIVE_POSLOVNI_TOKOVI_PASS'
            and rows[0]['fixtureReadiness'] is True and rows[0]['permanentPolicyActivated'] is False
            and rows[1] == {'status': 'O10_NATIVE_POSLOVNI_FIXTURE_VRACEN', 'readiness': False,
                'originalDefinitionRestored': True, 'fullCatalogRestored': True, 'bindingsUnbound': True,
                'authUsers': 0, 'retentionJobs': 0}, 'O10_NATIVE_POSLOVNI_DOKAZ_NEPOTPUN')
    final = runner.json_query('retention-native-after-behavior', read(FRESH / 'source/current-runtime-readback.sql'))
    require(final == ddl_proof['finalReadback'], 'O10_NATIVE_SOURCE_POSLE_FIXTURE_PROMENJEN')
    proof = {'status': 'ISOLATED_NATIVE_O10_BEHAVIOR_PASS', 'scope': SCOPE, 'sourceSha': runner.source_sha,
             'sqlSha256': sha(sql.encode()), 'observations': rows, 'separateConnectionReadback': final,
             'technicalFixture': 'EXACT_LOCAL_DIGEST_ONLY_WITH_ALL_STRUCTURAL_PREDICATES_THEN_FULL_ROLLBACK',
             'hostedApplied': False}
    save_json(Path(runner.proofs) / 'retention-native-behavior.json', proof)
    return proof


def qualify_two_sessions(runner, expected, ddl_proof, sanitizer):
    h = wi70_module();h.assert_owned_runner(runner)
    setup = exact(read(HERE / 'race-setup.sql'), '__FIXTURE_SQL__', read(HERE / 'fixture.sql'))
    sql = ('BEGIN;SET LOCAL search_path=pg_catalog;\n' + helpers() + expected_insert('O10_AFTER', expected)
           + "DO $admit$ BEGIN PERFORM pg_temp.o10_assert_metadata('O10_AFTER');END $admit$;\n" + setup + '\nCOMMIT;\n')
    prepared = runner.json_query('retention-race-setup', sql, bootstrap=True)
    require(prepared == {'status': 'O10_NATIVE_RACE_PRIPREMLJEN', 'readiness': False, 'candidate': 'HELD'},
            'O10_NATIVE_RACE_PRIPREMA_NEPOTVRDJENA')
    processes = {}; observations = {}; began = time.monotonic()
    try:
        # Oba procesa dobijaju ceo SQL pre prvog čekanja. Druga sesija nezavisno
        # vidi prvu u PgSleep, zatim stvarno čeka njen account/job lock.
        for name in ('a', 'b'):
            source = "SET uskoci.r01.bootstrap='LOCAL_ONLY';\n" + read(HERE / ('race-executor-' + name + '.sql'))
            path = Path(runner.private) / ('retention-race-' + name + '.sql')
            path.write_bytes(source.encode());path.chmod(0o600)
            with path.open() as stream:
                processes[name] = subprocess.Popen([runner.psql, '-X', '-q', '-A', '-t', '--set=ON_ERROR_STOP=1'],
                    cwd=ROOT, stdin=stream, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=runner.database_env())
        require(processes['a'].pid != processes['b'].pid, 'O10_NATIVE_NEZAVISNI_PROCESI_NEDOSTAJU')
        for name, process in processes.items():
            stdout, stderr = process.communicate(timeout=40)
            for suffix, value in (('stdout', stdout), ('stderr', stderr)):
                path = Path(runner.private) / ('retention-race-' + name + '.' + suffix)
                path.write_bytes(value.encode());path.chmod(0o600)
            if process.returncode:
                save_json(Path(runner.proofs) / ('retention-race-' + name + '-failure.json'),
                          {'session': name, 'exitCode': process.returncode, 'diagnostic': sanitizer(stderr or stdout),
                           'sourceSha': runner.source_sha, 'status': 'FAILED_NO_NATIVE_PASS'})
            require(process.returncode == 0, 'O10_NATIVE_RACE_SESIJA_NEUSPELA_' + name.upper())
            rows = [json.loads(line) for line in stdout.splitlines() if line.strip()]
            require(len(rows) == 1 and rows[0]['session'] == name, 'O10_NATIVE_RACE_ODGOVOR_NEODREDJEN')
            observations[name] = rows[0]
        a, b = observations['a'], observations['b']
        require(a['backendPid'] != b['backendPid'] and a['result']['status'] == b['result']['status'] == 'BLOCKED'
                and a['result']['code'] == b['result']['code'] == 'HELD'
                and a['result']['idempotentReplay'] is False and b['result']['idempotentReplay'] is True
                and a['result']['jobId'] == b['result']['jobId'] and b['elapsedMilliseconds'] >= 200,
                'O10_NATIVE_RACE_STVARNI_PREKLOP_NEPOTVRDJEN')
        result = runner.json_query('retention-race-readback', read(HERE / 'race-readback.sql'), bootstrap=True)
        require(result['status'] == 'O10_NATIVE_DVE_SESIJE_PASS' and result['readiness'] is False,
                'O10_NATIVE_RACE_READBACK_NEPOTVRDJEN')
        final = runner.json_query('retention-native-after-race', read(FRESH / 'source/current-runtime-readback.sql'))
        require(final == ddl_proof['finalReadback'], 'O10_NATIVE_SOURCE_POSLE_RACE_PROMENJEN')
        proof = {'status': 'ISOLATED_NATIVE_O10_TWO_SESSION_PASS', 'scope': SCOPE, 'sourceSha': runner.source_sha,
                 'sessions': observations, 'readback': result, 'separateConnectionReadback': final,
                 'elapsedMilliseconds': round((time.monotonic() - began) * 1000, 3),
                 'successfulDeleteConcurrency': False,
                 'scopeDetail': 'DVA_STVARNA_SERVICE_RPC_EXECUTE_POKUSAJA_ISTOG_ATTEMPTA_SA_HOLD_ISHODOM',
                 'hostedApplied': False}
        save_json(Path(runner.proofs) / 'retention-native-two-sessions.json', proof)
        return proof
    finally:
        for process in processes.values():
            if process.poll() is None:
                process.terminate()
                try:
                    process.communicate(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill();process.communicate(timeout=5)


def qualify_candidate(runner, baseline_capture, baseline_manifest):
    require(runner.scenario == 'retention-candidate', 'O10_NATIVE_POGRESAN_SCENARIO')
    h = wi70_module()
    ownership = h.assert_owned_runner(runner)
    inputs = verified_inputs()
    require(baseline_manifest['qualification_scope'] == SCOPE
            and baseline_manifest['sections']['function_inventory']['row_count'] == 771
            and baseline_manifest['sections']['application_relations']['row_count'] == 169,
            'O10_NATIVE_PRETHODNI_WI70_DOKAZ_NEDOSTAJE')
    sql, states = build_sql(baseline_capture, inputs)
    path = Path(runner.private) / 'retention-native-rehearsal.sql'
    path.write_bytes(sql.encode()); path.chmod(0o600)
    try:
        stdout = runner.database('retention-native-rehearsal', sql, bootstrap=True)
    except Exception:
        completed = []
        private_output = Path(runner.private) / 'retention-native-rehearsal.stdout'
        if private_output.exists():
            for line in read(private_output).splitlines():
                try:
                    row = json.loads(line)
                    if row.get('phase') in PHASES and row.get('scope') == SCOPE:
                        completed.append({key: row[key] for key in ('phase', 'applicationFunctions', 'applicationRelations',
                            'metadataSha256', 'seals', 'readiness', 'bindingsUnbound')})
                except (ValueError, KeyError, AttributeError, TypeError):
                    pass
        save_json(Path(runner.proofs) / 'retention-native-ddl-failure.json', {'status': 'FAILED_NO_NATIVE_PASS',
            'scope': SCOPE, 'sourceSha': runner.source_sha, 'completedPhases': completed,
            'commitOutcome': 'UNCONFIRMED', 'hostedApplied': False})
        raise
    phases = [json.loads(line) for line in stdout.splitlines() if line.strip()]
    require(tuple(row['phase'] for row in phases) == PHASES
            and [row['applicationFunctions'] for row in phases] == [771, 776, 771, 771, 776]
            and all(row['applicationRelations'] == 169 and row['readiness'] is False
                    and row['bindingsUnbound'] is True and row['checkFunctionBodies'] == 'on' for row in phases),
            'O10_NATIVE_FAZE_NISU_POTVRDJENE')
    require(phases[0]['seals'] == phases[2]['seals'] == phases[3]['seals']
            and phases[1]['seals'] == phases[4]['seals']
            and phases[0]['physicalSha256'] == phases[3]['physicalSha256'],
            'O10_NATIVE_RESTORE_ILI_REPLAY_NEUSPEO')
    final = runner.json_query('retention-native-final-runtime', read(FRESH / 'source/current-runtime-readback.sql'))
    require(final['retentionAiSourceReady'] is False and final['bindingsUnbound'] is True
            and all(final[key] == phases[-1]['seals'][value] for key, value in
                    [('sourceDigest', 'source_digest'), ('erasureDigest', 'erasure_digest'), ('schemaDigest', 'schema_digest')]),
            'O10_NATIVE_ODVOJENI_READBACK_NEUSPEO')
    proof = {'status': 'ISOLATED_NATIVE_O10_DDL_PASS', 'scope': SCOPE, 'sourceSha': runner.source_sha,
        'packageHashes': inputs['packageHashes'], 'rehearsalSqlSha256': sha(sql.encode()), 'ownedDatabase': ownership,
        'expectedFunctionCount': 776, 'actualFunctionCount': 776, 'expectedRelationCount': 169,
        'phases': phases, 'finalReadback': final, 'hostedApplied': False,
        'metadataParity': 'FULL_EXPECTED_CAPTURE_INDEPENDENT_OF_EXECUTED_DDL',
        'physicalRestore': 'EXACT_PG_ATTRIBUTE_AND_RELNATTS_AFTER_SAVEPOINT'}
    save_json(Path(runner.proofs) / 'retention-native-ddl.json', proof)
    return proof, states['O10_AFTER']
