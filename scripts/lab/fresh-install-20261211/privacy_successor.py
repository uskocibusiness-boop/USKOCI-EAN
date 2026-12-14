"""Reviewed privacy/pin/R10 replacements and the managed inbox policy on qualified850.

The hosted readiness literal and OID seals are deliberately not fresh-install
inputs. This scenario establishes full catalog/clean-install parity only;
hosted privacy behavior retains its separate, independently recorded evidence.
"""
from copy import deepcopy
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SCENARIO = 'privacy-clean-install'
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
ARCHIVE = 'scripts/lab/r10-operational-retention-20261214/ci/run-49265610276/proofs'
PACKAGE = 'scripts/lab/privacy-lifecycle-recovery-20261214'
PIN_PACKAGE = 'scripts/lab/confirmed-pin-recovery-20261214'
R10_PACKAGE = 'scripts/lab/r10-agreement-content-20261214/cancelled-nonmember'
INBOX_PACKAGE = 'scripts/lab/inbox-realtime-20261214'
INBOX_PINS = {
    'forward.sql': '16078f8dbdebfbbabea28ac84734f41645e52b8fe9dd4d3c1b15ba4ceb6a2b7b',
    'qualification.sql': 'e30635c40e712ebe2baa2b735b250e878c1dcf379ca3bf1fc8358793778569d8',
    'readback.sql': '97d643d687caae8dbac23e758f45f94e20d07a3b49bd0806301402ee491e7d8a',
}
SOURCE = '28de5f7e014b040c8394ec2122f59aa588273bd2'
DEFINITIONS_SHA = '8f153746014b024573ccb7785a4a1c0b6852cdaa8b974ea97ad4543ced783e43'
PIN_DEFINITIONS_SHA = '9fb25b58ab8c29777d3bb522b4b4aa050496b1323a22a633a842e0ad8c2181b1'
R10_DEFINITIONS_SHA = '35ccb4db28f8856a7d1a1351a666ded47492bef88041fcd3fde68df4b45433d6'
PINS = {
    'isolated-candidate-application.sql': '72fc34808bfe809825110899fad62ec8b630b1a35688acd67bf9a13c08f83d5d',
    'candidate-object-provenance.json': '6ca119504f862cd8629c991a06240d57f47baee4530162003455ec652bc5d3c7',
    'candidate-generation-coverage.json': '0bde7c3124e229813d5d096df72ddf7104c1ef4ca2417765d4dc5a7c05fc4f0f',
    'qualification.json': '4e772dac61dbd040421992d36104cb8aeb994e3a64d6b9bf8def279f1f87c5c7',
    'clean-install-parity.json': '7cce9c3e0488939c4ea379bc79b1e2a352a67a25dd96870c49a770e59a78363b',
    'isolated-candidate-reference.sql': 'b0a64b34bfc98c4c3271e88b9d2263f39182b4afb385f96d09b47cf3d9240670',
    'candidate-reference-manifest.json': 'b6a20f4dfa0943373e6cd521adcbbc1e8c0dc7489f379d6f176c83fadd835ca4',
    'candidate-buckets.json': 'e8d9a72ede0ded9275eaf5139a605a00aa93b5e738e39195767d9207d4810b38',
    'candidate-current-runtime-readback.json': 'd380b070dc5a4b7aad641d1dfd4bcc7d9c5039a2dceed88b3f50a1bb23cd31fd',
    'cleanup.json': '03431de355e031d6190919609bf2bdc47c34aa87c10d3eb82111fe9524b5c08f',
    'derivation-stack-cleanup.json': '6fcf29e785710269e99bf4079a7b979cb73b581c6b81ea3b287cbfc69255cb8f',
}
BODY_PINS = {
    'public.rpc_claim_account_closure_action_service': ('6eaede9bed7eea0ddfbbdb1962230c39', 'fd94f7333ef141b081c5530dd511f415'),
    'private.retention_storage_write_fence': ('e09c67883663d18497c56c7c785225c7', 'e6855ad18d1cc4cfc415ebd83a6b8cc2'),
    'public.rpc_claim_data_export_cleanup': ('89b9b8d1565a30e5fb8ea287f8ddce3c', '26ee6bdfb4b36dcc83e6014e9f56eed3'),
    'public.rpc_complete_data_export_cleanup': ('90c59e434ce06d03399f2543053046e1', '03583307239776379d18bff31489daa6'),
    'private.edge_worker_tick_v5': ('0780a64a254d680ec1ecdfa1d4f5ed21', 'f0e6b081ddc8a224f37eb34a7661ca1e'),
    'public.rpc_ai_confirmed_pin_context_service': ('46101124fb8000dfb38c2e0199f15d4f', 'd08db53bfe8ba6896df45b3921a739fa'),
    'public.rpc_ai_store_confirmed_pin_result_service': ('b3f2f286555ff7790352fabb27659a33', '5affffc8942cb11de1d5a4e85800089a'),
    'private.retention_agreement_binding': ('89094033bdf1ac91c414cbec5d578759', '7ac9ffc5418c6a73dcd6a78511141dc9'),
    'private.retention_agreement_candidate': ('26a37a40dccc23dba31901cde247c4b1', 'f1c1c89021cfd096d40786f4554d5689'),
    'private.retention_agreement_lock': ('aedbfaac85a5a84945528171f1bc73ae', '62e6a1c6a10935a23644bad6a44baa14'),
    'private.claim_agreement_retention_job': ('2f4a1d8d958cf0119dcffd79972f3a46', '3c53282c5bf7f705afa1623f6615f5e6'),
    'private.retention_agreement_maintenance': ('a096b34dc8a521663cc64d282c6e4f15', '6b111ba90b5c1aad3f54823ab5c9d568'),
    'private.retention_maintenance': ('8f05b53fa10c895b09a6f042595ecba9', '16e82433c304fefb7afdd2b0d48ad215'),
    'public.rpc_get_retention_execution_status': ('1246736b7ea3fdc8f6c069b4db095401', '27107895e09e04fd84ba1816d9ca0e3f'),
    'public.rpc_close_remaining_search': ('39fa830132d714a1cc61d3bba73d5cec', 'cfe0a9c9b04fccfe26c222caa8eee7d5'),
}


