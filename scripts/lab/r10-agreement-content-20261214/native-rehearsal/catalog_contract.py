"""Exact reviewed797-to812 catalog boundary for the owned native replay.

The first native postimage is admitted against this source-derived object
contract. It becomes the reference for exact SAVEPOINT restoration/replay and
the independent post-COMMIT capture. It is not a precomputed PGlite postimage.
"""
from __future__ import annotations

import hashlib
import json
import re


class Refused(RuntimeError):
    pass


def require(condition, code):
    if not condition:
        raise Refused('R10_AGREEMENT_NATIVE_' + code)


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True,
                      separators=(',', ':'), allow_nan=False)


def sha(value):
    return hashlib.sha256(canonical(value).encode('utf-8')).hexdigest()


def key(section, row):
    if section in ('function_inventory', 'function_definitions'):
        return row['schema'] + '.' + row['name'] + '(' + row['identity_arguments'] + ')'
    if section in ('constraints', 'indexes', 'policies', 'triggers'):
        return row['schema'] + '.' + row['relation'] + '.' + row['name']
    return row['schema'] + '.' + row['name']


def rows_by_key(section, rows):
    require(isinstance(rows, list), 'CATALOG_SECTION_ARRAY_REQUIRED')
    result = {key(section, row): row for row in rows}
    require(len(result) == len(rows), 'DUPLICATE_CATALOG_IDENTITY')
    return result


def routine_name(row):
    return row['schema'] + '.' + row['name']


def bodies(sources):
    found = {}
    pattern = re.compile(r'\bCREATE\s+OR\s+REPLACE\s+FUNCTION\s+("?[\w]+"?)\.("?[\w]+"?)\s*\(', re.I)
    for filename, text in sources.items():
        starts = list(pattern.finditer(text))
        for i, match in enumerate(starts):
            end = starts[i + 1].start() if i + 1 < len(starts) else len(text)
            statement = text[match.start():end]
            opening = re.search(r'\bAS\s+(\$[A-Za-z0-9_]*\$)', statement, re.I)
            require(opening is not None, 'REVIEWED_DOLLAR_BODY_REQUIRED')
            marker = opening.group(1)
            finish = statement.find(marker, opening.end())
            require(finish >= 0, 'REVIEWED_DOLLAR_BODY_UNCLOSED')
            name = match.group(1).strip('"') + '.' + match.group(2).strip('"')
            require(name not in found, 'DUPLICATE_REVIEWED_FUNCTION')
            body = statement[opening.end():finish]
            found[name] = {'body': body, 'header': statement[:opening.start()], 'file': filename}
    return found


def source_body(definition):
    opening = re.search(r'\bAS\s+(\$[A-Za-z0-9_]*\$)', definition, re.I)
    require(opening is not None, 'NATIVE_DOLLAR_BODY_REQUIRED')
    finish = definition.find(opening.group(1), opening.end())
    require(finish >= 0, 'NATIVE_DOLLAR_BODY_UNCLOSED')
    return definition[opening.end():finish]


CHANGED_CONSTRAINTS = frozenset((
    'private.retention_jobs.retention_jobs_dataset_check',
    'private.retention_jobs.retention_jobs_subject_check',
    'private.retention_jobs.retention_jobs_attempt_number_check',
    'private.retention_jobs.retention_jobs_mutation_certificate_check',
    'private.retention_storage_actions.retention_storage_actions_bucket_check',
))
ADDED_CONSTRAINTS = frozenset((
    'private.retention_jobs.retention_jobs_account_agreement_key',
    'private.retention_jobs.retention_jobs_account_group_key',
    'public.agreement_execution.agreement_execution_cancelled_clock_check',
))
ADDED_INDEXES = frozenset((
    'private.retention_jobs.retention_jobs_account_agreement_key',
    'private.retention_jobs.retention_jobs_account_group_key',
    'public.agreement_execution.agreement_execution_retention_completed_idx',
))
ADDED_TRIGGERS = frozenset((
    'public.agreement_execution.agreement_execution_cancelled_clock_v1',
))
ADDED_COLUMNS = {
    'private.retention_jobs': (('agreement_id', 'uuid'), ('group_id', 'uuid')),
    'public.agreement_execution': (('cancelled_at', 'timestamp with time zone'),
                                   ('cancelled_at_source', 'text')),
}
BODY_METADATA = frozenset(('body_md5', 'body_chars', 'pinned_definition_md5'))
APP = frozenset(('public', 'private', 'rls_private'))


