#!/usr/bin/env python3
"""Generate a guarded LAB-only candidate from complete pinned definitions; never contacts a server."""
from pathlib import Path
import hashlib
import json
import re

HERE = Path(__file__).resolve().parent
preimage = json.loads((HERE / 'preimage.json').read_text())
before = {f['name']: f for f in preimage['functions']}

def signature(f):
    args = ','.join(arg.strip().split(' ', 1)[1] for arg in f['identity_arguments'].split(',') if arg.strip())
    return f"{f['schema']}.{f['name']}({args})"

def replace_once(text, old, new):
    assert text.count(old) == 1, (old, text.count(old))
    return text.replace(old, new)

def statement(text):
    return text.rstrip().removesuffix(';') + ';\n'

def body(text):
    return re.search(r'AS \$function\$([\s\S]*?)\$function\$', text)[1]

def md5(text):
    return hashlib.md5(text.encode()).hexdigest()

definitions = (HERE / 'new-functions.sql').read_text()
after = {}
for match in re.finditer(r'CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?AS \$function\$[\s\S]*?\$function\$;', definitions):
    after[match[1].split('.')[1]] = match[0] + '\n'

for name in ('rpc_complete_data_export', 'rpc_fail_data_export', 'rpc_renew_data_export_lease'):
    value = before[name]['definition']
    value = replace_once(value, 'where id=p_attempt_id and receipt_id=r.id for update;',
        'where id=r.active_export_attempt_id and receipt_id=r.id and worker_claim_id=p_attempt_id for update;')
    if name == 'rpc_complete_data_export':
        value = replace_once(value, "if p_byte_length is distinct from a.byte_length or p_sha256 is distinct from a.sha256 then",
            "if p_byte_length is distinct from a.byte_length or p_sha256 is distinct from a.sha256\n"
            "   or a.uploaded_part_count<>cardinality(a.part_sha256) then")
        value = replace_once(value, 'set verified_at=v_now where id=a.id;', 'set verified_at=v_now,snapshot_text=null where id=a.id;')
    elif name == 'rpc_fail_data_export':
        value = replace_once(value, 'retry:=p_retryable and r.export_attempt_count<5;',
            'retry:=p_retryable and (r.export_attempt_count<5 or a.uploaded_part_count=cardinality(a.part_sha256));')
        value = replace_once(value,
            'set cleanup_not_before=greatest(lease_until,v_now),download_grant_id=null,download_grant_expires_at=null where id=a.id;',
            'set cleanup_not_before=case when retry then cleanup_not_before else greatest(lease_until,v_now) end,\n'
            ' snapshot_text=case when retry then snapshot_text end,worker_claim_id=null,\n'
            ' download_grant_id=null,download_grant_expires_at=null where id=a.id;')
    else:
        value = replace_once(value, "'attemptId',a.id", "'attemptId',a.worker_claim_id")
        value = replace_once(value, "least(v_now+interval '120 seconds',artifact_expires_at)",
            "least(v_now+interval '120 seconds',artifact_expires_at,case when uploaded_part_count<cardinality(part_sha256) then snapshot_expires_at else artifact_expires_at end)")
    after[name] = value

name = 'rpc_resolve_data_export_download'
after[name] = replace_once(before[name]['definition'], "'sha256',a.sha256,'md5',a.md5);",
    "'sha256',a.sha256,'md5',a.md5,'partSha256',a.part_sha256);")

name = 'rpc_claim_data_export_cleanup'
value = before[name]['definition']
value = replace_once(value, 'set cleanup_attempt_id=token,cleanup_deleted=null,',
    'set snapshot_text=null,worker_claim_id=null,cleanup_attempt_id=token,cleanup_deleted=null,')
value = replace_once(value, "if r.active_export_attempt_id=a.id and r.status='READY' then update public.data_export_requests set status='EXPIRED',updated_at=v_now where id=r.id; end if;",
    "if r.active_export_attempt_id=a.id and r.status in ('REQUESTED','PROCESSING','READY') then\n"
    "   update public.data_export_requests set status='EXPIRED',completed_at=coalesce(completed_at,v_now),cancelled_at=null,\n"
    "   failure_code=null,export_next_attempt_at=null,updated_at=v_now where id=r.id; end if;")
value = replace_once(value, "'objectPath',a.object_path);", "'objectPath',a.object_path,'byteLength',a.byte_length,'partCount',cardinality(a.part_sha256));")
after[name] = value

