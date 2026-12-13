"""Exact reviewed SQL006/WI70 rehearsal on the fresh runner's owned PG17 stack.

This is a test harness, not a hosted migration or an alternative LAB snapshot.
Every source adaptation is closed over a pinned input and an exact occurrence
count. The only adaptations are transaction composition, target admission and
OID-dependent SQL006 seals; application DDL and business guards are unchanged.
"""
from __future__ import annotations

import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import stat
import sys
import tempfile
from urllib.parse import unquote, urlsplit

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
FRESH = ROOT / 'scripts/lab/fresh-install-20261211'
SQL006 = 'scripts/lab/application-submit-wrapper-retirement-20261213'
WI70 = 'scripts/lab/export-parts-20261213'
SOURCE = 'scripts/lab/fresh-install-20261211/source'
CAPTURE = 'scripts/bootstrap/capture-metadata.sql'
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
STATUS = 'ISOLATED_NATIVE_SQL006_WI70_REHEARSAL_PASS'
BASELINE_CAPTURE_SHA = 'c5ff2d86f01ac4ba24cacfb3bf11c0cf80535d53b94611935a91b37123e61a44'
PINS = {
    SOURCE + '/reviewed-source.json': 'b011ef9506d650e9ce7abcb76f69b908686d73b4439cee747a96769125b1f8fc',
    SOURCE + '/current-generation-manifest.json': 'd7e9051c93c6c124a38b102f717a9c8d9fec8a7f2313204658859e2b8a4a8acd',
    SOURCE + '/current-application.sql': '8c5acba8a49b482f8c40f9a9b1528e2870ff3bc914392a659d5442027f0ce2f2',
    CAPTURE: '1e4ae594882e3c9897dd2b8d1bc0e962ca5108261ca0b9008d9c05512c2fc29b',
    'scripts/lab/fresh-install-20261211/docker_psql.py': '8a7d77fd1c02e788c49b420fb6663be83bba65f20dd48c9f269d403f877e2052',
    'scripts/lab/fresh-install-20261211/supabase.lock': 'bc942f4db27701f1589ea399686e6d08cdd4e2372c955fe25d1e6408b82511e5',
    SQL006 + '/manifest.json': 'a86d10c0f3b1ed10407d7426436322ffc0995803480ebab0650375b88eeda36f',
    WI70 + '/manifest.json': '89acfa16dbb704f8bfee362f4056e662e527d5c0defa8d1a1257a517ab573a2b',
}
PARITY_FIELDS = ('sections', 'sequence_options_sha256', 'captured_view_definition_sha256',
                 'application_event_triggers_sha256', 'pre_request')
OBSERVATION_FIELDS = ('captured_at', 'transaction_read_only', 'normalized_sections')
LEGACY = ('rpc_submit_response', 'rpc_submit_response_with_capacity_v1',
          'rpc_read_response_submit_result', 'rpc_read_response_submit_result_with_capacity_v1')
PHASES = ('BASELINE', 'SQL006_FORWARD', 'SQL006_RESTORED', 'SQL006_FINAL',
          'WI70_FORWARD', 'WI70_MANUAL_ROLLBACK', 'WI70_SAVEPOINT_RESTORED', 'WI70_FINAL')
NEW_ARGUMENTS = {
    'data_export_part_document': 'a private.data_export_artifacts',
    'rpc_record_data_export_part': ('p_receipt_id uuid, p_attempt_id uuid, p_part_index integer, '
                                  'p_byte_length integer, p_sha256 text, p_continue boolean'),
}
SHAPE_DEFINITION = ("CHECK (array_ndims(part_sha256) = 1 AND array_lower(part_sha256, 1) = 1 "
    "AND cardinality(part_sha256) = ((byte_length - 1) / 8388608 + 1) "
    "AND array_position(part_sha256, NULL::text) IS NULL "
    "AND array_to_string(part_sha256, ','::text) ~ '^[a-f0-9]{64}(,[a-f0-9]{64})*$'::text "
    "AND uploaded_part_count >= 0 AND uploaded_part_count <= cardinality(part_sha256))")


class Refused(RuntimeError):
    pass


def require(condition, code):
    if not condition:
        raise Refused(code)


def sha(value):
    return hashlib.sha256(value).hexdigest()


def md5(value):
    return hashlib.md5(value.encode('utf-8')).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False)