class Refused(RuntimeError):
    pass


def require(condition, code):
    if not condition:
        raise Refused('FRESH_PRIVACY_' + code)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def md5(text):
    return hashlib.md5(text.encode('utf-8')).hexdigest()


def body(definition):
    match = re.search(r'AS \$function\$([\s\S]*?)\$function\$', definition)
    require(match is not None, 'FUNCTION_BODY_REQUIRED')
    return match.group(1)


def definitions(root=ROOT):
    result = {}
    for package, digest, count in ((PACKAGE, DEFINITIONS_SHA, 5), (PIN_PACKAGE, PIN_DEFINITIONS_SHA, 2),
                                  (R10_PACKAGE, R10_DEFINITIONS_SHA, 8)):
        raw = (Path(root) / package / 'definitions.sql').read_bytes()
        require(sha(raw) == digest, 'DEFINITIONS_HASH_MISMATCH')
        matches = list(re.finditer(r'CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?\$function\$;', raw.decode('utf-8')))
        package_result = {m.group(1): m.group(0)[:-1] + '\n' for m in matches}
        require(len(matches) == len(package_result) == count and not (set(result) & set(package_result)),
                'EXACT_REVIEWED_DEFINITION_PACKAGE_REQUIRED')
        result.update(package_result)
    require(len(result) == 15 and set(result) == set(BODY_PINS), 'EXACT_FIFTEEN_DEFINITIONS_REQUIRED')
    require(all(md5(body(definition)) == BODY_PINS[name][1] for name, definition in result.items()),
            'REVIEWED_POSTIMAGE_REQUIRED')
    return result


def inbox_sources(root=ROOT):
    result = {}
    for name, digest in INBOX_PINS.items():
        raw = (Path(root) / INBOX_PACKAGE / name).read_bytes()
        require(sha(raw) == digest, 'MANAGED_REALTIME_SOURCE_CHANGED_' + name)
        result[name] = raw.decode('utf-8')
    return result


def verify_inbox_readback(before, after):
    require(after.get('expectedPolicyPresent') is True and after.get('rls') is True
            and after.get('authenticatedSelect') is True
            and len(after.get('policies', [])) == 1, 'MANAGED_REALTIME_POLICY_REQUIRED')
    policy = after['policies'][0]
    require(policy.get('policyname') == 'inbox_signal_read_v1'
            and policy.get('cmd') == 'SELECT' and policy.get('roles') == ['authenticated']
            and policy.get('permissive') == 'PERMISSIVE' and policy.get('with_check') is None,
            'MANAGED_REALTIME_POLICY_SCOPE_CHANGED')
    require(before.get('seals') == after.get('seals') and after['seals']['ready'] is False
            and before.get('producers') == after.get('producers')
            and before.get('triggers') == after.get('triggers'), 'MANAGED_REALTIME_APPLICATION_CHANGED')
    return policy


