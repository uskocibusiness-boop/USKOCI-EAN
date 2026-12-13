"""Offline admission/projector regressions. These do not claim native795 PASS."""
import copy
import importlib.util
import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('profile_rehearsal_test', HERE / 'harness.py')
harness = importlib.util.module_from_spec(spec)
spec.loader.exec_module(harness)


def projection_fixture():
    """Known selected preimages plus explicit unrelated unit placeholders."""
    pre = json.loads((HERE.parent / 'preimage.json').read_bytes())
    functions = [{k: v for k, v in f.items() if k != 'definition'} for f in pre['functions']]
    functions += [{'schema': 'private', 'name': f'unit_unchanged_{i:04d}', 'identity_arguments': '',
                   'owner': 'postgres'} for i in range(797 - len(functions))]
    functions.sort(key=lambda row: harness.row_identity('function_inventory', row))
    definitions = [{'schema': f['schema'], 'name': f['name'], 'identity_arguments': f['identity_arguments'],
                    'definition': f['definition']} for f in pre['functions']]
    definitions += [{'schema': row['schema'], 'name': row['name'], 'identity_arguments': '',
                     'definition': 'UNIT_UNRELATED_NOT_EXECUTABLE'} for row in functions if row['name'].startswith('unit_')]
    definitions.sort(key=lambda row: harness.row_identity('function_definitions', row))
    relations = [pre['relation']] + [{'schema': 'private', 'name': f'unit_unchanged_{i:03d}',
                                      'unchanged': ['complete', 'unit', 'metadata']} for i in range(169)]
    relations.sort(key=lambda row: harness.row_identity('application_relations', row))
    catalog = {'function_inventory': copy.deepcopy(functions), 'application_relations': relations,
               **copy.deepcopy(pre['sections']), 'untouched_section': [{'value': 'keep'}]}
    return {'captured_at': 'unit fixture', 'transaction_read_only': 'on', 'normalized_sections': {},
            'database_name': 'postgres', 'server_version_num': 170011, 'format_version': 3,
            'unit': 'R01_BOOTSTRAP_METADATA_ONLY', 'function_inventory': functions,
            'function_definitions': definitions, 'catalog_sections': catalog, 'other_source': {'must': 'remain'}}


