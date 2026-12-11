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
    'work_taxonomy_aliases', 'work_taxonomy_relations', 'work_taxonomy_standard_coverage',
    'work_taxonomy_legacy_kind_map', 'work_taxonomy_service_meanings', 'work_taxonomy_service_scopes',
    'work_taxonomy_service_verbs', 'work_taxonomy_sentence_prefixes', 'work_taxonomy_risk_rules',
    'need_fact_registry', 'marketplace_config', 'location_market_configs', 'connection_policy_versions',
    'publication_policy_bundles', 'publication_policy_rule_refs', 'taxonomy_match_scope_control_v1',
    'work_taxonomy_binding_control_v1', 'work_taxonomy_review_outbox_control_v1',
    'rs_district_boundary', 'locality_boundaries_v1',
)
EXPECTED_COUNTS = {
    'work_taxonomy_categories': 369, 'work_taxonomy_category_modes': 392, 'work_taxonomy_control': 1,
    'work_taxonomy_aliases': 0, 'work_taxonomy_relations': 0, 'work_taxonomy_standard_coverage': 0,
    'work_taxonomy_legacy_kind_map': 0, 'work_taxonomy_service_meanings': 0, 'work_taxonomy_service_scopes': 0,
    'work_taxonomy_service_verbs': 0, 'work_taxonomy_sentence_prefixes': 0, 'work_taxonomy_risk_rules': 2,
    'need_fact_registry': 24, 'marketplace_config': 1, 'location_market_configs': 1,
    'connection_policy_versions': 1, 'publication_policy_bundles': 2, 'publication_policy_rule_refs': 21,
    'taxonomy_match_scope_control_v1': 1, 'work_taxonomy_binding_control_v1': 1,
    'work_taxonomy_review_outbox_control_v1': 1, 'rs_district_boundary': 25, 'locality_boundaries_v1': 0,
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


def build(capture, capture_sha, source=SOURCE):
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
    closure = json.loads(closure_raw)
    require(len(closure) == 15 and sum(len(row['relations']) for row in closure) == 129,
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
        '-- Current LAB reference data; executable only on an empty disposable local stack.',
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
    proof = {'status': 'FRESH_REFERENCE_PARITY_PASS', 'tables': counts, 'closureRelations': 129,
             'runtimeInputSha256': sha(raw), 'closureInputSha256': sha(closure_raw),
             'scope': 'CURRENT_REVIEWED_REFERENCES_LOCAL_ONLY_NO_PERSONAL_OR_BUDGET_STATE'}
    output += ['SELECT ' + quote(json.dumps(proof, ensure_ascii=False, separators=(',', ':'))) + '::jsonb;', 'COMMIT;']
    text = '\n\n'.join(output) + '\n'
    manifest = {'schemaVersion': 'USKOCI_CURRENT_REFERENCE_SEED_V1', 'status': 'GENERATED_NOT_EXECUTED',
                'captureSha256': capture_sha, 'runtimeInputSha256': sha(raw), 'closureInputSha256': sha(closure_raw),
                'sqlSha256': sha(text.encode()), 'counts': counts, 'closureRelations': 129,
                'verification': 'Every row/column value compared with original captured JSONB inside the seed transaction.',
                'sequenceValues': 'Only fresh identity progression from explicitly seeded reference IDs; no hosted values copied.'}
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
