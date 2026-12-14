#!/usr/bin/env python3
"""Wrap the exact native-qualified six-file successor for the observed LAB.

No network, database connection, source rewrite, policy or readiness admission.
The private hosted capture must first match the full qualified797 object map;
the existing projector supplies the independently derived812 expectation.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import zipfile

HERE = Path(__file__).resolve().parent
PACKAGE = HERE.parent
ROOT = HERE.parents[3]
sys.path.insert(0, str(ROOT / 'scripts/bootstrap'))
from generate import APP, canonical, digest, is_app_hook, stable_key
from function_sources import load_captured_functions

RUN = 49232904780
SOURCE = 'deb8939ea8dd3b775572206c6c7ed0efa90854b5'
ARCHIVE_SHA = '97f822d94d759656b4542a44b83781c3f0e624a8c26e1181eb5b8e0ab87e7a9b'
MIGRATION = 'r10_agreement_content_20261214'
NEW_COLUMNS = {
    'private.retention_jobs': ['agreement_id', 'group_id'],
    'public.agreement_execution': ['cancelled_at', 'cancelled_at_source'],
}
sha = lambda raw: hashlib.sha256(raw).hexdigest()
quote = lambda value: "'" + str(value).replace("'", "''") + "'"


def require(ok, code):
    if not ok:
        raise ValueError('AGREEMENT_HOSTED_' + code)


def jsonb_text(value):
    """PostgreSQL JSONB text for this integer-only catalog vocabulary.

    Before use, every complete original section must reproduce its server MD5.
    This keeps the generated guards small without dropping metadata fields.
    Floats are deliberately refused, not guessed or rounded.
    """
    if isinstance(value, dict):
        keys = sorted(value, key=lambda key: (len(key.encode('utf-8')), key.encode('utf-8')))
        return '{' + ', '.join(json.dumps(key, ensure_ascii=False) + ': ' + jsonb_text(value[key]) for key in keys) + '}'
    if isinstance(value, list):
        return '[' + ', '.join(jsonb_text(item) for item in value) + ']'
    require(value is None or isinstance(value, (str, bool, int)), 'UNREVIEWED_JSONB_SCALAR')
    return json.dumps(value, ensure_ascii=False, allow_nan=False)


def section_hashes(capture, verify_observed=False):
    result = {}
    for name, rows in capture['catalog_sections'].items():
        raw = jsonb_text(rows).encode('utf-8')
        md5 = hashlib.md5(raw).hexdigest()
        if verify_observed:
            require(capture['normalized_sections'][name] == {'row_count': len(rows), 'md5': md5},
                    'OBSERVED_SECTION_ENCODING_MISMATCH_' + name)
        result[name] = {'row_count': len(rows), 'sha256': sha(raw)}
    return result


def object_map(capture):
    sections = capture['catalog_sections']
    rows = {
        'application_relations': sections['application_relations'],
        'function_inventory': [r for r in sections['function_inventory'] if r['schema'] in APP],
        'constraints': [r for r in sections['constraints'] if r['schema'] in APP],
        'indexes': [r for r in sections['indexes'] if r['schema'] in APP],
        'policies': [r for r in sections['policies'] if r['schema'] in APP or r['schema'] == 'storage'],
        'triggers': [r for r in sections['triggers'] if is_app_hook(r)],
        'schemas': [r for r in sections['schemas'] if r['name'] in APP],
        'default_acl': [r for r in sections['default_acl'] if r['owner'] == 'postgres' and r['schema'] in APP],
    }
    result = {}
    for section, objects in rows.items():
        keyed = sorted((stable_key(section, row), row) for row in objects)
        require(len({key for key, _ in keyed}) == len(keyed), 'DUPLICATE_' + section)
        result[section] = {
            'row_count': len(keyed), 'sha256': digest([row for _, row in keyed]),
            'objects': [{'identity': key, 'sha256': digest(row)} for key, row in keyed],
        }
    return result


def check_provenance(capture, manifest, label):
    require(object_map(capture) == manifest['sections'], label + '_FULL_NATIVE_OBJECT_PARITY')
    require(digest(capture['sequences']) == manifest['sequence_options_sha256'], label + '_SEQUENCES')
    require(digest(capture['view_definitions']) == manifest['captured_view_definition_sha256'], label + '_VIEWS')
    events = [r for r in capture['event_triggers'] if any(r['function_signature'].startswith(s + '.') for s in APP)]
    require(digest(events) == manifest['application_event_triggers_sha256'], label + '_EVENT_TRIGGERS')
    settings = [r['setting'] for r in capture['catalog_sections']['safe_role_settings']
                if r['role'] == 'authenticator' and r['database'] is None and r['setting'].startswith('pgrst.db_pre_request=')]
    require(settings == [manifest['pre_request']], label + '_PRE_REQUEST')
    load_captured_functions(capture)


def source_inputs():
    path = PACKAGE / 'native-rehearsal/harness.py'
    spec = importlib.util.spec_from_file_location('agreement_hosted_native_source', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    inputs = module.verified_inputs()
    baseline = json.loads(inputs['sources']['candidate-object-provenance.json'].read_bytes())
    archive = PACKAGE / f'ci/run-{RUN}/original.zip'
    raw = archive.read_bytes()
    require(sha(raw) == ARCHIVE_SHA, 'ORIGINAL_NATIVE_ARCHIVE_CHANGED')
    with zipfile.ZipFile(archive) as z:
        require(z.testzip() is None and len(z.namelist()) == 46, 'NATIVE_ARCHIVE_INTEGRITY')
        read = lambda name: json.loads(z.read(name))
        qualification = read('qualification.json')
        final = read('candidate-object-provenance.json')
        receipt = read('candidate-sql-rehearsal.json')
        require(qualification['status'] == 'ISOLATED_AGREEMENT_CONTENT_CANDIDATE_SQL_HTTP_AUTH_PASS'
                and qualification['sourceSha'] == SOURCE
                and qualification['applicationCatalogAfterHttp'] == 'NORMALIZED_OBJECT_PARITY_PASS'
                and qualification['applicationCatalogAfterAuth'] == 'NORMALIZED_OBJECT_PARITY_PASS',
                'COMPLETE_NATIVE812_QUALIFICATION_REQUIRED')
        require(final['input_capture_sha256'] == qualification['captureSha256']
                and final['sql_sha256'] == qualification['sourceSqlSha256']
                and receipt['status'] == 'ISOLATED_NATIVE_AGREEMENT_CONTENT_REHEARSAL_PASS'
                and receipt['actualFunctionCount'] == 812, 'NATIVE812_LINEAGE')
        for name in module.ORDER:
            relative = 'scripts/lab/r10-agreement-content-20261214/' + name
            require(receipt['packageHashes'][relative] == inputs['packageHashes'][relative], 'QUALIFIED_SQL_CHANGED_' + name)
    return module, inputs, baseline, final


TARGET = """DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_REQUIRES_UNBOUND_SOURCE';END IF;
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state<>'CLOSED')
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp())
 OR EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE state='DISPATCHED')
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ACTIVE_PRIVACY_WORK';END IF;
END $target$;
"""
SETTINGS = "SET LOCAL search_path=pg_catalog;\nSET LOCAL timezone='UTC';\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n"
MEASURE = """jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),'bindingsUnbound',
 private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL
 AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL)"""


def capture_query():
    source = (ROOT / 'scripts/bootstrap/capture-metadata.sql').read_bytes().decode('utf-8')
    start = source.index('WITH app_namespaces')
    end_token = ') AS r01_bootstrap_metadata;'
    query = source[start:source.index(end_token, start) + len(end_token)]
    require(query.count(' AS r01_bootstrap_metadata;') == 1, 'CAPTURE_TRANSFORM')
    return query.replace(' AS r01_bootstrap_metadata;', ' INTO actual;')


def guard(capture, phase):
    checks = section_hashes(capture)
    extra = {name: sha(jsonb_text(capture[name]).encode('utf-8'))
             for name in ('function_definitions', 'sequences', 'view_definitions', 'event_triggers')}
    return ('DO $catalog$ DECLARE actual jsonb;observed jsonb;expected jsonb;entry record;BEGIN\n'
            + capture_query() + '\n'
            + "SELECT jsonb_object_agg(key,jsonb_build_object('row_count',jsonb_array_length(value),"
              "'sha256',encode(sha256(convert_to(value::text,'UTF8')),'hex'))) INTO observed "
              "FROM jsonb_each(actual->'catalog_sections');\n"
            + 'expected:=' + quote(canonical(checks)) + "::jsonb;\n"
            + "IF observed IS DISTINCT FROM expected THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_FULL_CATALOG_DRIFT' USING DETAIL="
            + quote(phase) + ";END IF;\n"
            + 'FOR entry IN SELECT * FROM jsonb_each_text(' + quote(canonical(extra)) + "::jsonb) LOOP\n"
            + " IF encode(sha256(convert_to((actual->entry.key)::text,'UTF8')),'hex') IS DISTINCT FROM entry.value"
              " THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXTRA_METADATA_DRIFT' USING DETAIL=entry.key;END IF;\n"
              "END LOOP;END $catalog$;\n")


def physical_query(remove_new=False):
    adjustment = "-CASE WHEN n.nspname||'.'||c.relname IN('private.retention_jobs','public.agreement_execution') THEN 2 ELSE 0 END" if remove_new else ''
    exclusion = " AND NOT(n.nspname||'.'||c.relname||'.'||a.attname=ANY(ARRAY['private.retention_jobs.agreement_id','private.retention_jobs.group_id','public.agreement_execution.cancelled_at','public.agreement_execution.cancelled_at_source']))" if remove_new else ''
    return ("SELECT coalesce(jsonb_agg(jsonb_build_object('relation',c.oid::regclass::text,"
            f"'relnatts',c.relnatts{adjustment},'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) "
            f"FROM pg_attribute a WHERE a.attrelid=c.oid{exclusion})) ORDER BY c.oid::regclass::text),'[]'::jsonb) "
            "FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace "
            "WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m')")


def engine_guard(setting, server_version_num):
    literal = 'NULL' if setting is None else quote(setting)
    return f"""DO $engine$ BEGIN
 IF current_setting('server_version_num')::integer<>{server_version_num}
 OR current_setting('composite_type_mismatch',true) IS DISTINCT FROM {literal}
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ENGINE_CHANGED';END IF;
END $engine$;
"""


def new_attribute_guard(setting):
    checks = """IF a.attoptions IS NULL OR cardinality(a.attoptions)<>1
 OR a.attoptions[1] !~ '^pg_attver=[1-9][0-9]{0,19}$'
 OR substring(a.attoptions[1] FROM 11)::numeric>18446744073709551615
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_NEW_ATTRIBUTE_VERSION_INVALID';END IF;
""" if setting == 'error' else """IF a.attoptions IS NOT NULL
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_UNEXPECTED_ATTRIBUTE_OPTIONS';END IF;
"""
    return """DO $new_attributes$ DECLARE a record;seen integer:=0;BEGIN
 FOR a IN SELECT att.* FROM pg_attribute att JOIN pg_class c ON c.oid=att.attrelid
 JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname||'.'||c.relname||'.'||att.attname=ANY(ARRAY[
 'private.retention_jobs.agreement_id','private.retention_jobs.group_id',
 'public.agreement_execution.cancelled_at','public.agreement_execution.cancelled_at_source']) LOOP
 seen:=seen+1;
 IF a.attisdropped OR a.attnum<=0 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_NEW_ATTRIBUTE_INVALID';END IF;