def quote(value):
    return "'" + value.replace("'", "''") + "'"


def exact_replace(text, old, new, count=1):
    require(old and text.count(old) == count, 'WI70_NATIVE_UNKNOWN_TRANSFORM')
    return text.replace(old, new)


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def read_text(path):
    # Captured CR bytes are part of function definitions and their fingerprints.
    return Path(path).read_bytes().decode('utf-8')


def verified_inputs(root=ROOT):
    root = Path(root)
    for name, expected in PINS.items():
        require((root / name).is_file() and sha((root / name).read_bytes()) == expected,
                'WI70_NATIVE_PINNED_SOURCE_CHANGED')
    review = json.loads(read_text(root / SOURCE / 'reviewed-source.json'))
    require(review['captureSha256'] == BASELINE_CAPTURE_SHA,
            'WI70_NATIVE_BASELINE_CAPTURE_CHANGED')
    for name, expected in review['files'].items():
        require(Path(name).name == name and sha((root / SOURCE / name).read_bytes()) == expected,
                'WI70_NATIVE_BASELINE_MEMBER_CHANGED')
    packages, hashes = {}, {}
    for directory in (SQL006, WI70):
        manifest = json.loads(read_text(root / directory / 'manifest.json'))
        packages[directory] = manifest
        hashes[directory + '/manifest.json'] = PINS[directory + '/manifest.json']
        for name, expected in manifest['files'].items():
            require(Path(name).name == name and re.fullmatch('[a-f0-9]{64}', expected),
                    'WI70_NATIVE_PACKAGE_PATH_INVALID')
            require(sha((root / directory / name).read_bytes()) == expected,
                    'WI70_NATIVE_PACKAGE_MEMBER_CHANGED')
            hashes[directory + '/' + name] = expected
    require(len(packages[WI70]['changed']) == 14 and len(packages[WI70]['added']) == 2
            and packages[WI70]['projectionChanged'] is False
            and packages[WI70]['policyActivated'] is False
            and packages[WI70]['readinessAdvanced'] is False,
            'WI70_NATIVE_REVIEWED_SCOPE_CHANGED')
    return {'review': review, 'packages': packages, 'packageHashes': hashes,
            'manifest': json.loads(read_text(root / SOURCE / 'current-generation-manifest.json'))}


def normalize_capture(capture):
    result = copy.deepcopy(capture)
    for key in OBSERVATION_FIELDS:
        require(key in result, 'WI70_NATIVE_CAPTURE_SHAPE_CHANGED')
        del result[key]
    return result


def function_body(definition):
    matches = list(re.finditer(r'AS \$function\$([\s\S]*?)\$function\$', definition))
    require(len(matches) == 1, 'WI70_NATIVE_FUNCTION_BODY_AMBIGUOUS')
    return matches[0][1]


def definitions(text):
    result = {}
    for match in re.finditer(r'CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?AS \$function\$[\s\S]*?\$function\$', text):
        key = match[1]
        require(key not in result, 'WI70_NATIVE_FUNCTION_OVERLOAD_UNREVIEWED')
        result[key] = match[0] + '\n'
    return result


def replace_function(capture, name, definition):
    schema, function_name = name.split('.')
    targets = [r for r in capture['function_definitions'] if (r['schema'], r['name']) == (schema, function_name)]
    require(len(targets) == 1, 'WI70_NATIVE_FUNCTION_PREIMAGE_MISSING')
    old = targets[0]['definition']
    new = exact_replace(old, function_body(old), function_body(definition))
    targets[0]['definition'] = new
    for rows in (capture['function_inventory'], capture['catalog_sections']['function_inventory']):
        targets = [r for r in rows if (r['schema'], r['name']) == (schema, function_name)]
        require(len(targets) == 1, 'WI70_NATIVE_FUNCTION_METADATA_MISSING')
        targets[0].update(body_md5=md5(function_body(new)), body_chars=len(function_body(new)),
                          pinned_definition_md5=md5(new))