class ProfileNativeAdmission(unittest.TestCase):
    def test_archive_797_pass_and_closed_gates_are_required(self):
        value = harness.qualified_baseline()
        self.assertEqual(value['qualification']['runId'], 49159911907)
        self.assertEqual(value['qualification']['sourceSha'], harness.SOURCE)
        self.assertEqual(value['manifest']['sections']['function_inventory']['row_count'], 797)
        self.assertEqual(value['referenceManifest']['closureRelations'], 127)
        self.assertEqual(len(value['buckets']), 3)
        self.assertFalse(value['runtime']['retentionAiSourceReady'])
        self.assertTrue(value['runtime']['bindingsUnbound'])
        self.assertIn(harness.WI70 + '/session-helpers.sql', value['packageHashes'])
        original = Path.read_bytes
        qualification = value['sources']['qualification.json']
        with patch.object(Path, 'read_bytes', lambda path: b'{"status":"UNQUALIFIED"}' if path == qualification else original(path)):
            with self.assertRaisesRegex(harness.Refused, 'ARCHIVE_SOURCE_CHANGED'):
                harness.qualified_baseline()

    def test_unknown_or_hosted_transform_is_refused_without_changing_business_pins(self):
        inputs = harness.verified_inputs()
        source = harness.text(HERE.parent / 'forward.sql')
        adapted = harness.adapt(source, inputs['manifest']['files']['forward.sql'])
        self.assertEqual(adapted.count('PERFORM pg_temp.wi70_target();'), 2)
        self.assertNotIn('uskoci_lab.environment_marker', adapted)
        for token in ('PROFILE_RETIRE_SOURCE_DRIFT', 'PROFILE_RETIRE_UNEXPECTED_CALLER',
                      'PROFILE_RETIRE_PHYSICAL_SHAPE', 'PROFILE_RETIRE_REQUIRES_UNBOUND_SOURCE'):
            self.assertIn(token, adapted)
        with self.assertRaisesRegex(harness.Refused, 'FORWARD_SOURCE_CHANGED'):
            harness.adapt(source + '\n', inputs['manifest']['files']['forward.sql'])
        unknown = source.replace("current_user<>'postgres'", "current_user<>'someone_else'", 1)
        with self.assertRaisesRegex(harness.Refused, 'UNKNOWN_TARGET_TRANSFORM'):
            harness.adapt(unknown, harness.sha(unknown.encode()))

    def test_full_projector_only_changes_the_five_declared_routines_and_profile_objects(self):
        before = projection_fixture()
        states = harness.expected_states(before)
        self.assertEqual(states['PROFILE_BASELINE'], harness.normalize_capture(before))
        after = states['PROFILE_AFTER']
        self.assertEqual(len(after['catalog_sections']['function_inventory']), 795)
        self.assertEqual(len(after['catalog_sections']['application_relations']), 170)
        self.assertEqual(after['other_source'], before['other_source'])
        self.assertEqual(after['catalog_sections']['untouched_section'], before['catalog_sections']['untouched_section'])
        original = {harness.row_identity('function_inventory', row): row for row in before['function_inventory']}
        observed = {harness.row_identity('function_inventory', row): row for row in after['function_inventory']}
        delta = harness.verified_inputs()['delta']
        changed = {row['identity'] for row in delta['functions']}
        self.assertEqual({key for key in original if original[key] != observed.get(key)}, changed)
        for row in after['function_definitions']:
            if row['name'] == 'closure_taxonomy_patch_v1':
                old = next(value for value in before['function_definitions'] if value['name'] == row['name'])
                self.assertEqual(row, old, 'qualified exact-equality taxonomy helper is not changed')
        bad = copy.deepcopy(before)
        target = next(row for row in bad['catalog_sections']['function_inventory'] if row['name'] == 'guard_worker_fact_authority')
        target['owner'] = 'authenticated'
        bad['function_inventory'] = copy.deepcopy(bad['catalog_sections']['function_inventory'])
        with self.assertRaisesRegex(harness.Refused, 'METADATA_PREIMAGE_MISMATCH'):
            harness.expected_states(bad)

    def test_transaction_uses_exact_forward_twice_and_savepoint_restore_between(self):
        inputs = harness.verified_inputs()
        sql, _ = harness.build_sql(projection_fixture(), inputs)
        forward = harness.adapt(harness.text(HERE.parent / 'forward.sql'), inputs['manifest']['files']['forward.sql'])
        self.assertEqual(sql.count(forward), 2)
        self.assertEqual(sql.count('SAVEPOINT profile_exact_preimage;'), 2)  # SAVEPOINT + ROLLBACK TO
        self.assertEqual(sql.count('COMMIT;'), 1)
        self.assertIn('PROFILE_NATIVE_PHYSICAL_RESTORE_MISMATCH', sql)
        self.assertIn('WI70_NATIVE_HOSTED_TARGET_REFUSED', sql)
        self.assertIn("current_setting('check_function_bodies')<>'on'", sql)
        self.assertNotIn('SET LOCAL check_function_bodies=off', sql)
        positions = [sql.index("SELECT pg_temp.profile_phase('" + name + "');") for name in harness.PHASES]
        self.assertEqual(positions, sorted(positions))
        self.assertLess(positions[1], sql.index('ROLLBACK TO SAVEPOINT profile_exact_preimage;'))
        self.assertGreater(positions[2], sql.index('ROLLBACK TO SAVEPOINT profile_exact_preimage;'))

    def test_correct_manifest_cannot_be_paired_with_an_unobserved_capture(self):
        baseline = harness.qualified_baseline()
        with self.assertRaisesRegex(harness.Refused, 'CAPTURE_REBUILD_REFUSED'):
            harness.validate_installed(projection_fixture(), baseline['manifest'], baseline)
        drift = copy.deepcopy(baseline['manifest']); drift['sections']['function_inventory']['row_count'] = 795
        with self.assertRaisesRegex(harness.Refused, 'INSTALLED_797_PARITY_REQUIRED'):
            harness.validate_installed(projection_fixture(), drift, baseline)

    def test_existing_owned_transport_refuses_hosted_url_before_docker_or_sql(self):
        schema = 'USKOCI_ISOLATED_LOCAL_RUNTIME_V1'
        with tempfile.TemporaryDirectory(prefix='profile-owned-test-') as directory:
            private = Path(directory)
            (private / 'docker-psql.json').write_text('{}'); (private / 'docker-psql.json').chmod(0o600)
            owner = {'schemaVersion': schema, 'sourceSha': 'a' * 40, 'stackId': 'unit-owned', 'runtime': 'docker'}
            runtime = dict(owner, databaseUrl='postgresql://postgres:unit@db.fvyqqudqvizjrxaflhex.supabase.co:5432/postgres')
            runner = SimpleNamespace(source_sha='a' * 40, owner=owner, runtime=runtime, private=private, psql=private / 'psql')
            with self.assertRaisesRegex(RuntimeError, 'HOSTED_TARGET_REFUSED'):
                harness.previous().assert_owned_runner(runner)

    def test_phase_failure_evidence_rejects_arbitrary_data_or_open_gates(self):
        buckets = harness.qualified_baseline()['buckets']
        phase = {'phase': 'PROFILE_FINAL', 'scope': harness.SCOPE, 'applicationFunctions': 795,
                 'applicationRelations': 170, 'readiness': False, 'bindingsUnbound': True,
                 'checkFunctionBodies': 'on', 'metadataSha256': 'a' * 64, 'functionDefinitionsSha256': 'b' * 64,
                 'physicalSha256': 'c' * 64, 'seals': {key: 'd' * 64 for key in
                    ('source_digest', 'schema_digest', 'erasure_digest', 'export_projection_digest')}, 'buckets': buckets}
        self.assertEqual(harness.phase_receipt(phase | {'ignored': 'not retained'}, buckets), phase)
        for change in ({'readiness': True}, {'bindingsUnbound': False}, {'checkFunctionBodies': 'off'},
                       {'applicationFunctions': 797}, {'metadataSha256': 'arbitrary text'}, {'buckets': []},
                       {'seals': phase['seals'] | {'unexpected': 'not a seal'}}):
            with self.subTest(change=change), self.assertRaisesRegex(harness.Refused, 'PHASE_CONTRACT_MISMATCH'):
                harness.phase_receipt(phase | change, buckets)


if __name__ == '__main__':
    unittest.main()