name = 'rpc_complete_data_export_cleanup'
after[name] = replace_once(before[name]['definition'],
    'snapshot_text=case when snapshot_expires_at<=v_now then null else snapshot_text end where id=a.id;',
    'snapshot_text=null,worker_claim_id=null where id=a.id;')

name = 'revoke_data_export_receipt'
after[name] = replace_once(before[name]['definition'],
    'set download_grant_id=null,download_grant_expires_at=null,cleanup_not_before=greatest(lease_until,v_now)',
    'set snapshot_text=null,worker_claim_id=null,download_grant_id=null,download_grant_expires_at=null,cleanup_not_before=greatest(lease_until,v_now)')

name = 'closure_redaction_patch_v5'
after[name] = replace_once(before[name]['definition'],
    "where bucket_id='data-export-artifacts' and name=t->>'object_path')",
    "where bucket_id='data-export-artifacts'\n"
    "    and (name=t->>'object_path' or left(name,length(t->>'object_path')+1)=(t->>'object_path')||'.'))")

for name, account in [('rpc_start_account_closure_execution', 'u'), ('rpc_claim_account_closure_action_service', 'e.account_id')]:
    after[name] = replace_once(before[name]['definition'],
        f"union select 'data-export-artifacts',object_path from private.data_export_artifacts where account_id={account}",
        "union select 'data-export-artifacts',case when export_part.i=0 then export_artifact.object_path else export_artifact.object_path||'.'||export_part.i::text||'.part' end\n"
        "   from private.data_export_artifacts export_artifact cross join lateral generate_series(0,cardinality(export_artifact.part_sha256)-1) export_part(i)\n"
        f"   where export_artifact.account_id={account}")

# Pin the whole export lifecycle, including the new part ACK, in the existing fail-closed R10 inventory.
# No readiness literal, policy publication, binding or attestation is advanced here.
new_signatures = {
    'data_export_part_document': 'private.data_export_part_document(private.data_export_artifacts)',
    'rpc_record_data_export_part': 'public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)',
}
export_signatures = sorted({signature(f) for f in before.values() if 'data_export' in f['name']} | set(new_signatures.values()))
normalize = lambda value: re.sub(r'\s+', '', value)
name = 'closure_erasure_program_digest_v5'
value = before[name]['definition']
existing = {normalize(s) for s in re.findall(r"'((?:public|private)\.[^']+\))'", value)}
added_erasure = [s for s in export_signatures if normalize(s) not in existing]
value = replace_once(value, 'with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[\n',
    'with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[\n' + ''.join(f"  '{s}',\n" for s in added_erasure))
after[name] = value
name = 'closure_source_digest_v5'
value = before[name]['definition']
existing = {normalize(s) for s in re.findall(r"'((?:public|private)\.[^']+\))'", value)}
added_source = [s for s in export_signatures if normalize(s) not in existing]
value = replace_once(value, "from unnest(array['private.capture_agreement_media_v5", "from unnest(array[" + ''.join(f"'{s}'," for s in added_source) + "'private.capture_agreement_media_v5")
value = replace_once(value, 'having count(*)=164', f'having count(*)={164 + len(added_source)}')
after[name] = value

schema = """ALTER TABLE private.data_export_artifacts
 ADD COLUMN part_sha256 text[],
 ADD COLUMN uploaded_part_count integer NOT NULL DEFAULT 0,
 ADD COLUMN worker_claim_id uuid;
-- Existing admitted artifacts have one part and keep their original exact object path.
UPDATE private.data_export_artifacts SET part_sha256=ARRAY[sha256],
 uploaded_part_count=CASE WHEN verified_at IS NOT NULL THEN 1 ELSE 0 END,worker_claim_id=id;
ALTER TABLE private.data_export_artifacts
 ALTER COLUMN part_sha256 SET NOT NULL,
 DROP CONSTRAINT data_export_artifacts_byte_length_check,
 ADD CONSTRAINT data_export_artifacts_byte_length_check CHECK (byte_length>0),
 ADD CONSTRAINT export_artifact_parts_shape CHECK (
   array_ndims(part_sha256)=1 AND array_lower(part_sha256,1)=1
   AND cardinality(part_sha256)=(byte_length-1)/8388608+1
   AND array_position(part_sha256,NULL) IS NULL
   AND array_to_string(part_sha256,',') ~ '^[a-f0-9]{64}(,[a-f0-9]{64})*$'
   AND uploaded_part_count BETWEEN 0 AND cardinality(part_sha256));
-- A bounded raw part may split a UTF8 character; it is not an independent JSON document.
UPDATE storage.buckets SET allowed_mime_types=ARRAY['application/octet-stream'] WHERE id='data-export-artifacts';
"""
new_acl = ''.join(f"ALTER FUNCTION {sig} OWNER TO postgres;\nREVOKE ALL ON FUNCTION {sig} FROM PUBLIC,anon,authenticated,service_role;\n" +
    (f"GRANT EXECUTE ON FUNCTION {sig} TO service_role;\n" if sig.startswith('public.') else '') for sig in new_signatures.values())
