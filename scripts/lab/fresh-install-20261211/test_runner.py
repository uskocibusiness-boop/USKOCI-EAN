"""Offline admission/disposal tests. Never a substitute for the actual CI run."""
from copy import deepcopy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('fresh_runner', HERE / 'run.py')
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)
SHA = '1234567890abcdef1234567890abcdef12345678'


def platform():
    return {'database': 'postgres', 'user': 'postgres', 'address': '127.0.0.1', 'port': 5432, 'serverVersion': 170011,
            'postgresSuperuser': False, 'publicOwner': 'pg_database_owner',
            'supautils': {'value': 'supabase_privileged_role', 'context': 'sighup'}, 'inheritedPrivilegedRole': True,
            'managed': {name: True for name in ('authUsers', 'identities', 'sessions', 'refreshTokens', 'storageObjects', 'realtimeMessages')},
            'applicationRelations': 0, 'applicationRoutines': 0}


def docker_fixture():
    stack = 'a' * 64
    root = '/tmp/own-ci/supabase-home/stacks/' + stack + '/data'
    instance = 'database'
    namespace = 'instance-' + stack + '-' + instance
    config = {'schemaVersion': runner.docker_psql.SCHEMA, 'containerId': 'b' * 64, 'stackId': stack,
              'instanceId': instance, 'stackRoot': root, 'supabaseHome': '/tmp/own-ci/supabase-home',
              'image': 'ghcr.io/supabase/cli/postgres:17.12.0.006-r0@sha256:' + 'c' * 64,
              'daemonId': 'test-owned-local-daemon', 'docker': '/usr/bin/docker',
              'dockerHost': 'unix:///var/run/docker.sock', 'externalHost': '127.0.0.1', 'externalPort': 22677}
    marker = {'initialized': True, 'backend': 'docker', 'volume': 'supabase-db-fixture',
              'namespace': namespace, 'daemonId': config['daemonId']}
    key_source = root + '/' + instance + '/pgsodium_root.key'
    inspect = {'Id': config['containerId'], 'Status': 'running', 'Image': config['image'], 'Labels': {
        'com.supabase.stack': stack, 'com.supabase.instance': instance,
        'com.supabase.stack-root': root, 'com.supabase.service': 'database'},
        'HostMounts': [
            {'Type': 'volume', 'Source': marker['volume'], 'Target': runner.docker_psql.DATA_TARGET,
             'VolumeOptions': {'Subpath': namespace + '/data'}},
            {'Type': 'bind', 'Source': key_source, 'Target': runner.docker_psql.KEY_TARGET, 'ReadOnly': True}],
        'Mounts': [
            {'Type': 'volume', 'Destination': runner.docker_psql.DATA_TARGET, 'RW': True},
            {'Type': 'bind', 'Source': key_source, 'Destination': runner.docker_psql.KEY_TARGET, 'RW': False}]}
    return config, inspect, marker


