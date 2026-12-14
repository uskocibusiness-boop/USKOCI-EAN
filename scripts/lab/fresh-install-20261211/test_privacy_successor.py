"""Offline source/admission tests, not evidence of native or hosted execution."""
from copy import deepcopy
import importlib.util
from pathlib import Path
import re
import tempfile
import unittest
from unittest.mock import patch

import privacy_successor as privacy


def fixture():
    baseline = privacy.qualified_baseline()
    sql = baseline['sqlPath'].read_bytes().decode('utf-8')
    rows, definitions = [], []
    for name in privacy.BODY_PINS:
        definition = re.search(r'CREATE OR REPLACE FUNCTION ' + re.escape(name) + r'\([\s\S]*?\$function\$;', sql).group(0)[:-1] + '\n'
        schema, function = name.split('.')
        rows.append({'schema': schema, 'name': function, 'identity_arguments': 'unit identity',
                     'owner': 'postgres', 'acl': ['postgres=X/postgres'], 'security_definer': True,
                     'settings': ['search_path=pg_catalog'], 'body_md5': privacy.md5(privacy.body(definition)),
                     'body_chars': len(privacy.body(definition)), 'pinned_definition_md5': privacy.md5(definition)})
        definitions.append({'schema': schema, 'name': function, 'definition': definition})
    rows.append({'schema': 'private', 'name': 'retention_ai_source_ready', 'body_md5': 'unchanged closed gate'})
    definitions.append({'schema': 'private', 'name': 'retention_ai_source_ready', 'definition': 'unit closed gate'})
    return {'captured_at': 'unit', 'transaction_read_only': 'on', 'normalized_sections': {},
            'function_inventory': rows, 'function_definitions': definitions,
            'catalog_sections': {'function_inventory': deepcopy(rows), 'policies': [{'name': 'unchanged'}]},
            'sequence_options': [{'name': 'global_order', 'start': 1}], 'pre_request': {'name': 'unchanged'}}, baseline


