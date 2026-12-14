#!/usr/bin/env python3
"""Prepare a single exact LAB812 ->850 transaction from actual native evidence.

No network or database operation is performed. The final native850 run and its
separate clean850 installation must already have succeeded. Original ZIP bytes,
GitHub run/artifact metadata, every ZIP member and the independently derived
catalog delta remain pinned inputs. No policy or source attestation is installed.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import io
import json
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import zipfile

HERE = Path(__file__).resolve().parent
PACKAGE = HERE.parent
ROOT = HERE.parents[3]
PARENT_PATH = ROOT / 'scripts/lab/r10-agreement-content-20261214/hosted-upgrade/build.py'
PARENT_GIT = '05cea3bd1e4f492e31864814b20fa8fd5658ab12'
MIGRATION = 'r10_operational_retention_20261214'
PROJECT = 'fvyqqudqvizjrxaflhex'
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
QUALIFIED = 'ISOLATED_OPERATIONAL_RETENTION_850_CLEAN_INSTALL_SQL_HTTP_AUTH_CONFIG_PASS'
PARITY_FIELDS = ['sections', 'sequence_options_sha256', 'captured_view_definition_sha256',
                 'application_event_triggers_sha256', 'pre_request']
PARITY_SCOPE = 'EXACT_APPLICATION_OBJECTS_AND_APPLICATION_AUTH_STORAGE_HOOKS_NOT_HOSTED_OPERATIONAL_ROLES'
PHASE_NAMES = ['OPERATIONAL_BASELINE812', 'OPERATIONAL_FORWARD850',
               'OPERATIONAL_SAVEPOINT_RESTORED812', 'OPERATIONAL_FINAL850']
CENSUS = dict(applicationRoutines=850, applicationFunctions=849, applicationProcedures=1,
              applicationRelations=170, applicationTables=160)
BASE_BINDINGS = ['private.closure_binding_v5()', 'private.closure_erasure_binding_v5()',
                 'private.data_export_policy_binding()', 'private.retention_execution_binding()',
                 'private.retention_need_binding()', 'private.retention_legal_consent_binding()',
                 'private.retention_agreement_binding()']
EXTRA_BINDINGS = ['private.retention_upload_binding()', 'private.retention_core_binding()',
                 "private.retention_operational_binding('TECHNICAL_LOGS_30D')",
                 "private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D')",
                 "private.retention_operational_binding('SECURITY_LOGS_90D')"]
sha = lambda raw: hashlib.sha256(raw).hexdigest()
git_blob = lambda raw: hashlib.sha1(('blob ' + str(len(raw)) + '\0').encode() + raw).hexdigest()


def require(ok, code):
    if not ok:
        raise ValueError('OPERATIONAL_HOSTED_' + code)


def load_parent():
    raw = PARENT_PATH.read_bytes()
    require(git_blob(raw) == PARENT_GIT, 'REVIEWED_PARENT_HELPERS_CHANGED')
    spec = importlib.util.spec_from_file_location('operational_hosted_parent', PARENT_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


parent = load_parent()
jsonb_text = parent.jsonb_text
section_hashes = parent.section_hashes
object_map = parent.object_map
check_provenance = parent.check_provenance
guard = parent.guard
capture_query = parent.capture_query
engine_guard = parent.engine_guard
canonical = parent.canonical
digest = parent.digest
quote = parent.quote


def checked_sha(value, label):
    require(isinstance(value, str) and re.fullmatch('[a-f0-9]{64}', value), label)
    return value


def safe_member(name):
    require(isinstance(name, str) and name and '\\' not in name
            and not re.search(r'[\x00-\x1f\x7f]', name), 'NATIVE_MEMBER_NAME')
    p = PurePosixPath(name)
    require(not p.is_absolute() and str(p) == name
            and all(part not in ('', '.', '..') for part in name.split('/')), 'NATIVE_MEMBER_PATH')


def read_native_archive(archive_path, lineage_path, lineage_sha):
    lineage_raw = Path(lineage_path).read_bytes()
    require(sha(lineage_raw) == checked_sha(lineage_sha, 'LINEAGE_SHA_FORMAT'), 'NATIVE_LINEAGE_SHA')
    lineage = json.loads(lineage_raw)
    require(lineage.get('schemaVersion') == 'USKOCI_OPERATIONAL_HOSTED_NATIVE_LINEAGE_V1',
            'NATIVE_LINEAGE_SCHEMA')
    run, artifact = lineage['run'], lineage['artifact']
    require(type(run.get('id')) is int and run['id'] > 0
            and run.get('status') == 'completed' and run.get('conclusion') == 'success'
            and run.get('workflow_id') == 450437101
            and run.get('path') == '.github/workflows/uskoci-fresh-qualification.yml'
            and run.get('repository', {}).get('full_name') == 'uskocibusiness-boop/USKOCI-EAN'
            and re.fullmatch('[a-f0-9]{40}', run.get('head_sha', '')), 'ACTUAL_SUCCESSFUL_NATIVE_RUN')
    require(type(artifact.get('id')) is int and artifact['id'] > 0
            and artifact.get('workflow_run', {}).get('id') == run['id']
            and artifact['workflow_run'].get('head_sha') == run['head_sha']
            and artifact.get('expired') is False
            and isinstance(artifact.get('digest'), str)
            and re.fullmatch('sha256:[a-f0-9]{64}', artifact['digest']), 'ACTUAL_NATIVE_ARTIFACT_IDENTITY')
    raw = Path(archive_path).read_bytes()
    require(type(artifact.get('size_in_bytes')) is int and artifact['size_in_bytes'] == len(raw)
            and artifact['digest'] == 'sha256:' + sha(raw), 'NATIVE_ZIP_BYTES_AND_SHA')
    members = {}
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        entries = archive.infolist()
        require(len(entries) == len({item.filename for item in entries}), 'UNIQUE_NATIVE_ZIP_MEMBERS')
        for item in entries:
            safe_member(item.filename)
            require(not item.is_dir() and not (item.flag_bits & 1)
                    and stat.S_IFMT(item.external_attr >> 16) in (0, stat.S_IFREG),
                    'NATIVE_REGULAR_ZIP_MEMBER')
            members[item.filename] = archive.read(item)
        # Reading every member above verifies every CRC without extracting any path.
    index = lineage.get('members')
    require(isinstance(index, list) and len(index) == len(members), 'COMPLETE_NATIVE_MEMBER_INVENTORY')
    seen = set()
    for item in index:
        require(isinstance(item, dict) and set(item) == {'path', 'bytes', 'sha256'},
                'NATIVE_MEMBER_INVENTORY_SHAPE')
        name = item['path']; safe_member(name)
        require(name in members and name not in seen and type(item['bytes']) is int
                and item['bytes'] == len(members[name]) and item['sha256'] == sha(members[name]),
                'NATIVE_MEMBER_EXACT_BYTES')
        seen.add(name)
    require(seen == set(members), 'ALL_NATIVE_MEMBERS_AUTHENTICATED')
    prefixes = [p for p in ('', 'proofs/') if p + 'qualification.json' in members]
    require(len(prefixes) == 1, 'ONE_ORIGINAL_NATIVE_PROOF_ROOT')
    prefix = prefixes[0]
    def read(name):
        require(prefix + name in members, 'MISSING_NATIVE_PROOF_' + name.replace('.', '_').replace('/', '_'))
        return members[prefix + name]
    return {'lineage': lineage, 'lineageSha256': lineage_sha, 'zipSha256': sha(raw),
            'zipBytes': len(raw), 'memberCount': len(members), 'prefix': prefix, 'read': read}

def validate_native(archive, projected):
    read = archive['read']
    doc = lambda name: json.loads(read(name))
    q = doc('qualification.json')
    clean = doc('clean-install-parity.json')
    final = doc('candidate-object-provenance.json')
    installed = doc('clean-installed-object-provenance.json')
    phase = doc('operational-native-phases.json')
    receipt = doc('candidate-sql-rehearsal.json')
    delta = doc('operational-expected-catalog-delta.json')
    postcommit = doc('candidate-post-commit-parity.json')
    source = archive['lineage']['run']['head_sha']
    require(q.get('status') == QUALIFIED and q.get('sourceSha') == source
            and q.get('scenario') == 'operational-retention-candidate' and q.get('scope') == SCOPE,
            'ACTUAL_COMPLETE_NATIVE850_QUALIFICATION')
    require(all(q.get(k) == v and clean.get(k) == v for k, v in CENSUS.items()), 'EXACT_NATIVE850_CENSUS')
    require(clean.get('schemaVersion') == 'USKOCI_OPERATIONAL_CLEAN_INSTALL_PARITY_V1'
            and clean.get('status') == 'CLEAN_INSTALL_FULL_OBJECT_PARITY_PASS'
            and clean.get('scope') == SCOPE and clean.get('sourceSha') == source,
            'ACTUAL_SEPARATE_CLEAN_INSTALL_REQUIRED')
    hashes = {
        'cleanInstallParitySha256': 'clean-install-parity.json',
        'candidateProvenanceSha256': 'candidate-object-provenance.json',
        'cleanProvenanceSha256': 'clean-installed-object-provenance.json',
        'nativePhasesSha256': 'operational-native-phases.json',
        'nativeReceiptSha256': 'candidate-sql-rehearsal.json',
        'independentCatalogDeltaSha256': 'operational-expected-catalog-delta.json',
    }
    for field, name in hashes.items():
        require(q.get(field) == sha(read(name)), 'NATIVE_QUALIFICATION_HASH_' + field)
    application_sha = sha(read('isolated-candidate-application.sql'))
    require(q.get('sourceSqlSha256') == final.get('sql_sha256')
            == clean.get('executedApplicationSqlSha256') == application_sha,
            'EXACT_NATIVE_EXECUTED850_SQL')
    require(q.get('candidateCaptureSha256') == q.get('captureSha256')
            == final.get('input_capture_sha256') == clean['derivation']['captureSha256']
            and q.get('cleanCaptureSha256') == installed.get('input_capture_sha256')
            == clean['clean']['captureSha256'], 'ORIGINAL_DERIVATION_AND_CLEAN_CAPTURE_LINEAGE')
    require(clean['derivation']['provenanceSha256'] == q['candidateProvenanceSha256']
            and clean['clean']['provenanceSha256'] == q['cleanProvenanceSha256'],
            'ORIGINAL_DERIVATION_AND_CLEAN_PROVENANCE_LINEAGE')
    require(clean['derivation']['stackId'] != clean['clean']['stackId']
            and clean['derivation']['containerId'] != clean['clean']['containerId']
            and q.get('derivationStackId') == clean['derivation']['stackId']
            and q.get('stackId') == clean['clean']['stackId'], 'ACTUAL_DISTINCT_CLEAN_STACK')
    for stack in (clean['derivation'], clean['clean']):
        require(all(isinstance(stack.get(k), str) and stack[k] for k in ('stackId', 'containerId', 'daemonId')),
                'ACTUAL_STACK_IDENTITY')
        require(stack['runtimeReadback'].get('retentionAiSourceReady') is False
                and stack['runtimeReadback'].get('bindingsUnbound') is True, 'CLOSED_NATIVE_STACK_SOURCE')
    require(clean.get('firstStackCleanup') == {
        'status': 'OWN_ISOLATED_STACK_DESTROYED', 'sourceSha': source,
        'stackId': clean['derivation']['stackId']}, 'FIRST_NATIVE_STACK_CLEANED')
    require(doc('cleanup.json') == {
        'status': 'OWN_ISOLATED_STACK_DESTROYED', 'sourceSha': source,
        'stackId': clean['clean']['stackId']}, 'FINAL_NATIVE_STACK_CLEANED')
    comparison = clean.get('parity', {})
    require(comparison.get('status') == 'PASS' and comparison.get('compared') == PARITY_FIELDS
            and comparison.get('scope') == PARITY_SCOPE and comparison.get('differences') == [],
            'CLEAN_FULL_OBJECT_PARITY')
    require(all(final[field] == installed[field] for field in PARITY_FIELDS), 'ORIGINAL_CLEAN_OBJECTS_EQUAL')
    require(clean.get('historicalSqlFilesApplied') == 0
            and clean.get('executedOnlyFinalApplicationAndReferences') is True
            and clean.get('cleanSourceReady') is False and clean.get('cleanBindingsUnbound') is True
            and q.get('freshInstall') == 'FINAL_CONSOLIDATED850_AND_CANONICAL_REFERENCE_ONLY_ON_SEPARATE_EMPTY_OWNED_STACK',
            'CLEAN_INSTALL_ONLY_FINAL_SQL')
    for field, name in [('referenceSqlSha256', 'isolated-candidate-reference.sql'),
                        ('referenceManifestSha256', 'candidate-reference-manifest.json'),
                        ('bucketsSha256', 'candidate-buckets.json'),
                        ('cleanPlatformBeforeSha256', 'platform-before.json')]:
        require(clean.get(field) == sha(read(name)), 'CLEAN_ORIGINAL_INPUT_HASH_' + field)
    platform = doc('platform-before.json')
    require(platform.get('applicationRoutines') == platform.get('applicationRelations') == 0,
            'CLEAN_STACK_ORIGINALLY_EMPTY')
    require(not doc('candidate-generation-coverage.json').get('publication_risks', {}).get('blocking', True),
            'CLEAN_INSTALL_SOURCE_COVERAGE')
    require(q.get('packageHashes') == receipt.get('packageHashes') == phase.get('packageHashes')
            == projected['packageHashes'], 'ALL_QUALIFIED_SOURCE_BYTES_UNCHANGED')
    require(phase.get('schemaVersion') == 'USKOCI_OPERATIONAL_NATIVE_REHEARSAL_V1'
            and phase.get('status') == 'PASS' and phase.get('scope') == SCOPE
            and phase.get('sourceSha') == source and phase.get('committed') is True
            and phase.get('preCommitFullCatalogChecks') is True
            and phase.get('savepointPreimageRestored') is True and phase.get('hostedCalls') == 0,
            'ACTUAL_NATIVE_COMMITTED_FOUR_PHASES')
    require(receipt.get('schemaVersion') == 'USKOCI_OPERATIONAL_NATIVE_RECEIPT_V1'
            and receipt.get('status') == 'ISOLATED_NATIVE_OPERATIONAL_RETENTION_REHEARSAL_PASS'
            and receipt.get('sourceSha') == source and receipt.get('scope') == SCOPE
            and receipt.get('expectedFunctionCount') == receipt.get('actualFunctionCount') == 850
            and receipt.get('expectedRelationCount') == receipt.get('actualRelationCount') == 170,
            'ACTUAL_NATIVE_RECEIPT')
    phases = phase.get('phases', [])
    require([p.get('phase') for p in phases] == PHASE_NAMES
            and [p.get('applicationRoutines') for p in phases] == [812, 850, 812, 850]
            and receipt.get('phases') == phases, 'NATIVE_PHASE_IDENTITY')
    for p, count in zip(phases, [812, 850, 812, 850]):
        require(p.get('applicationFunctions') == count - 1 and p.get('applicationProcedures') == 1
                and p.get('applicationRelations') == 170 and p.get('applicationTables') == 160
                and p.get('readiness') is False and p.get('bindingsUnbound') is True
                and p.get('bindingsChecked') == BASE_BINDINGS + (EXTRA_BINDINGS if count == 850 else [])
                and p.get('checkFunctionBodies') == 'on' and p.get('compositeTypeMismatch') == 'error',
                'NATIVE_PHASE_EXACT_CENSUS_BINDINGS_ENGINE')
    require(postcommit.get('status') == 'PASS' and postcommit.get('scope') == SCOPE
            and postcommit.get('sourceSha') == source
            and postcommit.get('authority') == 'INDEPENDENT_REVIEWED_DELTA_THEN_FULL_POST_COMMIT_NATIVE_CAPTURE'
            and postcommit.get('changedTopLevelKeys') == []
            and postcommit.get('expectedSha256') == postcommit.get('actualSha256')
            == phase.get('expectedPostimageSha256') == phases[1]['metadataSha256'] == phases[3]['metadataSha256'],
            'ACTUAL_INDEPENDENT_POSTCOMMIT_PARITY')
    physical = phase.get('physicalReplay', {})
    require(receipt.get('physicalReplay') == physical and physical.get('status') == 'PASS'
            and physical.get('scope') == 'TWO_REVIEWED_NEW_COLUMNS_RESERVED_PG_ATTVER_ONLY'
            and physical.get('rawSavepointExact') is True and physical.get('rawForwardReplayExact') is False
            and physical.get('original812AttributesOtherwiseExact') is True
            and physical.get('allOther850AttributesExact') is True
            and physical['rawHashes']['baseline812'] == physical['rawHashes']['restored812']
            == phases[0]['physicalSha256'] == phases[2]['physicalSha256']
            and physical['rawHashes']['forward850'] == phases[1]['physicalSha256']
            and physical['rawHashes']['replay850'] == phases[3]['physicalSha256']
            and physical['normalizedHashes']['forward850'] == physical['normalizedHashes']['replay850'],
            'ACTUAL_BOUNDED_NATIVE_PHYSICAL_REPLAY')
    require(q.get('qualified812Preimage') == receipt.get('qualifiedBaseline')
            == phase.get('baselineQualification') == projected['baselineQualification'],
            'EXACT_QUALIFIED812_PREIMAGE')
    require(delta.get('sourceSha') == source and phase.get('independentDeltaSha256') == sha(read('operational-expected-catalog-delta.json')),
            'ORIGINAL_INDEPENDENT_DELTA')
    expected_semantics = dict(unfinished=10, agreementCore=8, operational=9, total=27)
    require(q.get('semanticTests') == receipt.get('semanticTests') == expected_semantics
            and q.get('historical812BusinessCasesRerun') == receipt.get('historical812BusinessCasesRerun') == 0,
            'ACTUAL_SUCCESSOR_SEMANTICS')
    config = doc('operational-configuration.json')
    require(q.get('configuration', {}).get('status') == config.get('status') == 'PASS_SCOPED_NATIVE_850_CONFIGURATION'
            and config.get('sourceSha') == source and config.get('scope') == 'SCOPED_NATIVE_850_CONFIGURATION_ROLLBACK_ONLY'
            and config.get('boundaries', {}).get('allFixtureWritesRolledBack') is True
            and len(config.get('cases', [])) == q['configuration'].get('businessCases') == 4
            and len(config.get('negativeControls', [])) == q['configuration'].get('negativeControls') == 19
            and q['configuration'].get('allFixtureWritesRolledBack') is True
            and q['configuration'].get('sourceContractSha256') == sha(read('operational-configuration-source-contract.json')),
            'ACTUAL_ROLLED_BACK_CONFIGURATION')
    http, auth = doc('http/local-http-lifecycle.json'), doc('http/local-http-auth.json')
    require(http.get('status') == 'ISOLATED_LOCAL_AUTH_STORAGE_MEDIA_EXPORT_CLOSURE_PASS'
            and auth.get('status') == 'ISOLATED_LOCAL_EMAIL_AUTH_CLIENT_LIFECYCLE_PASS'
            and http.get('sourceSha') == auth.get('sourceSha') == source
            and http.get('stackId') == auth.get('stackId') == clean['clean']['stackId']
            and len(http.get('steps', [])) == q.get('httpSteps')
            and len(auth.get('steps', [])) == q.get('authSteps'), 'ACTUAL_CLEAN_HTTP_AUTH')
    require(q.get('applicationCatalogAfterHttp') == q.get('applicationCatalogAfterAuth')
            == 'NORMALIZED_OBJECT_PARITY_PASS', 'CLEAN_HTTP_AUTH_CATALOG_RESTORED')
    for field in ('runtimeReadback', 'runtimeReadbackAfterHttp', 'runtimeReadbackAfterAuth'):
        require(q.get(field, {}).get('retentionAiSourceReady') is False, 'NO_NATIVE_SOURCE_ACTIVATION')
    for field in ('runtimeReadbackAfterHttp', 'runtimeReadbackAfterAuth'):
        require(all(q[field].get(k) == q['runtimeReadback'].get(k)
                    for k in ('schemaDigest', 'sourceDigest', 'erasureDigest')), 'ORIGINAL_NATIVE_SOURCE_RESTORED')
    require(q.get('limits', {}).get('hostedDeployment') is False, 'NATIVE_IS_NOT_HOSTED_DEPLOYMENT')
    return dict(qualification=q, clean=clean, final=final, installed=installed, phase=phase,
                receipt=receipt, delta=delta, postcommit=postcommit)

SETTINGS = ("SET LOCAL search_path=pg_catalog;\nSET LOCAL timezone='UTC';\n"
            "SET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n")


def binding_expression(after):
    return ' AND '.join(call + ' IS NULL' for call in BASE_BINDINGS + (EXTRA_BINDINGS if after else []))


def measure(after):
    return """jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),'sourceAttestations',(SELECT count(*) FROM private.closure_source_v5),
 'erasureAttestations',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'bindingsUnbound',""" + binding_expression(after) + ",'bindingsChecked'," + str(12 if after else 7) + ")"


def target(after):
    return """DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
 WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR NOT (""" + binding_expression(after) + """)
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_REQUIRES_UNBOUND_UNATTESTED_SOURCE';END IF;
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state<>'CLOSED')
 OR EXISTS(SELECT 1 FROM private.account_closure_requests WHERE state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp())
 OR EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE state='DISPATCHED')
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_ACTIVE_PRIVACY_WORK';END IF;
END $target$;
"""


def physical_query(project_old=False):
    count = "-CASE WHEN n.nspname||'.'||c.relname='private.retention_jobs' THEN 2 ELSE 0 END" if project_old else ''
    image = """CASE WHEN n.nspname||'.'||c.relname IN('public.marketplace_responses','public.marketplace_response_versions')
 AND a.attname='price_rsd' THEN to_jsonb(a)||jsonb_build_object('attnotnull',true) ELSE to_jsonb(a) END""" if project_old else 'to_jsonb(a)'
    exclude = """ AND NOT(n.nspname||'.'||c.relname='private.retention_jobs'
 AND a.attname=ANY(ARRAY['media_relation','media_asset_id']))""" if project_old else ''
    return ("SELECT coalesce(jsonb_agg(jsonb_build_object('relation',c.oid::regclass::text,"
            f"'relnatts',c.relnatts{count},'attributes',(SELECT jsonb_agg({image} ORDER BY a.attnum) "
            f"FROM pg_attribute a WHERE a.attrelid=c.oid{exclude})) ORDER BY c.oid::regclass::text),'[]'::jsonb) "
            "FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace "
            "WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m')")


def physical_after():
    # No hosted replay or attribute-version normalization. The two new columns
    # are checked separately. Only the two reviewed NOT NULL changes are
    # projected back, after proving their exact before/after booleans.
    return """DO $physical$ DECLARE actual jsonb;previous jsonb;relation text;old_price jsonb;
 current_price boolean;previous_seals jsonb;current_seals jsonb;k text;BEGIN
 SELECT physical,seals INTO STRICT previous,previous_seals FROM pg_temp.operational_hosted_before;
 FOREACH relation IN ARRAY ARRAY['public.marketplace_responses','public.marketplace_response_versions'] LOOP
  SELECT a INTO STRICT old_price FROM jsonb_array_elements(previous) r,
   LATERAL jsonb_array_elements(r->'attributes') a WHERE r->>'relation'=relation AND a->>'attname'='price_rsd';
  SELECT attnotnull INTO STRICT current_price FROM pg_attribute
   WHERE attrelid=relation::regclass AND attname='price_rsd' AND NOT attisdropped;
  IF old_price->'attnotnull' IS DISTINCT FROM 'true'::jsonb OR current_price IS DISTINCT FROM false
  THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_EXACT_PRICE_NULLABILITY_REQUIRED';END IF;
 END LOOP;