(HERE / 'schema.sql').write_text(schema)
complete_definitions = ''.join(statement(value) for value in after.values()) + new_acl
(HERE / 'definitions.sql').write_text(complete_definitions)

guard = """ IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_WRONG_TARGET'; END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_READINESS_NOT_CLOSED'; END IF;
"""

def quote(value):
    return "'" + value.replace("'", "''") + "'"

def checks(post=False):
    lines = []
    for name, f in before.items():
        source = md5(body(after[name])) if post and name in after else f['body_md5']
        lines.append(f""" IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure({quote(signature(f))})
 AND md5(p.prosrc)={quote(source)} AND pg_get_userbyid(p.proowner)={quote(f['owner'])}
 AND p.proacl::text IS NOT DISTINCT FROM {quote(f['acl']) if f['acl'] is not None else 'NULL'}
 AND p.prosecdef={str(f['security_definer']).lower()} AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind={quote(f['kind'])} AND p.provolatile={quote(f['volatility'])} AND p.proparallel={quote(f['parallel'])}
 AND p.proisstrict={str(f['strict']).lower()} AND p.proretset={str(f['returns_set']).lower()} AND p.proleakproof={str(f['leakproof']).lower()}
 AND pg_get_function_result(p.oid)={quote(f['returns'])} AND p.pronargdefaults={f['default_argument_count']}
 AND md5(pg_get_function_arguments(p.oid))={quote(f['pinned_arguments_md5'])}
 AND p.procost={f['cost']} AND p.prorows={f['rows']}
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname={quote(f['language'])})) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL={quote(signature(f))}; END IF;
""")
    for name, sig in new_signatures.items():
        if post:
            acl = '{postgres=X/postgres,service_role=X/postgres}' if sig.startswith('public.') else '{postgres=X/postgres}'
            lines.append(f""" IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('{sig}') AND md5(p.prosrc)='{md5(body(after[name]))}'
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{acl}' AND p.prosecdef
 AND p.proconfig=ARRAY['search_path=pg_catalog']) THEN RAISE EXCEPTION 'LAB_EXPORT_PARTS_NEW_SOURCE_DRIFT'; END IF;
""")
        else:
            schema_name, function_name = sig.split('(')[0].split('.')
            lines.append(f" IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='{schema_name}' AND p.proname='{function_name}') THEN RAISE EXCEPTION 'LAB_EXPORT_PARTS_NEW_FUNCTION_EXISTS'; END IF;\n")
    return ''.join(lines)

pre = guard + checks() + """ IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='private' AND table_name='data_export_artifacts'
 AND column_name IN ('part_sha256','uploaded_part_count','worker_claim_id')) THEN RAISE EXCEPTION 'LAB_EXPORT_PARTS_COLUMNS_EXIST'; END IF;
 IF EXISTS(SELECT 1 FROM private.data_export_artifacts a JOIN public.data_export_requests r ON r.active_export_attempt_id=a.id
 WHERE r.status='PROCESSING' AND a.verified_at IS NULL AND a.lease_until>clock_timestamp()) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_WORKER_IN_FLIGHT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='data-export-artifacts' AND name=id AND NOT public
 AND file_size_limit=8388608 AND allowed_mime_types=ARRAY['application/json']) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_BUCKET_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='private.data_export_artifacts'::regclass
 AND relrowsecurity AND relforcerowsecurity AND pg_get_userbyid(relowner)='postgres'
 AND relacl::text='{postgres=arwdDxtm/postgres}') THEN RAISE EXCEPTION 'LAB_EXPORT_PARTS_TABLE_AUTHORITY_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='private.data_export_artifacts'::regclass
 AND conname='data_export_artifacts_byte_length_check' AND convalidated
 AND pg_get_constraintdef(oid,true)='CHECK (byte_length >= 1 AND byte_length <= 8388608)') THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_OLD_BYTE_BOUND_DRIFT'; END IF;
"""
header = '-- LAB-only reviewed candidate. No policy, paid provider, DEV or public-PROD mutation.\n'
begin = "BEGIN;\nSET LOCAL search_path=pg_catalog;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n"
def block(tag, content):
    return f'DO ${tag}$ BEGIN\n{content}END ${tag}$;\n'