def same_without(left, right, ignored):
    return ({k: v for k, v in left.items() if k not in ignored}
            == {k: v for k, v in right.items() if k not in ignored})


def differences(section, before, after):
    left, right = rows_by_key(section, before), rows_by_key(section, after)
    return left, right, set(right) - set(left), set(left) - set(right), {
        identity for identity in set(left) & set(right) if left[identity] != right[identity]}


def admit_columns(identity, before, after):
    require(same_without(before, after, {'columns'}), 'RELATION_METADATA_OUTSIDE_COLUMNS_CHANGED')
    original = before['columns']
    require(after['columns'][:len(original)] == original, 'EXISTING_COLUMN_CHANGED')
    added = after['columns'][len(original):]
    expected = ADDED_COLUMNS[identity]
    require(len(added) == len(expected), 'ADDED_COLUMN_COUNT_CHANGED')
    positions = [row['position'] for row in original] + before.get('dropped_column_positions', [])
    position = max(positions, default=0)
    for offset, (row, (name, kind)) in enumerate(zip(added, expected), 1):
        require(row['name'] == name and row['type'] == kind and row['position'] == position + offset,
                'ADDED_COLUMN_IDENTITY_OR_POSITION_CHANGED')
        require(row['not_null'] is False and row['identity'] == row['generated'] == ''
                and row['acl'] is None and row['default_or_generated'] is None
                and row['compression'] == '', 'ADDED_COLUMN_AUTHORITY_OR_DEFAULT_CHANGED')
        if kind == 'text':
            require(row['storage'] == 'x' and row['collation'] in ('"default"', 'pg_catalog."default"'),
                    'ADDED_TEXT_COLUMN_STORAGE_CHANGED')
        else:
            require(row['storage'] == 'p' and row['collation'] is None,
                    'ADDED_FIXED_COLUMN_STORAGE_CHANGED')


def reviewed_settings(header):
    # Preserve the reviewed SET order and quoted GUC spelling. capture-metadata
    # stores p.proconfig directly, without sorting or discarding TimeZone.
    pattern = re.compile(r'\bSET\s+(?:"([^"]+)"|([A-Za-z_][A-Za-z0-9_]*))\s+TO\s+'
                         r"'((?:[^']|'')*)'", re.I)
    rows = list(pattern.finditer(header))
    require(len(rows) == len(re.findall(r'\bSET\b', header, re.I)),
            'REVIEWED_FUNCTION_SETTING_SYNTAX_CHANGED')
    settings = [(row.group(1) or row.group(2).lower()) + '=' + row.group(3).replace("''", "'")
                for row in rows]
    require(settings in (['search_path=pg_catalog'],
                         ['search_path=pg_catalog', 'TimeZone=UTC']),
            'REVIEWED_FUNCTION_SETTING_SET_CHANGED')
    return settings


