#!/usr/bin/env python3
"""Compose reviewed LAB SQL source only. This program never connects or applies."""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
from pathlib import Path
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PACKAGES = (
    ('SQL006', 'application-submit-wrapper-retirement-20261213',
     'a86d10c0f3b1ed10407d7426436322ffc0995803480ebab0650375b88eeda36f'),
    ('WI70', 'export-parts-20261213',
     '89acfa16dbb704f8bfee362f4056e662e527d5c0defa8d1a1257a517ab573a2b'),
    ('O10', 'need-retention-20261213',
     'f6ddb34a989d493144b7b1365f6a039185d2ca2e85241d81c699d0ab47394359'),
)
EXPECTED_DELTA_SHA = '29470facfba3d40e04b5338f32a7df195ac607c6156c0afd95fce605211230a2'
ERASURE = 'private.closure_erasure_program_digest_v5()'
MIGRATION_NAME = 'terminal_task_retention_integral_20261213'
ATTRIBUTES = (
    'owner', 'acl', 'language', 'kind', 'volatility', 'parallel', 'strict',
    'returns_set', 'leakproof', 'security_definer', 'returns', 'settings',
    'cost', 'rows', 'default_argument_count', 'support_function', 'pinned_arguments_md5',
)


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def read_utf8(path):
    # PostgreSQL hashes function prosrc bytes, including embedded CRLF. Never
    # apply Python's universal-newline translation to an executable artifact.
    return path.read_bytes().decode('utf-8')


def quote(value):
    return "'" + value.replace("'", "''") + "'"


def canonical(signature):
    return re.sub(r'\s*,\s*', ',', signature.replace('timestamptz', 'timestamp with time zone'))


def signature(row):
    if 'signature' in row:
        return canonical(row['signature'])
    args = ','.join(arg.strip().split(' ', 1)[1]
                    for arg in row['identity_arguments'].split(',') if arg.strip())
    return canonical(row['schema'] + '.' + row['name'] + '(' + args + ')')


def descriptor(row):
    result = {key: row[key] for key in ATTRIBUTES if key in row}
    result.update(signature=signature(row), body_md5=row['body_md5'])
    definition_hash = row.get('pinned_definition_md5', row.get('definition_md5'))
    if definition_hash:
        result['definition_md5'] = definition_hash
    return result


def package(root, name, expected):
    folder = root / 'scripts/lab' / name
    raw = (folder / 'manifest.json').read_bytes()
    require(sha(raw) == expected, 'INTEGRAL_PACKAGE_MANIFEST_CHANGED_' + name)
    manifest = json.loads(raw)
    for filename, digest in manifest['files'].items():
        require(Path(filename).name == filename, 'INTEGRAL_UNREVIEWED_PACKAGE_PATH')
        require(sha((folder / filename).read_bytes()) == digest,
                'INTEGRAL_PACKAGE_FILE_CHANGED_' + name + '/' + filename)
    return folder, manifest


def transaction_body(text):
    """Only remove the one reviewed outer transaction, preserving its body."""
    starts = list(re.finditer(r'^BEGIN(?: READ ONLY)?;\n', text, re.M))
    endings = list(re.finditer(r'^(?:COMMIT|ROLLBACK);\s*$', text, re.M))
    require(len(starts) == len(endings) == 1, 'INTEGRAL_TRANSACTION_SHAPE_CHANGED')
    begin, end = starts[0], endings[0]
    require(not text[end.end():].strip() and begin.end() < end.start(),
            'INTEGRAL_TRANSACTION_BOUNDARY_CHANGED')
    return text[:begin.start()] + text[begin.end():end.start()]