def add_function(capture, name, definition):
    schema, function_name = name.split('.')
    require(function_name in NEW_ARGUMENTS, 'WI70_NATIVE_NEW_FUNCTION_UNREVIEWED')
    args = NEW_ARGUMENTS[function_name]
    stable = 'STABLE ' if schema == 'private' else ''
    normalized = (f'CREATE OR REPLACE FUNCTION {name}({args})\n RETURNS jsonb\n LANGUAGE plpgsql\n'
                  f' {stable}SECURITY DEFINER\n SET search_path TO \'pg_catalog\'\n'
                  f'AS $function${function_body(definition)}$function$\n')
    # Schema privileges are retained from the same real baseline. The new
    # private helper is postgres-only, the public ACK is service-role-only.
    template = 'data_export_snapshot' if schema == 'private' else 'rpc_complete_data_export'
    before = next(r for r in capture['catalog_sections']['function_inventory'] if r['schema'] == schema and r['name'] == template)
    row = copy.deepcopy(before)
    row.update(name=function_name, identity_arguments=args, returns='jsonb', kind='f', language='plpgsql',
        owner='postgres', security_definer=True, volatility='s' if schema == 'private' else 'v', strict=False,
        parallel='u', leakproof=False, returns_set=False, cost=100, rows=0, settings=['search_path=pg_catalog'],
        acl='{postgres=X/postgres}' if schema == 'private' else '{postgres=X/postgres,service_role=X/postgres}',
        default_argument_count=0, pinned_arguments_md5=md5(args), body_md5=md5(function_body(normalized)),
        body_chars=len(function_body(normalized)), pinned_definition_md5=md5(normalized), support_function=None)
    for access in row['effective_access']:
        access['execute'] = schema == 'public' and access['role'] == 'service_role'
    for rows in (capture['function_inventory'], capture['catalog_sections']['function_inventory']):
        require(not any(r['schema'] == schema and r['name'] == function_name for r in rows),
                'WI70_NATIVE_NEW_FUNCTION_ALREADY_PRESENT')
        rows.append(copy.deepcopy(row))
        rows.sort(key=lambda r: (r['schema'], r['name'], r['identity_arguments']))
    capture['function_definitions'].append({'schema': schema, 'name': function_name,
        'identity_arguments': args, 'definition': normalized})
    capture['function_definitions'].sort(key=lambda r: (r['schema'], r['name'], r['identity_arguments']))


def expected_states(baseline, root=ROOT):
    """Project only reviewed DDL, never adopt observations from its execution."""
    root = Path(root)
    base = normalize_capture(baseline)
    sql006 = copy.deepcopy(base)
    for key in ('function_inventory', 'function_definitions'):
        sql006[key] = [r for r in sql006[key] if not (r['schema'] == 'public' and r['name'] in LEGACY)]
    sql006['catalog_sections']['function_inventory'] = [r for r in sql006['catalog_sections']['function_inventory']
        if not (r['schema'] == 'public' and r['name'] in LEGACY)]
    changed = definitions(read_text(root / SQL006 / 'forward.sql'))
    require(set(changed) == {'private.closure_erasure_program_digest_v5'}, 'WI70_NATIVE_SQL006_SCOPE_CHANGED')
    replace_function(sql006, 'private.closure_erasure_program_digest_v5', next(iter(changed.values())))
    candidate = copy.deepcopy(sql006)
    changed = definitions(read_text(root / WI70 / 'definitions.sql'))
    require(len(changed) == 16, 'WI70_NATIVE_WI70_FUNCTION_SCOPE_CHANGED')
    for name, definition in changed.items():
        if name.split('.')[1] in NEW_ARGUMENTS:
            add_function(candidate, name, definition)
        else:
            replace_function(candidate, name, definition)
    table = next(r for r in candidate['catalog_sections']['application_relations']
                 if r['schema'] == 'private' and r['name'] == 'data_export_artifacts')
    require(len(table['columns']) == 25 and table['dropped_column_positions'] == []
            and [r['position'] for r in table['columns']] == list(range(1, 26)),
            'WI70_NATIVE_EXPORT_ATTRIBUTE_BASELINE_CHANGED')
    common = {'acl': None, 'identity': '', 'generated': '', 'compression': ''}
    table['columns'].extend([
        dict(common, position=26, name='part_sha256', type='text[]', storage='x', not_null=True,
             collation='"default"', default_or_generated=None),
        dict(common, position=27, name='uploaded_part_count', type='integer', storage='p', not_null=True,
             collation=None, default_or_generated='0'),
        dict(common, position=28, name='worker_claim_id', type='uuid', storage='p', not_null=False,
             collation=None, default_or_generated=None),
    ])
    constraints = candidate['catalog_sections']['constraints']
    bound = next(r for r in constraints if r['schema'] == 'private' and r['relation'] == 'data_export_artifacts'
                 and r['name'] == 'data_export_artifacts_byte_length_check')
    require(bound['definition'] == 'CHECK (byte_length >= 1 AND byte_length <= 8388608)',
            'WI70_NATIVE_OLD_CONSTRAINT_CHANGED')
    bound['definition'] = 'CHECK (byte_length > 0)'
    constraints.append(dict(bound, name='export_artifact_parts_shape', definition=SHAPE_DEFINITION))
    constraints.sort(key=lambda r: (r['schema'], r['relation'], r['name']))
    manual = copy.deepcopy(sql006)
    table = next(r for r in manual['catalog_sections']['application_relations']
                 if r['schema'] == 'private' and r['name'] == 'data_export_artifacts')
    table['dropped_column_positions'] = [26, 27, 28]
    states = {'BASELINE': base, 'SQL006_AFTER': sql006, 'WI70_AFTER': candidate, 'WI70_MANUAL': manual}
    for name, count in (('BASELINE', 773), ('SQL006_AFTER', 769), ('WI70_AFTER', 771), ('WI70_MANUAL', 769)):
        rows = states[name]['catalog_sections']
        require(sum(r['schema'] in ('public', 'private', 'rls_private') for r in rows['function_inventory']) == count
                and len(rows['application_relations']) == 169, 'WI70_NATIVE_EXPECTED_FOOTPRINT_CHANGED')
    return states