""" + checks + """ END LOOP;
 IF seen<>4 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_NEW_ATTRIBUTE_COUNT';END IF;
END $new_attributes$;
"""


def physical_after():
    # A single hosted installation does not replay ADD COLUMN. Every old raw
    # attribute field, including attoptions and the old physical slots, remains
    # byte-exact. New columns are checked separately, never normalized away.
    return """DO $physical$ DECLARE current_physical jsonb;current_seals jsonb;previous jsonb;k text;BEGIN
""" + physical_query(True).replace(' FROM pg_class c', ' INTO current_physical FROM pg_class c') + ";\n" + """IF current_physical IS DISTINCT FROM (SELECT physical FROM pg_temp.agreement_hosted_before)
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXISTING_PHYSICAL_ATTRIBUTE_CHANGED';END IF;
 SELECT seals INTO STRICT previous FROM pg_temp.agreement_hosted_before;
 current_seals:=""" + MEASURE + """;
 FOREACH k IN ARRAY ARRAY['schemaDigest','sourceDigest','erasureDigest','exportProjectionDigest'] LOOP
 IF current_seals->>k IS NULL OR current_seals->>k !~ '^[a-f0-9]{64}$'
 OR current_seals->>k IS NOT DISTINCT FROM previous->>k
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_LOCAL_SEAL_NOT_CHANGED' USING DETAIL=k;END IF;
 END LOOP;