def function_state(packages):
    """Prove every downstream preimage against the exact reviewed predecessor."""
    initial, state, introduced, removed, changes = {}, {}, set(), [], []
    checkpoints = []
    routine_count = 773
    for stage, folder, manifest in packages:
        preimage = json.loads((folder / 'preimage.json').read_bytes())
        for row in preimage['functions']:
            incoming = descriptor(row)
            sig = incoming['signature']
            require(sig not in removed, 'INTEGRAL_PREIMAGE_REQUIRES_RETIRED_' + sig)
            if sig in state:
                for key, value in incoming.items():
                    if key in state[sig]:
                        require(state[sig][key] == value,
                                'INTEGRAL_PREIMAGE_CHAIN_MISMATCH_' + sig + '_' + key)
                # A later exact preimage supplies complete attributes for a
                # predecessor that originally pinned the entire definition.
                state[sig].update(incoming)
                if sig in initial:
                    for key in ATTRIBUTES:
                        if key in incoming and key not in initial[sig]:
                            initial[sig][key] = incoming[key]
            else:
                require(sig not in introduced, 'INTEGRAL_ADDED_PREIMAGE_MISSING_' + sig)
                initial[sig] = copy.deepcopy(incoming)
                state[sig] = copy.deepcopy(incoming)
        if stage == 'SQL006':
            drops = [canonical(value) for value in re.findall(
                r'^DROP FUNCTION ([^;]+);$', read_utf8(folder / 'forward.sql'), re.M)]
            require(len(drops) == 4 and len(set(drops)) == 4, 'INTEGRAL_SQL006_DROP_SCOPE_CHANGED')
            for sig in drops:
                require(sig in state, 'INTEGRAL_UNPINNED_SQL006_DROP')
                del state[sig]
            removed.extend(drops)
            routine_count -= len(drops)
            state[ERASURE]['body_md5'] = manifest['changed_erasure_body_md5']
            state[ERASURE]['definition_md5'] = manifest['changed_erasure_definition_md5']
            changes.append(ERASURE)
        else:
            for change in manifest['changed']:
                sig = canonical(change['signature'])
                require(sig in state and state[sig]['body_md5'] == change['beforeBodyMd5'],
                        'INTEGRAL_UNREVIEWED_CHANGE_' + sig)
                state[sig]['body_md5'] = change['afterBodyMd5']
                state[sig].pop('definition_md5', None)
                changes.append(sig)
            for added in manifest['added']:
                sig = canonical(added['signature'])
                require(sig not in state and sig not in initial, 'INTEGRAL_ADDED_ROUTINE_COLLISION_' + sig)
                introduced.add(sig)
                routine_count += 1
                state[sig] = {
                    'signature': sig, 'body_md5': added['bodyMd5'],
                    'owner': added.get('owner', 'postgres'),
                    'acl': added.get('acl', '{postgres=X/postgres,service_role=X/postgres}'
                                     if sig.startswith('public.') else '{postgres=X/postgres}'),
                    'security_definer': True, 'settings': ['search_path=pg_catalog'],
                }
                changes.append(sig)
        require(routine_count == {'SQL006': 769, 'WI70': 771, 'O10': 797}[stage],
                'INTEGRAL_REVIEWED_ROUTINE_DELTA_CHANGED_' + stage)
        checkpoints.append({'stage': stage, 'routineCount': routine_count,
                            'relationCount': 170 if stage == 'O10' else 169})
    return initial, state, introduced, removed, sorted(set(changes)), checkpoints


def pins(rows, label):
    checks = []
    columns = {'kind': 'prokind', 'volatility': 'provolatile', 'parallel': 'proparallel',
               'strict': 'proisstrict', 'returns_set': 'proretset', 'leakproof': 'proleakproof',
               'security_definer': 'prosecdef', 'cost': 'procost', 'rows': 'prorows',
               'default_argument_count': 'pronargdefaults'}
    for sig, row in sorted(rows.items()):
        conditions = ['p.oid=to_regprocedure(' + quote(sig) + ')',
                      'md5(p.prosrc)=' + quote(row['body_md5']),
                      'pg_get_userbyid(p.proowner)=' + quote(row['owner']),
                      'p.proacl::text IS NOT DISTINCT FROM ' + (quote(row['acl']) if row['acl'] else 'NULL')]
        if row.get('definition_md5'):
            conditions.append('md5(pg_get_functiondef(p.oid))=' + quote(row['definition_md5']))
        for key, column in columns.items():
            if key in row:
                value = row[key]
                literal = str(value).lower() if isinstance(value, (bool, int, float)) else quote(value)
                conditions.append('p.' + column + '=' + literal)
        for key, expression in (
                ('language', '(SELECT lanname FROM pg_language WHERE oid=p.prolang)'),
                ('returns', 'pg_get_function_result(p.oid)'),
                ('pinned_arguments_md5', 'md5(pg_get_function_arguments(p.oid))')):
            if key in row:
                conditions.append(expression + '=' + quote(row[key]))
        if 'settings' in row:
            literal = 'ARRAY[' + ','.join(quote(value) for value in row['settings']) + ']::text[]' if row['settings'] else 'NULL'
            conditions.append('p.proconfig IS NOT DISTINCT FROM ' + literal)
        if 'support_function' in row:
            require(row['support_function'] is None, 'INTEGRAL_UNREVIEWED_SUPPORT_FUNCTION')
            conditions.append('p.prosupport=0')
        checks.append(' IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE ' + '\n  AND '.join(conditions)
                      + ') THEN RAISE EXCEPTION ' + quote('INTEGRAL_' + label + '_SOURCE_DRIFT')
                      + ' USING DETAIL=' + quote(sig) + ';END IF;')
    return 'DO $integral_pins$ BEGIN\n' + '\n'.join(checks) + '\nEND $integral_pins$;\n'