""" + physical_query(True).replace(' FROM pg_class c', ' INTO actual FROM pg_class c') + """;

 IF actual IS DISTINCT FROM previous
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_EXISTING_PHYSICAL_ATTRIBUTE_CHANGED';END IF;
 current_seals:=""" + measure(True) + """;
 FOREACH k IN ARRAY ARRAY['schemaDigest','sourceDigest','erasureDigest','exportProjectionDigest'] LOOP
  IF current_seals->>k IS NULL OR current_seals->>k !~ '^[a-f0-9]{64}$'
   OR current_seals->>k IS NOT DISTINCT FROM previous_seals->>k
  THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_LOCAL_SEAL_NOT_CHANGED' USING DETAIL=k;END IF;
 END LOOP;
END $physical$;
"""


def new_attribute_guard(setting, before):
    relations = {row['schema'] + '.' + row['name']: row
                 for row in before['catalog_sections']['application_relations']}
    columns = relations['private.retention_jobs']['columns']
    require(not any(c['name'] in ('media_relation', 'media_asset_id') for c in columns),
            'NEW_MEDIA_COLUMNS_ABSENT_IN812')
    last = max(c['position'] for c in columns)
    require(type(last) is int and last > 0, 'ORIGINAL_RETENTION_COLUMN_POSITIONS')
    for name in ('public.marketplace_responses', 'public.marketplace_response_versions'):
        price = [c for c in relations[name]['columns'] if c['name'] == 'price_rsd']
        require(len(price) == 1 and price[0]['not_null'] is True, 'ORIGINAL_PRICE_NOT_NULL')
    options = """IF a.attoptions IS NULL OR cardinality(a.attoptions)<>1
 OR a.attoptions[1] !~ '^pg_attver=[1-9][0-9]{0,19}$'
 OR substring(a.attoptions[1] FROM 11)::numeric>18446744073709551615
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_NEW_ATTRIBUTE_VERSION_INVALID';END IF;
""" if setting == 'error' else """IF a.attoptions IS NOT NULL
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_UNEXPECTED_NEW_ATTRIBUTE_OPTIONS';END IF;
"""
    return """DO $new_attributes$ DECLARE a record;seen integer:=0;BEGIN
 FOR a IN SELECT att.*,wanted.type_oid,wanted.position FROM pg_attribute att
 JOIN (VALUES ('media_relation','25',""" + str(last + 1) + """),('media_asset_id','2950',""" + str(last + 2) + """))
 wanted(name,type_oid,position) ON wanted.name=att.attname
 WHERE att.attrelid='private.retention_jobs'::regclass LOOP
  seen:=seen+1;
  IF a.attisdropped OR a.attnum<>a.position OR a.atttypid::text<>a.type_oid
   OR a.attnotnull OR a.atthasdef OR a.atthasmissing OR a.attidentity<>'' OR a.attgenerated<>''
  THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_NEW_ATTRIBUTE_INVALID';END IF;
