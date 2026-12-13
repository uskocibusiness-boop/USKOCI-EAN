#!/usr/bin/env python3
"""Generate the reviewed current references for one empty local Supabase stack.

The captured JSON is quoted losslessly as data. This is neither the historical
V15 seed nor a copier of account, budget, certificate, Vault or Cron state.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE = HERE / 'source'
TABLES = (
    'work_taxonomy_categories', 'work_taxonomy_category_modes', 'work_taxonomy_control',
    'work_taxonomy_aliases', 'work_taxonomy_relations', 'work_taxonomy_risk_rules',
    'need_fact_registry', 'marketplace_config', 'location_market_configs', 'connection_policy_versions',
    'publication_policy_bundles', 'publication_policy_rule_refs', 'taxonomy_match_scope_control_v1',
    'rs_district_boundary', 'locality_boundaries_v1',
)
EXPECTED_COUNTS = {
    'work_taxonomy_categories': 369, 'work_taxonomy_category_modes': 392, 'work_taxonomy_control': 1,
    'work_taxonomy_aliases': 0, 'work_taxonomy_relations': 0, 'work_taxonomy_risk_rules': 2,
    'need_fact_registry': 24, 'marketplace_config': 1, 'location_market_configs': 1,
    'connection_policy_versions': 1, 'publication_policy_bundles': 2, 'publication_policy_rule_refs': 21,
    'taxonomy_match_scope_control_v1': 1, 'rs_district_boundary': 25, 'locality_boundaries_v1': 0,
}
GUARD = """DO $local_guard$ BEGIN
 IF current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'
  OR current_database()<>'postgres' OR current_user<>'postgres'
  OR inet_server_addr() IS NULL OR inet_server_addr() NOT IN('127.0.0.1'::inet,'::1'::inet)
  OR current_setting('server_version_num')::integer/10000<>17
  OR coalesce((SELECT rolsuper FROM pg_roles WHERE rolname=current_user),true)
  OR NOT EXISTS(SELECT 1 FROM pg_settings s JOIN pg_roles r ON r.rolname=s.setting
    WHERE s.name='supautils.privileged_role' AND s.setting='supabase_privileged_role'
    AND s.context='sighup' AND pg_has_role(current_user,r.oid,'USAGE'))
 THEN RAISE EXCEPTION 'FRESH_REFERENCE_LOCAL_MANAGED_TARGET_REQUIRED'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
  OR EXISTS(SELECT 1 FROM private.closure_scope_sources_v5)
 THEN RAISE EXCEPTION 'FRESH_REFERENCE_NONEMPTY_PERSONAL_TARGET'; END IF;
