"""Offline admission/disposal tests. Never a substitute for the actual native run."""
from copy import deepcopy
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
    return {'database': 'postgres', 'user': 'postgres', 'address': '127.0.0.1', 'serverVersion': 170011,
            'postgresSuperuser': False, 'publicOwner': 'pg_database_owner',
            'supautils': {'value': 'supabase_privileged_role', 'context': 'sighup'}, 'inheritedPrivilegedRole': True,
            'managed': {name: True for name in ('authUsers', 'identities', 'sessions', 'refreshTokens', 'storageObjects', 'realtimeMessages')},
            'applicationRelations': 0, 'applicationRoutines': 0}


class FreshAdmission(unittest.TestCase):
    def test_captured_sql_bytes_do_not_undergo_universal_newline_translation(self):
        path = HERE / 'source/current-application.sql'
        raw = path.read_bytes()
        self.assertIn(b'\r', raw)  # This is a real current-capture regression fixture.
        self.assertNotEqual(path.read_text().encode(), raw)
        self.assertEqual(runner.source_text(path).encode(), raw)
        manifest = json.loads((HERE / 'source/current-generation-manifest.json').read_text())
        self.assertEqual(runner.sha(runner.source_text(path).encode()), manifest['sql_sha256'])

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
            {'serverVersion': 160011}, {'applicationRelations': 1}, {'applicationRoutines': 1},
            {'managed': {'authUsers': True}}, {'database': 'other'},
        ]
        for mutation in changes:
            with self.subTest(mutation=mutation), self.assertRaises(runner.Refused):
                runner.admit_platform(platform() | mutation)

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