""" + options + """ END LOOP;
 IF seen<>2 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_NEW_ATTRIBUTE_COUNT';END IF;
END $new_attributes$;
"""


PROJECTOR = """const fs=require('node:fs');
const {sourceInputs}=require('./scripts/lab/r10-operational-retention-20261214/native-rehearsal/source-inputs.cjs');
const {projectExpectedCapture}=require('./scripts/lab/r10-operational-retention-20261214/native-rehearsal/catalog-projector.cjs');
const input=sourceInputs(),request=JSON.parse(fs.readFileSync(0,'utf8'));
const after=projectExpectedCapture(request.capture,request.delta,input);
process.stdout.write(JSON.stringify({after,baseline:input.frozen812.provenance,
 baselineQualification:{sourceSha:input.frozen812.sourceSha,runId:input.frozen812.runId,sqlSha256:input.frozen812.sqlSha256,
  provenanceSha256:input.frozen812.provenanceSha256,qualificationSha256:input.frozen812.qualificationSha256},
 packageHashes:input.packageHashes,ORDER:input.ORDER,
 sourceSha256:Object.fromEntries(input.ORDER.map(p=>[p,input.sources[p].sha256]))}));"""

def build(capture_path, expected_sha, engine_setting, native_zip, native_lineage, native_lineage_sha, output=HERE):
    raw = Path(capture_path).read_bytes()
    require(sha(raw) == checked_sha(expected_sha, 'CAPTURE_SHA_FORMAT'), 'PRIVATE_HOSTED_CAPTURE_SHA')
    before = json.loads(raw)
    require(before.get('unit') == 'R01_BOOTSTRAP_METADATA_ONLY' and before.get('format_version') == 3
            and before.get('transaction_read_only') == 'on' and before.get('database_name') == 'postgres'
            and before.get('server_version_num', 0) // 10000 == 17
            and before.get('normalization', {}).get('search_path') == 'pg_catalog', 'READ_ONLY_HOSTED_PG17_CAPTURE')
    require(engine_setting in ('ABSENT', 'error'), 'OBSERVED_COMPOSITE_SETTING_REQUIRED')
    engine_setting = None if engine_setting == 'ABSENT' else engine_setting
    section_hashes(before, verify_observed=True)
    archive = read_native_archive(native_zip, native_lineage, native_lineage_sha)
    delta = json.loads(archive['read']('operational-expected-catalog-delta.json'))
    request = json.dumps({'capture': before, 'delta': delta}, ensure_ascii=False).encode('utf-8')
    result = subprocess.run(['node', '-e', PROJECTOR], input=request, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, cwd=ROOT, check=False)
    require(result.returncode == 0, 'EXISTING_OPERATIONAL_CATALOG_PROJECTOR_REJECTED')
    projected = json.loads(result.stdout)
    native = validate_native(archive, projected)
    after = projected['after']
    check_provenance(before, projected['baseline'], 'HOSTED_BEFORE812')
    check_provenance(after, native['final'], 'HOSTED_AFTER850')
    check_provenance(after, native['installed'], 'HOSTED_AFTER_MATCHES_ACTUAL_CLEAN850')
    require(len([r for r in before['catalog_sections']['function_inventory'] if r['schema'] in parent.APP]) == 812
            and len([r for r in after['catalog_sections']['function_inventory'] if r['schema'] in parent.APP]) == 850
            and len(before['catalog_sections']['application_relations']) == len(after['catalog_sections']['application_relations']) == 170,
            'EXACT_HOSTED_SUCCESSOR_CENSUS')
    require(len(projected['ORDER']) == len(set(projected['ORDER'])) == 18
            and set(projected['sourceSha256']) == set(projected['ORDER']), 'EXACT_EIGHTEEN_SOURCE_FILES')
    sources = []
    for relative in projected['ORDER']:
        safe_member(relative)
        source = (ROOT / relative).read_bytes()
        require(sha(source) == projected['sourceSha256'][relative]
                == projected['packageHashes'][relative], 'QUALIFIED_SOURCE_BYTES_CHANGED')
        sources.append(source.decode('utf-8') + '\n')
    source_sql = ''.join(sources)
    run_id = archive['lineage']['run']['id']
    source_sha = archive['lineage']['run']['head_sha']
    engine = engine_guard(engine_setting, before['server_version_num'])
    before_target, after_target = target(False) + engine, target(True) + engine
    before_guard, after_guard = guard(before, 'QUALIFIED812'), guard(after, 'OPERATIONAL850')
    attributes = new_attribute_guard(engine_setting, before)
    report = ("SELECT jsonb_build_object('status','OPERATIONAL_HOSTED_850_READBACK_PASS',"
        "'routines',(SELECT count(*) FROM pg_proc WHERE pronamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace)),"
        "'relations',(SELECT count(*) FROM pg_class WHERE relnamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace) AND relkind IN('r','p','v','m','S','f')),"
        "'nativeRunId'," + str(run_id) + ",'nativeSourceSha'," + quote(source_sha)
        + ",'policyActivated',false,'physicalSha256',encode(sha256(convert_to(("
        + physical_query() + ")::text,'UTF8')),'hex'))||" + measure(True) + " AS operational_hosted_readback;\n")
    ledger_absent = ("DO $ledger$ BEGIN IF EXISTS(SELECT 1 FROM supabase_migrations.schema_migrations WHERE name="
        + quote(MIGRATION) + ") THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_ALREADY_APPLIED';END IF;END $ledger$;\n")
    ledger_present = ("DO $ledger$ BEGIN IF (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name="
        + quote(MIGRATION) + ")<>1 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_EXACT_LEDGER_REQUIRED';END IF;END $ledger$;\n")
    physical_before = ("CREATE TEMP TABLE operational_hosted_before ON COMMIT DROP AS SELECT ("
        + physical_query() + ") physical," + measure(False) + " seals;\n")
    # Existing retention actions are serialized before the preimage checks.
    # Every remaining ALTER TABLE obtains its ordinary PostgreSQL DDL locks.
    lock = "LOCK TABLE private.retention_jobs,private.retention_storage_actions,public.agreement_execution IN ACCESS EXCLUSIVE MODE;\n"
    forward = ('BEGIN;\n' + SETTINGS + before_target + ledger_absent + lock + before_target
        + before_guard + physical_before + source_sql + after_target + after_guard
        + attributes + physical_after() + report + "NOTIFY pgrst,'reload schema';\nCOMMIT;\n")
    files = {
        'preflight.sql': 'BEGIN READ ONLY;\n' + SETTINGS + before_target + ledger_absent + before_guard
            + "SELECT jsonb_build_object('status','OPERATIONAL_HOSTED_812_PREFLIGHT_PASS')||" + measure(False) + ";\nROLLBACK;\n",
        'forward.review.sql': forward,
        'readback.sql': 'BEGIN READ ONLY;\n' + SETTINGS + after_target + ledger_present + after_guard
            + attributes + report + 'ROLLBACK;\n',
    }
    require(len(forward.encode('utf-8')) < 1_000_000, 'MIGRATION_PAYLOAD_LIMIT')
    destination = Path(output)
    destination.mkdir(parents=True, exist_ok=True)
    for name, value in files.items():
        (destination / name).write_bytes(value.encode('utf-8'))
    manifest = {
        'schemaVersion': 'USKOCI_OPERATIONAL_HOSTED_UPGRADE_V1', 'status': 'PREPARED_NOT_APPLIED',
        'projectRef': PROJECT, 'migrationName': MIGRATION,
        'hostedBeforeCaptureSha256': expected_sha, 'hostedBeforeCapturedAt': before['captured_at'],
        'beforeRoutineCount': 812, 'afterRoutineCount': 850, 'relationCount': 170,
        'nativeRunId': run_id, 'nativeSourceSha': source_sha,
        'nativeArtifactId': archive['lineage']['artifact']['id'],
        'nativeLineageSha256': native_lineage_sha,
        'originalNativeZipSha256': archive['zipSha256'], 'originalNativeZipBytes': archive['zipBytes'],
        'originalNativeZipMembers': archive['memberCount'],
        'nativeQualificationStatus': native['qualification']['status'],
        'nativeCleanInstallStatus': native['clean']['status'],
        'nativeProofSha256': {name: sha(archive['read'](name)) for name in (
            'qualification.json', 'clean-install-parity.json', 'candidate-object-provenance.json',
            'clean-installed-object-provenance.json', 'candidate-post-commit-parity.json',
            'operational-native-phases.json', 'operational-expected-catalog-delta.json')},
        'beforeFullNativeObjectParity': True, 'afterProjectedFullNativeObjectParity': True,
        'afterProjectedActualCleanObjectParity': True,
        'fullCatalogFieldsRetained': True, 'sectionEncodingMatchesObservedServerMd5': True,
        'sourceOrder': projected['ORDER'], 'sourceFiles': projected['sourceSha256'],
        'sourceBodiesRewritten': False, 'historicalMigrationsReplayed': False,
        'nativeOidDependentSealsCopied': False,
        'observedEngine': {'serverVersionNum': before['server_version_num'], 'compositeTypeMismatch': engine_setting},
        'physicalContract': {
            'allOriginalAttributesPreserved': 'Except only the two explicitly verified NOT NULL to nullable changes below.',
            'newColumns': ['private.retention_jobs.media_relation', 'private.retention_jobs.media_asset_id'],
            'reviewedNotNullToNullable': ['public.marketplace_responses.price_rsd', 'public.marketplace_response_versions.price_rsd'],
            'existingAttributeOptionsUnchanged': True, 'existingOidAndDroppedPositionsUnchanged': True,
            'newAttributeOptions': 'NULL' if engine_setting is None else 'SINGLE_CANONICAL_NONZERO_UINT64_PG_ATTVER',
            'globalAttributeNormalization': False, 'hostedReplayClaimed': False,
        },
        'beforeBindingCalls': BASE_BINDINGS, 'afterBindingCalls': BASE_BINDINGS + EXTRA_BINDINGS,
        'sourceAttestationWritten': False, 'erasureAttestationWritten': False,
        'requiresSourceAttestations': 0, 'requiresErasureAttestations': 0,
        'policyWritten': False, 'readinessAdvanced': False,
        'beforeSections': section_hashes(before), 'expectedAfterSections': section_hashes(after),
        'forwardBytes': len(forward.encode('utf-8')),
        'files': {name: sha(value.encode('utf-8')) for name, value in files.items()},
        'builderSha256': sha(Path(__file__).read_bytes()), 'reviewedParentGitBlob': PARENT_GIT,
        'rollback': 'Any failed guard aborts the single transaction. No destructive post-COMMIT reverse is generated or executed.',
        'limits': ['Only root may apply through the existing Supabase MCP migration path after reviewing these concrete outputs.',
                   'Prepared application source is not policy activation, legal certification or hosted HTTP/device qualification.',
                   'Raw hosted capture is private and is not copied into this output or Git.',
                   'The clean provenance describes observed objects; its generator SQL hash is not a second executed SQL claim.'],
    }
    (destination / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    return manifest


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--capture', required=True, type=Path)
    parser.add_argument('--capture-sha256', required=True)
    parser.add_argument('--composite-type-mismatch', required=True, choices=('ABSENT', 'error'))
    parser.add_argument('--native-zip', required=True, type=Path)
    parser.add_argument('--native-lineage', required=True, type=Path,
        help='SHA-pinned JSON: schemaVersion USKOCI_OPERATIONAL_HOSTED_NATIVE_LINEAGE_V1; original GitHub run/artifact objects and complete members[{path,bytes,sha256}].')
    parser.add_argument('--native-lineage-sha256', required=True)
    parser.add_argument('--output', type=Path, default=HERE)
    args = parser.parse_args()
    try:
        result = build(args.capture, args.capture_sha256, args.composite_type_mismatch,
                       args.native_zip, args.native_lineage, args.native_lineage_sha256, args.output)
        print(json.dumps({'status': result['status'], 'nativeRunId': result['nativeRunId'],
                          'forwardBytes': result['forwardBytes'], 'files': result['files']}))
    except Exception as error:
        detail = str(error) if isinstance(error, ValueError) and re.fullmatch('[A-Z0-9_]+', str(error)) else type(error).__name__
        print(json.dumps({'status': 'HOSTED_WRAPPER_NOT_PREPARED', 'error': detail}))
        raise SystemExit(1)