def qualify_inbox(runner, baseline, phase, api):
    """Use actual native RLS, separately from application-only catalog capture."""
    require(phase in ('derivation', 'clean'), 'MANAGED_REALTIME_PHASE_INVALID')
    prefix = 'privacy-inbox-' + phase
    sources = baseline['inboxSources']
    before = runner.json_query(prefix + '-before', sources['readback.sql'], bootstrap=True)
    runner.database(prefix + '-install', 'BEGIN;\n' + sources['forward.sql'] + '\nCOMMIT;', bootstrap=True)
    runner.database(prefix + '-permissions', 'BEGIN;\n' + sources['qualification.sql'] + '\nROLLBACK;', bootstrap=True)
    after = runner.json_query(prefix + '-after', sources['readback.sql'], bootstrap=True)
    policy = verify_inbox_readback(before, after)
    proof = {'status': 'MANAGED_REALTIME_INBOX_NATIVE_RLS_PASS', 'sourceSha': runner.source_sha,
             'stackId': runner.owner['stackId'], 'phase': phase, 'sourcePins': INBOX_PINS,
             'policy': policy, 'readback': after, 'applicationSealsUnchanged': True,
             'permissionChecks': ['own account allowed', 'other account denied', 'other topic denied', 'anonymous denied'],
             'qualificationRowsRolledBack': True, 'websocketDeliveryTested': False}
    api.write_json(runner.proofs / (prefix + '.json'), proof)
    return proof


def qualified_baseline(root=ROOT):
    root = Path(root)
    paths = {name: root / ARCHIVE / name for name in PINS}
    for name, path in paths.items():
        require(sha(path.read_bytes()) == PINS[name], 'ARCHIVED_SOURCE_CHANGED_' + name)
    read = lambda name: json.loads(paths[name].read_bytes())
    manifest, coverage, qualification, clean = (read(name) for name in (
        'candidate-object-provenance.json', 'candidate-generation-coverage.json', 'qualification.json', 'clean-install-parity.json'))
    require(qualification['status'] == 'ISOLATED_OPERATIONAL_RETENTION_850_CLEAN_INSTALL_SQL_HTTP_AUTH_CONFIG_PASS'
            and qualification['sourceSha'] == SOURCE and qualification['scope'] == SCOPE
            and qualification['sourceSqlSha256'] == manifest['sql_sha256'] == PINS['isolated-candidate-application.sql']
            and qualification['captureSha256'] == manifest['input_capture_sha256'] == coverage['input_capture_sha256']
            and coverage['output_sql_sha256'] == manifest['sql_sha256']
            and not coverage['publication_risks']['blocking'], 'ARCHIVED850_PROVENANCE_REQUIRED')
    require(clean['status'] == 'CLEAN_INSTALL_FULL_OBJECT_PARITY_PASS' and clean['sourceSha'] == SOURCE
            and clean['executedApplicationSqlSha256'] == manifest['sql_sha256']
            and clean['applicationRoutines'] == manifest['sections']['function_inventory']['row_count'] == 850
            and clean['applicationRelations'] == manifest['sections']['application_relations']['row_count'] == 170
            and clean['applicationTables'] == 160 and clean['historicalSqlFilesApplied'] == 0
            and clean['derivation']['stackId'] != clean['clean']['stackId'], 'ARCHIVED850_CLEAN_PARITY_REQUIRED')
    for name in ('cleanup.json', 'derivation-stack-cleanup.json'):
        require(read(name)['status'] == 'OWN_ISOLATED_STACK_DESTROYED', 'ARCHIVED_STACK_CLEANUP_REQUIRED')
    reference, buckets, runtime = (read(name) for name in (
        'candidate-reference-manifest.json', 'candidate-buckets.json', 'candidate-current-runtime-readback.json'))
    require(reference['captureSha256'] == manifest['input_capture_sha256']
            and reference['sqlSha256'] == PINS['isolated-candidate-reference.sql']
            and buckets['status'] == 'PASS' and runtime['retentionAiSourceReady'] is False
            and runtime['bindingsUnbound'] is True, 'ARCHIVED_CLOSED_REFERENCES_REQUIRED')
    replacements = definitions(root)
    # Check every exact old body before the owned runtime is created.
    sql = paths['isolated-candidate-application.sql'].read_bytes().decode('utf-8')
    for name in replacements:
        matches = re.findall(r'CREATE OR REPLACE FUNCTION ' + re.escape(name) + r'\([\s\S]*?\$function\$;', sql)
        require(len(matches) == 1 and md5(body(matches[0])) == BODY_PINS[name][0], 'ARCHIVED_PREIMAGE_MISMATCH')
    return {'manifest': manifest, 'coverage': coverage,
        'sqlPath': paths['isolated-candidate-application.sql'], 'referencePath': paths['isolated-candidate-reference.sql'],
        'referenceManifest': reference, 'buckets': buckets['buckets'], 'runtime': runtime,
        'definitions': replacements, 'inboxSources': inbox_sources(root),
        'qualification': {'runId': 49265610276, 'sourceSha': SOURCE, 'status': qualification['status'],
            'sourceSqlSha256': manifest['sql_sha256'], 'captureSha256': manifest['input_capture_sha256'],
            'archivePins': PINS, 'definitionsSha256': DEFINITIONS_SHA,
            'pinDefinitionsSha256': PIN_DEFINITIONS_SHA, 'r10DefinitionsSha256': R10_DEFINITIONS_SHA,
            'sourcePurpose': 'QUALIFIED_NATIVE850_PLUS_FIVE_PRIVACY_TWO_PIN_EIGHT_R10_DEFINITIONS_NOT_HOSTED_OID_SEALS'}}