post = guard + checks(True) + """ IF NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='data-export-artifacts' AND name=id AND NOT public
 AND file_size_limit=8388608 AND allowed_mime_types=ARRAY['application/octet-stream']) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_BUCKET_DRIFT'; END IF;
"""
(HERE / 'preflight.sql').write_text(header + begin.replace('BEGIN;', 'BEGIN READ ONLY;') + block('preflight', pre) +
    "SELECT count(*) AS existing_artifacts, count(*) FILTER(WHERE byte_length>8388608) AS large_artifacts FROM private.data_export_artifacts;\nCOMMIT;\n")
(HERE / 'forward.sql').write_text(header + begin + block('preflight', pre) + schema + complete_definitions + block('postflight', post) + 'COMMIT;\n')
restore = ''.join(statement(before[name]['definition']) for name in reversed(list(after)) if name in before)
restore += ''.join(f'DROP FUNCTION {sig} RESTRICT;\n' for sig in reversed(list(new_signatures.values())))
restore += """ALTER TABLE private.data_export_artifacts DROP CONSTRAINT export_artifact_parts_shape,
 DROP CONSTRAINT data_export_artifacts_byte_length_check,
 ADD CONSTRAINT data_export_artifacts_byte_length_check CHECK (byte_length>=1 AND byte_length<=8388608),
 DROP COLUMN worker_claim_id,DROP COLUMN uploaded_part_count,DROP COLUMN part_sha256;
UPDATE storage.buckets SET allowed_mime_types=ARRAY['application/json'] WHERE id='data-export-artifacts';
"""
rollback_guard = """ IF EXISTS(SELECT 1 FROM private.data_export_artifacts WHERE byte_length>8388608 OR cardinality(part_sha256)>1)
 OR EXISTS(SELECT 1 FROM public.data_export_requests WHERE status IN ('REQUESTED','PROCESSING') AND active_export_attempt_id IS NOT NULL) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_ROLLBACK_HAS_NEW_LIFECYCLE_DATA'; END IF;
"""
(HERE / 'rollback-definitions.sql').write_text(restore)
(HERE / 'rollback.sql').write_text(header + begin + block('rollback_preflight', post + rollback_guard) + restore + block('restored', guard + checks()) + 'COMMIT;\n')
manifest = {
    'project': 'fvyqqudqvizjrxaflhex', 'candidateOnly': True, 'sourceHead': preimage['source_head'], 'partBytes': 8388608,
    'projectionChanged': False, 'policyActivated': False, 'readinessAdvanced': False,
    'newColumns': ['part_sha256', 'uploaded_part_count', 'worker_claim_id'],
    'changed': [{'signature': signature(before[name]), 'beforeBodyMd5': before[name]['body_md5'], 'afterBodyMd5': md5(body(value))}
        for name, value in after.items() if name in before],
    'added': [{'signature': new_signatures[name], 'bodyMd5': md5(body(after[name]))} for name in new_signatures],
    'r10SourceInventoryAdded': added_source, 'r10ErasureInventoryAdded': added_erasure,
    'preservedProjection': {name: before[name]['body_md5'] for name in ['data_export_snapshot','data_export_dataset_catalog','data_export_policy_binding','data_export_projection_sha_v5'] if name in before},
    'preimageBasis': 'AI006 current metadata plus reviewed, not-yet-asserted-live SQL006 postimage; exact runtime preflight is mandatory',
    'files': {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(HERE.glob('*')) if p.suffix in ('.sql', '.py', '.md') or p.name in ('preimage.json','bucket-preimage.json')},
}
(HERE / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
print(json.dumps({'changedFunctions':len(manifest['changed']), 'newFunctions':len(manifest['added']),
    'r10SourceCount':164+len(added_source), 'projectionChanged':False, 'candidateOnly':True}))
