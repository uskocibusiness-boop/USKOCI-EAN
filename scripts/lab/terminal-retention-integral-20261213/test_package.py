"""Source admission/composition tests; no database or hosted execution."""
import copy
import importlib.util
import json
import os
from pathlib import Path
import shutil
import tempfile
import unittest

from pglast import ast, parse_sql

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('integral_builder', HERE / 'build.py')
b = importlib.util.module_from_spec(spec)
spec.loader.exec_module(b)
SOURCE = Path(os.environ.get('USKOCI_INTEGRAL_SOURCE_ROOT', str(b.ROOT)))


class IntegralPackageTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.loaded = [(stage, *b.package(SOURCE, folder, digest)) for stage, folder, digest in b.PACKAGES]

    def test_reviewed_chain_preserves_exact_preimages_and_expected_counts(self):
        before, after, added, removed, changed, steps = b.function_state(self.loaded)
        self.assertEqual([step['routineCount'] for step in steps], [769, 771, 797])
        self.assertEqual([step['relationCount'] for step in steps], [169, 169, 170])
        self.assertEqual(len(added), 28)
        self.assertEqual(len(removed), 4)
        self.assertTrue(set(removed).issubset(before))
        self.assertTrue(set(removed).isdisjoint(after))
        self.assertTrue(set(changed).issubset(after))

    def test_all_three_original_forward_bodies_remain_byte_identical(self):
        final = b.read_utf8(HERE / 'forward.review.sql')
        for _, folder, _ in self.loaded:
            with self.subTest(folder=folder.name):
                body = b.transaction_body(b.read_utf8(folder / 'forward.sql'))
                self.assertEqual(final.count(body), 1)
        self.assertNotIn('sql006_probe', final)
        self.assertNotIn('integral_compile_restored', final)

    def test_one_atomic_transaction_and_read_only_separate_probes(self):
        for filename, expected in (
                ('forward.review.sql', ['TRANS_STMT_BEGIN', 'TRANS_STMT_COMMIT']),
                ('preflight.sql', ['TRANS_STMT_BEGIN', 'TRANS_STMT_ROLLBACK']),
                ('readback.sql', ['TRANS_STMT_BEGIN', 'TRANS_STMT_ROLLBACK'])):
            with self.subTest(filename=filename):
                statements = parse_sql(b.read_utf8(HERE / filename))
                tx = [row.stmt for row in statements if isinstance(row.stmt, ast.TransactionStmt)]
                self.assertEqual([row.kind.name for row in tx], expected)
                if filename != 'forward.review.sql':
                    self.assertEqual(tx[0].options[0].defname, 'transaction_read_only')
                    self.assertEqual(tx[0].options[0].arg.val.ival, 1)
                    self.assertTrue(all(isinstance(row.stmt, (ast.TransactionStmt, ast.VariableSetStmt,
                                                             ast.DoStmt, ast.SelectStmt))
                                        for row in statements))

    def test_raw_function_line_endings_survive_transaction_composition(self):
        text = 'BEGIN;\nCREATE FUNCTION public.f() RETURNS text LANGUAGE sql AS $$\r\nSELECT \'x\';\r\n$$;\nCOMMIT;\n'
        body = b.transaction_body(text)
        self.assertEqual(body.count('\r\n'), 2)
        self.assertEqual(body.encode(), text[len('BEGIN;\n'):-len('COMMIT;\n')].encode())

    def test_unknown_nested_or_trailing_transaction_shape_is_refused(self):
        for text in ('BEGIN;\nBEGIN;\nSELECT 1;\nCOMMIT;\n',
                     'BEGIN;\nSELECT 1;\nCOMMIT;\nSELECT 2;\n',
                     'SELECT 1;\nCOMMIT;\n'):
            with self.subTest(text=text), self.assertRaisesRegex(ValueError, 'TRANSACTION_'):
                b.transaction_body(text)

    def test_package_pin_refuses_a_modified_original_guard(self):
        stage, source, original = self.loaded[0]
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            target = root / 'scripts/lab' / source.name
            target.mkdir(parents=True)
            shutil.copyfile(source / 'manifest.json', target / 'manifest.json')
            for name in original['files']:
                shutil.copyfile(source / name, target / name)
            path = target / 'forward.sql'
            path.write_bytes(path.read_bytes().replace(b'SQL006_PREIMAGE_DRIFT', b'SQL006_PREIMAGE_BYPASS', 1))
            with self.assertRaisesRegex(ValueError, 'PACKAGE_FILE_CHANGED'):
                b.package(root, source.name, b.PACKAGES[0][2])
            with self.assertRaisesRegex(ValueError, 'PACKAGE_MANIFEST_CHANGED'):
                b.package(root, source.name, '0' * 64)

    def test_self_consistent_unknown_downstream_transition_is_refused(self):
        loaded = [(stage, folder, copy.deepcopy(manifest)) for stage, folder, manifest in self.loaded]
        loaded[1][2]['changed'][0]['beforeBodyMd5'] = '0' * 32
        with self.assertRaisesRegex(ValueError, 'INTEGRAL_UNREVIEWED_CHANGE'):
            b.function_state(loaded)

    def test_final_seals_are_not_fabricated_or_copied_from_native(self):
        proof = json.loads((HERE / 'composition.json').read_bytes())
        self.assertIsNone(proof['finalHostedSeals'])
        self.assertEqual(proof['finalHostedSealStatus'], 'MUST_BE_MEASURED_NO_NATIVE_OID_DIGEST_SUBSTITUTION')
        self.assertEqual(proof['sql006HostedSeals']['before'], self.loaded[0][2]['before'])
        for value in self.loaded[0][2]['before'].values():
            self.assertIn(value, b.read_utf8(HERE / 'preflight.sql'))
        self.assertIn("'schemaDigest',private.closure_schema_digest_v5_139()", b.read_utf8(HERE / 'readback.sql'))

    def test_forward_rechecks_the_single_ledger_identity_before_ddl(self):
        text = b.read_utf8(HERE / 'forward.review.sql')
        guard = text.index('INTEGRAL_LEDGER_ALREADY_PRESENT')
        first_ddl = min(row.stmt_location for row in parse_sql(text)
                        if isinstance(row.stmt, (ast.CreateFunctionStmt, ast.AlterTableStmt, ast.DropStmt)))
        self.assertLess(guard, first_ddl)
        self.assertEqual(text.count('INTEGRAL_LEDGER_ALREADY_PRESENT'), 1)
        self.assertNotIn('INSERT INTO supabase_migrations', text)
        readback = b.read_utf8(HERE / 'readback.sql')
        self.assertIn('INTEGRAL_ONE_MIGRATION_LEDGER_REQUIRED', readback)
        self.assertIn("'separateHistoricalLedgerRowsRequired',false", readback)

    def test_manifest_is_review_draft_and_preserves_approval_boundary(self):
        manifest = json.loads((HERE / 'manifest.json').read_bytes())
        self.assertEqual(manifest['status'], 'REVIEW_DRAFT_NOT_APPLIED_OR_ADMITTED')
        self.assertEqual(manifest['projectRef'], 'fvyqqudqvizjrxaflhex')
        self.assertTrue(manifest['nativeResultsDoNotAuthorizeHostedApplication'])
        self.assertFalse(manifest['policyActivated'])
        self.assertFalse(manifest['sourceAttestationWritten'])
        self.assertFalse(manifest['readinessAdvanced'])
        self.assertEqual(len(manifest['prerequisites']), 3)
        for filename, digest in manifest['files'].items():
            self.assertEqual(b.sha((HERE / filename).read_bytes()), digest, filename)


if __name__ == '__main__':
    unittest.main()