def transaction_body(text):
    require(len(re.findall(r'^BEGIN;$', text, re.M)) == 1 and len(re.findall(r'^COMMIT;$', text, re.M)) == 1,
            'WI70_NATIVE_TRANSACTION_SHAPE_CHANGED')
    return re.sub(r'^COMMIT;\n?', '', re.sub(r'^BEGIN;\n', '', text, flags=re.M), flags=re.M)


def seal_guard(values, stage=None):
    value = (lambda key: quote(values[key])) if stage is None else (
        lambda key: f"(SELECT seal->>{quote(key)} FROM pg_temp.wi70_seals WHERE stage={quote(stage)})")
    return '\n'.join([
        ' IF private.closure_schema_digest_v5_139() IS DISTINCT FROM ' + value('schema_digest'),
        '  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM ' + value('erasure_digest'),
        '  OR private.closure_source_digest_v5() IS DISTINCT FROM ' + value('source_digest'),
        " THEN RAISE EXCEPTION 'SQL006_R10_DIGEST_DRIFT'; END IF;",
    ])


def adapt_sql006(text, manifest, direction):
    require(direction in ('forward', 'rollback'), 'WI70_NATIVE_DIRECTION_INVALID')
    require(sha(text.encode()) == manifest['files'][direction + '.sql'], 'WI70_NATIVE_ADAPT_SOURCE_CHANGED')
    environment = re.findall(r'DO \$environment\$ BEGIN[\s\S]*?END \$environment\$;', text)
    require(len(environment) == 1 and "project_ref='fvyqqudqvizjrxaflhex'" in environment[0]
            and "to_regclass('uskoci_lab.environment_marker') IS NULL" in environment[0],
            'WI70_NATIVE_UNKNOWN_TRANSFORM')
    result = exact_replace(transaction_body(text), environment[0],
        'DO $environment$ BEGIN PERFORM pg_temp.wi70_target(); END $environment$;')
    result = exact_replace(result, seal_guard(manifest['before']), seal_guard(None, 'BASELINE'))
    result = exact_replace(result, seal_guard(manifest['projected_after']), seal_guard(None, 'SQL006_AFTER'))
    pre, post = ('BASELINE', 'SQL006_AFTER') if direction == 'forward' else ('SQL006_AFTER', 'BASELINE')
    for label, stage in (('preflight', pre), ('postflight', post)):
        old = f'DO ${label}$ BEGIN\n'
        result = exact_replace(result, old, old + f' PERFORM pg_temp.wi70_assert_metadata({quote(stage)});\n')
    require('FROM uskoci_lab.environment_marker' not in result, 'WI70_NATIVE_UNKNOWN_HOSTED_GUARD')
    return result