def admit_functions(before, after, review, sources):
    left, right, added, removed, changed = differences('function_inventory', before, after)
    require(not removed, 'APPLICATION_FUNCTION_REMOVED')
    expected_added = {signature.split('(', 1)[0] for signature in review['newSignatures']}
    expected_changed = set(review['modifiedFunctions'])
    require(len(expected_added) == 15 and len(expected_changed) == 27
            and not expected_added & expected_changed, 'REVIEWED_FUNCTION_SET_REQUIRED')
    require(len(added) == 15 and {routine_name(right[k]) for k in added} == expected_added
            and len(changed) == 27 and {routine_name(right[k]) for k in changed} == expected_changed,
            'EXACT_FIFTEEN_ADDED_TWENTY_SEVEN_CHANGED_REQUIRED')
    source = bodies(sources)
    require(set(source) == expected_added | expected_changed, 'EXACT_REVIEWED_FUNCTION_SOURCES_REQUIRED')
    for identity in changed:
        require(same_without(left[identity], right[identity], BODY_METADATA),
                'REPLACED_FUNCTION_AUTHORITY_OR_SIGNATURE_CHANGED')
    for identity in added | changed:
        row = right[identity]
        reviewed = source[routine_name(row)]
        body = reviewed['body']
        require(row['kind'] == 'f' and row['owner'] == 'postgres'
                and row['body_md5'] == hashlib.md5(body.encode('utf-8')).hexdigest()
                and row['body_chars'] == len(body), 'NATIVE_FUNCTION_BODY_DIFFERS_FROM_REVIEWED_SQL')
        if identity in added:
            header = reviewed['header']
            language = re.search(r'\bLANGUAGE\s+(\w+)', header, re.I)
            require(language is not None and row['language'].lower() == language.group(1).lower(),
                    'NEW_FUNCTION_LANGUAGE_CHANGED')
            require(row['security_definer'] is True and re.search(r'\bSECURITY\s+DEFINER\b', header, re.I)
                    and row['settings'] == reviewed_settings(header)
                    and row['acl'] == '{postgres=X/postgres}'
                    and row['leakproof'] is False and row['parallel'] == 'u'
                    and row['support_function'] is None
                    and all(item['execute'] is False for item in row['effective_access']),
                    'NEW_FUNCTION_AUTHORITY_CHANGED')
            volatility = 'i' if re.search(r'\bIMMUTABLE\b', header, re.I) else 's' if re.search(r'\bSTABLE\b', header, re.I) else 'v'
            require(row['volatility'] == volatility, 'NEW_FUNCTION_VOLATILITY_CHANGED')
    return left, right, added, changed, source


def normalize_capture(capture):
    result = json.loads(json.dumps(capture, ensure_ascii=False, allow_nan=False))
    for name in ('captured_at', 'transaction_read_only', 'normalized_sections'):
        result.pop(name, None)
    return result


