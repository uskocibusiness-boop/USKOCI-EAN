#!/usr/bin/env python3
"""Prepare exact hosted850 source/event-erasure admission; never connect to a DB.

The original successful native run, published original configuration, real worker
responses and an actual post-trigger-O hosted capture are mandatory inputs. A
native digest or a fabricated post-O capture is never an admission substitute.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import subprocess

HERE = Path(__file__).resolve().parent
PACKAGE = HERE.parent
ROOT = HERE.parents[3]
RUN = 49265610276
SOURCE = '28de5f7e014b040c8394ec2122f59aa588273bd2'
PROJECT = 'fvyqqudqvizjrxaflhex'
ARCHIVE = PACKAGE / f'ci/run-{RUN}'
LINEAGE_SHA = '1900876b230e60f4a3e0f563613c760e3b589a6dd6861e05ee3bdfe0269d9880'
HELPER = PACKAGE / 'hosted-upgrade/build.py'
HELPER_SHA = 'e8a463bd9757cda01241e25e652ea32a31fc1ec747f8ea2b2ffbda9af69e9583'
CAPTURE_SQL_SHA = '1e4ae594882e3c9897dd2b8d1bc0e962ca5108261ca0b9008d9c05512c2fc29b'
CONTINUITY_SHA = '71e005692d8154fcef1a326d197a0e3b055f8a93c778237a67fa5fe935ab4354'
READY_NAME = 'retention_ai_source_ready'
OLD_LITERAL = 'b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c'
READY_CLAUSE = "private.closure_source_digest_v5()='" + OLD_LITERAL + "'"
SCHEMA = 'USKOCI_OPERATIONAL850_HOSTED_ADMISSION_CAPTURE_V1'
REPROBE_SCHEMA = 'USKOCI_OPERATIONAL850_HOSTED_CONFIGURED_REPROBE_CAPTURE_V1'
AUDIT = 'R10_OPERATIONAL850_SOURCE_ADMITTED'
sha = lambda raw: hashlib.sha256(raw).hexdigest()


def require(ok, code):
    if not ok:
        raise ValueError('HOSTED_ACTIVATION_' + code)


require(sha(HELPER.read_bytes()) == HELPER_SHA, 'REVIEWED_HELPER_CHANGED')
spec = importlib.util.spec_from_file_location('operational850_activation_helpers', HELPER)
helper = importlib.util.module_from_spec(spec)
spec.loader.exec_module(helper)
from function_sources import load_captured_functions, parse_function_definition

quote = helper.quote
canonical = helper.canonical

SOURCE_INPUTS = """const {sourceInputs}=require('./scripts/lab/r10-operational-retention-20261214/native-rehearsal/source-inputs.cjs');
const i=sourceInputs();process.stdout.write(JSON.stringify({packageHashes:i.packageHashes,
 baselineQualification:{sourceSha:i.frozen812.sourceSha,runId:i.frozen812.runId,
 sqlSha256:i.frozen812.sqlSha256,provenanceSha256:i.frozen812.provenanceSha256,
 qualificationSha256:i.frozen812.qualificationSha256}}));"""


def qualified_inputs():
    """Reuse verified archive/source lineage; no native harness or tests run."""
    archive = helper.read_native_archive(ARCHIVE / 'original.zip',
                                         ARCHIVE / 'hosted-native-lineage.json', LINEAGE_SHA)
    require(archive['lineage']['run']['id'] == RUN
            and archive['lineage']['run']['head_sha'] == SOURCE, 'ORIGINAL_QUALIFIED_RUN')
    result = subprocess.run(['node', '-e', SOURCE_INPUTS], cwd=ROOT,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    require(result.returncode == 0, 'REVIEWED_SOURCE_INPUTS')
    native = helper.validate_native(archive, json.loads(result.stdout))
    read = archive['read']
    manifest = json.loads(read('operational-configuration-generated/manifest.json'))
    config_proof = json.loads(read('operational-configuration.json'))
    require(config_proof['manifestSha256'] == sha(read('operational-configuration-generated/manifest.json')),
            'QUALIFIED_CONFIG_MANIFEST')
    for name, expected in manifest['files'].items():
        require(sha(read('operational-configuration-generated/' + name)) == expected,
                'ORIGINAL_CONFIG_' + name.replace('.', '_').replace('-', '_').upper())
    policy_raw = read('operational-configuration-generated/approved-policy-input.json')
    contract_raw = read('operational-configuration-source-contract.json')
    require(manifest['inputSha256'] == sha(policy_raw)
            and manifest['sourceContractSha256'] == sha(contract_raw), 'CONFIG_INPUT_CONTRACT')
    policy, contract = json.loads(policy_raw), json.loads(contract_raw)
    require(policy['sourceCommit'] == contract['runtimeSourceCommit'] == SOURCE
            and policy['projectRef'] == PROJECT, 'CONFIG_SOURCE_TARGET')
    continuity = ROOT / policy['authority']['continuityPath']
    require(sha(continuity.read_bytes()) == CONTINUITY_SHA, 'OWNER_APPROVAL_CONTINUITY_CHANGED')
    require(sha((ROOT / policy['authority']['archivePath']).read_bytes()) == policy['authority']['archiveSha256'],
            'ORIGINAL_OWNER_R53_ARCHIVE')
    require(sha((ROOT / 'scripts/bootstrap/capture-metadata.sql').read_bytes()) == CAPTURE_SQL_SHA,
            'REVIEWED_CAPTURE_SQL_CHANGED')
    sql = read('isolated-candidate-application.sql').decode('utf-8')
    start = sql.index('CREATE OR REPLACE FUNCTION private.' + READY_NAME + '()')
    definition = sql[start:sql.index('$function$;', start) + len('$function$')] + '\n'
    ready_pin = next(p for p in contract['routines'] if p['signature'] == 'private.' + READY_NAME + '()')
    require(sha(definition.encode()) == ready_pin['definitionSha256'], 'QUALIFIED_READY_DEFINITION')
    require(definition.count(READY_CLAUSE) == definition.count(OLD_LITERAL) == 1,
            'ONE_QUALIFIED_READY_LITERAL')
    config_readback = read('operational-configuration-generated/readback.sql').decode('utf-8')
    start = config_readback.index('DO $r10_config$')
    end = config_readback.index('END $r10_config$;', start) + len('END $r10_config$;')
    return dict(archive=archive, native=native, manifest=manifest, policy=policy,
                contract=contract, ready=definition, configGuard=config_readback[start:end] + '\n')


SETTINGS = helper.SETTINGS
TARGET = """DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name='r10_operational_retention_20261214')<>1
 OR current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_WRONG_TARGET_OR_SOURCE';END IF;