def adapt_wi70(text, direction, expected_sha):
    require(direction in ('forward', 'rollback'), 'WI70_NATIVE_DIRECTION_INVALID')
    require(sha(text.encode()) == expected_sha, 'WI70_NATIVE_ADAPT_SOURCE_CHANGED')
    target = (" IF current_user<>'postgres' OR current_database()<>'postgres'\n"
        " OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1\n"
        " OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'\n"
        " AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN\n"
        " RAISE EXCEPTION 'LAB_EXPORT_PARTS_WRONG_TARGET'; END IF;\n")
    result = exact_replace(transaction_body(text), target, ' PERFORM pg_temp.wi70_target();\n', 2)
    phases = (('preflight', 'SQL006_AFTER'), ('postflight', 'WI70_AFTER')) if direction == 'forward' else (
        ('rollback_preflight', 'WI70_AFTER'), ('restored', 'WI70_MANUAL'))
    for label, stage in phases:
        old = f'DO ${label}$ BEGIN\n'
        result = exact_replace(result, old, old + f' PERFORM pg_temp.wi70_assert_metadata({quote(stage)});\n')
    require('FROM uskoci_lab.environment_marker' not in result, 'WI70_NATIVE_UNKNOWN_HOSTED_GUARD')
    return result


def capture_query(text):
    require(text.count('BEGIN TRANSACTION READ ONLY;') == text.count('\nROLLBACK;') == 1,
            'WI70_NATIVE_CAPTURE_TRANSACTION_CHANGED')
    result = text[text.index('WITH app_namespaces AS MATERIALIZED ('):text.rindex('\nROLLBACK;')].strip()
    require(result.endswith('AS r01_bootstrap_metadata;'), 'WI70_NATIVE_CAPTURE_QUERY_CHANGED')
    return result[:-1]