def shape(routines, relations):
    return f"""DO $integral_shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>{routines}
 THEN RAISE EXCEPTION 'INTEGRAL_ROUTINE_SHAPE_DRIFT';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>{relations}
 THEN RAISE EXCEPTION 'INTEGRAL_RELATION_SHAPE_DRIFT';END IF;
 IF current_setting('check_function_bodies')<>'on' THEN RAISE EXCEPTION 'INTEGRAL_FUNCTION_BODY_CHECKS_REQUIRED';END IF;
END $integral_shape$;
"""


def compile_exact(signatures, tag):
    return "SET LOCAL check_function_bodies=on;\nDO $" + tag + "$ DECLARE f record;BEGIN\n" \
        " FOR f IN SELECT pg_get_functiondef(to_regprocedure(s)) definition FROM unnest(ARRAY[" \
        + ','.join(quote(sig) for sig in signatures) + "]::text[]) x(s) LOOP\n" \
        "  IF f.definition IS NULL THEN RAISE EXCEPTION 'INTEGRAL_COMPILE_SOURCE_MISSING';END IF;\n" \
        "  EXECUTE f.definition;\n END LOOP;\nEND $" + tag + "$;\n"


def receipt(phase, routines, relations):
    return "SELECT jsonb_build_object('phase'," + quote(phase) + f",'expectedRoutineCount',{routines},'expectedRelationCount',{relations}," \
        "'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139()," \
        "'erasureDigest',private.closure_erasure_program_digest_v5(),'retentionAiSourceReady',private.retention_ai_source_ready()," \
        "'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL" \
        " AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL," \
        "'checkFunctionBodies',current_setting('check_function_bodies'));\n"


