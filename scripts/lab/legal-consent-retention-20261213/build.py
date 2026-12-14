#!/usr/bin/env python3
"""Consent component over the real qualified795 source; no DB invocation."""
from pathlib import Path
import argparse
import hashlib
import json
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
ARCHIVE = Path('scripts/lab/fresh-install-20261211/ci/run-49173065999/proofs')
SQL_SHA = '45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68'
PROVENANCE_SHA = '081733e77b09f43b8b26d83b66ac26531f1ff044510cbf94e64adf05859a1f2d'
QUALIFICATION_SHA = '50a2b0d5a1cb014451062b0dbab9913cf96533e08694da3bbb8236cc9b0497c7'
SOURCE_SHA = '637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98'
sha = lambda v: hashlib.sha256(v).hexdigest()
md5 = lambda v: hashlib.md5(v.encode()).hexdigest()
pattern = re.compile(r'^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) ([^(]+)\(.*?\$(?:function|procedure)\$;', re.M | re.S)
body = lambda v: re.search(r'AS \$function\$(.*?)\$function\$', v, re.S)[1]
q = lambda v: "'" + str(v).replace("'", "''") + "'"


def once(value, before, after):
    if value.count(before) != 1:
        raise ValueError('CONSENT_UNREVIEWED_TRANSFORM:' + before)
    return value.replace(before, after)