def build_sql(baseline_capture, inputs, root=ROOT):
    root = Path(root)
    states = expected_states(baseline_capture, root)
    sql006 = inputs['packages'][SQL006]
    pieces = {name: adapt_sql006(read_text(root / SQL006 / (name + '.sql')), sql006, name)
              for name in ('forward', 'rollback')}
    wi70 = {name: adapt_wi70(read_text(root / WI70 / (name + '.sql')), name,
                           inputs['packageHashes'][WI70 + '/' + name + '.sql'])
            for name in ('forward', 'rollback')}
    buckets = json.loads(read_text(root / SOURCE / 'storage-buckets.json'))
    after_buckets = copy.deepcopy(buckets)
    next(r for r in after_buckets if r['id'] == 'data-export-artifacts')['allowedMimeTypes'] = ['application/octet-stream']
    helper = read_text(HERE / 'session-helpers.sql')
    helper = exact_replace(helper, '__CAPTURE_QUERY__', capture_query(read_text(root / CAPTURE)))
    helper = exact_replace(helper, '__NORMALIZE_FIELDS__', ','.join(quote(k) for k in OBSERVATION_FIELDS))
    inserted = '\n'.join('INSERT INTO pg_temp.wi70_expected(stage,metadata,buckets) VALUES('
        + quote(stage) + ',' + quote(canonical(snapshot)) + '::jsonb,'
        + quote(canonical(after_buckets if stage == 'WI70_AFTER' else buckets)) + '::jsonb);'
        for stage, snapshot in states.items())
    preview = read_text(root / SQL006 / 'preview-digests.sql')
    query = preview[preview.index('WITH projected_proc AS ('):preview.rindex('\nROLLBACK;')].strip().removesuffix(';')
    require(query.endswith('AS preview'), 'WI70_NATIVE_PREVIEW_SHAPE_CHANGED')
    native_preview = ("INSERT INTO pg_temp.wi70_seals(stage,seal) SELECT 'SQL006_AFTER',"
        "jsonb_build_object('schema_digest',v->>'schema_digest','erasure_digest',v->>'erasure_digest',"
        "'source_digest',v->>'source_digest') FROM (" + query + ') p(v);\n')
    phase = lambda name: 'SELECT pg_temp.wi70_phase(' + quote(name) + ');\n'
    output = [
        '-- ISOLATED_NATIVE_REHEARSAL. Never run against a hosted project.\n',
        "BEGIN;\nSET LOCAL search_path=pg_catalog;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n",
        helper, inserted,
        "DO $start$ BEGIN PERFORM pg_temp.wi70_target(); PERFORM pg_temp.wi70_assert_metadata('BASELINE'); END $start$;\n",
        "LOCK TABLE private.data_export_artifacts,public.data_export_requests,private.closure_source_v5,"
        "private.closure_erasure_source_v5,private.closure_executions_v5 IN SHARE ROW EXCLUSIVE MODE;\n",
        "INSERT INTO pg_temp.wi70_seals VALUES('BASELINE',pg_temp.wi70_seal());\n", native_preview,
        phase('BASELINE'), pieces['forward'], phase('SQL006_FORWARD'), pieces['rollback'],
        # Its removed COMMIT normally resets this rollback-local setting.
        # Restore that boundary before any replay or candidate validation.
        'SET LOCAL check_function_bodies=on;\n',
        phase('SQL006_RESTORED'), pieces['forward'], phase('SQL006_FINAL'),
        "CREATE TEMP TABLE wi70_physical_before ON COMMIT DROP AS SELECT pg_temp.wi70_physical() AS value;\n",
        "SAVEPOINT wi70_exact_preimage;\n", wi70['forward'],
        "INSERT INTO pg_temp.wi70_seals VALUES('WI70_AFTER',pg_temp.wi70_seal());\n",
        phase('WI70_FORWARD'),
        # psql keeps this nonsecret seal through ROLLBACK TO SAVEPOINT. No PII,
        # credentials, payload or metadata body is put in a client variable.
        "SELECT seal::text AS wi70_forward_seal FROM pg_temp.wi70_seals WHERE stage='WI70_AFTER'\n\\gset\n",
        wi70['rollback'],
        "DO $manual$ BEGIN PERFORM pg_temp.wi70_manual_physical(); PERFORM pg_temp.wi70_assert_seal('SQL006_AFTER'); END $manual$;\n",
        phase('WI70_MANUAL_ROLLBACK'),
        "ROLLBACK TO SAVEPOINT wi70_exact_preimage;\n",
        "DO $physical$ BEGIN PERFORM pg_temp.wi70_assert_metadata('SQL006_AFTER');"
        " PERFORM pg_temp.wi70_assert_seal('SQL006_AFTER');"
        " IF pg_temp.wi70_physical() IS DISTINCT FROM (SELECT value FROM pg_temp.wi70_physical_before)"
        " THEN RAISE EXCEPTION 'WI70_NATIVE_PHYSICAL_RESTORE_MISMATCH'; END IF; END $physical$;\n",
        phase('WI70_SAVEPOINT_RESTORED'),
        "INSERT INTO pg_temp.wi70_seals VALUES('WI70_AFTER', :'wi70_forward_seal'::jsonb);\n",
        wi70['forward'],
        "DO $final$ BEGIN PERFORM pg_temp.wi70_assert_metadata('WI70_AFTER');"
        " PERFORM pg_temp.wi70_assert_seal('WI70_AFTER'); END $final$;\n",
        phase('WI70_FINAL'), 'COMMIT;\n',
    ]
    return '\n'.join(output), states


def assert_owned_runner(runner):
    """Real Docker identity is rechecked independently, then by every psql call."""
    require(re.fullmatch('[a-f0-9]{40}', runner.source_sha or '') is not None,
            'WI70_NATIVE_SOURCE_SHA_REQUIRED')
    runtime, owner = runner.runtime, runner.owner
    require(runtime and runtime.get('schemaVersion') == owner.get('schemaVersion') == 'USKOCI_ISOLATED_LOCAL_RUNTIME_V1'
            and runtime.get('sourceSha') == owner.get('sourceSha') == runner.source_sha
            and runtime.get('stackId') == owner.get('stackId') and owner.get('runtime') == 'docker',
            'WI70_NATIVE_OWN_STACK_REQUIRED')
    private = Path(runner.private).resolve()
    require(ROOT not in private.parents and private != ROOT
            and str(runner.psql) == str(private / 'psql'), 'WI70_NATIVE_PRIVATE_TRANSPORT_REQUIRED')
    path = private / 'docker-psql.json'
    require(path.is_file() and not path.is_symlink() and stat.S_IMODE(path.stat().st_mode) == 0o600,
            'WI70_NATIVE_PRIVATE_TRANSPORT_REQUIRED')
    config = json.loads(read_text(path))
    parsed = urlsplit(runtime.get('databaseUrl', ''))
    require(parsed.scheme in ('postgres', 'postgresql') and parsed.hostname in ('127.0.0.1', '::1', 'localhost')
            and parsed.port is not None and parsed.path == '/postgres' and not parsed.query and not parsed.fragment
            and unquote(parsed.username or '') == 'postgres' and bool(parsed.password),
            'WI70_NATIVE_HOSTED_TARGET_REFUSED')
    require(config.get('schemaVersion') == 'USKOCI_OWN_DOCKER_PSQL_V1'
            and config.get('sourceSha') == runner.source_sha and config.get('stackId') == owner['stackId']
            and config.get('containerId') == owner.get('databaseContainerId')
            and config.get('daemonId') == owner.get('dockerDaemonId')
            and config.get('image') == json.loads(read_text(FRESH / 'supabase.lock'))['services']['database']['resolved']['image']
            and config.get('externalHost') == parsed.hostname and config.get('externalPort') == parsed.port,
            'WI70_NATIVE_TRANSPORT_OWNER_MISMATCH')
    transport = load_module('wi70_owned_docker_transport', FRESH / 'docker_psql.py')
    return transport.inspect_owned(config)