def expected_capture(before, replacements):
    """Derive only the reviewed fifteen bodies; metadata/ACLs/other objects stay exact."""
    expected = deepcopy(before)
    for rows in (expected['function_inventory'], expected['catalog_sections']['function_inventory']):
        found = set()
        for row in rows:
            name = row['schema'] + '.' + row['name']
            if name not in replacements:
                continue
            require(name not in found and row['body_md5'] == BODY_PINS[name][0], 'NATIVE_PREIMAGE_MISMATCH')
            found.add(name)
            definition = replacements[name]
            row.update(body_md5=md5(body(definition)), body_chars=len(body(definition)), pinned_definition_md5=md5(definition))
        require(found == set(replacements), 'NATIVE_FIFTEEN_ROUTINES_REQUIRED')
    found = set()
    for row in expected['function_definitions']:
        name = row['schema'] + '.' + row['name']
        if name in replacements:
            require(name not in found and md5(body(row['definition'])) == BODY_PINS[name][0], 'NATIVE_DEFINITION_PREIMAGE_MISMATCH')
            found.add(name)
            row['definition'] = replacements[name]
    require(found == set(replacements), 'NATIVE_FIFTEEN_DEFINITIONS_REQUIRED')
    return expected


def normalized(capture):
    result = deepcopy(capture)
    for key in ('captured_at', 'transaction_read_only', 'normalized_sections'):
        require(key in result, 'CAPTURE_SHAPE_CHANGED')
        del result[key]
    return result


def verify_postimage(before, after, replacements):
    expected = normalized(expected_capture(before, replacements))
    actual = normalized(after)
    require(expected == actual, 'FULL_CATALOG_POSTIMAGE_MISMATCH')
    return {'status': 'PASS', 'expectedSha256': sha(json.dumps(expected, sort_keys=True).encode()),
            'actualSha256': sha(json.dumps(actual, sort_keys=True).encode()), 'changedFunctions': len(replacements),
            'readinessDefinitionChanged': False, 'otherCatalogObjectsChanged': False}