def build(source_root):
    loaded = [(stage, *package(source_root, directory, digest)) for stage, directory, digest in PACKAGES]
    sql006, wi70, retention = loaded
    first, state, introduced, removed, changed, checkpoints = function_state(loaded)
    delta_raw = (retention[1] / 'expected-catalog-delta.json').read_bytes()
    require(sha(delta_raw) == EXPECTED_DELTA_SHA, 'INTEGRAL_EXPECTED_CATALOG_CHANGED')
    delta = json.loads(delta_raw)
    require(delta['retentionManifestSha256'] == PACKAGES[2][2], 'INTEGRAL_EXPECTED_CATALOG_SOURCE_MISMATCH')
    for item in delta['functions']:
        sig = canonical(item['signature'])
        require(sig in state and item['after']['body_md5'] == state[sig]['body_md5'],
                'INTEGRAL_EXPECTED_FUNCTION_MISMATCH_' + sig)
        state[sig] = descriptor(item['after'])

    original = read_utf8(sql006[1] / 'forward.sql')
    prefix = transaction_body(original).split('-- BEGIN SQL006 CHANGE\n')[0]
    target = re.search(r'DO \$environment\$[\s\S]*?END \$environment\$;\n', prefix).group()
    lock = 'LOCK TABLE private.closure_source_v5,private.closure_erasure_source_v5,private.closure_executions_v5 IN SHARE ROW EXCLUSIVE MODE;\n'
    require(prefix.count(lock) == 1, 'INTEGRAL_SQL006_LOCK_SHAPE_CHANGED')
    readonly_prefix = prefix.replace(lock, '')
    wi70_text = read_utf8(wi70[1] / 'preflight.sql')
    start = wi70_text.index(" IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='private' AND p.proname='data_export_part_document')")
    end = wi70_text.index('END $preflight$;', start)
    pending = 'DO $integral_pending$ BEGIN\n' + wi70_text[start:end] + "\n IF to_regclass('private.retention_storage_actions') IS NOT NULL" \
        " OR EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.needs'::regclass AND NOT attisdropped" \
        " AND attname IN('retention_terminal_at','retention_terminal_clock_source','retention_location_erased_at','retention_content_erased_at'))" \
        " THEN RAISE EXCEPTION 'INTEGRAL_RETENTION_ALREADY_PRESENT';END IF;\nEND $integral_pending$;\n"
    absent = 'DO $integral_absent$ BEGIN\n' + ''.join(
        ' IF to_regprocedure(' + quote(sig) + ") IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;\n"
        for sig in sorted(introduced)) + 'END $integral_absent$;\n'
    old_catalog = read_utf8(retention[1] / 'closure-dataset-catalog.preimage.json')
    reference_guard = "DO $integral_reference$ BEGIN IF (SELECT jsonb_agg(to_jsonb(t) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 t)" \
        " IS DISTINCT FROM (SELECT jsonb_agg(v ORDER BY v->>'data_class') FROM jsonb_array_elements(" + quote(old_catalog) \
        + "::jsonb) v) THEN RAISE EXCEPTION 'INTEGRAL_REFERENCE_PREIMAGE_DRIFT';END IF;END $integral_reference$;\n"
    ledger_guard = "DO $integral_ledger_pre$ BEGIN IF EXISTS(SELECT 1 FROM supabase_migrations.schema_migrations WHERE name=" \
        + quote(MIGRATION_NAME) + ") THEN RAISE EXCEPTION 'INTEGRAL_LEDGER_ALREADY_PRESENT';END IF;END $integral_ledger_pre$;\n"
    preflight = 'BEGIN READ ONLY;\nSET LOCAL search_path=pg_catalog;\n' + readonly_prefix \
        + shape(773, 169) + pins(first, 'PREIMAGE') + absent + pending + reference_guard + ledger_guard \
        + receipt('PREFLIGHT_773_READ_ONLY', 773, 169) + 'ROLLBACK;\n'

    # SQL006's native forward/rollback/replay is independently qualified. Its
    # ordinary forward has the same exact predecessor/dependency/hosted-seal
    # and successor guards, without repeating that DDL rehearsal on hosted LAB.
    atomic = transaction_body(original)
    wi70_body = transaction_body(read_utf8(wi70[1] / 'forward.sql'))
    retention_body = transaction_body(read_utf8(retention[1] / 'forward.sql'))
    footer = target + pins(state, 'POSTIMAGE') + shape(797, 170)
    footer += 'DO $integral_retired$ BEGIN\n' + ''.join(
        ' IF to_regprocedure(' + quote(sig) + ") IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_RETIRED_ROUTINE_PRESENT';END IF;\n"
        for sig in removed) + 'END $integral_retired$;\n'
    footer += "DO $integral_bucket$ BEGIN IF NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='data-export-artifacts' AND name=id" \
        " AND NOT public AND file_size_limit=8388608 AND allowed_mime_types=ARRAY['application/octet-stream'])" \
        " THEN RAISE EXCEPTION 'INTEGRAL_EXPORT_BUCKET_POSTIMAGE_DRIFT';END IF;END $integral_bucket$;\n"
    retention_readback = transaction_body(read_utf8(retention[1] / 'readback.sql'))
    readback = 'BEGIN READ ONLY;\nSET LOCAL search_path=pg_catalog;\n' + footer + retention_readback \
        + "DO $integral_ledger_post$ BEGIN IF (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name=" \
        + quote(MIGRATION_NAME) + ")<>1 THEN RAISE EXCEPTION 'INTEGRAL_ONE_MIGRATION_LEDGER_REQUIRED';END IF;END $integral_ledger_post$;\n" \
        + receipt('FINAL_797_READ_ONLY', 797, 170) \
        + "SELECT jsonb_build_object('status','INTEGRAL_SUBSUMED_OBJECTS_AND_LEDGER_VERIFIED','migrationName'," + quote(MIGRATION_NAME) \
        + ",'ledger',(SELECT jsonb_build_object('version',version,'name',name) FROM supabase_migrations.schema_migrations WHERE name=" \
        + quote(MIGRATION_NAME) + "),'subsumedPackages',jsonb_build_array('SQL006','WI70','O10'),'separateHistoricalLedgerRowsRequired',false);\nROLLBACK;\n"
    forward = "-- REVIEW DRAFT: native retention PASS and fresh exact LAB773 preflight are required before application.\nBEGIN;\nSET LOCAL search_path=pg_catalog;\n" \
        + target + shape(773, 169) + pins(first, 'PREIMAGE') + absent + pending + reference_guard + ledger_guard \
        + receipt('INITIAL_773', 773, 169) + '\n-- Original reviewed SQL006 forward, outer transaction only removed.\n' + atomic \
        + 'SET LOCAL check_function_bodies=on;\n' + shape(769, 169) + receipt('SQL006_769', 769, 169) \
        + '\n-- Original reviewed WI70 forward, outer transaction only removed.\n' + wi70_body \
        + shape(771, 169) + receipt('WI70_771', 771, 169) \
        + '\n-- Original reviewed O10 forward, outer transaction only removed.\n' + retention_body \
        + pins(state, 'POSTIMAGE') + compile_exact(changed, 'integral_compile_final') + footer \
        + receipt('FINAL_797', 797, 170) + 'COMMIT;\n'
    chain = {
        'scope': 'OFFLINE_REVIEWED_PACKAGE_COMPOSITION_NOT_RUNTIME_PROOF',
        'before': {'routines': 773, 'relations': 169}, 'checkpoints': checkpoints,
        'beforeFunctionPins': [first[key] for key in sorted(first)],
        'afterFunctionPins': [state[key] for key in sorted(state)],
        'removed': sorted(removed), 'added': sorted(introduced), 'recompileFinal': changed,
        'sql006HostedSeals': {'before': sql006[2]['before'], 'projectedAfter': sql006[2]['projected_after']},
        'finalHostedSeals': None,
        'finalHostedSealStatus': 'MUST_BE_MEASURED_NO_NATIVE_OID_DIGEST_SUBSTITUTION',
    }
    files = {'preflight.sql': preflight, 'forward.review.sql': forward, 'readback.sql': readback,
             'composition.json': json.dumps(chain, ensure_ascii=False, indent=2) + '\n'}
    for name, text in files.items():
        (HERE / name).write_text(text)
    manifest = {
        'schemaVersion': 'USKOCI_TERMINAL_RETENTION_INTEGRAL_LAB_SOURCE_V1',
        'status': 'REVIEW_DRAFT_NOT_APPLIED_OR_ADMITTED', 'projectRef': 'fvyqqudqvizjrxaflhex',
        'migrationName': MIGRATION_NAME, 'migrationHistoryWriter': 'SUPABASE_APPLY_MIGRATION_TOOL_ONLY',
        'historicalMigrationRowsInserted': False,
        'qualificationScope': 'HOSTED_LAB_CANDIDATE_NO_EXECUTION',
        'prerequisites': ['REVIEWED_NATIVE_RETENTION_PASS', 'FRESH_EXACT_LAB_773_PREFLIGHT', 'REVIEW_OF_THIS_DISTINCT_INTEGRAL_OPERATION'],
        'transactionCount': 1, 'commits': 1, 'checkpointCounts': [773, 769, 771, 797],
        'policyActivated': False, 'sourceAttestationWritten': False, 'readinessAdvanced': False,
        'nativeResultsDoNotAuthorizeHostedApplication': True,
        'packageManifests': {directory: digest for _, directory, digest in PACKAGES},
        'packageFiles': {folder.name + '/' + name: digest for _, folder, m in loaded for name, digest in m['files'].items()},
        'expectedCatalogDeltaSha256': EXPECTED_DELTA_SHA,
        'transformations': [
            'Remove only the three reviewed outer BEGIN/COMMIT pairs and add one outer transaction.',
            'After O10 recompile the exact final reviewed changed/added definitions with check_function_bodies=on.',
            'Preserve all original stage target/preimage/postimage/closed-binding/dependency/hosted-digest guards.',
            'Use the exact SQL006 ordinary forward; its separately qualified native rollback/replay is not repeated on hosted LAB.',
        ],
        'files': {name: sha((HERE / name).read_bytes()) for name in [*files, 'build.py', 'README.md', 'test_package.py']},
    }
    (HERE / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-root', type=Path, default=ROOT)
    args = parser.parse_args()
    result = build(args.source_root.resolve())
    print(json.dumps({'status': result['status'], 'forwardSha256': result['files']['forward.review.sql'],
                      'checkpoints': result['checkpointCounts']}))


if __name__ == '__main__':
    main()