def validate_baseline(baseline_capture, baseline_manifest, inputs):
    expected = inputs['manifest']
    require(all(baseline_manifest.get(k) == expected.get(k) for k in PARITY_FIELDS),
            'WI70_NATIVE_BASELINE_MANIFEST_MISMATCH')
    require(baseline_capture.get('unit') == 'R01_BOOTSTRAP_METADATA_ONLY'
            and baseline_capture.get('format_version') == 3
            and baseline_capture.get('server_version_num', 0) // 10000 == 17
            and baseline_capture.get('database_name') == 'postgres'
            and baseline_capture.get('transaction_read_only') == 'on',
            'WI70_NATIVE_BASELINE_CAPTURE_REQUIRED')
    # Rebuild from this exact observed capture as well. A caller cannot pair a
    # correct manifest with a different capture, add an unlisted object, swap a
    # full function body behind its metadata, or omit an application hook.
    bootstrap = str(ROOT / 'scripts/bootstrap')
    if bootstrap not in sys.path:
        sys.path.insert(0, bootstrap)
    generator = load_module('wi70_baseline_generator', Path(bootstrap) / 'generate.py')
    with tempfile.TemporaryDirectory(prefix='uskoci-wi70-baseline-') as directory:
        path = Path(directory) / 'capture.json'
        path.write_bytes(canonical({'data': baseline_capture}).encode('utf-8'))
        path.chmod(0o600)
        try:
            _, observed, _ = generator.build(path, sha(path.read_bytes()))
        except Exception as error:
            raise Refused('WI70_NATIVE_BASELINE_CAPTURE_REBUILD_REFUSED') from error
    require(all(observed.get(k) == expected.get(k) for k in PARITY_FIELDS),
            'WI70_NATIVE_BASELINE_CAPTURE_PARITY_MISMATCH')
    return True


