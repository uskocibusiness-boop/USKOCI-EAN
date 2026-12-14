"""Source admission and lossless full-cohort transport; no database or network."""
from pathlib import Path
import importlib.util
import hashlib
import json
import os
import re
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('r10_followup_builder', HERE/'build.py')
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


class SourceContract(unittest.TestCase):
    def setUp(self):
        self.manifest = json.loads((HERE/'manifest.json').read_bytes())

    def test_all_reviewed_files_and_component_bytes_are_pinned(self):
        for name, expected in self.manifest['files'].items():
            self.assertEqual(hashlib.sha256((HERE/name).read_bytes()).hexdigest(), expected, name)
        self.assertEqual(self.manifest['components']['aiManifestSha256'], builder.AI_SHA)
        self.assertEqual(self.manifest['components']['consentComponentSha256'], builder.CONSENT_SHA)
        self.assertEqual(len(self.manifest['changed']), 9)
        self.assertEqual(len(self.manifest['added']), 2)

    def test_recovered_executable_gate_rejects_any_changed_output(self):
        reviewed = {name: (HERE/name).read_text() for name in builder.REVIEWED_EXECUTABLE_SHA256}
        builder.require_reviewed_executable_bytes(reviewed)
        for name in reviewed:
            with self.subTest(output=name):
                altered = dict(reviewed)
                altered[name] += '\n'
                with self.assertRaisesRegex(ValueError, 'R10_FOLLOWUP_REVIEWED_EXECUTABLE_DRIFT'):
                    builder.require_reviewed_executable_bytes(altered)

    def test_exact_raw_native_input_is_required(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            (path/'isolated-candidate-application.sql').write_bytes(b'-- unqualified source\n')
            with self.assertRaisesRegex(ValueError, 'R10_FOLLOWUP_INPUT_DRIFT'):
                builder.build(path)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)/'unknown.sql'
            path.write_bytes(b'-- altered component\n')
            with self.assertRaisesRegex(ValueError, 'R10_FOLLOWUP_INPUT_DRIFT'):
                builder.pinned(path, builder.SQL_SHA)

    def test_combined_definitions_preserve_both_exact_components(self):
        consent = (HERE.parent/'legal-consent-retention-20261213/definitions.sql').read_bytes()
        ai = (HERE.parent/'ai-security-retention-20261213/definitions.sql').read_bytes()
        self.assertEqual((HERE/'definitions.sql').read_bytes(), consent+b'\n'+ai)
        self.assertEqual(hashlib.sha256(ai).hexdigest(), 'b502019bb417dc226f77a8412be290f2aa6025029c8c926893da082036e3d95f')
        self.assertEqual((HERE/'definitions.sql').read_text().count('CREATE OR REPLACE FUNCTION private.retention_ai_source_ready()'), 1)
        self.assertNotIn('SET LOCAL check_function_bodies=off', (HERE/'forward.review.sql').read_text())

    def test_lossless_dictionary_keeps_all24_metadata_fields_all795_and797_routines(self):
        pre = json.loads((HERE/'preimage.json').read_bytes())
        delta = json.loads((HERE/'expected-catalog-delta.json').read_bytes())
        fields = sorted(pre['functions'][0])
        self.assertEqual(len(fields), 24)
        before = {builder.key(row): row for row in pre['functions']}
        after = dict(before)
        for item in delta['functions']:
            after[builder.key(item['after'])] = item['after']
        text = (HERE/'forward.review.sql').read_text()
        literals = re.findall(r"encoded:=('(?:''|[^'])*')::jsonb;", text)
        self.assertEqual(len(literals), 2)
        for literal, expected in zip(literals, (before, after)):
            encoded = json.loads(literal[1:-1].replace("''", "'"))
            rows = [[encoded['columns'][i][index] for i, index in enumerate(row)] for row in encoded['rows']]
            actual = []
            for row in rows:
                metadata = dict(zip(fields, row))
                metadata['effective_access'] = [dict(zip(('role', 'execute', 'schema_usage'), entry)) for entry in metadata['effective_access']]
                actual.append(metadata)
            self.assertEqual(actual, [expected[key] for key in sorted(expected)])

    def test_payload_and_transaction_boundaries_are_concrete(self):
        forward = (HERE/'forward.review.sql').read_text()
        payload = json.dumps({'project_id':'fvyqqudqvizjrxaflhex', 'name':'r10_retention_followup_20261213', 'query':forward}, ensure_ascii=False).encode()
        self.assertEqual(len(payload), self.manifest['applyMigrationJsonBytes'])
        self.assertLess(len(payload), 1_000_000)
        self.assertEqual(len(forward.encode()), self.manifest['forwardBytes'])
        self.assertTrue(forward.startswith('BEGIN ISOLATION LEVEL READ COMMITTED;\n'))
        self.assertTrue(forward.endswith('COMMIT;\n'))
        self.assertEqual(forward.count('R10_FOLLOWUP_WRONG_TARGET'), 2)
        self.assertEqual(forward.count('R10_FOLLOWUP_REQUIRES_UNBOUND_SOURCE'), 2)
        self.assertIn('R10_FOLLOWUP_UNEXPECTED_CATALOG_CHANGE', forward)
        self.assertIn('R10_FOLLOWUP_SEAL_SCOPE_MISMATCH', forward)

    def test_rollback_has_all_exact_original_definitions_and_only_two_drops(self):
        delta = json.loads((HERE/'expected-catalog-delta.json').read_bytes())
        rollback = (HERE/'rollback.sql').read_text()
        for item in delta['functions']:
            if item['beforeDefinition']:
                self.assertIn(item['beforeDefinition']['definition'].rstrip()+';', rollback)
        self.assertEqual(re.findall(r'^DROP FUNCTION (.*);$', rollback, re.M), [
            'private.retention_legal_consent_maintenance(integer)', 'private.retention_legal_consent_binding()'])
        self.assertNotIn('CASCADE', '\n'.join(re.findall(r'^DROP .*$', rollback, re.M)))
        self.assertIn('RESTORED795', rollback)


if __name__ == '__main__':
    unittest.main()
