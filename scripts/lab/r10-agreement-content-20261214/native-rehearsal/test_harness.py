"""Source/receipt refusal tests, not a claim that native rehearsal executed."""
import copy
import importlib.util
import json
from pathlib import Path
import unittest

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('agreement_native_harness_test', HERE / 'harness.py')
harness = importlib.util.module_from_spec(spec)
spec.loader.exec_module(harness)


class AdmissionTests(unittest.TestCase):
    def test_new_column_engine_versions_do_not_hide_any_other_physical_drift(self):
        # Actual failed native phase shapes, with explicitly SYNTHETIC new
        # witness fields: this tests admission, not an upgraded native result.
        observed = HERE.parent / 'ci/run-49231016936/proofs/agreement-content-native-phase-observation.json'
        phases = json.loads(observed.read_text())['phases']
        for row in phases:
            row.update(compositeTypeMismatch='error', newColumnVersions={},
                       physicalReplaySha256=row['physicalSha256'], attributeVersionEncoding='UNSIGNED_DECIMAL_WAL_LSN')
        phases[1]['physicalReplaySha256'] = phases[3]['physicalReplaySha256'] = 'e' * 64
        for index, name in enumerate(sorted(harness.NEW_VERSIONED_COLUMNS)):
            phases[1]['newColumnVersions'][name] = str(9996 + index)
            phases[3]['newColumnVersions'][name] = str(10000 + index)
        self.assertEqual(harness.validate_replay_physical(phases)['status'], 'PASS')
        mutations = [
            lambda p: p[2].update(physicalSha256='f' * 64),
            lambda p: p[3].update(physicalReplaySha256='f' * 64),
            lambda p: p[3]['physicalFieldsSha256'].update(attnotnull='f' * 64),
            lambda p: p[3].update(compositeTypeMismatch='warning'),
            lambda p: p[3]['newColumnVersions'].update({'public.other.secret': '1/1'}),
            lambda p: p[3]['newColumnVersions'].update(p[1]['newColumnVersions']),
            lambda p: p[3].update(functionDefinitionsSha256='f' * 64),
            lambda p: p[3]['seals'].update(source_digest='f' * 64),
            lambda p: (p[1].update(physicalLayoutSha256=None), p[3].update(physicalLayoutSha256=None)),
            lambda p: (p[1]['physicalFieldsSha256'].update(attnotnull=None), p[3]['physicalFieldsSha256'].update(attnotnull=None)),
            lambda p: (p[0].update(physicalReplaySha256='f' * 64), p[2].update(physicalReplaySha256='f' * 64)),
            lambda p: p[3]['newColumnVersions'].update({sorted(harness.NEW_VERSIONED_COLUMNS)[0]: '18446744073709551616'}),
            lambda p: p[3]['newColumnVersions'].update({sorted(harness.NEW_VERSIONED_COLUMNS)[0]: '1/1'}),
        ]
        for index, mutate in enumerate(mutations):
            wrong = copy.deepcopy(phases); mutate(wrong)
            with self.subTest(index=index), self.assertRaises(harness.Refused):
                harness.validate_replay_physical(wrong)

    def test_exact_latest_qualified_797_preimage(self):
        baseline = harness.qualified_baseline()
        self.assertEqual(baseline['qualification']['runId'], 49202158145)
        self.assertEqual(baseline['qualification']['sourceSha'], 'd093c99a04555ca22a532c7984c8885554993b80')
        self.assertEqual(baseline['manifest']['sections']['function_inventory']['row_count'], 797)
        self.assertIn(harness.RETENTION, baseline['packageHashes'])
        self.assertIs(baseline['runtime']['retentionAiSourceReady'], False)

    def test_full_812_receipt_contract_and_fail_closed_variants(self):
        buckets = harness.qualified_baseline()['buckets']
        row = dict(phase='AGREEMENT_FINAL', scope=harness.SCOPE, applicationFunctions=812,
            applicationRelations=170, applicationTables=160, readiness=False, bindingsUnbound=True,
            checkFunctionBodies='on', metadataSha256='a' * 64, functionDefinitionsSha256='b' * 64,
            physicalSha256='c' * 64, buckets=buckets,
            seals={key: 'd' * 64 for key in ('source_digest', 'schema_digest', 'erasure_digest', 'export_projection_digest')})
        self.assertEqual(harness.phase_receipt(row, buckets), row)
        for key, value in (('readiness', True), ('bindingsUnbound', False), ('applicationFunctions', 797),
                           ('applicationTables', 159), ('checkFunctionBodies', 'off'), ('scope', 'HOSTED')):
            wrong = copy.deepcopy(row); wrong[key] = value
            with self.subTest(key=key), self.assertRaises(harness.Refused):
                harness.phase_receipt(wrong, buckets)

    def test_missing_native_capture_is_refused_before_generator(self):
        baseline = harness.qualified_baseline()
        with self.assertRaisesRegex(harness.Refused, 'REAL_CAPTURE_REQUIRED'):
            harness.validate_installed({}, baseline['manifest'], baseline)

    def test_data_restore_query_hashes_rows_without_publishing_contents(self):
        relations = [{'schema': 'private', 'name': 't' + str(i), 'kind': 'r'} for i in range(160)]
        sql = harness.data_snapshot_query({'catalog_sections': {'application_relations': relations}})
        self.assertTrue(sql.startswith('BEGIN READ ONLY;'))
        self.assertTrue(sql.endswith('ROLLBACK;'))
        self.assertEqual(sql.count('count(*) rows'), 166)
        self.assertIn('sha256(convert_to', sql)
        relations[0]['name'] = 'unsafe;select'
        with self.assertRaisesRegex(harness.Refused, 'SNAPSHOT_IDENTIFIER_INVALID'):
            harness.data_snapshot_query({'catalog_sections': {'application_relations': relations}})


if __name__ == '__main__':
    unittest.main()