def qualify_candidate(runner, baseline_capture, baseline_manifest):
    inputs = verified_inputs()
    validate_baseline(baseline_capture, baseline_manifest, inputs)
    ownership = assert_owned_runner(runner)
    sql, states = build_sql(baseline_capture, inputs)
    private_sql = Path(runner.private) / 'wi70-native-rehearsal.sql'
    private_sql.write_bytes(sql.encode('utf-8'))
    private_sql.chmod(0o600)
    try:
        stdout = runner.database('wi70-native-rehearsal', sql, bootstrap=True)
    except Exception:
        # The owned stack is disposable and cleanup removes private stdout.
        # Keep only a whitelist of nonsecret phase evidence, never arbitrary
        # command output, source, metadata bodies or application data.
        receipts = []
        path = Path(runner.private) / 'wi70-native-rehearsal.stdout'
        if path.is_file():
            for line in read_text(path).splitlines():
                try:
                    row = json.loads(line)
                    if (row.get('scope') == SCOPE and row.get('phase') in PHASES
                        and type(row.get('applicationFunctions')) is int
                        and type(row.get('applicationRelations')) is int
                        and isinstance(row.get('seals'), dict)
                        and set(row['seals']) == {'source_digest', 'erasure_digest', 'schema_digest'}
                        and all(isinstance(v, str) and re.fullmatch('[a-f0-9]{64}', v) for v in row['seals'].values())
                        and type(row.get('readiness')) is bool and type(row.get('bindingsUnbound')) is bool):
                        receipts.append({key: row[key] for key in ('phase', 'scope', 'applicationFunctions',
                            'applicationRelations', 'seals', 'readiness', 'bindingsUnbound')})
                except (ValueError, TypeError, AttributeError):
                    continue
        failure = {'status': 'ISOLATED_NATIVE_SQL_REHEARSAL_FAILED', 'scope': SCOPE,
            'sourceSha': runner.source_sha, 'rehearsalSqlSha256': sha(sql.encode()),
            'completedPhases': receipts, 'commitOutcome': 'UNCONFIRMED_NO_NATIVE_PASS', 'hostedDeployment': False}
        (Path(runner.proofs) / 'candidate-sql-rehearsal-failed.json').write_text(
            json.dumps(failure, ensure_ascii=False, indent=2) + '\n')
        raise
    phases = [json.loads(line) for line in stdout.splitlines() if line.strip()]
    require(tuple(row.get('phase') for row in phases) == PHASES, 'WI70_NATIVE_PHASE_RECEIPT_MISMATCH')
    expected_counts = (773, 769, 773, 769, 771, 769, 769, 771)
    require(all(row.get('applicationFunctions') == count and row.get('applicationRelations') == 169
                and row.get('readiness') is False and row.get('bindingsUnbound') is True
                and row.get('checkFunctionBodies') == 'on'
                and row.get('exportArtifacts') == row.get('exportRequests') == 0
                for row, count in zip(phases, expected_counts)), 'WI70_NATIVE_PHASE_CONTRACT_MISMATCH')
    require(phases[0]['seals'] == phases[2]['seals']
            and phases[1]['seals'] == phases[3]['seals'] == phases[5]['seals'] == phases[6]['seals']
            and phases[4]['seals'] == phases[7]['seals'], 'WI70_NATIVE_REPLAY_SEAL_MISMATCH')
    require(phases[3]['physicalSha256'] == phases[6]['physicalSha256']
            and phases[5]['droppedAttributePositions'] == [26, 27, 28]
            and phases[6]['droppedAttributePositions'] == [], 'WI70_NATIVE_PHYSICAL_RESTORE_UNCONFIRMED')
    # Independent connection after the sole COMMIT, through the same owned
    # transport; no temporary helper or optimistic transaction output suffices.
    final = runner.json_query('wi70-native-final-runtime', read_text(ROOT / SOURCE / 'current-runtime-readback.sql'))
    final_seals = {'schema_digest': final.get('schemaDigest'), 'erasure_digest': final.get('erasureDigest'),
                   'source_digest': final.get('sourceDigest')}
    require(final_seals == phases[-1]['seals'] and final.get('retentionAiSourceReady') is False
            and final.get('bindingsUnbound') is True, 'WI70_NATIVE_COMMITTED_READBACK_MISMATCH')
    proof = {'status': STATUS, 'scope': SCOPE, 'sourceSha': runner.source_sha,
        'packageHashes': inputs['packageHashes'],
        'baselineProvenance': {'captureSha256': BASELINE_CAPTURE_SHA,
            'manifestSha256': PINS[SOURCE + '/current-generation-manifest.json'],
            'schemaSqlSha256': PINS[SOURCE + '/current-application.sql']},
        'rehearsalSqlSha256': sha(sql.encode()), 'ownedDatabase': ownership,
        'expectedFunctionCount': 771, 'actualFunctionCount': phases[-1]['applicationFunctions'],
        'expectedRelationCount': 169, 'finalReadback': final, 'finalStorageBuckets': phases[-1]['buckets'],
        'phases': phases, 'localActualDigests': {row['phase']: row['seals'] for row in phases},
        'hostedProjectedDigests': {'sql006Before': inputs['packages'][SQL006]['before'],
                                  'sql006ProjectedAfter': inputs['packages'][SQL006]['projected_after']},
        'metadataParity': 'FULL_NORMALIZED_CAPTURE_AND_FUNCTION_DEFINITIONS_AT_EVERY_PHASE',
        'physicalRestore': 'EXACT_PG_ATTRIBUTE_AND_RELNATTS_AFTER_SAVEPOINT',
        'boundaries': {'hostedDeployment': False, 'labSnapshotUpdated': False, 'policyActivated': False,
                       'readinessAdvanced': False, 'businessRowsCopied': False, 'physicalDevice': False}}
    return proof
