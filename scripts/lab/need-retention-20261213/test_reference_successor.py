"""Only reviewed reference data can enter the clean retention installer."""
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location(
    'retention_reference_builder', HERE.parent / 'fresh-install-20261211' / 'build_reference.py')
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


class ReferenceSuccessorTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.addCleanup(self.temp.cleanup)
        self.manifest = json.loads((HERE / 'manifest.json').read_bytes())
        self.before = (HERE / 'closure-dataset-catalog.preimage.json').read_bytes()
        for filename in ('closure-dataset-catalog.preimage.json', 'closure-dataset-catalog.json'):
            (self.root / filename).write_bytes((HERE / filename).read_bytes())

    def call(self, *, scope='ISOLATED_NATIVE_REHEARSAL', baseline=None, manifest_hash=None):
        raw = (json.dumps(self.manifest, sort_keys=True) + '\n').encode()
        path = self.root / 'manifest.json'
        path.write_bytes(raw)
        return builder.retention_successor(
            self.before if baseline is None else baseline, path,
            sha(raw) if manifest_hash is None else manifest_hash, scope)

    def test_exact_qualified_successor_preserves_every_other_reference(self):
        raw, proof = self.call()
        old, new = json.loads(self.before), json.loads(raw)
        self.assertEqual(len(new), 15)
        self.assertEqual(sum(len(row['relations']) for row in new), 127)
        for before, after in zip(old, new):
            if before['data_class'] == 'COMMAND_LEDGERS':
                self.assertEqual(after['relations'], before['relations'] + ['private.retention_storage_actions'])
            else:
                self.assertEqual(after, before)
        self.assertEqual(proof['scenario'], 'need-retention-candidate')
        self.assertEqual(proof['beforeSha256'], sha(self.before))

    def test_hosted_or_unspecified_scope_cannot_admit_candidate_references(self):
        for scope in (None, 'CURRENT_LAB', 'fvyqqudqvizjrxaflhex', 'ISOLATED_NEED_RETENTION_REHEARSAL'):
            with self.subTest(scope=scope), self.assertRaisesRegex(ValueError, 'NATIVE_SCOPE_REQUIRED'):
                self.call(scope=scope)

    def test_external_manifest_hash_is_required(self):
        with self.assertRaisesRegex(ValueError, 'MANIFEST_HASH_MISMATCH'):
            self.call(manifest_hash='0' * 64)

    def test_qualified_source_and_unbound_activation_boundary_are_pinned(self):
        for key, value in (('qualifiedApplicationSha256', '0' * 64),
                           ('bindingsWritten', True), ('readinessActivated', True),
                           ('beforeFunctionCount', 773)):
            with self.subTest(key=key):
                original = copy.deepcopy(self.manifest)
                self.manifest[key] = value
                with self.assertRaisesRegex(ValueError, 'SUCCESSOR_NOT_ADMITTED'):
                    self.call()
                self.manifest = original

    def test_old_reference_cannot_be_substituted_even_with_new_local_hashes(self):
        other = self.before + b' '
        (self.root / 'closure-dataset-catalog.preimage.json').write_bytes(other)
        self.manifest['referenceData']['beforeSha256'] = sha(other)
        self.manifest['files']['closure-dataset-catalog.preimage.json'] = sha(other)
        with self.assertRaisesRegex(ValueError, 'PREIMAGE_MISMATCH'):
            self.call(baseline=other)

    def test_self_consistent_unknown_transform_is_still_refused(self):
        post = json.loads((self.root / 'closure-dataset-catalog.json').read_bytes())
        post[0]['relations'].append('private.retention_holds')
        raw = (json.dumps(post) + '\n').encode()
        (self.root / 'closure-dataset-catalog.json').write_bytes(raw)
        self.manifest['referenceData']['afterSha256'] = sha(raw)
        self.manifest['files']['closure-dataset-catalog.json'] = sha(raw)
        with self.assertRaisesRegex(ValueError, 'UNREVIEWED_CATALOG_DELTA'):
            self.call()

    def test_unknown_descriptor_and_path_escape_are_refused(self):
        for key, value in (('afterFile', '../closure-dataset-catalog.json'),
                           ('addedRelation', 'private.other_actions'), ('afterRelations', 128)):
            original = copy.deepcopy(self.manifest)
            self.manifest['referenceData'][key] = value
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, 'TRANSFORM_NOT_ADMITTED'):
                self.call()
            self.manifest = original


if __name__ == '__main__':
    unittest.main()
