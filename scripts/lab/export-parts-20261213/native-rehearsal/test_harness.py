"""Focused source/admission/transform checks; these do not attest native PG17."""
from __future__ import annotations

import copy
import json
from pathlib import Path
import shutil
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import harness as h


def projection_fixture():
    """An explicitly non-admissible unit fixture, not a captured LAB catalog.

    Real package definitions exercise exact projection and SQL composition;
    filler identities only let the pure projector check its footprint math.
    validate_baseline rejects this fixture before any database operation.
    """
    before = json.loads(h.read_text(h.ROOT / h.WI70 / 'preimage.json'))['functions']
    metadata = []
    bodies = []
    for row in before:
        metadata.append({k: copy.deepcopy(v) for k, v in row.items() if k not in ('definition', 'preimage_source')})
        bodies.append({k: row[k] for k in ('schema', 'name', 'identity_arguments', 'definition')})
    rows = json.loads(h.read_text(h.ROOT / h.SQL006 / 'preimage.json'))['functions']
    erasure = next(r for r in rows if r['name'] == 'closure_erasure_program_digest_v5')
    # WI70's reviewed preimage is SQL006's postimage; recover the true earlier
    # body for the first phase of this source-composition unit fixture.
    capture = {'function_inventory': metadata, 'function_definitions': bodies,
               'catalog_sections': {'function_inventory': copy.deepcopy(metadata)}}
    h.replace_function(capture, 'private.closure_erasure_program_digest_v5', erasure['definition'])
    for row in rows:
        if row['name'] not in h.LEGACY:
            continue
        function = copy.deepcopy(next(r for r in metadata if r['name'] == 'rpc_complete_data_export'))
        function.update(schema=row['schema'], name=row['name'], identity_arguments=row['signature'].split('(', 1)[1][:-1],
                        owner=row['owner'], acl=row['acl'], body_md5=row['body_md5'],
                        pinned_definition_md5=row['definition_md5'], body_chars=len(h.function_body(row['definition'])))
        capture['function_inventory'].append(function)
        capture['catalog_sections']['function_inventory'].append(copy.deepcopy(function))
        capture['function_definitions'].append({k: function[k] for k in ('schema', 'name', 'identity_arguments')} |
                                               {'definition': row['definition']})
    count = len(capture['function_inventory'])
    for index in range(773 - count):
        row = {'schema': 'private', 'name': f'unit_only_{index:04}', 'identity_arguments': '', 'owner': 'postgres',
               'acl': '{postgres=X/postgres}', 'body_md5': '0' * 32}
        capture['function_inventory'].append(row)
        capture['catalog_sections']['function_inventory'].append(copy.deepcopy(row))
        capture['function_definitions'].append({k: row[k] for k in ('schema', 'name', 'identity_arguments')} |
                                               {'definition': 'UNIT_FIXTURE_NOT_EXECUTABLE'})
    for key in ('function_inventory', 'function_definitions'):
        capture[key].sort(key=lambda r: (r['schema'], r['name'], r['identity_arguments']))
    capture['catalog_sections']['function_inventory'].sort(key=lambda r: (r['schema'], r['name'], r['identity_arguments']))
    table = {'schema': 'private', 'name': 'data_export_artifacts', 'columns': [
        {'name': f'unit_column_{i}', 'position': i} for i in range(1, 26)], 'dropped_column_positions': []}
    capture['catalog_sections']['application_relations'] = [table] + [
        {'schema': 'private', 'name': f'unit_relation_{i:03}'} for i in range(168)]
    capture['catalog_sections']['constraints'] = [{'schema': 'private', 'relation': 'data_export_artifacts',
        'name': 'data_export_artifacts_byte_length_check', 'kind': 'c', 'deferrable': False,
        'initially_deferred': False, 'validated': True, 'no_inherit': False,
        'definition': 'CHECK (byte_length >= 1 AND byte_length <= 8388608)'}]
    capture.update(captured_at='UNIT_ONLY', transaction_read_only='on', normalized_sections={})
    return capture


class NativeRehearsalSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.inputs = h.verified_inputs()

    def test_all_reviewed_members_and_original_baseline_are_pinned(self):
        self.assertEqual(len(self.inputs['manifest']['sections']['function_inventory']['objects']), 773)
        self.assertEqual(len(self.inputs['packageHashes']), 20)
        self.assertEqual(self.inputs['review']['captureSha256'], h.BASELINE_CAPTURE_SHA)

    def test_wrong_source_or_self_rehashed_manifest_is_refused(self):
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory)
            required = set(h.PINS) | set(self.inputs['packageHashes']) | {
                h.SOURCE + '/' + name for name in self.inputs['review']['files']}
            for name in required:
                (target / name).parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(h.ROOT / name, target / name)
            source = target / h.WI70 / 'forward.sql'
            source.write_bytes(source.read_bytes() + b'\nSELECT 1;\n')
            with self.assertRaisesRegex(h.Refused, 'PACKAGE_MEMBER_CHANGED'):
                h.verified_inputs(target)
            manifest_path = target / h.WI70 / 'manifest.json'
            manifest = json.loads(manifest_path.read_text())
            manifest['files']['forward.sql'] = h.sha(source.read_bytes())
            manifest_path.write_text(json.dumps(manifest))
            with self.assertRaisesRegex(h.Refused, 'PINNED_SOURCE_CHANGED'):
                h.verified_inputs(target)

    def test_unknown_transform_cardinality_and_source_are_refused(self):
        for text in ('missing', 'guard guard'):
            with self.assertRaisesRegex(h.Refused, 'UNKNOWN_TRANSFORM'):
                h.exact_replace(text, 'guard', 'different')
        for directory, name in ((h.SQL006, 'forward'), (h.SQL006, 'rollback'), (h.WI70, 'forward'), (h.WI70, 'rollback')):
            text = h.read_text(h.ROOT / directory / (name + '.sql')) + '\n-- unknown addition\n'
            with self.assertRaisesRegex(h.Refused, 'ADAPT_SOURCE_CHANGED'):
                if directory == h.SQL006:
                    h.adapt_sql006(text, self.inputs['packages'][h.SQL006], name)
                else:
                    h.adapt_wi70(text, name, self.inputs['packageHashes'][directory + '/' + name + '.sql'])

    def test_reviewed_ddl_business_and_dependency_guards_survive_adaptation(self):
        for directory in (h.SQL006, h.WI70):
            for direction in ('forward', 'rollback'):
                source = h.read_text(h.ROOT / directory / (direction + '.sql'))
                adapted = (h.adapt_sql006(source, self.inputs['packages'][h.SQL006], direction) if directory == h.SQL006
                    else h.adapt_wi70(source, direction, self.inputs['packageHashes'][directory + '/' + direction + '.sql']))
                self.assertEqual(h.definitions(source), h.definitions(adapted))
                for guard in (('SQL006_UNREVIEWED_CALLER', 'SQL006_R10_GATES_NOT_CLOSED') if directory == h.SQL006
                              else ('LAB_EXPORT_PARTS_READINESS_NOT_CLOSED', 'LAB_EXPORT_PARTS_SOURCE_DRIFT')):
                    self.assertEqual(source.count(guard), adapted.count(guard))
                self.assertNotIn('FROM uskoci_lab.environment_marker', adapted)
                self.assertNotIn('CREATE OR REPLACE FUNCTION private.retention_ai_source_ready', adapted)
                if directory == h.WI70:
                    fragment = 'schema.sql' if direction == 'forward' else 'rollback-definitions.sql'
                    self.assertIn(h.read_text(h.ROOT / directory / fragment), adapted)

    def test_projection_has_only_reviewed_function_and_export_schema_delta(self):
        fixture = projection_fixture()
        states = h.expected_states(fixture)
        self.assertEqual([len(states[k]['function_inventory']) for k in ('BASELINE', 'SQL006_AFTER', 'WI70_AFTER', 'WI70_MANUAL')],
                         [773, 769, 771, 769])
        self.assertEqual(len(states['WI70_AFTER']['catalog_sections']['application_relations']), 169)
        manual_table = next(r for r in states['WI70_MANUAL']['catalog_sections']['application_relations'] if r['name'] == 'data_export_artifacts')
        self.assertEqual(manual_table['dropped_column_positions'], [26, 27, 28])
        restored = copy.deepcopy(states['WI70_MANUAL'])
        next(r for r in restored['catalog_sections']['application_relations'] if r['name'] == 'data_export_artifacts')['dropped_column_positions'] = []
        self.assertEqual(restored, states['SQL006_AFTER'])
        self.assertEqual(fixture['transaction_read_only'], 'on')
        with self.assertRaisesRegex(h.Refused, 'BASELINE_CAPTURE_REQUIRED'):
            h.validate_baseline(fixture, self.inputs['manifest'], self.inputs)

    def test_single_transaction_proves_manual_restore_before_savepoint_replay(self):
        sql, _ = h.build_sql(projection_fixture(), self.inputs)
        self.assertEqual(sql.count('\nBEGIN;\n'), 1)
        self.assertEqual(sql.count('\nCOMMIT;\n'), 1)
        self.assertEqual(sql.count('-- BEGIN SQL006 CHANGE'), 2)
        self.assertEqual(sql.count('-- BEGIN SQL006 RESTORE'), 1)
        positions = [sql.index("SELECT pg_temp.wi70_phase('" + name + "')") for name in h.PHASES]
        self.assertEqual(positions, sorted(positions))
        savepoint_restore = sql.index('ROLLBACK TO SAVEPOINT wi70_exact_preimage;')
        self.assertLess(positions[5], savepoint_restore)
        self.assertGreater(positions[6], savepoint_restore)
        self.assertIn("INSERT INTO pg_temp.wi70_seals VALUES('WI70_AFTER', :'wi70_forward_seal'::jsonb)", sql)
        self.assertLess(sql.index('WI70_NATIVE_HOSTED_TARGET_REFUSED'), sql.index('CREATE TEMP TABLE'))
        self.assertIn('WI70_NATIVE_PHYSICAL_RESTORE_MISMATCH', sql)
        self.assertNotIn('SET uskoci_lab', sql)
        rollback_end = sql.index('-- END SQL006 RESTORE')
        reset_checks = sql.index('SET LOCAL check_function_bodies=on;', rollback_end)
        self.assertLess(rollback_end, reset_checks)
        self.assertLess(reset_checks, positions[2])
        self.assertIn("'checkFunctionBodies',current_setting('check_function_bodies')", sql)
        self.assertIn("current_setting('check_function_bodies')<>'on'", sql[:sql.index('CREATE TEMP TABLE')])

    def test_paired_wrong_baseline_manifest_is_refused(self):
        wrong = copy.deepcopy(self.inputs['manifest'])
        wrong['sections']['function_inventory']['objects'][0]['sha256'] = '0' * 64
        with self.assertRaisesRegex(h.Refused, 'BASELINE_MANIFEST_MISMATCH'):
            h.validate_baseline({}, wrong, self.inputs)

    def test_hosted_database_url_cannot_reach_docker_or_sql(self):
        with tempfile.TemporaryDirectory() as directory:
            private = Path(directory)
            config = private / 'docker-psql.json'
            config.write_text('{}')
            config.chmod(0o600)
            source_sha = 'a' * 40
            runtime = {'schemaVersion': 'USKOCI_ISOLATED_LOCAL_RUNTIME_V1', 'sourceSha': source_sha,
                'stackId': 'owned_stack', 'databaseUrl': 'postgresql://postgres:unit-only@db.example.invalid:5432/postgres'}
            runner = SimpleNamespace(source_sha=source_sha, runtime=runtime, owner=dict(runtime, runtime='docker'),
                private=private, psql=str(private / 'psql'))
            with patch.object(h, 'load_module', side_effect=AssertionError('transport must not be touched')):
                with self.assertRaisesRegex(h.Refused, 'HOSTED_TARGET_REFUSED'):
                    h.assert_owned_runner(runner)


if __name__ == '__main__':
    unittest.main()