def build(archive=None):
    archive = Path(archive) if archive else ROOT / ARCHIVE
    raw = (archive / 'isolated-candidate-application.sql').read_bytes()
    native_provenance = (archive / 'candidate-object-provenance.json').read_bytes()
    native_qualification = (archive / 'qualification.json').read_bytes()
    if (sha(raw), sha(native_provenance), sha(native_qualification)) != (SQL_SHA, PROVENANCE_SHA, QUALIFICATION_SHA):
        raise ValueError('CONSENT_QUALIFIED795_BYTES_CHANGED')
    qualification = json.loads(native_qualification)
    provenance = json.loads(native_provenance)
    if (qualification['sourceSha'] != SOURCE_SHA
        or qualification['status'] != 'ISOLATED_PROFILE_RETIRED_CANDIDATE_SQL_HTTP_AUTH_PASS'
        or qualification['captureSha256'] != provenance['input_capture_sha256']
        or qualification['sourceSqlSha256'] != provenance['sql_sha256']):
        raise ValueError('CONSENT_QUALIFIED795_PROOF_REQUIRED')
    originals = list(pattern.finditer(raw.decode()))
    if len(originals) != 795:
        raise ValueError('CONSENT_EXACT795_REQUIRED')
    targets = ['private.retention_execution_binding','private.retention_maintenance','public.rpc_get_retention_execution_status','public.rpc_accept_legal_bundle',
        'private.closure_source_digest_v5','private.closure_erasure_program_digest_v5']
    old = {}
    for name in targets:
        matching = [m[0] for m in originals if m[1] == name]
        if len(matching) != 1:
            raise ValueError('CONSENT_UNIQUE_PREIMAGE_REQUIRED:' + name)
        old[name] = matching[0]
    changed = {}
    name = 'private.retention_execution_binding'
    changed[name] = once(old[name], "m-'needTerminal'-ARRAY[", "m-ARRAY['needTerminal','legalConsent']-ARRAY[")
    name = 'private.retention_maintenance'
    value = once(old[name], 'DECLARE i integer;j jsonb;r jsonb;deleted', 'DECLARE i integer;j jsonb;r jsonb;consent jsonb;deleted')
    value = once(value, " RETURN jsonb_build_object('deletedConversations'", " consent:=private.retention_legal_consent_maintenance(p_batch);\n RETURN jsonb_build_object('deletedConversations'")
    changed[name] = once(value, "'storageCleanup','TASK_OWNED_MEDIA_ONLY');", "'storageCleanup','TASK_OWNED_MEDIA_ONLY','legalConsent',consent);")
    changed[name] = once(changed[name], " SET search_path TO 'pg_catalog'", " SET search_path TO 'pg_catalog'\n SET \"TimeZone\" TO 'UTC'")
    name = 'public.rpc_get_retention_execution_status'
    value = once(old[name], 'DECLARE b jsonb;n jsonb;s boolean;', 'DECLARE b jsonb;n jsonb;l jsonb;s boolean;')
    value = once(value, 'n:=private.retention_need_binding();s:=', 'n:=private.retention_need_binding();l:=private.retention_legal_consent_binding();s:=')
    value = once(value, "code NOT IN('AI_VOLATILE','NEED_PUBLIC')", "code NOT IN('AI_VOLATILE','NEED_PUBLIC','LEGAL_CONSENT')")
    value = once(value, "'engineVersion','O10_RETENTION_V2'", "'engineVersion','R10_RETENTION_V3'")
    value = once(value, '(b IS NOT NULL OR n IS NOT NULL)', '(b IS NOT NULL OR n IS NOT NULL OR l IS NOT NULL)')
    changed[name] = once(value, "'reason',CASE WHEN n IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END)),", "'reason',CASE WHEN n IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),\n   jsonb_build_object('dataset','LEGAL_CONSENT_CLOSED','dataClass','LEGAL_CONSENT','action','DELETE','ready',s AND l IS NOT NULL,\n    'reason',CASE WHEN l IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END)),")
    changed[name] = once(changed[name], " SET search_path TO 'pg_catalog'", " SET search_path TO 'pg_catalog'\n SET \"TimeZone\" TO 'UTC'")
    name = 'public.rpc_accept_legal_bundle'
    changed[name] = once(old[name], '  insert into public.account_legal_acceptance_events(',
        '  -- A genuine earlier request can replay above. A new write must share\n'
        '  -- the canonical closure fence, including after expiry erased its ledger.\n'
        '  perform private.closure_assert_open(u);\n\n'
        '  insert into public.account_legal_acceptance_events(')
    runtime = (HERE / 'runtime.sql').read_bytes().decode()
    added = dict((m[1], m[0]) for m in pattern.finditer(runtime))
    if set(added) != {'private.retention_legal_consent_binding', 'private.retention_legal_consent_maintenance'}:
        raise ValueError('CONSENT_RUNTIME_FOOTPRINT_CHANGED')
    for name in added:
        if any(m[1] == name for m in originals):
            raise ValueError('CONSENT_NEW_NAME_ALREADY_EXISTS')
    inventory = ['private.retention_legal_consent_binding()','private.retention_legal_consent_maintenance(integer)',
        'public.rpc_accept_legal_bundle(text)','public.rpc_accept_reviewed_legal_bundle(text,text,text)',
        'private.closure_assert_open(uuid,uuid)','private.closure_account_key(uuid)','private.closure_account_restricted(uuid)']
    additions = {}
    for name in ['private.closure_source_digest_v5','private.closure_erasure_program_digest_v5']:
        existing = {value.replace(' ','') for value in re.findall(r"'([^']+\([^']*\))'", old[name])}
        missing = [value for value in inventory if value.replace(' ','') not in existing]
        additions[name] = missing
        changed[name] = once(old[name], "'private.retention_maintenance(integer)'", ','.join(map(q,missing))+",'private.retention_maintenance(integer)'")
    source_count = 230 + len(additions['private.closure_source_digest_v5'])
    changed['private.closure_source_digest_v5'] = once(changed['private.closure_source_digest_v5'], 'having count(*)=230', f'having count(*)={source_count}')
    routines = {**changed, **added}
    definitions = '\n\n'.join(routines[name] for name in sorted(routines)) + '\n'
    for name in sorted(added):
        args = 'integer' if name.endswith('_maintenance') else ''
        definitions += f'ALTER FUNCTION {name}({args}) OWNER TO postgres;\n'
        definitions += f'REVOKE ALL ON FUNCTION {name}({args}) FROM PUBLIC,anon,authenticated,service_role;\n'
        definitions += f'GRANT EXECUTE ON FUNCTION {name}({args}) TO postgres;\n'
    (HERE / 'definitions.sql').write_bytes(definitions.encode())
    result = {'status': 'REVIEWABLE_COMPONENT_NOT_STANDALONE_APPLY',
        'qualifiedPreimage': {'runId': 49173065999, 'sourceSha': SOURCE_SHA,
            'applicationSha256': SQL_SHA, 'provenanceSha256': PROVENANCE_SHA,
            'qualificationSha256': QUALIFICATION_SHA, 'canonicalArchive': str(ARCHIVE),
            'functionCount': 795, 'relationCount': 170},
        'changed': [{'name': name, 'beforeBodyMd5': md5(body(old[name])), 'afterBodyMd5': md5(body(value)),
            'beforeDefinition': old[name], 'afterDefinition': value} for name, value in sorted(changed.items())],
        'added': [{'name': name, 'bodyMd5': md5(body(value)), 'definition': value} for name, value in sorted(added.items())],
        'sourceInventoryRequired': [name + ('(integer)' if name.endswith('_maintenance') else '()') for name in sorted(added)],
        'inventoryAdditions': additions,
        'files': {name: sha((HERE/name).read_bytes()) for name in ['runtime.sql','definitions.sql','build.py']},
        'activation': 'NONE; final combined795 successor must inventory both helpers before source attestation',
        'businessRowsChangedDuringBuild': False}
    (HERE / 'component.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--archive', type=Path)
    args = parser.parse_args()
    result = build(args.archive)
    print(json.dumps({'changed': len(result['changed']), 'added': len(result['added']),
        'componentSha256': sha((HERE/'component.json').read_bytes())}))