END $target$;
"""

LOCKS = """SELECT pg_advisory_xact_lock(hashtextextended('uskoci:operational850:source-admission',0));
LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,
 private.legal_document_versions,private.processor_map_sets,private.processor_provider_inventory,
 private.closure_source_v5,private.closure_erasure_source_v5,
 private.retention_jobs,private.retention_storage_actions,private.closure_executions_v5,
 public.data_export_requests,private.data_export_artifacts IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE public.notification_deliveries IN SHARE MODE;
"""

BINDING_CALLS = [
    'private.data_export_policy_binding()', 'private.retention_execution_binding()',
    'private.retention_need_binding()', 'private.retention_legal_consent_binding()',
    'private.retention_agreement_binding()', 'private.retention_upload_binding()',
    'private.retention_core_binding()', "private.retention_operational_binding('TECHNICAL_LOGS_30D')",
    "private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D')",
    "private.retention_operational_binding('SECURITY_LOGS_90D')",
    'private.closure_binding_v5()', 'private.closure_erasure_binding_v5()',
]


def probe_query(ids):
    expected = {
        'PUSH': {'kind': 'READINESS_RECORDED', 'enabled': True},
        'EXPORT': {'kind': 'TICK_COMPLETED'},
        'CLOSURE': {'kind': 'MAINTENANCE_CHECKED', 'checked': 0, 'verified': 0, 'pending': 0,
                    'closed': 0, 'blocked': 0, 'retention': {'checked': 0, 'verified': 0,
                    'pending': 0, 'blocked': 0, 'notReady': True}},
    }
    require(set(ids) == set(expected) and all(type(v) is int and v > 0 for v in ids.values())
            and len(set(ids.values())) == 3, 'THREE_ACTUAL_DISTINCT_PROBE_IDS')
    rows = ',\n'.join('(' + quote(k) + ',' + str(ids[k]) + '::bigint,'
                       + quote(canonical(expected[k])) + '::jsonb)' for k in sorted(ids))
    return """WITH requested(worker,request_id,expected) AS (VALUES """ + rows + """), responses AS (
 SELECT q.*,r.id,r.status_code,r.timed_out,r.created,r.error_msg IS NOT NULL AS transport_error,
  CASE WHEN r.content IS NOT NULL AND pg_input_is_valid(r.content,'jsonb')
   THEN r.content::jsonb ELSE '{}'::jsonb END AS document,
  CASE WHEN r.content IS NOT NULL THEN encode(sha256(convert_to(r.content,'UTF8')),'hex') END AS body_sha256
 FROM requested q LEFT JOIN net._http_response r ON r.id=q.request_id
)
SELECT jsonb_agg(jsonb_build_object('worker',worker,'requestId',request_id,
 'responseCreatedAt',created,'statusCode',status_code,'timedOut',timed_out,
 'transportError',transport_error,'bodySha256',body_sha256,
 'fresh',created>statement_timestamp()-interval '300 seconds' AND created<=statement_timestamp(),
 'authenticatedExpectedResult',id IS NOT NULL AND status_code=200 AND timed_out IS false
   AND NOT transport_error AND document=expected) ORDER BY worker) FROM responses"""


def protected_query():
    tables = [
        ('policies', 'private.retention_policy_sets', 'id'),
        ('rules', 'private.retention_policy_rules', 'policy_id,data_class'),
        ('classes', 'private.retention_data_classes', 'code'),
        ('legalDocuments', 'private.legal_document_versions', 'id'),
        ('processorMaps', 'private.processor_map_sets', 'id'),
        ('providerInventory', 'private.processor_provider_inventory', 'code'),
    ]
    entries = [quote(label) + ",encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY "
               + order + "),'[]'::jsonb) FROM " + table + " x)::text,'UTF8')),'hex')"
               for label, table, order in tables]
    # No personal/legal acceptance values leave the database.
    entries.append("'legalAcceptanceCount',(SELECT count(*) FROM public.account_legal_acceptance_events)")
    return 'jsonb_build_object(' + ',\n'.join(entries) + ')'


def structural_query(inputs):
    parsed = parse_function_definition(inputs['ready'])
    body = parsed.body.strip()
    require(body.endswith(';') and body.count(READY_CLAUSE) == 1, 'EXACT_STRUCTURAL_PREDICATE')
    return body[:-1].replace(READY_CLAUSE, 'true')


def state_query(inputs, ids=None):
    bindings = ','.join(call + ' IS NOT NULL' for call in BINDING_CALLS)
    return """SELECT jsonb_build_object(
 'observedAt',statement_timestamp(),
 'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),
 'engineSetting',current_setting('composite_type_mismatch',true),
 'sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'projectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),
 'structuralReady',(""" + structural_query(inputs) + """),
 'bindings',jsonb_build_array(""" + bindings + """),
 'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'erasureRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'protected',""" + protected_query() + """,
 'emptyWork',jsonb_build_object(
  'exportRequests',(SELECT count(*) FROM public.data_export_requests),
  'exportArtifacts',(SELECT count(*) FROM private.data_export_artifacts),
  'retentionJobs',(SELECT count(*) FROM private.retention_jobs),
  'retentionStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
  'closureExecutions',(SELECT count(*) FROM private.closure_executions_v5),
  'storageObjects',(SELECT count(*) FROM storage.objects)),
 'workerJob',(SELECT jsonb_build_object('jobId',jobid,'jobName',jobname,'schedule',schedule,
  'command',command,'active',active,'database',database,'username',username)
  FROM cron.job WHERE jobname='uskoci_edge_workers'),
 'pushTrigger',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
  AND tgname='trg_wake_push_on_delivery' AND NOT tgisinternal),
 'vaultNames',jsonb_build_object('workerKey',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key'),
  'baseUrl',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')),
 'pushReadiness',(SELECT jsonb_build_object('senderVersion',sender_version,'observation',observation,
  'observedAt',observed_at,'lastSuccessAt',last_success_at,
  'freshEnabled',sender_version='PRE_V3_PUSH_READINESS_V1'
    AND (observation='PROBE_ENABLED' OR (observation='TICK_OK' AND last_success_at=observed_at))
    AND observed_at>statement_timestamp()-interval '300 seconds' AND observed_at<=statement_timestamp())
   FROM private.push_runtime_readiness WHERE singleton),
 'probeProofs',(""" + (probe_query(ids) if ids is not None else 'SELECT NULL::jsonb') + '))'


def runtime_guard(inputs, ids, after=False, expected=None, require_empty=True, transport=True):
    """Check actual runtime facts, never a caller-supplied success boolean."""
    bindings = [True] * 10 + [False, after]
    body = "DO $admission$ DECLARE s jsonb;BEGIN\n" + state_query(inputs, ids) + " INTO s;\n"
    body += "IF s->>'projectRef' IS DISTINCT FROM " + quote(PROJECT) + " OR s->'sourceReady' IS DISTINCT FROM " + quote(str(after).lower()) + "::jsonb"
    body += " OR s->'structuralReady' IS DISTINCT FROM 'true'::jsonb OR s->'bindings' IS DISTINCT FROM " + quote(canonical(bindings)) + "::jsonb"
    body += " OR s->'sourceRows' IS DISTINCT FROM '0'::jsonb OR s->'erasureRows' IS DISTINCT FROM " + quote(str(int(after))) + "::jsonb"
    body += " OR s->>'pushTrigger' IS DISTINCT FROM 'O' OR s->'vaultNames' IS DISTINCT FROM '{\"workerKey\":1,\"baseUrl\":1}'::jsonb"
    body += " OR s->'workerJob' IS NULL OR s->'workerJob'->'active' IS DISTINCT FROM 'true'::jsonb"
    body += " OR s->'workerJob'->>'command'<>'select private.edge_worker_tick_v5()'"
    body += " OR s->'workerJob'->>'schedule'<>'* * * * *' OR s->'workerJob'->>'database'<>'postgres'"
    body += " OR s->'workerJob'->>'username'<>'postgres'"
    if transport:
        body += " OR s->'pushReadiness'->'freshEnabled' IS DISTINCT FROM 'true'::jsonb"
        body += " OR jsonb_array_length(s->'probeProofs')<>3 OR EXISTS(SELECT 1 FROM jsonb_array_elements(s->'probeProofs') p WHERE p->'authenticatedExpectedResult' IS DISTINCT FROM 'true'::jsonb OR p->'fresh' IS DISTINCT FROM 'true'::jsonb)"
    if require_empty:
        body += " OR EXISTS(SELECT 1 FROM jsonb_each(s->'emptyWork') x WHERE x.value<>'0'::jsonb)"
    body += " THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_RUNTIME_NOT_ADMITTED';END IF;\n"
    if expected is not None:
        keys = ['engineSetting', 'sourceDigest', 'schemaDigest', 'erasureDigest',
                'projectionDigest', 'protected', 'workerJob', 'vaultNames']
        if transport:
            keys.append('probeProofs')
        constant = {k: expected[k] for k in keys}
        body += 'IF (SELECT jsonb_object_agg(k,s->k) FROM unnest(ARRAY[' + ','.join(quote(k) for k in constant) + ']) k)'
        body += ' IS DISTINCT FROM ' + quote(canonical(constant)) + "::jsonb THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_CAPTURE_STATE_DRIFT';END IF;\n"
    if after:
        body += "IF (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM s->>'sourceDigest'"
        body += " OR private.closure_erasure_binding_v5()->>'adapterVersion'<>'OWNER_AF_D22_EVENT_ERASURE_V1'"
        body += " OR private.closure_erasure_binding_v5()->>'provenance'<>'OWNER_AF_D22'"
        body += " OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb"
        body += " THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_EVENT_ERASURE_DRIFT';END IF;\n"
    return body + 'END $admission$;\n'


def render_capture(inputs, ids, for_reprobe=False):
    metadata = helper.capture_query().removesuffix(' INTO actual;')
    require(metadata.startswith('WITH app_namespaces') and not metadata.endswith(';'), 'CAPTURE_QUERY_FORM')
    return ('-- Read only. Supply actual positive request IDs; no secret values are read or returned.\n'
            + 'BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\n' + SETTINGS + TARGET
            + inputs['configGuard'] + runtime_guard(inputs, ids, transport=not for_reprobe)
            + "SELECT jsonb_build_object('schemaVersion'," + quote(REPROBE_SCHEMA if for_reprobe else SCHEMA)
            + ",'capture',(" + metadata + "),'state',(" + state_query(inputs, ids)
            + ")) AS hosted_activation_capture;\nROLLBACK;\n")


def validate_capture(doc, inputs, for_reprobe=False):
    require(doc.get('schemaVersion') == (REPROBE_SCHEMA if for_reprobe else SCHEMA)
            and set(doc) == {'schemaVersion', 'capture', 'state'},
            'ACTUAL_ADMISSION_CAPTURE_SHAPE')
    raw, state = doc['capture'], doc['state']
    require(raw.get('unit') == 'R01_BOOTSTRAP_METADATA_ONLY' and raw.get('format_version') == 3
            and raw.get('transaction_read_only') == 'on' and raw.get('database_name') == 'postgres'
            and raw.get('session_role') == 'postgres' and raw.get('server_version_num', 0) // 10000 == 17
            and raw.get('normalization', {}).get('search_path') == 'pg_catalog', 'ACTUAL_HOSTED_READ_ONLY_CAPTURE')
    helper.section_hashes(raw, verify_observed=True)
    require(raw['function_inventory'] == raw['catalog_sections']['function_inventory'], 'FULL_INVENTORY_ALIAS')
    load_captured_functions(raw)
    require(len([r for r in raw['function_inventory'] if r['schema'] in helper.parent.APP]) == 850
            and len(raw['catalog_sections']['application_relations']) == 170, 'ACTUAL850_CENSUS')
    normalized = copy.deepcopy(raw)
    trigger = [r for r in normalized['catalog_sections']['triggers'] if r['schema'] == 'public'
               and r['relation'] == 'notification_deliveries' and r['name'] == 'trg_wake_push_on_delivery']
    require(len(trigger) == 1 and trigger[0]['enabled'] == 'O', 'ACTUAL_POST_WORKER_TRIGGER_O_REQUIRED')
    trigger[0]['enabled'] = 'D'  # Sole admitted native-to-hosted operational delta, not a target capture.
    helper.check_provenance(normalized, inputs['native']['final'], 'ADMISSION_QUALIFIED850')
    helper.check_provenance(normalized, inputs['native']['installed'], 'ADMISSION_CLEAN850')
    require(state.get('projectRef') == PROJECT and state.get('sourceReady') is False
            and state.get('structuralReady') is True and state.get('bindings') == [True] * 10 + [False] * 2
            and state.get('sourceRows') == state.get('erasureRows') == 0, 'ACTUAL_CONFIGURED_UNATTESTED_STATE')
    require(state.get('pushTrigger') == 'O' and state.get('vaultNames') == {'workerKey': 1, 'baseUrl': 1},
            'ACTUAL_CONFIGURED_TRANSPORT')
    if not for_reprobe:
        require(state.get('pushReadiness', {}).get('freshEnabled') is True, 'ACTUAL_ENABLED_TRANSPORT')
    job = state.get('workerJob') or {}
    require(job.get('active') is True and job.get('schedule') == '* * * * *'
            and job.get('command') == 'select private.edge_worker_tick_v5()'
            and job.get('database') == job.get('username') == 'postgres'
            and job.get('jobName') == 'uskoci_edge_workers' and type(job.get('jobId')) is int,
            'ACTUAL_EXISTING_WORKER_JOB')
    require(set(state.get('emptyWork', {})) == {'exportRequests', 'exportArtifacts', 'retentionJobs',
            'retentionStorageActions', 'closureExecutions', 'storageObjects'}
            and all(type(v) is int and v == 0 for v in state['emptyWork'].values()),
            'UNUSED_PRIVACY_WORK_REQUIRED')
    proofs = state.get('probeProofs', [])
    require(len(proofs) == 3 and {p.get('worker') for p in proofs} == {'PUSH', 'EXPORT', 'CLOSURE'},
            'THREE_OBSERVED_PROBE_IDS')
    if not for_reprobe:
        require(all(p.get('authenticatedExpectedResult') is True and p.get('fresh') is True and p.get('statusCode') == 200
                    and p.get('timedOut') is False and p.get('transportError') is False
                    and re.fullmatch('[a-f0-9]{64}', p.get('bodySha256', '')) for p in proofs),
                'ACTUAL_AUTHENTICATED_WORKER_RESPONSES')
    for name in ('sourceDigest', 'schemaDigest', 'erasureDigest', 'projectionDigest'):
        require(isinstance(state.get(name), str) and re.fullmatch('[a-f0-9]{64}', state[name]),
                'ACTUAL_HOSTED_' + name.upper())
    require(state['sourceDigest'] != OLD_LITERAL
            and state['projectionDigest'] == inputs['contract']['projectionSha256'], 'ACTUAL_NEW_SOURCE_AND_PROJECTION')
    ids = {p['worker']: p['requestId'] for p in proofs}
    probe_query(ids)
    return raw, state, ids


def project_admitted_capture(before, source_digest, inputs):
    after = copy.deepcopy(before)
    rows = [r for r in after['function_definitions'] if r['schema'] == 'private'
            and r['name'] == READY_NAME and r['identity_arguments'] == '']
    require(len(rows) == 1 and rows[0]['definition'] == inputs['ready'], 'EXACT_QUALIFIED_READY_PREIMAGE')
    old_definition = rows[0]['definition']
    new_definition = old_definition.replace(READY_CLAUSE,
                       "private.closure_source_digest_v5()='" + source_digest + "'")
    require(old_definition.count(OLD_LITERAL) == 1 and new_definition != old_definition
            and new_definition.replace(source_digest, OLD_LITERAL) == old_definition, 'ONLY_ONE_LITERAL_CHANGE')
    parsed = parse_function_definition(new_definition)
    rows[0]['definition'] = new_definition
    for inventory in (after['function_inventory'], after['catalog_sections']['function_inventory']):
        selected = [r for r in inventory if r['schema'] == 'private' and r['name'] == READY_NAME
                    and r['identity_arguments'] == '']
        require(len(selected) == 1, 'ONE_READY_METADATA_ROW')
        selected[0].update(body_md5=parsed.body_md5, body_chars=len(parsed.body),
                           pinned_definition_md5=parsed.definition_md5)
    load_captured_functions(after)
    definitions_changed = [(a, b) for a, b in zip(before['function_definitions'], after['function_definitions']) if a != b]
    require(len(definitions_changed) == 1
            and definitions_changed[0][0]['definition'] == old_definition
            and definitions_changed[0][1]['definition'] == new_definition,
            'EXACTLY_ONE_DEFINITION_DELTA')
    # Prove the projection contains only the one definition and its three derived metadata values.
    inverse = copy.deepcopy(after)
    inverse['function_definitions'] = before['function_definitions']
    for field in ('function_inventory',):
        inverse[field] = before[field]
        inverse['catalog_sections'][field] = before['catalog_sections'][field]
    require(inverse == before, 'NO_OTHER_PROJECTED_CHANGE')
    before_rows = before['catalog_sections']['function_inventory']
    after_rows = after['catalog_sections']['function_inventory']
    changed = [(a, b) for a, b in zip(before_rows, after_rows) if a != b]
    require(len(changed) == 1 and {k for k in changed[0][0] if changed[0][0][k] != changed[0][1][k]}
            == {'body_md5', 'pinned_definition_md5'}, 'ONLY_EXPECTED_READY_METADATA_DELTA')
    # Both SHA literals are 64 characters, so body_chars must remain identical.
    return after, old_definition, new_definition


def installed_guard(inputs, state):
    """Durable source verification; cached transport responses are historical evidence."""
    # Real jobs and acceptances can be created after COMMIT. Do not treat them as source drift.
    invariant = {k: state[k] for k in ('sourceDigest', 'schemaDigest', 'erasureDigest', 'projectionDigest')}
    policy = {k: state['protected'][k] for k in ('policies', 'rules', 'classes', 'legalDocuments')}
    return ('DO $installed$ DECLARE s jsonb;BEGIN\n' + state_query(inputs) + ' INTO s;\n'
            + "IF s->'sourceReady' IS DISTINCT FROM 'true'::jsonb OR s->'structuralReady' IS DISTINCT FROM 'true'::jsonb"
            + " OR s->'bindings' IS DISTINCT FROM " + quote(canonical([True] * 10 + [False, True])) + '::jsonb'
            + " OR s->'sourceRows' IS DISTINCT FROM '0'::jsonb OR s->'erasureRows' IS DISTINCT FROM '1'::jsonb"
            + " OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM s->>'sourceDigest'"
            + " OR private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'"
            + " OR private.closure_erasure_binding_v5()->>'provenance' IS DISTINCT FROM 'OWNER_AF_D22'"
            + " OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb"
            + ' OR (SELECT jsonb_object_agg(k,s->k) FROM unnest(ARRAY[' + ','.join(quote(k) for k in invariant) + ']) k)'
            + ' IS DISTINCT FROM ' + quote(canonical(invariant)) + '::jsonb'
            + " OR (SELECT jsonb_object_agg(k,s->'protected'->k) FROM unnest(ARRAY["
            + ','.join(quote(k) for k in policy) + ']) k) IS DISTINCT FROM ' + quote(canonical(policy)) + '::jsonb'
            + " THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_INSTALLED_SOURCE_OR_POLICY_DRIFT';END IF;\nEND $installed$;\n")


def build_reprobe(capture_path, capture_sha, output, inputs):
    """Refresh only actual no-op transport evidence after configuration; no admission DDL."""
    raw = Path(capture_path).read_bytes()
    require(re.fullmatch('[a-f0-9]{64}', capture_sha) and sha(raw) == capture_sha, 'ACTUAL_REPROBE_CAPTURE_SHA')
    capture, state, ids = validate_capture(json.loads(raw), inputs, for_reprobe=True)
    guard = (TARGET + helper.engine_guard(state['engineSetting'], capture['server_version_num'])
             + inputs['configGuard'] + helper.guard(capture, 'ACTUAL_CONFIGURED850_REPROBE')
             + runtime_guard(inputs, ids, expected=state, transport=False))
    credential_and_network = """DO $network$ BEGIN
 IF (SELECT extversion FROM pg_extension WHERE extname='pg_net') IS DISTINCT FROM '0.20.4'
 OR md5(pg_get_functiondef('net.http_post(text,jsonb,jsonb,jsonb,integer)'::regprocedure))
    IS DISTINCT FROM '05103078b4b36c776bc0925f4fecf8e2'
 OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_base_url'
     AND decrypted_secret='https://fvyqqudqvizjrxaflhex.supabase.co')<>1
 OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_worker_key'
     AND length(decrypted_secret) BETWEEN 16 AND 4096
     AND decrypted_secret ~ '^sb_secret_[A-Za-z0-9_-]+$')<>1
 OR EXISTS(SELECT 1 FROM net.http_request_queue)
 THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_REPROBE_NETWORK_OR_CREDENTIAL_NOT_ADMITTED';END IF;