def qualify(runner, baseline, before, api):
    from generate import build
    runner.capture_scope = SCOPE
    # Separate transactions preserve the preimage capture; any extra catalog
    # change is rejected before this source can reach the second clean stack.
    runner.database('privacy-pin-and-r10-fifteen-definitions', 'BEGIN;\n' + '\n'.join(
        definition.rstrip('\n') + ';' for definition in baseline['definitions'].values()) + '\nCOMMIT;', bootstrap=True)
    after = runner.json_query('privacy-postimage-capture', api.source_text(ROOT / 'scripts/bootstrap/capture-metadata.sql'))
    comparison = verify_postimage(before, after, baseline['definitions'])
    api.write_json(runner.proofs / 'candidate-post-commit-parity.json', dict(comparison, scope=SCOPE, sourceSha=runner.source_sha))
    capture = runner.private / 'privacy-candidate-capture.json'
    api.write_json(capture, {'data': after}, True)
    capture_sha = sha(capture.read_bytes())
    application, manifest, coverage = build(capture, capture_sha, qualification_scope=SCOPE)
    api.require(not coverage['publication_risks']['blocking'], 'FRESH_PRIVACY_PUBLICATION_BLOCKED')
    (runner.proofs / 'isolated-candidate-application.sql').write_text(application, encoding='utf-8', newline='\n')
    api.write_json(runner.proofs / 'candidate-object-provenance.json', manifest)
    api.write_json(runner.proofs / 'candidate-generation-coverage.json', coverage)
    reference_sql = api.source_text(baseline['referencePath'])
    (runner.proofs / 'isolated-candidate-reference.sql').write_bytes(baseline['referencePath'].read_bytes())
    # The unchanged reference evidence retains its original capture identity.
    api.write_json(runner.proofs / 'candidate-reference-manifest.json', baseline['referenceManifest'])
    api.write_json(runner.proofs / 'candidate-buckets.json', {'status': 'PASS', 'buckets': baseline['buckets']})
    current = runner.json_query('privacy-current-runtime-readback', runner.runtime_readback_sql())
    api.require(current['retentionAiSourceReady'] is False and current['bindingsUnbound'] is True,
                'FRESH_PRIVACY_SOURCE_MUST_REMAIN_CLOSED')
    api.write_json(runner.proofs / 'candidate-current-runtime-readback.json', current)
    derivation_inbox = qualify_inbox(runner, baseline, 'derivation', api)
    # realtime is a managed platform schema. Its one required application policy
    # remains a named installer input rather than silently extending the
    # application-only catalog or changing the already qualified generator.
    (runner.proofs / 'managed-realtime-inbox.sql').write_text(
        baseline['inboxSources']['forward.sql'], encoding='utf-8', newline='\n')
    spec = importlib.util.spec_from_file_location('privacy_existing_clean_install', api.OPERATIONAL_HARNESS)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    clean, _, _, clean_current, _ = module.clean_install(runner, manifest, current, capture_sha,
        reference_sql, baseline['referenceManifest'], baseline['buckets'], api)
    clean_inbox = qualify_inbox(runner, baseline, 'clean', api)
    require(derivation_inbox['stackId'] != clean_inbox['stackId']
            and derivation_inbox['policy'] == clean_inbox['policy'], 'MANAGED_REALTIME_CLEAN_PARITY_REQUIRED')
    api.write_json(runner.proofs / 'qualification.json', {
        'status': 'ISOLATED_PRIVACY_RECOVERY_850_CLEAN_INSTALL_PARITY_PASS', 'sourceSha': runner.source_sha,
        'scenario': SCENARIO, 'scope': SCOPE, 'qualified850Preimage': baseline['qualification'],
        'definitionsSha256': DEFINITIONS_SHA, 'pinDefinitionsSha256': PIN_DEFINITIONS_SHA,
        'r10DefinitionsSha256': R10_DEFINITIONS_SHA, 'changedFunctions': 15, 'sourceSqlSha256': manifest['sql_sha256'],
        'captureSha256': capture_sha, 'cleanCaptureSha256': clean['clean']['captureSha256'],
        'applicationRoutines': 850, 'applicationRelations': 170, 'applicationTables': 160,
        'freshInstall': 'ONE_CONSOLIDATED_SCHEMA_ON_DISTINCT_EMPTY_STACK', 'fullCatalogParity': comparison,
        'managedRealtimePolicy': {'sourcePins': INBOX_PINS, 'derivation': derivation_inbox,
                                  'clean': clean_inbox, 'fullPolicyParity': True},
        'installerInputs': {'applicationSql': 'isolated-candidate-application.sql',
                            'managedRealtimeSql': 'managed-realtime-inbox.sql',
                            'referenceSql': 'isolated-candidate-reference.sql',
                            'storageBuckets': 'candidate-buckets.json',
                            'policyOrder': 'after application SQL and before opening source readiness'},
        'runtimeReadback': clean_current, 'referenceChanges': False, 'hostedReadinessCopied': False,
        'limits': {'hostedDeployment': False, 'httpBehaviorReexecuted': False, 'physicalDevice': False,
                   'externalProviders': False, 'legalPolicyCertified': False}})