class PrivacySuccessorTests(unittest.TestCase):
    def test_managed_realtime_input_is_exact_and_unreviewed_policy_sql_is_rejected(self):
        sources = privacy.inbox_sources()
        self.assertEqual(set(sources), set(privacy.INBOX_PINS))
        original = Path.read_bytes
        def changed(path):
            raw = original(path)
            return raw + b' ' if path.as_posix().endswith(privacy.INBOX_PACKAGE + '/forward.sql') else raw
        with patch.object(Path, 'read_bytes', changed), self.assertRaisesRegex(RuntimeError, 'MANAGED_REALTIME_SOURCE_CHANGED'):
            privacy.inbox_sources()

    def test_managed_realtime_qualification_rejects_extra_policy_or_changed_application_seal(self):
        before = {'seals': {'source': 'same', 'schema': 'same', 'erasure': 'same', 'ready': False},
                  'producers': [{'name': 'same producer'}], 'triggers': [{'name': 'same trigger'}]}
        after = dict(deepcopy(before), expectedPolicyPresent=True, rls=True, authenticatedSelect=True,
                     policies=[{'policyname': 'inbox_signal_read_v1', 'cmd': 'SELECT', 'roles': ['authenticated'],
                                'permissive': 'PERMISSIVE', 'with_check': None}])
        self.assertEqual(privacy.verify_inbox_readback(before, after), after['policies'][0])
        for mutation in (lambda x: x['policies'].append({'policyname': 'unreviewed'}),
                         lambda x: x['seals'].update(ready=True),
                         lambda x: x['seals'].update(source='changed'),
                         lambda x: x['policies'][0].update(roles=['anon'])):
            invalid = deepcopy(after)
            mutation(invalid)
            with self.assertRaisesRegex(RuntimeError, 'MANAGED_REALTIME_'):
                privacy.verify_inbox_readback(before, invalid)

    def test_exact_archived850_and_only_fifteen_business_definitions(self):
        baseline = privacy.qualified_baseline()
        self.assertEqual(baseline['manifest']['sections']['function_inventory']['row_count'], 850)
        self.assertEqual(set(baseline['definitions']), set(privacy.BODY_PINS))
        self.assertEqual(len(baseline['definitions']), 15)
        self.assertEqual(baseline['qualification']['r10DefinitionsSha256'], privacy.R10_DEFINITIONS_SHA)
        self.assertNotIn('private.retention_ai_source_ready', baseline['definitions'])
        self.assertNotIn('public.rpc_ai_complete_confirmed_pin_event_service', baseline['definitions'])
        self.assertFalse(baseline['runtime']['retentionAiSourceReady'])
        self.assertTrue(baseline['runtime']['bindingsUnbound'])
        # The fresh input is the executable package, not the LAB publication or
        # its readiness/source bindings. No hosted policy identifier is copied.
        loaded = []
        original = Path.read_bytes
        def observe(path):
            loaded.append(path.as_posix())
            return original(path)
        with patch.object(Path, 'read_bytes', observe):
            replacements = privacy.definitions()
        self.assertEqual([p for p in loaded if privacy.R10_PACKAGE in p],
                         [(privacy.ROOT / privacy.R10_PACKAGE / 'definitions.sql').as_posix()])
        for hosted in ('6b5a9c22-6121-5e14-a93c-20261214c901',
                       'aead87c3-0d8b-50c4-9463-bdcefcaca314', 'fvyqqudqvizjrxaflhex'):
            self.assertNotIn(hosted, '\n'.join(replacements.values()))

    def test_modified_archived_source_or_reviewed_definitions_are_rejected(self):
        original = Path.read_bytes
        for suffix in ('isolated-candidate-application.sql', 'clean-install-parity.json',
                       privacy.PACKAGE + '/definitions.sql', privacy.PIN_PACKAGE + '/definitions.sql',
                       privacy.R10_PACKAGE + '/definitions.sql'):
            def changed(path, suffix=suffix):
                raw = original(path)
                return raw + b' ' if path.as_posix().endswith(suffix) else raw
            with self.subTest(suffix=suffix), patch.object(Path, 'read_bytes', changed):
                with self.assertRaisesRegex(RuntimeError, 'ARCHIVED_SOURCE_CHANGED|DEFINITIONS_HASH_MISMATCH'):
                    privacy.qualified_baseline()

    def test_complete_expected_postimage_preserves_metadata_and_closed_readiness(self):
        before, baseline = fixture()
        untouched = deepcopy(before)
        after = privacy.expected_capture(before, baseline['definitions'])
        after['captured_at'] = 'new unit observation'
        after['normalized_sections'] = {'unit summary': 'computed by native capture'}
        proof = privacy.verify_postimage(before, after, baseline['definitions'])
        self.assertEqual(proof['expectedSha256'], proof['actualSha256'])
        self.assertEqual(before, untouched)
        self.assertEqual(before['function_definitions'][-1], after['function_definitions'][-1])

    def test_any_unreviewed_body_owner_acl_setting_policy_or_sequence_drift_fails(self):
        before, baseline = fixture()
        mutations = [
            lambda c: c['function_inventory'][0].update(owner='authenticated'),
            lambda c: c['catalog_sections']['function_inventory'][0].update(acl=['=X/postgres']),
            lambda c: c['catalog_sections']['function_inventory'][0].update(settings=['search_path=public']),
            lambda c: c['function_definitions'][0].update(definition='different body'),
            lambda c: c['function_definitions'][-1].update(definition='open readiness'),
            lambda c: c['catalog_sections']['policies'].append({'name': 'unexpected'}),
            lambda c: c['sequence_options'][0].update(start=2),
            lambda c: c['pre_request'].update(name='different'),
            lambda c: c['function_inventory'].append(deepcopy(c['function_inventory'][0])),
        ]
        for index, mutate in enumerate(mutations):
            after = privacy.expected_capture(before, baseline['definitions'])
            mutate(after)
            with self.subTest(mutation=index), self.assertRaisesRegex(RuntimeError, 'FULL_CATALOG_POSTIMAGE_MISMATCH'):
                privacy.verify_postimage(before, after, baseline['definitions'])

    def test_missing_duplicate_or_unknown_preimage_fails_before_derivation(self):
        before, baseline = fixture()
        for mode in ('missing', 'duplicate', 'changed'):
            invalid = deepcopy(before)
            if mode == 'missing':
                invalid['function_inventory'].pop(0)
            elif mode == 'duplicate':
                invalid['function_inventory'].append(deepcopy(invalid['function_inventory'][0]))
            else:
                invalid['function_inventory'][0]['body_md5'] = '0' * 32
            with self.subTest(mode=mode), self.assertRaisesRegex(RuntimeError, 'NATIVE_'):
                privacy.expected_capture(invalid, baseline['definitions'])

    def test_existing_runner_admits_scenario_and_uses850_readback(self):
        spec = importlib.util.spec_from_file_location('privacy_runner_unit', privacy.HERE / 'run.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as directory:
            runner = module.Runner(directory, 'unit-cli', 'a' * 40, privacy.SCENARIO)
            self.assertEqual(runner.runtime_readback_sql(), module.source_text(
                module.OPERATIONAL_PACKAGE / 'native-rehearsal/runtime-readback.sql'))


if __name__ == '__main__':
    unittest.main()