class FreshAdmission(unittest.TestCase):
    def test_captured_sql_bytes_do_not_undergo_universal_newline_translation(self):
        path = HERE / 'source/current-application.sql'
        raw = path.read_bytes()
        self.assertIn(b'\r', raw)  # This is a real current-capture regression fixture.
        self.assertNotEqual(path.read_text().encode(), raw)
        self.assertEqual(runner.source_text(path).encode(), raw)
        manifest = json.loads((HERE / 'source/current-generation-manifest.json').read_text())
        self.assertEqual(runner.sha(runner.source_text(path).encode()), manifest['sql_sha256'])

    def test_fresh_source_contains_final_m02_worker_r10_and_retirements_once(self):
        review, manifest = runner.reviewed_inputs()
        self.assertEqual(review['schemaVersion'], 'USKOCI_FRESH_SOURCE_REVIEW_V2')
        self.assertNotIn('pendingLabOverlays', review)
        relations = {row['identity'] for row in manifest['sections']['application_relations']['objects']}
        functions = {row['identity'].split('(')[0] for row in manifest['sections']['function_inventory']['objects']}
        for name in ('dispatch_match_fact_order_v1', 'dispatch_match_facts_v1',
                     'dispatch_publication_members_v1', 'dispatch_publications_v1'):
            self.assertIn('private.' + name, relations)
        for name in ('private.work_taxonomy_review_outbox_v1', 'private.work_taxonomy_review_outbox_control_v1',
                     'private.work_taxonomy_binding_control_v1', 'private.capacity4_transaction_probe',
                     'public.profile_availability_rules', 'public.profile_availability_windows'):
            self.assertNotIn(name, relations)
        for name in ('public.rpc_home_agreements_summary_v1', 'public.rpc_home_owned_tasks_summary_v1',
                     'public.rpc_save_worker_ai_review', 'private.closure_source_digest_v5',
                     'private.dispatch_next_wave', 'private.marketplace_tick'):
            self.assertIn(name, functions)
        for name in ('public.rpc_taxonomy_claim_reviewed_batches_service', 'public.rpc_taxonomy_bind_ready_reviews_service',
                     'public.rpc_taxonomy_finalize_reviewed_batch_service', 'public.rpc_taxonomy_reconcile_reviewed_outbox_service',
                     'public.rpc_home_agreement_prompts_page_v1', 'private.taxonomy_queue_review_after_save_v1'):
            self.assertNotIn(name, functions)
        run = runner.source_text(HERE / 'run.py')
        self.assertEqual(run.count("self.database('application-install'"), 1)
        self.assertNotIn("self.json_query('d12-review-retirement'", run)
        self.assertNotIn("self.json_query('legacy-taxonomy-retirement'", run)
        self.assertLess(run.index("require(comparison['status'] == 'PASS'"),
                        run.index("self.json_query('current-runtime-readback'"))
        self.assertLess(run.index("for index, seed_path in enumerate(seed_paths)"), run.index('self.storage(direct_baseline'))
        self.assertLess(run.index("for index, seed_path in enumerate(seed_paths)"),
                        run.index("self.json_query('current-runtime-readback'"))
        self.assertLess(run.index('self.storage(direct_baseline'), run.index("self.json_query('current-runtime-readback'"))
        self.assertIn('FRESH_APPLICATION_PARITY_AFTER_HTTP_MISMATCH', run)

    def test_reference_seed_is_current_v2_and_excludes_retired_runtime_state(self):
        review, _ = runner.reviewed_inputs()
        refs = json.loads((HERE / 'source/runtime-reference.json').read_text())
        seed = json.loads((HERE / 'source/reference-manifest.json').read_text())
        self.assertEqual(len(refs['references']), 15)
        self.assertEqual(seed['closureRelations'], 126)
        self.assertEqual(refs['references']['work_taxonomy_control'][0]['catalog_version'], 2)
        self.assertEqual(seed['sqlSha256'], review['files']['reference-seed.sql'])
        self.assertEqual(refs['references']['connection_policy_versions'][0]['platform_cost_rsd'], 0)
        for table in ('work_taxonomy_standard_coverage', 'work_taxonomy_service_meanings',
                      'work_taxonomy_binding_control_v1', 'work_taxonomy_review_outbox_control_v1'):
            self.assertNotIn(table, refs['references'])
        sql = runner.source_text(HERE / 'source/reference-seed.sql')
        self.assertIn('FRESH_REFERENCE_TARGET_NOT_EMPTY', sql)
        self.assertIn('FRESH_REFERENCE_LOCAL_MANAGED_TARGET_REQUIRED', sql)
        self.assertNotIn('INSERT INTO auth.', sql)
        self.assertNotIn('INSERT INTO vault.', sql)

    def test_current_http_cohort_rows_are_exact_generation_objects(self):
        review, manifest = runner.reviewed_inputs()
        cohort = json.loads((HERE / 'source/runtime-http-cohort.json').read_text())
        objects = {row['identity']: row['sha256'] for row in manifest['sections']['function_inventory']['objects']}
        package = lambda name: json.loads((HERE.parent / name / 'manifest.json').read_text())
        main = package('final-runtime-20261211')
        closure = package('final-runtime-20261211/lifecycle')
        overflow = package('export-outcome-20261211')
        selected = {row['signature'].split('(')[0]
                    for kind in ('changedFunctions', 'preservedFunctions', 'cohortFunctions') for row in main[kind]}
        selected |= {row['signature'].split('(')[0] for row in closure['after']}
        selected |= {'private.retention_ai_source_ready', 'private.data_export_policy_binding',
                     overflow['changed']['signature'].split('(')[0]}
        actual = {row['schema'] + '.' + row['name'] for row in cohort['functions']}
        # Current capture stays historical evidence. The multipart driver
        # independently refuses it; the next real capture must include all
        # selected export routines and every current overload of those names.
        if actual & {'private.data_export_part_document', 'public.rpc_record_data_export_part'}:
            preimage = json.loads((HERE.parent / 'export-parts-20261213/preimage.json').read_text())
            parts = package('export-parts-20261213')
            selected |= {row['schema'] + '.' + row['name'] for row in preimage['functions']}
            selected |= {row['signature'].split('(')[0] for row in parts['added']}
        self.assertEqual(actual, selected)
        self.assertEqual(cohort['captureSha256'], review['captureSha256'])
        for row in cohort['functions']:
            identity = f"{row['schema']}.{row['name']}({row['identity_arguments']})"
            self.assertEqual(runner.sha(runner.canonical(row)), objects[identity])
        self.assertIn('rpc_group_media_upload_service_v5', {row['name'] for row in cohort['functions']})
        self.assertEqual(cohort['syntheticFixture']['projectionVersion'], 'OWN_ACCOUNT_V5_20')

    def test_current_http_cohort_cannot_swap_function_metadata_behind_valid_file_hash(self):
        original = runner.read_json
        def drift(path):
            data = original(path)
            if Path(path).name == 'runtime-http-cohort.json':
                data['functions'][0]['owner'] = 'authenticated'
            return data
        with patch.object(runner, 'read_json', side_effect=drift):
            with self.assertRaisesRegex(runner.Refused, 'FRESH_HTTP_COHORT_PROVENANCE_MISMATCH'):
                runner.reviewed_inputs()

    def test_literal_loopback_endpoints_only(self):
        for host in ('127.0.0.1', 'localhost', '[::1]'):
            runner.local_url('http://' + host + ':54321')
            runner.local_url('postgresql://postgres:synthetic@' + host + ':54322/postgres', True)
        for url in ('https://fvyqqudqvizjrxaflhex.supabase.co', 'http://127.1:54321', 'http://2130706433:54321',
                    'http://[::ffff:127.0.0.1]:54321', 'http://localhost:54321?x=1', 'http://localhost:54321/#fragment',
                    'http://user:secret@localhost:54321', 'https://localhost:54321'):
            with self.subTest(url=url), self.assertRaises(runner.Refused):
                runner.local_url(url)
        for url in ('postgresql://postgres:synthetic@database.example:5432/postgres',
                    'postgresql://supabase_admin:synthetic@localhost:5432/postgres',
                    'postgresql://postgres:synthetic@localhost:5432/other',
                    'postgresql://postgres@localhost:5432/postgres'):
            with self.subTest(url=url), self.assertRaises(runner.Refused):
                runner.local_url(url, True)

    def test_real_platform_gate_does_not_accept_mocked_guc_or_privileged_role(self):
        runner.admit_platform(platform())
        changes = [
            {'postgresSuperuser': True}, {'supautils': None},
            {'supautils': {'value': 'supabase_privileged_role', 'context': 'user'}},
            {'inheritedPrivilegedRole': False}, {'publicOwner': 'postgres'}, {'address': '172.17.0.2'},
            {'port': None}, {'port': 6543}, {'address': None}, {'address': 'localhost'},
            {'serverVersion': 160011}, {'applicationRelations': 1}, {'applicationRoutines': 1},
            {'managed': {'authUsers': True}}, {'database': 'other'},
        ]
        for mutation in changes:
            with self.subTest(mutation=mutation), self.assertRaises(runner.Refused):
                runner.admit_platform(platform() | mutation)

    def test_actual_first_ci_artifact_stays_failed_for_socket_transport(self):
        directory = HERE / 'ci/run-48887411229'
        metadata = json.loads((directory / 'manifest.json').read_text())
        for name, evidence in metadata['files'].items():
            self.assertEqual(runner.sha((directory / name).read_bytes()), evidence['sha256'])
        actual = json.loads((directory / 'platform-before.json').read_text())
        self.assertIsNone(actual['address'])
        self.assertIsNone(actual['port'])
        self.assertFalse(actual['postgresSuperuser'])
        self.assertTrue(actual['inheritedPrivilegedRole'])
        with self.assertRaisesRegex(runner.Refused, 'FRESH_NATIVE_POSTGRES_TARGET_MISMATCH'):
            runner.admit_platform(actual)
        self.assertEqual(metadata['sourceSha'], 'e3869b9f961d75e595752f3ce98c42f6d06c3d54')
        self.assertEqual(metadata['status'], 'FAILED_BEFORE_APPLICATION_DDL')

    def test_actual_second_ci_tcp_artifact_replays_with_exact_inet_host_mask(self):
        directory = HERE / 'ci/run-48891600908'
        metadata = json.loads((directory / 'manifest.json').read_text())
        for name, evidence in metadata['files'].items():
            self.assertEqual(runner.sha((directory / name).read_bytes()), evidence['sha256'])
        actual = json.loads((directory / 'platform-before.json').read_text())
        self.assertEqual(actual['address'], '127.0.0.1/32')
        self.assertEqual(actual['port'], 5432)
        runner.admit_platform(actual)
        # Replaying real metadata with the corrected parser does not rewrite
        # the historical run outcome or claim the unexecuted application DDL.
        self.assertEqual(json.loads((directory / 'outcome.json').read_text())['status'], 'FAILED')
        self.assertEqual(metadata['sourceSha'], '5311c74cc603ad0f3879314c3ada4f3e174aba15')
        self.assertEqual(metadata['status'], 'FAILED_BEFORE_APPLICATION_DDL')
        transport = json.loads((directory / 'database-transport.json').read_text())
        readback = json.loads((directory / 'database-container-readback.json').read_text())
        config = {**transport, 'supabaseHome': str(Path(transport['stackRoot']).parents[2])}
        replay = runner.docker_psql.validate_container(config, readback['inspection'], readback['storageMarker'])
        self.assertEqual(replay['databaseTransport'], 'DOCKER_EXEC_PSQL_TCP_127_0_0_1_5432')

    def test_postgres_inet_admission_accepts_only_exact_hosts_with_complete_host_masks(self):
        for address in ('127.0.0.1', '127.0.0.1/32', '::1', '::1/128'):
            with self.subTest(address=address):
                runner.admit_platform(platform() | {'address': address})
        for address in (None, '', '127.0.0.0/8', '127.0.0.1/8', '127.0.0.1/24', '127.0.0.2/32',
                        '0.0.0.0/32', '172.17.0.2/32', '::1/64', '::/128', '::ffff:127.0.0.1/128',
                        'localhost', '127.0.0.1/255.255.255.255', '127.0.0.1/32 ', '::1%lo/128'):
            with self.subTest(address=address), self.assertRaisesRegex(runner.Refused, 'FRESH_NATIVE_POSTGRES_TARGET_MISMATCH'):
                runner.admit_platform(platform() | {'address': address})
        for mutation in ({'postgresSuperuser': True}, {'supautils': None}, {'inheritedPrivilegedRole': False},
                         {'user': 'supabase_admin'}, {'port': None}, {'port': 5433}, {'applicationRelations': 1}):
            with self.subTest(mutation=mutation), self.assertRaises(runner.Refused):
                runner.admit_platform(platform() | {'address': '127.0.0.1/32'} | mutation)

    def test_actual_available_extension_fixture_admits_only_explicit_empty_vault_preparation(self):
        actual = json.loads((HERE / 'ci/run-48887411229/platform-before.json').read_text())
        required = json.loads((HERE / 'source/current-generation-manifest.json').read_text())['prerequisite_extensions']
        actions = runner.extension_actions(actual, required)
        self.assertEqual([(action, row['name']) for action, row in actions], [
            ('create', 'pg_cron'), ('create', 'pg_net'), ('create', 'postgis'), ('prepare-empty-vault', 'supabase_vault')])
        for mutation in ({'version': '0.3.3'}, {'schema': 'public'}):
            changed = deepcopy(actual)
            next(row for row in changed['extensions'] if row['name'] == 'supabase_vault').update(mutation)
            with self.subTest(mutation=mutation), self.assertRaises(runner.Refused):
                runner.extension_actions(changed, required)
        changed = deepcopy(actual)
        changed['availableExtensions'] = [row for row in actual['availableExtensions']
            if (row['name'], row['version']) != ('supabase_vault', '0.3.1')]
        with self.assertRaisesRegex(runner.Refused, 'FRESH_PINNED_EXTENSION_VERSION_UNAVAILABLE'):
            runner.extension_actions(changed, required)

    def test_docker_target_requires_exact_running_image_stack_instance_and_storage_mounts(self):
        config, inspected, marker = docker_fixture()
        result = runner.docker_psql.validate_container(config, inspected, marker)
        self.assertEqual(result['databaseTransport'], 'DOCKER_EXEC_PSQL_TCP_127_0_0_1_5432')
        mutations = [
            lambda c, i, m: i.update(Id='d' * 64),
            lambda c, i, m: i.update(Status='exited'),
            lambda c, i, m: i.update(Image=i['Image'] + 'unreviewed'),
            lambda c, i, m: i['Labels'].update({'com.supabase.stack': 'foreign'}),
            lambda c, i, m: i['Labels'].update({'com.supabase.instance': 'foreign'}),
            lambda c, i, m: i['Labels'].update({'com.supabase.stack-root': '/tmp/foreign'}),
            lambda c, i, m: i['Labels'].update({'com.supabase.service': 'auth'}),
            lambda c, i, m: m.update(initialized=False),
            lambda c, i, m: m.update(namespace='foreign'),
            lambda c, i, m: m.update(daemonId='foreign-daemon'),
            lambda c, i, m: i['HostMounts'][0].update(Source='foreign-volume'),
            lambda c, i, m: i['HostMounts'][0]['VolumeOptions'].update(Subpath='foreign/data'),
            lambda c, i, m: i['HostMounts'][0].update(ReadOnly=True),
            lambda c, i, m: i['HostMounts'][1].update(Source='/tmp/foreign/key'),
            lambda c, i, m: i['HostMounts'][1].update(ReadOnly=False),
            lambda c, i, m: i['Mounts'][0].update(RW=False),
        ]
        for index, mutate in enumerate(mutations):
            args = deepcopy((config, inspected, marker)); mutate(*args)
            with self.subTest(index=index), self.assertRaises(runner.docker_psql.DockerBoundaryError):
                runner.docker_psql.validate_container(*args)
        self.assertNotIn('Config.Env', runner.docker_psql.INSPECT_FORMAT)

    def test_docker_psql_accepts_actual_driver_arguments_but_no_target_or_command_overrides(self):
        config, _, _ = docker_fixture()
        secret = 'ephemeral-test-password'
        env = {'PGHOST': config['externalHost'], 'PGPORT': str(config['externalPort']),
               'PGUSER': 'postgres', 'PGDATABASE': 'postgres', 'PGPASSWORD': secret}
        for args in runner.docker_psql.PSQL_ARGS:
            command = runner.docker_psql.psql_command(config, args, env)
            self.assertIn(config['containerId'], command)
            self.assertEqual(command[command.index('psql'):command.index('psql') + 9],
                ['psql', '-h', '127.0.0.1', '-p', '5432', '-U', 'postgres', '-d', 'postgres'])
            self.assertIn('PGPASSWORD', command)
            self.assertNotIn(secret, repr(command))
        for args in (['-h', 'remote'], ['-U', 'supabase_admin'], ['-c', 'select 1'], ['-f', 'input.sql']):
            with self.subTest(args=args), self.assertRaises(runner.docker_psql.DockerBoundaryError):
                runner.docker_psql.psql_command(config, args, env)
        for mutation in ({'PGHOST': 'remote'}, {'PGPORT': '5432'}, {'PGUSER': 'supabase_admin'}, {'PGDATABASE': 'other'}):
            with self.subTest(mutation=mutation), self.assertRaises(runner.docker_psql.DockerBoundaryError):
                runner.docker_psql.psql_command(config, runner.docker_psql.PSQL_ARGS[0], env | mutation)

    def test_empty_vault_admin_transport_is_explicit_and_cannot_change_target(self):
        config, _, _ = docker_fixture()
        secret = 'ephemeral-test-password'
        env = {'PGHOST': config['externalHost'], 'PGPORT': str(config['externalPort']),
               'PGUSER': 'supabase_admin', 'PGDATABASE': 'postgres', 'PGPASSWORD': secret}
        command = runner.docker_psql.psql_command(config, runner.docker_psql.PSQL_ARGS[0], env, True)
        self.assertEqual(command[command.index('psql'):command.index('psql') + 9],
            ['psql', '-h', '127.0.0.1', '-p', '5432', '-U', 'supabase_admin', '-d', 'postgres'])
        self.assertNotIn(secret, repr(command))
        with self.assertRaises(runner.docker_psql.DockerBoundaryError):
            runner.docker_psql.psql_command(config, runner.docker_psql.PSQL_ARGS[0], env)
        for mutation in ({'PGHOST': 'remote'}, {'PGPORT': '5433'}, {'PGUSER': 'postgres'},
                         {'PGDATABASE': 'other'}, {'PGPASSWORD': ''}):
            with self.subTest(mutation=mutation), self.assertRaises(runner.docker_psql.DockerBoundaryError):
                runner.docker_psql.psql_command(config, runner.docker_psql.PSQL_ARGS[0], env | mutation, True)
        for args in (['-h', 'remote'], ['-U', 'postgres'], ['-c', 'select 1']):
            with self.subTest(args=args), self.assertRaises(runner.docker_psql.DockerBoundaryError):
                runner.docker_psql.psql_command(config, args, env, True)

    def test_empty_vault_admin_sql_keeps_local_and_empty_guards(self):
        sql = (HERE / 'platform/prepare-empty-vault-031.sql').read_text()
        for invariant in ("current_user <> 'supabase_admin'", 'AND rolsuper',
                          "rolname = 'postgres' AND NOT rolsuper", "uskoci.r01.bootstrap",
                          'FRESH_EMPTY_VAULT_APPLICATION_NOT_EMPTY',
                          'FRESH_EMPTY_VAULT_PERSONAL_OR_SECRET_DATA_PRESENT',
                          'DROP EXTENSION supabase_vault RESTRICT',
                          "CREATE EXTENSION supabase_vault WITH SCHEMA vault VERSION '0.3.1'",
                          'FRESH_EMPTY_VAULT_VERSION_READBACK_FAILED'):
            self.assertIn(invariant, sql)

    def test_manifest_parity_detects_acl_shape_and_prerequest_drift(self):
        expected = {'sections': {'function_inventory': {'sha256': 'a'}}, 'sequence_options_sha256': 'b',
                    'captured_view_definition_sha256': 'c', 'application_event_triggers_sha256': 'd',
                    'pre_request': 'pgrst.db_pre_request=public.rpc_closure_api_guard'}
        self.assertEqual(runner.parity(expected, deepcopy(expected))['status'], 'PASS')
        for field in expected:
            changed = deepcopy(expected); changed[field] = None
            result = runner.parity(expected, changed)
            self.assertEqual(result['status'], 'FAIL')
            self.assertEqual(result['differences'], [field])

    def test_source_hash_and_actual_reference_review_are_consistent(self):
        review, manifest = runner.reviewed_inputs()
        self.assertEqual(manifest['sections']['function_inventory']['row_count'], 773)
        self.assertEqual(manifest['sections']['application_relations']['row_count'], 169)
        self.assertEqual(len(manifest['prerequisite_extensions']), 8)
        self.assertEqual(len(review['referenceSeeds']), 1)

    def test_native_runtime_seals_are_recorded_without_copying_oid_dependent_lab_hashes(self):
        review, _ = runner.reviewed_inputs()
        actual = deepcopy(review['labSnapshot']['runtimeReadback'])
        for key, fill in (('sourceDigest', 'a'), ('erasureDigest', 'b'), ('schemaDigest', 'c')):
            actual[key] = fill * 64
        result = runner.admit_current_runtime(actual, review)
        self.assertEqual(result['sourceDigest'], 'a' * 64)
        self.assertEqual(result['digestComparison'], 'NATIVE_OID_SEALS_RECORDED_NOT_COPIED')
        self.assertEqual(result['qualification'], 'SOURCE_CONTRACT_ONLY_NOT_LEGAL_OR_PROVIDER_ACCEPTANCE')
        changes = [{'retentionAiSourceReady': True}, {'bindingsUnbound': False}, {'m02PrivateRelations': 2},
                   {'availabilityRetired': False}, {'outboxRetired': False}, {'globalFactOrderUnowned': False},
                   {'dispatchBody': '0' * 32}, {'sourceDigest': None}, {'schemaDigest': 'native-unavailable'},
                   {'erasureDigest': 'x' * 64}, {'unexpected': True}]
        for mutation in changes:
            with self.subTest(mutation=mutation), self.assertRaises(runner.Refused):
                runner.admit_current_runtime(actual | mutation, review)

    def test_review_rejects_another_project_and_missing_reviewed_source(self):
        original = runner.read_json
        mutations = (lambda review: review['labSnapshot'].update(projectRef='leqcwgzvjsxugfgzdmth'),
                     lambda review: review['files'].pop('current-runtime-readback.sql'),
                     lambda review: review['labSnapshot'].update(nativeReplay='PASS'),
                     lambda review: review['labSnapshot']['runtimeReadback'].update(bindingsUnbound=False))
        for mutate in mutations:
            def changed(path):
                data = original(path)
                if Path(path).name == 'reviewed-source.json': mutate(data)
                return data
            with self.subTest(mutate=mutate), patch.object(runner, 'read_json', side_effect=changed):
                with self.assertRaises(runner.Refused): runner.reviewed_inputs()

    def test_post_http_seals_and_source_must_match_with_explicit_retained_policy_scope(self):
        review, _ = runner.reviewed_inputs()
        actual = deepcopy(review['labSnapshot']['runtimeReadback'])
        before = runner.admit_current_runtime(actual, review)
        http = {'boundaries': {'syntheticPolicyInput': True, 'applicationSourceRestoredAfterFixture': True,
                               'fixtureTechnicalSealMustNotBePromoted': True}}
        after = actual | {'bindingsUnbound': False}
        self.assertEqual(runner.admit_restored_runtime(after, before, http)['qualification'],
                         'ORIGINAL_SOURCE_RESTORED_RETAINED_SYNTHETIC_POLICY_LOCAL_ONLY')
        for mutation in ({'sourceDigest': '0' * 64}, {'schemaDigest': '0' * 64},
                         {'erasureDigest': '0' * 64}, {'retentionAiSourceReady': True}, {'dispatchBody': '0' * 32}):
            with self.subTest(mutation=mutation), self.assertRaises(runner.Refused):
                runner.admit_restored_runtime(after | mutation, before, http)
        with self.assertRaisesRegex(runner.Refused, 'FRESH_RETAINED_LOCAL_POLICY_BOUNDARY_REQUIRED'):
            runner.admit_restored_runtime(after, before, {'boundaries': {'applicationSourceRestoredAfterFixture': True}})

    def test_native_storage_baseline_failure_remains_failed_and_is_not_hash_rebased(self):
        directory = HERE / 'ci/run-49129843643'
        metadata = json.loads((directory / 'manifest.json').read_text())
        for name, evidence in metadata['files'].items():
            self.assertEqual(runner.sha((directory / name).read_bytes()), evidence['sha256'])
        initial = json.loads((directory / 'current-runtime-readback.json').read_text())
        http = json.loads((directory / 'http/local-http-lifecycle.json').read_text())
        preflight = next(step for step in http['steps'] if step['name'] == 'nativeCurrentCohortAndEmptyLocalStack')
        restored = next(step for step in http['steps'] if step['name'] == 'exactOriginalReadinessAndCohortRestored')
        self.assertNotEqual(initial['sourceDigest'], preflight['sourceSha256'])
        self.assertEqual(preflight['sourceSha256'], restored['sourceSha256'])
        self.assertEqual(initial['erasureDigest'], preflight['erasureSha256'])
        self.assertEqual(preflight['erasureSha256'], restored['erasureSha256'])
        # The actual old baseline is still rejected. The repair provisions the
        # bucket before observation; it never rewrites a seal to the later value.
        changed = {key: value for key, value in initial.items()
                   if key not in ('digestComparison', 'qualification')}
        changed['sourceDigest'] = restored['sourceSha256']
        with self.assertRaisesRegex(runner.Refused, 'FRESH_CURRENT_RUNTIME_AFTER_HTTP_CHANGED'):
            runner.admit_restored_runtime(changed, initial, http)
        for name in ('application-parity.json', 'application-parity-after-http.json'):
            self.assertEqual(json.loads((directory / name).read_text())['status'], 'PASS')
        self.assertEqual(json.loads((directory / 'outcome.json').read_text())['status'], 'FAILED')
        self.assertEqual(metadata['sourceSha'], '4ffc33e899bb1e4145661ba2129c952a92b8535c')

    def test_event_admission_can_create_a_new_private_workspace(self):
        with tempfile.TemporaryDirectory(prefix='uskoci-fresh-tests-') as temp:
            work = Path(temp) / 'isolated'
            current = runner.Runner(work, '/does-not-run', SHA)
            with patch.dict(os.environ, {'GITHUB_ACTIONS': 'true', 'GITHUB_SHA': SHA}), \
                 patch.object(current, 'command', return_value=json.dumps({'scenario': 'current-lab'})) as command, \
                 patch.object(runner, 'reviewed_inputs', side_effect=runner.Refused('TEST_STOP_BEFORE_RUNTIME')):
                with self.assertRaisesRegex(runner.Refused, 'TEST_STOP_BEFORE_RUNTIME'):
                    current.run()
                command.assert_called_once()
                self.assertEqual(command.call_args.args[0], 'event-admission')
                self.assertEqual(current.private.stat().st_mode & 0o777, 0o700)

    def test_candidate_scenario_requires_matching_event_before_any_runtime_or_sql(self):
        for scenario, admitted in (('wi70-candidate', 'current-lab'), ('current-lab', 'wi70-candidate'),
                                   ('profile-retired-candidate', 'need-retention-candidate'),
                                   ('need-retention-candidate', 'profile-retired-candidate'),
                                   ('r10-followup-candidate', 'profile-retired-candidate'),
                                   ('profile-retired-candidate', 'r10-followup-candidate'),
                                   ('r10-agreement-content-candidate', 'r10-followup-candidate'),
                                   ('r10-followup-candidate', 'r10-agreement-content-candidate')):
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory(prefix='uskoci-fresh-tests-') as temp:
                current = runner.Runner(Path(temp) / 'isolated', '/does-not-run', SHA, scenario)
                with patch.dict(os.environ, {'GITHUB_ACTIONS': 'true', 'GITHUB_SHA': SHA}), \
                     patch.object(current, 'command', return_value=json.dumps({'scenario': admitted})) as command, \
                     patch.object(runner, 'reviewed_inputs') as inputs:
                    with self.assertRaisesRegex(runner.Refused, 'FRESH_SCENARIO_EVENT_MISMATCH'):
                        current.run()
                    command.assert_called_once()
                    inputs.assert_not_called()

    def test_candidate_uses_completed_prior_native_baseline_without_relabeling_it(self):
        review, manifest = runner.reviewed_inputs()
        result = runner.prior_native_qualification(review, manifest)
        self.assertEqual(result['runId'], 49133361544)
        self.assertEqual(result['sourceSha'], '040b41c134343aca09efed868e5496822efc9362')
        for changed in (manifest | {'sql_sha256': '0' * 64},
                        manifest | {'sql_sha256': None}):
            with self.assertRaisesRegex(runner.Refused, 'FRESH_CANDIDATE_QUALIFIED_BASELINE_REQUIRED'):
                runner.prior_native_qualification(review, changed)

    def test_profile_baseline_is_the_pinned_complete_c8_native797_and_keeps_reference_successor(self):
        value = runner.qualified_profile_baseline()
        self.assertEqual(value['qualification']['runId'], 49159911907)
        self.assertEqual(value['qualification']['sourceSha'], 'c8e85d42f4def03667911eb7592825275b86f94b')
        self.assertEqual(value['manifest']['sections']['function_inventory']['row_count'], 797)
        self.assertEqual(value['manifest']['sections']['application_relations']['row_count'], 170)
        self.assertEqual(value['referenceManifest']['closureRelations'], 127)
        self.assertEqual(value['referenceManifest']['retentionSuccessor']['scenario'], 'need-retention-candidate')
        self.assertEqual(value['qualification']['sourcePurpose'], 'QUALIFIED_NATIVE_797_PREIMAGE_NOT_CURRENT_HOSTED_LAB')
        self.assertFalse(value['runtime']['retentionAiSourceReady'])
        self.assertTrue(value['runtime']['bindingsUnbound'])

    def test_candidate_cohort_selects_observed_rows_not_projected_package_bodies(self):
        original = runner.read_json(HERE / 'source/runtime-http-cohort.json')
        rows = deepcopy(original['functions'])
        extra = [dict(deepcopy(rows[0]), schema='private', name='unit_observed_' + str(n)) for n in range(18)]
        rows.extend(extra)
        identity = lambda row: f"{row['schema']}.{row['name']}({row['identity_arguments']})"
        manifest = {'qualification_scope': runner.REHEARSAL_SCOPE, 'input_capture_sha256': 'a' * 64,
                    'sections': {'function_inventory': {'row_count': 771, 'objects': [
                        {'identity': identity(row), 'sha256': runner.sha(runner.canonical(row))} for row in rows]},
                                 'application_relations': {'row_count': 169}}}
        data = {'catalog_sections': {'function_inventory': rows}, 'function_definitions': [
            {'schema': 'private', 'name': 'retention_ai_source_ready', 'definition':
             "SELECT closure_source_digest_v5() = '" + original['syntheticFixture']['expectedSourceSha256'] + "'"},
            {'schema': 'private', 'name': 'data_export_policy_binding', 'definition':
             "m->>'projectionVersion' is distinct from '" + original['syntheticFixture']['projectionVersion'] + "'"}]}
        names = ['private.' + row['name'] for row in extra]
        composed = runner.compose_rehearsal_cohort(data, manifest, 'a' * 64, names)
        self.assertEqual(len(composed['functions']), 65)
        self.assertEqual({identity(row) for row in composed['functions']}, {identity(row) for row in rows})
        changed = deepcopy(data); changed['catalog_sections']['function_inventory'][0]['owner'] = 'authenticated'
        with self.assertRaisesRegex(runner.Refused, 'FRESH_CANDIDATE_CAPTURE_COHORT_MISMATCH'):
            runner.compose_rehearsal_cohort(changed, manifest, 'a' * 64, names)
        with self.assertRaisesRegex(runner.Refused, 'FRESH_CANDIDATE_CAPTURE_COHORT_MISMATCH'):
            runner.compose_rehearsal_cohort(data, manifest, 'a' * 64, names[:-1])

    def test_r10_baseline_is_exact_qualified795_with_unchanged_reference_seed(self):
        value = runner.qualified_r10_baseline()
        self.assertEqual(value['qualification']['runId'], 49173065999)
        self.assertEqual(value['qualification']['sourceSha'], '637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98')
        self.assertEqual(value['qualification']['applicationFunctions'], 795)
        self.assertEqual(value['qualification']['sourcePurpose'], 'QUALIFIED_NATIVE_795_PREIMAGE_NOT_CURRENT_HOSTED_LAB')
        self.assertEqual(value['manifest']['sections']['function_inventory']['row_count'], 795)
        self.assertEqual(value['manifest']['sections']['application_relations']['row_count'], 170)
        self.assertEqual(runner.sha(value['sqlPath'].read_bytes()),
                         '45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68')
        self.assertEqual(runner.sha(value['referencePath'].read_bytes()),
                         'b0a64b34bfc98c4c3271e88b9d2263f39182b4afb385f96d09b47cf3d9240670')
        self.assertEqual(value['referenceManifest']['closureRelations'], 127)
        self.assertFalse(value['runtime']['retentionAiSourceReady'])
        self.assertTrue(value['runtime']['bindingsUnbound'])

    def test_r10_cohort73_is_limited_to_exact_r10_shape_and_observed_metadata(self):
        original = runner.read_json(HERE / 'source/runtime-http-cohort.json')
        rows = deepcopy(original['functions'])
        extra = [dict(deepcopy(rows[0]), schema='private', name='unit_r10_observed_' + str(n)) for n in range(26)]
        rows.extend(extra)
        identity = lambda row: f"{row['schema']}.{row['name']}({row['identity_arguments']})"
        manifest = {'qualification_scope': runner.REHEARSAL_SCOPE, 'input_capture_sha256': 'a' * 64,
                    'sections': {'function_inventory': {'row_count': 797, 'objects': [
                        {'identity': identity(row), 'sha256': runner.sha(runner.canonical(row))} for row in rows]},
                                 'application_relations': {'row_count': 170}}}
        data = {'catalog_sections': {'function_inventory': rows}, 'function_definitions': [
            {'schema': 'private', 'name': 'retention_ai_source_ready', 'definition':
             "SELECT closure_source_digest_v5() = '" + original['syntheticFixture']['expectedSourceSha256'] + "'"},
            {'schema': 'private', 'name': 'data_export_policy_binding', 'definition':
             "m->>'projectionVersion' is distinct from '" + original['syntheticFixture']['projectionVersion'] + "'"}]}
        names = ['private.' + row['name'] for row in extra]
        composed = runner.compose_rehearsal_cohort(data, manifest, 'a' * 64, names, 797, 170, runner.R10_SCENARIO)
        self.assertEqual(len(composed['functions']), 73)
        self.assertEqual({identity(row) for row in composed['functions']}, {identity(row) for row in rows})
        for scenario in ('wi70-candidate', 'need-retention-candidate', runner.PROFILE_SCENARIO):
            with self.subTest(scenario=scenario), self.assertRaisesRegex(runner.Refused, 'CAPTURE_COHORT_MISMATCH'):
                runner.compose_rehearsal_cohort(data, manifest, 'a' * 64, names, 797, 170, scenario)
        with self.assertRaisesRegex(runner.Refused, 'R10_CANDIDATE_SHAPE_REQUIRED'):
            runner.compose_rehearsal_cohort(data, manifest, 'a' * 64, names, 795, 170, runner.R10_SCENARIO)
        with self.assertRaisesRegex(runner.Refused, 'COHORT_SCENARIO_INVALID'):
            runner.compose_rehearsal_cohort(data, manifest, 'a' * 64, names, 797, 170, 'current-lab')
        for field, value in (('owner', 'authenticated'), ('acl', '{=X/postgres}'),
                             ('body_md5', '0' * 32), ('settings', ['search_path=public'])):
            changed = deepcopy(data)
            changed['catalog_sections']['function_inventory'][-1][field] = value
            with self.subTest(field=field), self.assertRaisesRegex(runner.Refused, 'CAPTURE_COHORT_MISMATCH'):
                runner.compose_rehearsal_cohort(changed, manifest, 'a' * 64, names, 797, 170, runner.R10_SCENARIO)
        with self.assertRaisesRegex(runner.Refused, 'CAPTURE_COHORT_MISMATCH'):
            runner.compose_rehearsal_cohort(data, manifest, 'a' * 64, names[:-1], 797, 170, runner.R10_SCENARIO)

    def test_existing_workspace_is_neither_reused_nor_deleted(self):
        with tempfile.TemporaryDirectory(prefix='uskoci-fresh-tests-') as temp:
            work = Path(temp) / 'isolated'; work.mkdir()
            marker = work / 'existing.txt'; marker.write_text('retain')
            current = runner.Runner(work, '/does-not-run', SHA)
            with patch.dict(os.environ, {'GITHUB_ACTIONS': 'true', 'GITHUB_SHA': SHA}), patch.object(current, 'command') as command:
                with self.assertRaisesRegex(runner.Refused, 'FRESH_WORKSPACE_ALREADY_EXISTS'):
                    current.run()
                command.assert_not_called()
            self.assertEqual(marker.read_text(), 'retain')

    def test_cleanup_refuses_a_different_source_owner(self):
        with tempfile.TemporaryDirectory(prefix='uskoci-fresh-tests-') as temp:
            current = runner.Runner(Path(temp) / 'isolated', '/does-not-run', SHA)
            runner.write_json(current.private / 'owner.json', {'schemaVersion': runner.SCHEMA,
                'sourceSha': 'a' * 40, 'projectRoot': str(current.project), 'supabaseHome': str(current.home)}, True)
            with patch.object(current, 'cli_command') as command:
                with self.assertRaisesRegex(runner.Refused, 'FRESH_CLEANUP_OWNER_MISMATCH'):
                    current.cleanup()
                command.assert_not_called()
            self.assertTrue((current.private / 'owner.json').exists())

    def test_cleanup_removes_only_confirmed_own_docker_stack_and_checks_remaining_containers(self):
        for remaining in ('', 'b' * 64):
            with self.subTest(remaining=bool(remaining)), tempfile.TemporaryDirectory(prefix='uskoci-fresh-tests-') as temp:
                current = runner.Runner(Path(temp) / 'isolated', '/does-not-run', SHA)
                owner = {'schemaVersion': runner.SCHEMA, 'sourceSha': SHA, 'runtime': 'docker',
                    'stackId': 'a' * 64, 'stackName': 'owned-only', 'projectRoot': str(current.project),
                    'supabaseHome': str(current.home), 'startAttempted': True}
                runner.write_json(current.private / 'owner.json', owner, True)
                def cli(name, args, timeout):
                    if name == 'stack-list':
                        return json.dumps({'stacks': [{'name': 'owned-only', 'runtime': 'docker', 'project_root': str(current.project)}]})
                    if name == 'stack-status':
                        return json.dumps({'runtime': 'docker', 'identity': {'name': 'owned-only',
                            'id': owner['stackId'], 'project_root': str(current.project)}})
                    self.assertEqual(args, ['stack', 'destroy', '--stack', 'owned-only', '--yes'])
                    return ''
                with patch.object(current, 'cli_command', side_effect=cli), \
                     patch.object(current, 'command', return_value=remaining) as readback, \
                     patch.object(runner.shutil, 'which', return_value='/usr/bin/docker'):
                    if remaining:
                        with self.assertRaisesRegex(runner.Refused, 'FRESH_DOCKER_OWN_CONTAINERS_REMAIN'):
                            current.cleanup()
                        self.assertTrue(current.private.exists())
                    else:
                        current.cleanup()
                        self.assertFalse(current.private.exists())
                        result = json.loads((current.proofs / 'cleanup.json').read_text())
                        self.assertEqual(result['status'], 'OWN_ISOLATED_STACK_DESTROYED')
                    args = readback.call_args.args[1]
                    self.assertIn('label=com.supabase.stack=' + owner['stackId'], args)
                    self.assertIn('label=com.supabase.stack-root=' + str(current.home / 'stacks' / owner['stackId'] / 'data'), args)

    def test_sanitized_failures_omit_credentials_and_connection_string(self):
        jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJzeW50aGV0aWMifQ.signature'
        key = 'sb_secret_synthetic0123456789012345'
        raw = 'password=synthetic-password\nJWT_SECRET=synthetic-jwt-secret\n' + jwt + '\n' + key \
            + '\npostgresql://postgres:synthetic-password@127.0.0.1:54322/postgres'
        output = runner.sanitized(raw, ['synthetic-password', 'synthetic-jwt-secret'])
        for secret in (jwt, key, 'synthetic-password', 'synthetic-jwt-secret', 'postgresql://'):
            self.assertNotIn(secret, output)


if __name__ == '__main__':
    unittest.main()