END $local_guard$;"""


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(value):
    return hashlib.sha256(value).hexdigest()


def quote(value):
    return "'" + value.replace("'", "''") + "'"


def ident(value):
    return '"' + value.replace('"', '""') + '"'


def retention_successor(closure_raw, manifest_path, manifest_sha256, qualification_scope):
    """Admit only the reviewed 126→127 reference successor for a native candidate.

    The caller already pins the package manifest as part of its owned native
    scenario. This function independently verifies those bytes and proves the
    complete old and new row sets. It never treats a generated catalog as LAB.
    """
    require(qualification_scope == 'ISOLATED_NATIVE_REHEARSAL',
            'REFERENCE_RETENTION_NATIVE_SCOPE_REQUIRED')
    path = Path(manifest_path)
    raw = path.read_bytes()
    require(isinstance(manifest_sha256, str) and sha(raw) == manifest_sha256,
            'REFERENCE_RETENTION_MANIFEST_HASH_MISMATCH')
    manifest = json.loads(raw)
    require(manifest.get('scope') == 'DERIVED_FROM_771_ISOLATED_NATIVE_PASS_NOT_CURRENT_HOSTED_LAB'
            and manifest.get('qualifiedApplicationSha256') ==
            'e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a'
            and manifest.get('beforeFunctionCount') == 771
            and manifest.get('beforeRelationCount') == 169
            and manifest.get('bindingsWritten') is False
            and manifest.get('readinessActivated') is False,
            'REFERENCE_RETENTION_SUCCESSOR_NOT_ADMITTED')
    descriptor = manifest.get('referenceData', {})
    require(descriptor.get('beforeFile') == 'closure-dataset-catalog.preimage.json'
            and descriptor.get('afterFile') == 'closure-dataset-catalog.json'
            and descriptor.get('dataClasses') == 15
            and descriptor.get('beforeRelations') == 126
            and descriptor.get('afterRelations') == 127
            and descriptor.get('dataClass') == 'COMMAND_LEDGERS'
            and descriptor.get('addedRelation') == 'private.retention_storage_actions',
            'REFERENCE_RETENTION_TRANSFORM_NOT_ADMITTED')
    before_raw = (path.parent / descriptor['beforeFile']).read_bytes()
    after_raw = (path.parent / descriptor['afterFile']).read_bytes()
    require(sha(closure_raw) ==
            'f7d7300107421e0a47c98fbf2df11f7c110a0d9ad265bc890e0587a4f81171b4'
            and before_raw == closure_raw
            and sha(before_raw) == descriptor['beforeSha256']
            == manifest['files'][descriptor['beforeFile']],
            'REFERENCE_RETENTION_PREIMAGE_MISMATCH')
    require(sha(after_raw) == descriptor['afterSha256']
            == manifest['files'][descriptor['afterFile']],
            'REFERENCE_RETENTION_POSTIMAGE_HASH_MISMATCH')
    before, after = json.loads(before_raw), json.loads(after_raw)
    require(len(before) == 15 and sum(len(row['relations']) for row in before) == 126
            and len({row['data_class'] for row in before}) == 15,
            'REFERENCE_RETENTION_PREIMAGE_SHAPE')
    expected = [dict(row, relations=row['relations'] + ['private.retention_storage_actions'])
                if row['data_class'] == 'COMMAND_LEDGERS' else row for row in before]
    require(after == expected, 'REFERENCE_RETENTION_UNREVIEWED_CATALOG_DELTA')
    return after_raw, {
        'scope': 'ISOLATED_NATIVE_REHEARSAL',
        'scenario': 'need-retention-candidate',
        'manifestSha256': manifest_sha256,
        'beforeSha256': sha(before_raw),
        'afterSha256': sha(after_raw),
        'transformation': 'COMMAND_LEDGERS_ADD_RETENTION_STORAGE_ACTIONS_ONLY',
    }


def build(capture, capture_sha, source=SOURCE, *, retention_manifest=None,
          retention_manifest_sha256=None, qualification_scope=None):
    raw_capture = Path(capture).read_bytes()
    require(sha(raw_capture) == capture_sha, 'REFERENCE_CAPTURE_HASH_MISMATCH')
    captured = json.loads(raw_capture)
    data = captured.get('data', captured)
    require(data['format_version'] == 3 and data['transaction_read_only'] == 'on', 'REFERENCE_CAPTURE_NOT_ADMITTED')
    raw = (source / 'runtime-reference.json').read_bytes()
    refs = json.loads(raw)
    require(refs.get('projectRef') == 'fvyqqudqvizjrxaflhex', 'REFERENCE_SOURCE_PROJECT_MISMATCH')
    require(set(refs['references']) == set(TABLES), 'REFERENCE_TABLE_SET_UNREVIEWED')
    counts = {name: len(rows) for name, rows in refs['references'].items()}
    require(counts == EXPECTED_COUNTS, 'REFERENCE_COUNTS_REQUIRE_REVIEW')
    closure_raw = (source / 'closure-dataset-catalog.json').read_bytes()
    successor = None
    if retention_manifest is not None:
        closure_raw, successor = retention_successor(
            closure_raw, retention_manifest, retention_manifest_sha256, qualification_scope)
    else:
        require(retention_manifest_sha256 is None, 'REFERENCE_RETENTION_MANIFEST_REQUIRED')
    closure = json.loads(closure_raw)
    closure_relations = 127 if successor else 126
    require(len(closure) == 15 and sum(len(row['relations']) for row in closure) == closure_relations,
            'REFERENCE_CLOSURE_CATALOG_REVIEW_REQUIRED')
    require(all(set(row) == {'data_class', 'relations'} for row in closure), 'REFERENCE_CLOSURE_ROW_SHAPE')
    require(refs['references']['work_taxonomy_control'][0]['catalog_version'] == 2,
            'REFERENCE_CURRENT_V2_REQUIRED')
    connection = refs['references']['connection_policy_versions'][0]
    require(connection['policy_key'] == 'REQUESTER_SELECTION_V1' and connection['platform_cost_rsd'] == 0
            and connection['charge_mode'] == 'PROMOTIONAL_FREE', 'REFERENCE_FREE_CONNECTION_REQUIRED')
    tables = {row['name']: row for row in data['catalog_sections']['application_relations']
              if row['schema'] == 'private' and row['kind'] == 'r'}
    names = (*TABLES, 'closure_dataset_catalog_v5')
    require(all(name in tables for name in names), 'REFERENCE_TABLE_SCHEMA_MISSING')
    for name in names:
        rows = closure if name == 'closure_dataset_catalog_v5' else refs['references'][name]
        columns = {column['name'] for column in tables[name]['columns'] if not column.get('dropped', False)}
        require(all(set(row) == columns for row in rows), 'REFERENCE_ROW_COLUMNS_CHANGED_' + name)
    output = [
        ('-- Reviewed retention candidate reference data; not current hosted LAB.' if successor else
         '-- Current LAB reference data; executable only on an empty disposable local stack.'),
        '-- No account rows, sequence snapshots, AI budget, Vault secrets, Cron jobs, retention policies,',
        '-- closure lineage, source qualifications or certificates are copied.',
        '-- Existing owner product publication metadata is preserved as data, not promoted to legal certification.',
        'BEGIN;', "SET LOCAL search_path='pg_catalog';", "SET LOCAL timezone='UTC';",
        "SET LOCAL statement_timeout='120s';", "SET LOCAL lock_timeout='5s';", GUARD,
        'DO $empty_reference$ BEGIN\n ' + '\n OR '.join(
            ('IF EXISTS' if index == 0 else 'EXISTS') + '(SELECT 1 FROM private.' + ident(name) + ')'
            for index, name in enumerate(names)) +
        "\n THEN RAISE EXCEPTION 'FRESH_REFERENCE_TARGET_NOT_EMPTY'; END IF; END $empty_reference$;",
        'CREATE TEMP TABLE r01_reference_payload(runtime jsonb NOT NULL, closure jsonb NOT NULL) ON COMMIT DROP;',
        'INSERT INTO pg_temp.r01_reference_payload VALUES (' + quote(raw.decode()) + '::jsonb,'
        + quote(closure_raw.decode()) + '::jsonb);',
    ]
    for name in names:
        columns = [column for column in tables[name]['columns'] if not column.get('dropped', False) and not column['generated']]
        target = 'private.' + ident(name)
        payload = '(SELECT ' + ('closure' if name == 'closure_dataset_catalog_v5' else
                    "runtime->'references'->" + quote(name)) + ' FROM pg_temp.r01_reference_payload)'
        if name == 'rs_district_boundary':
            output.append('INSERT INTO ' + target + '(code,name,geom) SELECT j->>\'code\',j->>\'name\','
                          'extensions.ST_GeomFromGeoJSON(j->\'geom\')::extensions.geometry(MultiPolygon,4326) '
                          'FROM jsonb_array_elements(' + payload + ') j;')
        else:
            selected = ','.join(ident(column['name']) for column in columns)
            override = ' OVERRIDING SYSTEM VALUE' if any(column['identity'] for column in columns) else ''
            output.append('INSERT INTO ' + target + '(' + selected + ')' + override + ' SELECT ' + selected
                          + ' FROM jsonb_populate_recordset(NULL::' + target + ',' + payload + ');')
        for column in columns:
            if column['identity'] and (closure if name == 'closure_dataset_catalog_v5' else refs['references'][name]):
                # Fresh sequence progression comes from the reviewed seed rows, never a hosted last_value.
                output.append('DO $fresh_sequence$ BEGIN PERFORM setval(pg_get_serial_sequence('
                    + quote(target) + ',' + quote(column['name']) + ')::regclass,(SELECT max('
                    + ident(column['name']) + ') FROM ' + target + '),true); END $fresh_sequence$;')
        output.append('DO $reference_equal$ BEGIN IF (SELECT coalesce(jsonb_agg(to_jsonb(r) '
                      'ORDER BY to_jsonb(r)::text COLLATE "C"),\'[]\'::jsonb) FROM ' + target + ' r) '
                      'IS DISTINCT FROM (SELECT coalesce(jsonb_agg(j ORDER BY j::text COLLATE "C"),\'[]\'::jsonb) '
                      'FROM jsonb_array_elements(' + payload + ') j) THEN RAISE EXCEPTION '
                      + quote('FRESH_REFERENCE_PARITY_' + name.upper()) + '; END IF; END $reference_equal$;')
    counts['closure_dataset_catalog_v5'] = len(closure)
    proof = {'status': 'FRESH_REFERENCE_PARITY_PASS', 'tables': counts, 'closureRelations': closure_relations,
             'runtimeInputSha256': sha(raw), 'closureInputSha256': sha(closure_raw),
             'scope': 'CURRENT_REVIEWED_REFERENCES_LOCAL_ONLY_NO_PERSONAL_OR_BUDGET_STATE'}
    if successor:
        proof['scope'] = 'ISOLATED_NATIVE_REHEARSAL_REFERENCE_SUCCESSOR_NOT_CURRENT_HOSTED_LAB'
        proof['retentionSuccessor'] = successor
    output += ['SELECT ' + quote(json.dumps(proof, ensure_ascii=False, separators=(',', ':'))) + '::jsonb;', 'COMMIT;']
    text = '\n\n'.join(output) + '\n'
    manifest = {'schemaVersion': 'USKOCI_CURRENT_REFERENCE_SEED_V1', 'status': 'GENERATED_NOT_EXECUTED',
                'captureSha256': capture_sha, 'runtimeInputSha256': sha(raw), 'closureInputSha256': sha(closure_raw),
                'sqlSha256': sha(text.encode()), 'counts': counts, 'closureRelations': closure_relations,
                'verification': 'Every row/column value compared with original captured JSONB inside the seed transaction.',
                'sequenceValues': 'Only fresh identity progression from explicitly seeded reference IDs; no hosted values copied.'}
    if successor:
        manifest['retentionSuccessor'] = successor
    return text, manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--capture', type=Path, required=True)
    parser.add_argument('--capture-sha256', required=True)
    parser.add_argument('--output-directory', type=Path, required=True)
    args = parser.parse_args()
    output = args.output_directory.resolve()
    require(output.is_dir() and not output.is_relative_to(ROOT), 'REFERENCE_OUTPUT_MUST_BE_PREPARED_OUTSIDE_REPO')
    text, manifest = build(args.capture, args.capture_sha256)
    for name, body in [('reference-seed.sql', text), ('reference-manifest.json', json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')]:
        path = output / name
        require(not path.exists(), 'REFERENCE_OUTPUT_ALREADY_EXISTS')
        path.write_text(body)
    print(json.dumps({'status': manifest['status'], 'counts': manifest['counts'], 'sqlSha256': manifest['sqlSha256']}))


if __name__ == '__main__':
    try:
        main()
    except (ValueError, KeyError) as error:
        print('REFERENCE_GENERATION_REFUSED: ' + str(error), file=sys.stderr)
        raise SystemExit(1) from None