END $network$;
"""
    actions = [('push', 'uskoci-push-transport', {'action': 'probe'}),
               ('export', 'uskoci-data-export-worker', {'action': 'tick'}),
               ('closure', 'uskoci-account-closure-worker', {'action': 'maintenance', 'maxSteps': 1})]
    calls = [quote(name + 'RequestId') + ',net.http_post(url:='
             + quote('https://' + PROJECT + '.supabase.co/functions/v1/' + slug)
             + ',body:=' + quote(canonical(body)) + "::jsonb,headers:=jsonb_build_object('Content-Type','application/json','apikey',"
             + "(SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='uskoci_edge_worker_key')),timeout_milliseconds:=60000)"
             for name, slug, body in actions]
    sql = ('-- Exact configured/source-false empty LAB only; real responses remain required.\n'
           + 'BEGIN ISOLATION LEVEL READ COMMITTED;\n' + SETTINGS + TARGET + LOCKS + guard + credential_and_network
           + "SELECT jsonb_build_object('scope','CONFIGURED_SOURCE_FALSE_REAL_REPROBE','queuedAt',clock_timestamp(),"
           + ','.join(calls) + ') AS configured_worker_probe_ids;\nCOMMIT;\n')
    destination = Path(output)
    destination.mkdir(parents=True, exist_ok=True)
    (destination / 'configured-probe.sql').write_text(sql)
    manifest = {'schemaVersion': 'USKOCI_OPERATIONAL850_CONFIGURED_REPROBE_V1',
                'status': 'PREPARED_NOT_EXECUTED', 'captureSha256': capture_sha,
                'capturedAt': capture['captured_at'], 'projectRef': PROJECT,
                'nativeRunId': RUN, 'nativeSourceSha': SOURCE, 'full850Parity': True,
                'sourceReadinessRequired': False, 'sourceAttestationsRequired': 0,
                'actualConfiguredPolicyRequired': True, 'workSurfacesRequiredEmpty': True,
                'outboundRequests': actions, 'secretValuesReturned': 0,
                'sourceAttestationsWritten': 0, 'policyChanges': 0, 'cronChanges': 0,
                'sourceAdmissionForwardGenerated': False,
                'sqlSha256': sha(sql.encode()), 'builderSha256': sha(Path(__file__).read_bytes()),
                'limits': ['This only queues the same bounded actual no-op handlers against the verified own LAB.',
                           'Expired or absent old cached responses can be refreshed; no old result is promoted to fresh.',
                           'The new actual response IDs, results and freshness must pass the ordinary strict admission capture.']}
    (destination / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    return manifest


def build(capture_path, capture_sha, output, inputs):
    raw = Path(capture_path).read_bytes()
    require(re.fullmatch('[a-f0-9]{64}', capture_sha) and sha(raw) == capture_sha, 'ACTUAL_CAPTURE_SHA')
    before, state, ids = validate_capture(json.loads(raw), inputs)
    after, old_definition, new_definition = project_admitted_capture(before, state['sourceDigest'], inputs)
    before_guard = helper.guard(before, 'ACTUAL_HOSTED850_TRIGGER_O_UNATTESTED')
    after_guard = helper.guard(after, 'HOSTED850_SINGLE_READINESS_LITERAL_ADMITTED')
    engine = helper.engine_guard(state['engineSetting'], before['server_version_num'])
    pre = TARGET + engine + inputs['configGuard'] + before_guard + runtime_guard(inputs, ids, expected=state)
    post = TARGET + engine + after_guard + runtime_guard(inputs, ids, after=True, expected=state)
    audit = {'nativeRunId': RUN, 'nativeSourceSha': SOURCE, 'captureSha256': capture_sha,
             'nativeQualificationSha256': sha(inputs['archive']['read']('qualification.json')),
             'nativeConfigurationManifestSha256': sha(inputs['archive']['read']('operational-configuration-generated/manifest.json')),
             'sourceDigest': state['sourceDigest'], 'erasureDigest': state['erasureDigest'],
             'schemaDigest': state['schemaDigest'], 'qualifiedPreimageLiteral': OLD_LITERAL,
             'admissionObservedAt': state['observedAt'], 'workerProbeEvidence': state['probeProofs'],
             'protectedStateAtAdmission': state['protected'],
             'readinessChange': 'EXACT_SINGLE_DIGEST_LITERAL', 'adapterVersion': 'OWNER_AF_D22_EVENT_ERASURE_V1',
             'legalPolicyAttested': False, 'legacyClosureActivated': False,
             'ownerAuthority': ['EXISTING_ISOLATED_LAB_CONTINUATION', 'OWNER_AF_D22', 'O-09', 'O-10'],
             'ownerR53ArchiveSha256': inputs['policy']['authority']['archiveSha256'],
             'approvalContinuitySha256': CONTINUITY_SHA}
    audit_condition = ("entity_id=" + quote(inputs['policy']['policyId']) + "::uuid AND event_type="
                       + quote(AUDIT) + " AND entity_type='SYSTEM' AND actor_user_id IS NULL"
                       + " AND entity_version IS NULL AND detail=" + quote(canonical(audit)) + '::jsonb')
    absent = "DO $audit$ BEGIN IF EXISTS(SELECT 1 FROM private.marketplace_audit_log WHERE " + audit_condition + ") THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_ALREADY_RECORDED';END IF;END $audit$;\n"
    present = "DO $audit$ BEGIN IF (SELECT count(*) FROM private.marketplace_audit_log WHERE " + audit_condition + ")<>1 THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_AUDIT_MISSING';END IF;END $audit$;\n"
    change = (new_definition.rstrip() + ';\nINSERT INTO private.closure_erasure_source_v5(singleton,sha256) VALUES(true,'
              + quote(state['sourceDigest']) + ');\n')
    record = ('SELECT private.audit_marketplace(NULL,' + quote(AUDIT) + ",'SYSTEM',"
              + quote(inputs['policy']['policyId']) + '::uuid,NULL,' + quote(canonical(audit)) + '::jsonb);\n')
    report = ("SELECT jsonb_build_object('status','HOSTED850_SOURCE_EVENT_ERASURE_ADMITTED',"
              "'sourceDigest',private.closure_source_digest_v5(),'sourceReady',private.retention_ai_source_ready(),"
              "'periodicDatasets',9,'erasureBinding',private.closure_erasure_binding_v5(),"
              "'legacyClosureBinding',private.closure_binding_v5(),'nativeRunId'," + str(RUN)
              + ",'captureSha256'," + quote(capture_sha)
              + ",'admissionWorkerEvidence'," + quote(canonical(state['probeProofs'])) + "::jsonb"
              + ",'currentState',(" + state_query(inputs) + "),'transportScope','CURRENT_DATABASE_STATUS_AND_HISTORICAL_ADMISSION_PROBES_NOT_PERMANENT_PROVIDER_CERTIFICATION') AS hosted_activation_readback;\n")
    files = {
        'preflight.sql': 'BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\n' + SETTINGS + pre + absent
                         + "SELECT 'HOSTED850_ACTIVATION_PREFLIGHT_PASS' AS status;\nROLLBACK;\n",
        'forward.review.sql': 'BEGIN ISOLATION LEVEL READ COMMITTED;\n' + SETTINGS + TARGET + LOCKS
                              + pre + absent + change + post + record + present + report + "NOTIFY pgrst,'reload schema';\nCOMMIT;\n",
        'readback.sql': 'BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\n' + SETTINGS + TARGET + engine
                        + after_guard + installed_guard(inputs, state) + present + report + 'ROLLBACK;\n',
    }
    # Source readiness may allow irreversible work after COMMIT. No blind reverse is generated.
    manifest = {'schemaVersion': 'USKOCI_OPERATIONAL850_HOSTED_ACTIVATION_V1', 'status': 'PREPARED_NOT_APPLIED',
                'projectRef': PROJECT, 'nativeRunId': RUN, 'nativeSourceSha': SOURCE,
                'captureSha256': capture_sha, 'capturedAt': before['captured_at'],
                'admittedHostedDigests': {k: state[k] for k in ('sourceDigest', 'schemaDigest', 'erasureDigest', 'projectionDigest')},
                'nativeLineageSha256': LINEAGE_SHA, 'reviewedHelperSha256': HELPER_SHA,
                'nativeQualificationSha256': audit['nativeQualificationSha256'],
                'nativeConfigurationManifestSha256': audit['nativeConfigurationManifestSha256'],
                'nativeToHostedDelta': {'trigger': 'public.notification_deliveries.trg_wake_push_on_delivery',
                                      'nativeEnabled': 'D', 'actuallyObservedHostedEnabled': 'O'},
                'readinessPreimageSha256': sha(old_definition.encode()),
                'readinessPostimageSha256': sha(new_definition.encode()),
                'readinessPreimageLiteral': OLD_LITERAL, 'readinessPostimageLiteral': state['sourceDigest'],
                'allOtherSourceAndMetadataUnchanged': True, 'legacySourceRowsWritten': 0,
                'eventErasureSourceRowsWritten': 1, 'legacyClosureBinding': None, 'legalPolicyAttested': False,
                'providerFactsWritten': 0, 'legalAcceptancesWritten': 0, 'cronChanges': 0, 'secretValuesRead': 0,
                'nativeOidDependentSealsCopied': False, 'newBusinessTestsExecuted': 0,
                'actualWorkerProbeIds': ids, 'ownerAdmissionAudit': audit,
                'probeFreshnessScope': 'REQUIRED_FOR_CAPTURE_PREFLIGHT_AND_IN_TRANSACTION_FORWARD_NOT_PERMANENT_READBACK',
                'readbackUsesNetResponseCache': False, 'readbackAllowsLegitimateWorkAndAcceptances': True,
                'beforeSections': helper.section_hashes(before), 'afterSections': helper.section_hashes(after),
                'files': {name: sha(value.encode()) for name, value in files.items()},
                'builderSha256': sha(Path(__file__).read_bytes()),
                'rollback': 'A failing pre/post guard aborts the transaction. After COMMIT, source readiness can admit irreversible periodic/owned closure work; no unqualified reverse is generated.',
                'limits': ['Only root applies the reviewed concrete package through the authorized LAB path.',
                           'The capture and generated SQL do not claim executed admission.',
                           'The admission is technical source qualification, not new legal/provider/public-production certification.',
                           'Existing owner approval persists; no invented legal approval or native runtime digest is inserted.',
                           'A 200 empty worker response is transport evidence, not a completed account erasure.']}
    destination = Path(output)
    destination.mkdir(parents=True, exist_ok=True)
    for name, value in files.items():
        (destination / name).write_text(value)
    (destination / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    capture = sub.add_parser('capture-query', help='Prepare one read-only actual hosted capture query.')
    for name in ('push', 'export', 'closure'):
        capture.add_argument('--' + name + '-request-id', required=True, type=int)
    capture.add_argument('--for-reprobe', action='store_true',
                         help='Capture exact configured/source-false state for real re-probing only; cannot build admission.')
    capture.add_argument('--output', required=True, type=Path)
    prepare = sub.add_parser('build', help='Prepare admission only from the actual post-O configured capture.')
    prepare.add_argument('--capture', required=True, type=Path)
    prepare.add_argument('--capture-sha256', required=True)
    prepare.add_argument('--output', required=True, type=Path)
    reprobe = sub.add_parser('reprobe', help='Prepare three real no-op HTTP requests from exact configured850 source-false state.')
    reprobe.add_argument('--capture', required=True, type=Path)
    reprobe.add_argument('--capture-sha256', required=True)
    reprobe.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    inputs = qualified_inputs()
    if args.command == 'capture-query':
        ids = {'PUSH': args.push_request_id, 'EXPORT': args.export_request_id, 'CLOSURE': args.closure_request_id}
        text = render_capture(inputs, ids, args.for_reprobe)
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(text)
        print(json.dumps({'status': 'READ_ONLY_CAPTURE_QUERY_PREPARED', 'bytes': len(text.encode()),
                          'sha256': sha(text.encode()), 'actualProbeIdsRequired': ids,
                          'purpose': 'REPROBE_ONLY_NOT_ADMISSION' if args.for_reprobe else 'STRICT_ADMISSION_INPUT'}))
    elif args.command == 'reprobe':
        result = build_reprobe(args.capture, args.capture_sha256, args.output, inputs)
        print(json.dumps({'status': result['status'], 'sqlSha256': result['sqlSha256'],
                          'sourceAdmissionForwardGenerated': False}))
    else:
        result = build(args.capture, args.capture_sha256, args.output, inputs)
        print(json.dumps({'status': result['status'], 'files': result['files'],
                          'sourceDigest': result['admittedHostedDigests']['sourceDigest']}))


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        detail = str(error) if isinstance(error, ValueError) and re.fullmatch('[A-Z0-9_]+', str(error)) else type(error).__name__
        print(json.dumps({'status': 'HOSTED_ACTIVATION_NOT_PREPARED', 'error': detail}))
        raise SystemExit(1)