def admit_forward(before, after, review, sources):
    before, after = normalize_capture(before), normalize_capture(after)
    require(set(before) == set(after)
            and same_without(before, after, {'catalog_sections', 'function_inventory', 'function_definitions'}),
            'UNREVIEWED_TOP_LEVEL_CAPTURE_CHANGE')
    left, right = before['catalog_sections'], after['catalog_sections']
    require(set(left) == set(right), 'CATALOG_SECTION_SET_CHANGED')
    allowed_sections = {'function_inventory', 'application_relations', 'constraints', 'indexes', 'triggers'}
    require(all(left[name] == right[name] for name in set(left) - allowed_sections),
            'UNREVIEWED_CATALOG_SECTION_CHANGED')
    require(before['function_inventory'] == left['function_inventory']
            and after['function_inventory'] == right['function_inventory'],
            'FUNCTION_INVENTORY_MIRROR_CHANGED')
    require(sum(row['schema'] in APP for row in left['function_inventory']) == 797
            and sum(row['schema'] in APP for row in right['function_inventory']) == 812
            and len(left['application_relations']) == len(right['application_relations']) == 170,
            'APPLICATION_CENSUS_CHANGED')

    require(sum(row['schema'] in APP and row['kind'] == 'f' for row in left['function_inventory']) == 796
            and sum(row['schema'] in APP and row['kind'] == 'p' for row in left['function_inventory']) == 1
            and sum(row['schema'] in APP and row['kind'] == 'f' for row in right['function_inventory']) == 811
            and sum(row['schema'] in APP and row['kind'] == 'p' for row in right['function_inventory']) == 1,
            'FUNCTION_AND_PROCEDURE_CENSUS_CHANGED')

    lf, rf, added_functions, changed_functions, source = admit_functions(
        left['function_inventory'], right['function_inventory'], review, sources)
    ld, rd, added_defs, removed_defs, changed_defs = differences(
        'function_definitions', before['function_definitions'], after['function_definitions'])
    require(not removed_defs and added_defs == added_functions and changed_defs == changed_functions,
            'FULL_DEFINITION_CHANGE_SET_MISMATCH')
    for identity in added_defs | changed_defs:
        definition = rd[identity]['definition']
        require(source_body(definition) == source[routine_name(rd[identity])]['body']
                and hashlib.md5(definition.encode('utf-8')).hexdigest() == rf[identity]['pinned_definition_md5'],
                'CANONICAL_DEFINITION_BODY_MISMATCH')

    lr, rr, added_relations, removed_relations, changed_relations = differences(
        'application_relations', left['application_relations'], right['application_relations'])
    require(not added_relations and not removed_relations and changed_relations == set(ADDED_COLUMNS),
            'EXACT_TWO_RELATIONS_REQUIRED')
    for identity in changed_relations:
        admit_columns(identity, lr[identity], rr[identity])

    lc, rc, added_constraints, removed_constraints, changed_constraints = differences(
        'constraints', left['constraints'], right['constraints'])
    require(added_constraints == ADDED_CONSTRAINTS and not removed_constraints
            and changed_constraints == CHANGED_CONSTRAINTS, 'CONSTRAINT_CHANGE_SET_MISMATCH')
    for identity in changed_constraints:
        require(same_without(lc[identity], rc[identity], {'definition'}),
                'EXISTING_CONSTRAINT_AUTHORITY_CHANGED')
    for identity in added_constraints:
        row = rc[identity]
        require(row['validated'] is True and row['deferrable'] is False
                and row['initially_deferred'] is False
                and row['kind'] == ('c' if identity.startswith('public.') else 'u'),
                'NEW_CONSTRAINT_STATE_CHANGED')
    li, ri, added_indexes, removed_indexes, changed_indexes = differences(
        'indexes', left['indexes'], right['indexes'])
    require(added_indexes == ADDED_INDEXES and not removed_indexes and not changed_indexes,
            'INDEX_CHANGE_SET_MISMATCH')
    for identity in added_indexes:
        row = ri[identity]
        require(row['valid'] is True and row['ready'] is True and row['live'] is True
                and row['is_primary'] is False and row['is_exclusion'] is False
                and row['is_unique'] == identity.startswith('private.'), 'NEW_INDEX_STATE_CHANGED')
    lt, rt, added_triggers, removed_triggers, changed_triggers = differences(
        'triggers', left['triggers'], right['triggers'])
    require(added_triggers == ADDED_TRIGGERS and not removed_triggers and not changed_triggers,
            'TRIGGER_CHANGE_SET_MISMATCH')
    trigger = rt[next(iter(ADDED_TRIGGERS))]
    require(trigger['enabled'] == 'O' and trigger['deferrable'] is False
            and trigger['initially_deferred'] is False
            and trigger['function_signature'] == 'private.agreement_execution_cancelled_clock_v1()',
            'NEW_TRIGGER_AUTHORITY_CHANGED')
    return {
        'status': 'FIRST_NATIVE_POSTIMAGE_ADMITTED_AGAINST_EXACT_REVIEWED_OBJECT_AND_BODY_SET',
        'beforeSha256': sha(before), 'afterSha256': sha(after),
        'applicationRoutinesBefore': 797, 'applicationRoutinesAfter': 812,
        'applicationFunctionsBefore': 796, 'applicationFunctionsAfter': 811,
        'applicationProceduresBefore': 1, 'applicationProceduresAfter': 1,
        'applicationRelations': 170, 'unchangedApplicationRoutines': 770,
        'unchangedApplicationFunctions': 769, 'unchangedApplicationProcedures': 1,
        'sourceBodiesVerified': len(source),
        'changedFunctions': sorted(changed_functions), 'addedFunctions': sorted(added_functions),
        'changedRelations': sorted(changed_relations), 'changedConstraints': sorted(changed_constraints),
        'addedConstraints': sorted(added_constraints), 'addedIndexes': sorted(added_indexes),
        'addedTriggers': sorted(added_triggers),
        'unchangedOutsideDeclaredCatalogAndDefinitionChanges': True,
        'authority': 'REVIEWED_SQL_BYTES_AND_FULL_NATIVE_DELTA_NOT_A_PRECOMPUTED_PGLITE_POSTIMAGE',
    }


def main():
    # This process is called inside the same owned namespace while the Node
    # transaction is still open. A refusal happens before the only COMMIT.
    import sys
    request = json.load(sys.stdin)
    require(isinstance(request, dict)
            and set(request) == {'before', 'after', 'review', 'sources'},
            'CONTRACT_INPUT_SHAPE_CHANGED')
    result = admit_forward(request['before'], request['after'],
                           request['review'], request['sources'])
    sys.stdout.write(canonical(result) + '\n')


if __name__ == '__main__':
    main()
