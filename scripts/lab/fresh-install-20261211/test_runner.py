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

    def test_processing_lease_overlay_is_the_deployed_lab_function(self):
        overlay = runner.source_text(HERE / 'source/group-media-processing-lease.sql')
        forward = runner.source_text(HERE.parent / 'group-media-20261211/processing-lease-forward.sql')
        signature = 'create or replace function public.rpc_group_media_upload_service_v5('
        def statement(source):
            start = source.index(signature)
            end = source.index('end $f$;', start) + len('end $f$;')
            return source[start:end]
        self.assertEqual(statement(overlay), statement(forward))
        body = statement(overlay).split('as $f$', 1)[1].rsplit('$f$', 1)[0]
        self.assertEqual(hashlib.md5(body.encode()).hexdigest(),
                         'a6f9d59888bc29c7bee7543b16268227')
        self.assertIn("md5(p.prosrc)='498782a64a82e1d7e1db28a289a7c342'", overlay)
        self.assertIn("current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'", overlay)
        review, _ = runner.reviewed_inputs()
        self.assertEqual(runner.sha(overlay.encode()), review['files']['group-media-processing-lease.sql'])

    def test_d12_overlay_is_pinned_after_baseline_parity(self):
        overlay = runner.source_text(HERE / 'source/d12-review-retirement.sql')
        review, _ = runner.reviewed_inputs()
        self.assertEqual(runner.sha(overlay.encode()), review['files']['d12-review-retirement.sql'])
        self.assertIn("current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'", overlay)
        self.assertIn('D12_LEGACY_PREIMAGE_DRIFT', overlay)
        self.assertIn('D12_V2_REPLACEMENT_DRIFT', overlay)
        self.assertIn('D12_RETIREMENT_POSTFLIGHT_FAILED', overlay)
        self.assertEqual(overlay.count('DROP FUNCTION public.rpc_'), 2)
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("require(comparison['status'] == 'PASS'"),
                        run.index("self.json_query('d12-review-retirement'"))

    def test_application_reader_retirement_is_the_lab_package(self):
        overlay = (HERE / 'source/application-reader-retirement.sql').read_bytes()
        forward = (HERE.parent / 'application-reader-retirement-20261212/forward.sql').read_bytes()
        review, _ = runner.reviewed_inputs()
        self.assertEqual(overlay, forward)
        self.assertEqual(runner.sha(overlay), review['files']['application-reader-retirement.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('d12-review-retirement'"),
                        run.index("self.json_query('application-reader-retirement'"))

    def test_inbox_lifecycle_overlay_is_the_lab_package(self):
        overlay = (HERE / 'source/inbox-lifecycle.sql').read_bytes()
        forward = (HERE.parent / 'inbox-lifecycle-20261212/forward.sql').read_bytes()
        review, _ = runner.reviewed_inputs()
        self.assertEqual(overlay, forward)
        self.assertEqual(runner.sha(overlay), review['files']['inbox-lifecycle.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('application-reader-retirement'"),
                        run.index("self.json_query('inbox-lifecycle'"))

    def test_sql019_manual_application_overlay_is_pinned_after_baseline(self):
        overlay = (HERE / 'source/sql019-manual-application.sql').read_bytes()
        forward = (HERE.parent.parent / 'sql/sql019_manual_application.sql').read_bytes()
        review, _ = runner.reviewed_inputs()
        self.assertEqual(overlay, forward)
        self.assertEqual(runner.sha(overlay), review['files']['sql019-manual-application.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("require(comparison['status'] == 'PASS'"),
                        run.index("self.json_query('sql019-manual-application'"))
        self.assertLess(run.index("self.json_query('inbox-lifecycle'"),
                        run.index("self.json_query('sql019-manual-application'"))

    def test_group_inbox_media_overlay_is_the_lab_package(self):
        overlay = (HERE / 'source/group-inbox-media.sql').read_bytes()
        forward = (HERE.parent / 'group-inbox-media-20261212/forward.sql').read_bytes()
        review, _ = runner.reviewed_inputs()
        self.assertEqual(overlay, forward)
        self.assertEqual(runner.sha(overlay), review['files']['group-inbox-media.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('inbox-lifecycle'"),
                        run.index("self.json_query('group-inbox-media'"))
        self.assertLess(run.index("self.json_query('group-inbox-media'"),
                        run.index("self.json_query('sql019-manual-application'"))

    def test_home_owned_tasks_overlay_is_the_lab_package(self):
        overlay = (HERE / 'source/home-owned-tasks.sql').read_bytes()
        forward = (HERE.parent / 'home-owned-tasks-20261212/forward.sql').read_bytes()
        review, _ = runner.reviewed_inputs()
        self.assertEqual(overlay, forward)
        self.assertEqual(runner.sha(overlay), review['files']['home-owned-tasks.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('sql019-manual-application'"),
                        run.index("self.json_query('home-owned-tasks'"))

    def test_owned_task_list_retirement_follows_home_summary(self):
        overlay = (HERE / 'source/owned-task-list-retirement.sql').read_bytes()
        forward = (HERE.parent / 'owned-task-list-retirement-20261212/forward.sql').read_bytes()
        review, _ = runner.reviewed_inputs()
        self.assertEqual(overlay, forward)
        self.assertEqual(runner.sha(overlay), review['files']['owned-task-list-retirement.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('home-owned-tasks'"),
                        run.index("self.json_query('owned-task-list-retirement'"))

    def test_agreement_history_v1_retirement_follows_reader_cutovers(self):
        overlay = (HERE / 'source/agreement-history-v1-retirement.sql').read_bytes()
        forward = (HERE.parent / 'agreement-history-v1-retirement-20261212/forward.sql').read_bytes()
        review, _ = runner.reviewed_inputs()
        self.assertEqual(overlay, forward)
        self.assertEqual(runner.sha(overlay), review['files']['agreement-history-v1-retirement.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('owned-task-list-retirement'"),
                        run.index("self.json_query('agreement-history-v1-retirement'"))

    def test_agreement_task_group_filter_follows_history_retirement(self):
        review, _ = runner.reviewed_inputs()
        for name, folder in (('agreement-task-group-filter', 'agreement-task-group-filter-20261212'),
                             ('agreement-task-group-uuid-fix', 'agreement-task-group-uuid-fix-20261212')):
            overlay = (HERE / 'source' / (name + '.sql')).read_bytes()
            forward = (HERE.parent / folder / 'forward.sql').read_bytes()
            self.assertEqual(overlay, forward)
            self.assertEqual(runner.sha(overlay), review['files'][name + '.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('agreement-history-v1-retirement'"),
                        run.index("self.json_query('agreement-task-group-filter'"))
        self.assertLess(run.index("self.json_query('agreement-task-group-filter'"),
                        run.index("self.json_query('agreement-task-group-uuid-fix'"))

    def test_duplicate_index_retirement_follows_group_reader(self):
        overlay = (HERE / 'source/duplicate-index-retirement.sql').read_bytes()
        forward = (HERE.parent / 'duplicate-index-retirement-20261213/forward.sql').read_bytes()
        review, _ = runner.reviewed_inputs()
        self.assertEqual(overlay, forward)
        self.assertEqual(runner.sha(overlay), review['files']['duplicate-index-retirement.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('agreement-task-group-uuid-fix'"),
                        run.index("self.json_query('duplicate-index-retirement'"))

    def test_one_name_atomic_overlay_follows_index_retirement(self):
        overlay = (HERE / 'source/profile-one-name.sql').read_bytes()
        forward = (HERE.parent / 'profile-one-name-20261213/forward.sql').read_bytes()
        review, _ = runner.reviewed_inputs()
        self.assertEqual(overlay, forward)
        self.assertEqual(runner.sha(overlay), review['files']['profile-one-name.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('duplicate-index-retirement'"),
                        run.index("self.json_query('profile-one-name'"))

    def test_later_independent_overlays_follow_retirements_in_exact_order(self):
        review, _ = runner.reviewed_inputs()
        for name, package in (
            ('home-attention-retirement', 'home-attention-retirement-20261213'),
            ('agreement-lifecycle-invalidation', 'agreement-lifecycle-invalidation-20261213'),
        ):
            overlay = (HERE / 'source' / (name + '.sql')).read_bytes()
            forward = (HERE.parent / package / 'forward.sql').read_bytes()
            self.assertTrue(overlay.startswith(forward + b'\nSELECT jsonb_build_object('))
            self.assertEqual(runner.sha(overlay), review['files'][name + '.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('retired-worker-capacity'"),
                        run.index("self.json_query('home-attention-retirement'"))
        self.assertLess(run.index("self.json_query('home-attention-retirement'"),
                        run.index("self.json_query('agreement-lifecycle-invalidation'"))
        self.assertLess(run.index("self.json_query('agreement-lifecycle-invalidation'"),
                        run.index("for index, seed in enumerate(review['referenceSeeds'])"))

    def test_home_prompt_rpc_retirement_overlay_preserves_summary(self):
        review, _ = runner.reviewed_inputs()
        overlay = (HERE / 'source/home-agreement-prompts-retirement.sql').read_bytes()
        self.assertEqual(runner.sha(overlay), review['files']['home-agreement-prompts-retirement.sql'])
        text = overlay.decode()
        self.assertIn('drop function public.rpc_home_agreement_prompts_page_v1(integer,jsonb)', text)
        self.assertIn("'summaryPresent'", text)
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('home-attention-retirement'"),
                        run.index("self.json_query('home-agreement-prompts-retirement'"))
        self.assertLess(run.index("self.json_query('home-agreement-prompts-retirement'"),
                        run.index("self.json_query('agreement-lifecycle-invalidation'"))

    def test_home_summary_slim_overlay_follows_prompt_retirement(self):
        review, _ = runner.reviewed_inputs()
        overlay = (HERE / 'source/home-agreements-summary-slim.sql').read_bytes()
        self.assertEqual(runner.sha(overlay), review['files']['home-agreements-summary-slim.sql'])
        self.assertIn(b"'schemaVersion',2", overlay)
        self.assertNotIn(b"'prompts',jsonb_build_object", overlay)
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('home-agreement-prompts-retirement'"),
                        run.index("self.json_query('home-agreements-summary-slim'"))
        self.assertLess(run.index("self.json_query('home-agreements-summary-slim'"),
                        run.index("self.json_query('agreement-lifecycle-invalidation'"))

    def test_ui011_overlay_precedes_unbound_dynamic_r10_fixture(self):
        manifests = (HERE.parent / 'final-runtime-20261211/manifest.json',
                     HERE.parent / 'final-runtime-20261211/lifecycle/manifest.json',
                     HERE.parent / 'export-outcome-20261211/manifest.json')
        signatures = {item['signature'] for path in manifests
                      for value in json.loads(path.read_text(encoding='utf-8')).values()
                      if isinstance(value, list) for item in value
                      if isinstance(item, dict) and 'signature' in item}
        self.assertFalse(any('agreement_invalidation_visible_v1' in name
                             or 'agreement_invalidation_cleanup_v1' in name
                             for name in signatures))
        http = (HERE.parent / 'final-runtime-20261211/lifecycle/local-http-media.cjs').read_text(encoding='utf-8')
        fixture = (HERE.parent / 'final-runtime-20261211/lifecycle/technical-fixture.sql').read_text(encoding='utf-8')
        self.assertIn('private.retention_ai_source_ready() IS DISTINCT FROM false', http)
        self.assertIn('SELECT private.closure_source_digest_v5() source_sha', fixture)
        self.assertIn('candidate:=replace(old_source', fixture)

    def test_retired_catalog_query_overlay_follows_active_edge_cutover(self):
        review, _ = runner.reviewed_inputs()
        overlay = (HERE / 'source' / 'retired-catalog-query.sql').read_bytes()
        forward = (HERE.parent / 'retired-catalog-query-20261213' / 'forward.sql').read_bytes()
        self.assertTrue(overlay.startswith(forward.rstrip(b'\r\n') + b'\n\nSELECT jsonb_build_object('))
        self.assertEqual(runner.sha(overlay), review['files']['retired-catalog-query.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("self.json_query('agreement-lifecycle-invalidation'"),
                        run.index("self.json_query('retired-catalog-query'"))
        self.assertLess(run.index("self.json_query('retired-catalog-query'"),
                        run.index("for index, seed in enumerate(review['referenceSeeds'])"))

    def test_empty_legacy_taxonomy_retirement_follows_reference_seed(self):
        review, _ = runner.reviewed_inputs()
        overlay = (HERE / 'source' / 'legacy-taxonomy-retirement.sql').read_bytes()
        forward = (HERE.parent / 'legacy-taxonomy-retirement-20261213' / 'fresh-overlay.sql').read_bytes()
        self.assertTrue(overlay.startswith(forward.rstrip(b'\r\n') + b'\n\nSELECT jsonb_build_object('))
        self.assertEqual(runner.sha(overlay), review['files']['legacy-taxonomy-retirement.sql'])
        run = runner.source_text(HERE / 'run.py')
        self.assertLess(run.index("for index, seed in enumerate(review['referenceSeeds'])"),
                        run.index("self.json_query('legacy-taxonomy-retirement'"))
        self.assertLess(run.index("self.json_query('legacy-taxonomy-retirement'"),
                        run.index('self.storage()'))

    def test_taxonomy_producers_and_capacity_probe_follow_legacy_retirement(self):
        review, _ = runner.reviewed_inputs()
        run = runner.source_text(HERE / 'run.py')
        previous = "self.json_query('legacy-taxonomy-retirement'"
        for name in ('taxonomy-producer-retirement', 'capacity4-probe-retirement'):
            overlay = (HERE / 'source' / (name + '.sql')).read_bytes()
            self.assertEqual(runner.sha(overlay), review['files'][name + '.sql'])
            current = "self.json_query('" + name + "'"
            self.assertLess(run.index(previous), run.index(current))
            previous = current
        self.assertLess(run.index(previous), run.index('self.storage()'))
        producer = (HERE / 'source/taxonomy-producer-retirement.sql').read_text()
        self.assertEqual(producer.lower().count('drop trigger '), 2)
        self.assertNotIn('cascade', producer.lower())
        probe = (HERE / 'source/capacity4-probe-retirement.sql').read_text()
        self.assertIn('SQL003_FRESH_RETIREMENT_PASS', probe)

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
        self.assertEqual(manifest['sections']['function_inventory']['row_count'], 777)
        self.assertEqual(manifest['sections']['application_relations']['row_count'], 178)
        self.assertEqual(len(manifest['prerequisite_extensions']), 8)
        self.assertEqual(len(review['referenceSeeds']), 1)

    def test_pending_lab_lineage_is_pinned_but_not_claimed_as_fresh_replay(self):
        review, _ = runner.reviewed_inputs()
        pending = review['pendingLabOverlays']
        self.assertEqual(pending['status'], 'SOURCE_ONLY_NOT_INSTALLED')
        self.assertIs(pending['freshReplaySupported'], False)
        self.assertEqual(len(pending['sourceDependencies']), 8)
        self.assertIn('M02', pending['reason'])
        original_read_json = runner.read_json

        def without_sql004_candidate(path):
            data = original_read_json(path)
            if Path(path).name == 'reviewed-source.json':
                data = deepcopy(data)
                data['pendingLabOverlays']['sourceDependencies'].pop(-2)
            return data

        with patch.object(runner, 'read_json', side_effect=without_sql004_candidate):
            with self.assertRaisesRegex(runner.Refused, 'FRESH_PENDING_LAB_DEPENDENCIES_INVALID'):
                runner.reviewed_inputs()

    def test_m02_baseline_preimages_match_but_hosted_forward_stays_blocked(self):
        review, _ = runner.reviewed_inputs()
        result = runner.m02_baseline_preimage_audit(review)
        self.assertEqual(result['status'], 'M02_BASELINE_PREIMAGES_MATCH_HOSTED_INSTALL_BLOCKED')
        self.assertEqual((result['matchedFunctions'], result['hostedGuards']), (19, 3))
        self.assertEqual(result['durableSourceSha256'],
                         review['pendingLabOverlays']['sourceDependencies'][0]['sha256'])

        original = runner.source_text
        def changed_package(path):
            sql = original(path)
            if Path(path).name == 'forward.sql' and 'M02_WRONG_LAB' in sql:
                return sql.replace('876cfc16f0ed1c4d32b128e8e18bdcda', '0' * 32, 1)
            return sql
        with patch.object(runner, 'source_text', side_effect=changed_package):
            with self.assertRaisesRegex(runner.Refused, 'FRESH_M02_BASELINE_PREIMAGE_DRIFT'):
                runner.m02_baseline_preimage_audit(review)

    def test_event_admission_can_create_a_new_private_workspace(self):
        with tempfile.TemporaryDirectory(prefix='uskoci-fresh-tests-') as temp:
            work = Path(temp) / 'isolated'
            current = runner.Runner(work, '/does-not-run', SHA)
            with patch.dict(os.environ, {'GITHUB_ACTIONS': 'true', 'GITHUB_SHA': SHA}), \
                 patch.object(current, 'command', return_value='') as command, \
                 patch.object(runner, 'reviewed_inputs', side_effect=runner.Refused('TEST_STOP_BEFORE_RUNTIME')):
                with self.assertRaisesRegex(runner.Refused, 'TEST_STOP_BEFORE_RUNTIME'):
                    current.run()
                command.assert_called_once()
                self.assertEqual(command.call_args.args[0], 'event-admission')
                self.assertEqual(current.private.stat().st_mode & 0o777, 0o700)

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
