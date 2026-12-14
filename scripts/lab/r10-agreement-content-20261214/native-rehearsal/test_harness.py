"""Source/receipt refusal tests, not a claim that native rehearsal executed."""
import copy
import importlib.util
from pathlib import Path
import unittest

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('agreement_native_harness_test', HERE / 'harness.py')
harness = importlib.util.module_from_spec(spec)
spec.loader.exec_module(harness)


class AdmissionTests(unittest.TestCase):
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