END $physical$;
"""


def build(capture_path, expected_sha, engine_setting, output=HERE):
    raw = Path(capture_path).read_bytes()
    require(sha(raw) == expected_sha, 'CAPTURE_SHA')
    before = json.loads(raw)
    require(before.get('unit') == 'R01_BOOTSTRAP_METADATA_ONLY'
            and before.get('format_version') == 3 and before.get('transaction_read_only') == 'on'
            and before.get('database_name') == 'postgres' and before.get('server_version_num', 0) // 10000 == 17
            and before.get('normalization', {}).get('search_path') == 'pg_catalog', 'READ_ONLY_PG17_CAPTURE')
    require(engine_setting in ('ABSENT', 'error'), 'UNREVIEWED_COMPOSITE_SAFETY')
    engine_setting = None if engine_setting == 'ABSENT' else engine_setting
    section_hashes(before, verify_observed=True)
    module, inputs, baseline, final = source_inputs()
    check_provenance(before, baseline, 'BEFORE797')
    script = """const fs=require('fs');
const {sourceInputs}=require('./scripts/lab/r10-agreement-content-20261214/native-rehearsal/source-inputs.cjs');
const {projectExpectedCapture}=require('./scripts/lab/r10-agreement-content-20261214/native-rehearsal/catalog-projector.cjs');
const {review,provenance}=sourceInputs();
const delta=JSON.parse(fs.readFileSync('./scripts/lab/r10-agreement-content-20261214/native-rehearsal/expected-catalog-delta.json'));
process.stdout.write(JSON.stringify(projectExpectedCapture(JSON.parse(fs.readFileSync(0,'utf8')),delta,review,provenance)));"""
    result = subprocess.run(['node', '-e', script], input=raw, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, cwd=ROOT, check=False)
    require(result.returncode == 0, 'EXISTING_CATALOG_PROJECTOR_REJECTED')
    after = json.loads(result.stdout)
    check_provenance(after, final, 'AFTER812')
    target = TARGET + engine_guard(engine_setting, before['server_version_num'])
    before_guard, after_guard = guard(before, 'QUALIFIED797'), guard(after, 'AGREEMENT812')
    report = f"SELECT jsonb_build_object('status','AGREEMENT_HOSTED_812_READBACK_PASS','routines',812,'relations',170,'nativeRunId',{RUN},'policyActivated',false)||{MEASURE} AS agreement_hosted_readback;\n"
    ledger_absent = f"DO $ledger$ BEGIN IF EXISTS(SELECT 1 FROM supabase_migrations.schema_migrations WHERE name={quote(MIGRATION)}) THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ALREADY_APPLIED';END IF;END $ledger$;\n"
    ledger_present = f"DO $ledger$ BEGIN IF (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name={quote(MIGRATION)})<>1 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXACT_LEDGER_REQUIRED';END IF;END $ledger$;\n"
    source_sql = ''.join(inputs['sql'][name] + '\n' for name in module.ORDER)
    physical_before = 'CREATE TEMP TABLE agreement_hosted_before ON COMMIT DROP AS SELECT (' + physical_query() + f') physical,{MEASURE} seals;\n'
    forward = ('BEGIN;\n' + SETTINGS + target + ledger_absent
        + 'LOCK TABLE private.retention_jobs,private.retention_storage_actions,public.agreement_execution IN ACCESS EXCLUSIVE MODE;\n'
        + before_guard + physical_before + source_sql + target + after_guard + new_attribute_guard(engine_setting) + physical_after() + report
        + "NOTIFY pgrst,'reload schema';\nCOMMIT;\n")
    files = {
        'preflight.sql': 'BEGIN READ ONLY;\n' + SETTINGS + target + ledger_absent + before_guard
            + f"SELECT jsonb_build_object('status','AGREEMENT_HOSTED_797_PREFLIGHT_PASS')||{MEASURE};\nROLLBACK;\n",
        'forward.review.sql': forward,
        'readback.sql': 'BEGIN READ ONLY;\n' + SETTINGS + target + ledger_present + after_guard
            + new_attribute_guard(engine_setting) + report + 'ROLLBACK;\n',
    }
    require(len(forward.encode('utf-8')) < 1_000_000, 'MIGRATION_PAYLOAD_LIMIT')
    output = Path(output)
    output.mkdir(parents=True, exist_ok=True)
    for name, value in files.items():
        (output / name).write_bytes(value.encode('utf-8'))
    manifest = {
        'schemaVersion': 'USKOCI_AGREEMENT_HOSTED_UPGRADE_V1', 'status': 'PREPARED_NOT_APPLIED',
        'projectRef': 'fvyqqudqvizjrxaflhex', 'migrationName': MIGRATION,
        'hostedBeforeCaptureSha256': expected_sha, 'hostedBeforeCapturedAt': before['captured_at'],
        'beforeRoutineCount': 797, 'afterRoutineCount': 812, 'relationCount': 170,
        'nativeRunId': RUN, 'nativeSourceSha': SOURCE, 'originalNativeZipSha256': ARCHIVE_SHA,
        'beforeFullNativeObjectParity': True, 'afterProjectedFullNativeObjectParity': True,
        'fullCatalogFieldsRetained': True, 'sectionEncodingMatchesObservedServerMd5': True,
        'sourceFiles': {name: inputs['packageHashes']['scripts/lab/r10-agreement-content-20261214/' + name] for name in module.ORDER},
        'sourceBodiesRewritten': False, 'nativeOidDependentSealsCopied': False,
        'observedEngine': {'serverVersionNum': before['server_version_num'], 'compositeTypeMismatch': engine_setting},
        'requiresExactOldPhysicalAttributePreservation': True, 'requiresValidNewAttributeOptions': True,
        'sourceAttestationWritten': False, 'policyWritten': False, 'readinessAdvanced': False,
        'beforeSections': section_hashes(before), 'expectedAfterSections': section_hashes(after),
        'forwardBytes': len(forward.encode('utf-8')),
        'files': {name: sha(value.encode('utf-8')) for name, value in files.items()},
        'builderSha256': sha(Path(__file__).read_bytes()),
        'rollback': 'Any failed guard aborts the single transaction. Exact post-COMMIT rollback requires the independently preserved preimage/backup; no destructive reverse is auto-executed.',
        'limits': ['Installed source is not policy activation or hosted HTTP/device qualification.',
                   'Historical cancellation backfill retains exact native-qualified trigger effects; cancelled Agreements are excluded from periodic expiry.'],
    }
    (output / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    return manifest


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--capture', required=True, type=Path)
    parser.add_argument('--capture-sha256', required=True)
    parser.add_argument('--composite-type-mismatch', required=True, choices=('ABSENT', 'error'))
    parser.add_argument('--output', type=Path, default=HERE)
    args = parser.parse_args()
    result = build(args.capture, args.capture_sha256, args.composite_type_mismatch, args.output)
    print(json.dumps({'status': result['status'], 'forwardBytes': result['forwardBytes'], 'files': result['files']}))
