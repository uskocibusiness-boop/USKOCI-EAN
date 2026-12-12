#!/usr/bin/env python3
"""Bounded recovery delta over the already installed 2026-12-11 group media.

No network or database writes. The historical applied package remains intact.
"""
import copy
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PRE = json.loads((ROOT / 'live-preimage.json').read_text())
SCHEMA = json.loads((ROOT / 'schema-preimage.json').read_text())[0]['metadata']
BY_NAME = {x['signature'].split('(')[0]: x for x in PRE}
changed = {}


def replace(text, old, new):
    assert text.count(old) == 1, (old[:100], text.count(old))
    return text.replace(old, new)


def q(value):
    return "'" + json.dumps(value, separators=(',', ':'), ensure_ascii=False).replace("'", "''") + "'::jsonb"


def write(name, value):
    (ROOT / name).write_bytes(value.encode())


name = 'private.group_media_document_v5'
changed[name] = replace(BY_NAME[name]['definition'], "'kind',a.kind,'state',a.state,",
    "'kind',a.kind,'state',case when a.state='CANCELLED' and a.dispatch_state='DISPATCHING' then 'CANCELLING' else a.state end,")
name = 'public.rpc_group_media_upload_service_v5'
text = BY_NAME[name]['definition']
text = replace(text, "or p_operation not in('LIST','CLAIM','READ','CANCEL','STAGE','DISPATCH','SETTLE','FAIL')",
    "or p_operation is null or p_operation not in('LIST','CLAIM','READ','CANCEL','STAGE','DISPATCH','SETTLE','EXPIRE','FAIL')")
assert text.count("attached_message_id is null and state not in('FAILED','CANCELLED')") == 2
text = text.replace("attached_message_id is null and state not in('FAILED','CANCELLED')",
    "attached_message_id is null and(state not in('FAILED','CANCELLED') or dispatch_state='DISPATCHING')")
text = replace(text, "p_operation in('READ','DISPATCH')", "p_operation in('READ','DISPATCH','EXPIRE')")
text = replace(text, "if not present then\n   insert into private.group_media_uploads_v5", """if not present then
   -- Cancel-before-claim creates a durable row and shares the account admission
   -- budget. Cancelling an existing upload never needs a new admission slot.
   media_kind:=v->>'kind';
   perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media-admission:'||p_account_id::text,137));
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and kind=media_kind and admitted_at>clock_timestamp()-interval '24 hours')>=(case media_kind when 'PHOTO' then 120 else 60 end)
    or(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and kind=media_kind and admitted_at>clock_timestamp()-interval '1 minute')>=(case media_kind when 'PHOTO' then 12 else 6 end) then raise exception 'MEDIA_RATE_LIMITED' using errcode='54000';end if;
   insert into private.group_media_uploads_v5""")
text = replace(text, "a.attached_message_id is null and a.state<>'CANCELLED'",
    "a.attached_message_id is null and a.state not in('FAILED','CANCELLED')")
text = replace(text, "elsif p_operation='SETTLE' then", """elsif p_operation='EXPIRE' then
  -- Storage INSERT takes the same ledger row lock, after the closure lock.
  -- A cancelled/expired first INSERT cannot race this exact-path absence test.
  if a.dispatch_state='DISPATCHING' and(a.state='CANCELLED' or a.dispatch_deadline<=clock_timestamp())
   and not exists(select 1 from storage.objects where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then
   update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome='REJECTED',state=case when state='CANCELLED' then state else 'FAILED' end where id=a.id returning * into a;
  end if;
 elsif p_operation='SETTLE' then""")
text = replace(text, "update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome=v->>'outcome'",
    "if v->>'outcome'='REJECTED' and exists(select 1 from storage.objects where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;\n  update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome=v->>'outcome'")
assert "dispatch_deadline=clock_timestamp()+interval '60 seconds'" in text
changed[name] = text
name = 'private.group_media_storage_guard_v5'
changed[name] = replace(BY_NAME[name]['definition'], "if a.dispatch_state<>'DISPATCHING'",
    "if a.state<>'STAGED' or a.dispatch_state<>'DISPATCHING'")
assert 'pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id))' in changed[name]
assert 'private.closure_account_restricted(a.account_id)' in changed[name]
name = 'public.rpc_list_my_conversations_v1'
text = replace(BY_NAME[name]['definition'], "'kind','TEXT','preview',nullif(left(btrim(m.body),240),'')",
    "'kind',coalesce(m.media_kind,'TEXT'),'preview',case when m.media_kind='VOICE' then null else nullif(left(btrim(m.body),240),'') end")
text = replace(text, 'select x.id,x.created_at,x.sender_account_id,x.body from private.group_messages_v5 x',
    "select x.id,x.created_at,x.sender_account_id,x.body,media.kind media_kind from private.group_messages_v5 x\n      left join private.group_media_uploads_v5 media on media.id=x.media_asset_id and media.attached_message_id=x.id and media.state='READY'")
changed[name] = text

send = 'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)'
schema_delta = """ALTER TABLE private.group_media_uploads_v5 ADD CONSTRAINT group_media_failure_state_v5 CHECK(failure_reason IS NULL OR state='FAILED');
ALTER TABLE private.group_media_uploads_v5 ADD CONSTRAINT group_media_ready_transfer_v5 CHECK(state<>'READY' OR(dispatch_state='SETTLED' AND dispatch_outcome='STORED' AND storage_path IS NOT NULL));
DROP INDEX private.group_media_uploads_unattached_v5;
CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5(account_id,group_id,admitted_at DESC)
 WHERE attached_message_id IS NULL AND(state NOT IN('FAILED','CANCELLED') OR dispatch_state='DISPATCHING');
"""
definitions = '\n'.join(value + ';\n' for value in changed.values()) + '\nREVOKE EXECUTE ON FUNCTION ' + send + ' FROM service_role;\n'
write('definitions.sql', definitions)
write('schema-delta.sql', schema_delta)
domain = schema_delta + definitions
write('domain.sql', domain)
original_pins = []
post_pins = []
for item in PRE:
    original = hashlib.md5(item['definition'].encode()).hexdigest()
    assert original == item['definition_md5'], item['signature']
    pin = {key: item[key] for key in ('signature', 'definition_md5', 'owner', 'acl')}
    original_pins.append(pin)
    post = dict(pin)
    post['definition_md5'] = hashlib.md5(changed.get(item['signature'].split('(')[0], item['definition']).encode()).hexdigest()
    if item['signature'] == send:
        post['acl'] = '{postgres=X/postgres,authenticated=X/postgres}'
    post_pins.append(post)
write('preflight-pins.json', json.dumps(original_pins, indent=2) + '\n')
write('postflight-pins.json', json.dumps(post_pins, indent=2) + '\n')

post_schema = copy.deepcopy(SCHEMA)
post_schema['constraints'] += [
    dict(conname='group_media_failure_state_v5', definition="CHECK (failure_reason IS NULL OR state = 'FAILED'::text)", condeferred=False, condeferrable=False),
    dict(conname='group_media_ready_transfer_v5', definition="CHECK (state <> 'READY'::text OR dispatch_state = 'SETTLED'::text AND dispatch_outcome = 'STORED'::text AND storage_path IS NOT NULL)", condeferred=False, condeferrable=False),
]
post_schema['constraints'].sort(key=lambda x: x['conname'])
for index in post_schema['indexes']:
    if index['indexname'] == 'group_media_uploads_unattached_v5':
        index['indexdef'] = "CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5 USING btree (account_id, group_id, admitted_at DESC) WHERE ((attached_message_id IS NULL) AND ((state <> ALL (ARRAY['FAILED'::text, 'CANCELLED'::text])) OR (dispatch_state = 'DISPATCHING'::text)))"
write('schema-postimage.json', json.dumps(post_schema, indent=2) + '\n')
schema_query = """SELECT jsonb_build_object(
 'columns',(SELECT jsonb_agg(jsonb_build_object('attnum',a.attnum,'attname',a.attname,'type',format_type(a.atttypid,a.atttypmod),'attnotnull',a.attnotnull,'default_expr',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum) FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE a.attrelid='private.group_media_uploads_v5'::regclass AND a.attnum>0 AND NOT a.attisdropped),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('conname',c.conname,'definition',pg_get_constraintdef(c.oid,true),'condeferrable',c.condeferrable,'condeferred',c.condeferred) ORDER BY c.conname) FROM pg_constraint c WHERE c.conrelid='private.group_media_uploads_v5'::regclass AND c.contype<>'n'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('indexname',indexname,'indexdef',indexdef) ORDER BY indexname) FROM pg_indexes WHERE schemaname='private' AND tablename='group_media_uploads_v5'))"""
write('schema-readback-query.sql', schema_query + ';\n')


def pins_check(pins, phase):
    return """DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements(""" + q(pins) + """) v LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
 WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM v->>'definition_md5' OR p.proacl::text IS DISTINCT FROM v->>'acl'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner') THEN RAISE EXCEPTION 'GROUP_RECOVERY_""" + phase + """_DRIFT';END IF;END $pins$;
"""


def schema_check(expected, phase):
    return "DO $schema$ DECLARE actual jsonb;BEGIN\n" + schema_query.replace('SELECT jsonb_build_object(', 'SELECT jsonb_build_object(', 1) + ' INTO actual;\nIF actual IS DISTINCT FROM ' + q(expected) + " THEN RAISE EXCEPTION 'GROUP_RECOVERY_" + phase + "_SCHEMA_DRIFT';END IF;END $schema$;\n"


target = """DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres' OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'GROUP_RECOVERY_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM private.group_media_uploads_v5)
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state='EXECUTING') OR EXISTS(SELECT 1 FROM public.data_export_requests WHERE status IN('REQUESTED','PROCESSING'))
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'GROUP_RECOVERY_REQUIRES_EMPTY_UNBOUND_LAB';END IF;
END $target$;
"""
header = """-- LAB fvyqqudqvizjrxaflhex only. Bounded delta; no legal/export/closure binding is manufactured.
BEGIN;
SET LOCAL lock_timeout='10s';
SET LOCAL statement_timeout='60s';
SET LOCAL search_path=public,pg_catalog;
SELECT pg_advisory_xact_lock(hashtextextended('USKOCI_GROUP_MEDIA_RECOVERY_20261211',0));
"""
preflight = target + pins_check(original_pins, 'PREIMAGE') + schema_check(SCHEMA, 'PREIMAGE')
postflight = pins_check(post_pins, 'POSTIMAGE') + schema_check(post_schema, 'POSTIMAGE')
write('preflight.sql', preflight)
write('postflight.sql', postflight)
write('forward.sql', header + preflight + domain + postflight + 'COMMIT;\n')

restoration = ''
for item in PRE:
    restoration += item['definition'] + ';\nREVOKE ALL ON FUNCTION ' + item['signature'] + ' FROM public,anon,authenticated,service_role;\n'
    for role in ('authenticated', 'service_role'):
        if role + '=X/postgres' in item['acl']:
            restoration += 'GRANT EXECUTE ON FUNCTION ' + item['signature'] + ' TO ' + role + ';\n'
restoration += 'ALTER TABLE private.group_media_uploads_v5 DROP CONSTRAINT group_media_failure_state_v5;\nALTER TABLE private.group_media_uploads_v5 DROP CONSTRAINT group_media_ready_transfer_v5;\nDROP INDEX private.group_media_uploads_unattached_v5;\n'
restoration += next(x['indexdef'] for x in SCHEMA['indexes'] if x['indexname'] == 'group_media_uploads_unattached_v5') + ';\n'
rollback_body = target + postflight + restoration + pins_check(original_pins, 'RESTORED') + schema_check(SCHEMA, 'RESTORED')
write('rollback.sql', header + rollback_body + 'COMMIT;\n')
capture = """CREATE TEMP TABLE group_recovery_before ON COMMIT DROP AS SELECT private.closure_schema_digest_v5_139() AS schema_digest,
 private.closure_source_digest_v5() AS source_digest,private.closure_erasure_program_digest_v5() AS erasure_digest,private.data_export_projection_sha_v5() AS export_digest;
DO $baseline$ BEGIN IF EXISTS(SELECT 1 FROM group_recovery_before WHERE schema_digest IS NULL OR source_digest IS NULL OR erasure_digest IS NULL OR export_digest IS NULL) THEN RAISE EXCEPTION 'GROUP_RECOVERY_BASELINE_UNAVAILABLE';END IF;END $baseline$;
"""
reversed_check = """DO $reversed$ BEGIN IF EXISTS(SELECT 1 FROM group_recovery_before WHERE schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139()
 OR source_digest IS DISTINCT FROM private.closure_source_digest_v5() OR erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
 OR export_digest IS DISTINCT FROM private.data_export_projection_sha_v5()) THEN RAISE EXCEPTION 'GROUP_RECOVERY_ROLLBACK_NOT_EXACT';END IF;END $reversed$;
"""
write('native-rollback-probe.sql', header + preflight + capture + domain + postflight + '\nSAVEPOINT group_recovery_fixture;\n' +
    (ROOT / 'behavioral-probe.sql').read_text() + '\nROLLBACK TO SAVEPOINT group_recovery_fixture;\nRELEASE SAVEPOINT group_recovery_fixture;\n' +
    rollback_body + reversed_check + '\n-- Replay the exact bounded forward after restoring the live preimages.\n' + preflight + domain + postflight +
    "SELECT jsonb_build_object('groupMediaRecovery','PASS','rollback','EXACT_FUNCTION_ACL_SCHEMA_AND_FOUR_DIGESTS','replay','PASS','boundary','SQL_ROLES_METADATA_AND_SELECTED_SUPPORT_NO_HTTP_OR_DEVICE') AS qualification;\nROLLBACK;\n")
write('readback.sql', "BEGIN READ ONLY;\nSET LOCAL search_path=public,pg_catalog;\n" + postflight +
    "SELECT jsonb_build_object('groupMediaRecoveryInstalled',true,'authUsers',(SELECT count(*) FROM auth.users),'storageObjects',(SELECT count(*) FROM storage.objects),'uploads',(SELECT count(*) FROM private.group_media_uploads_v5),'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),'exportDigest',private.data_export_projection_sha_v5()) AS readback;\nCOMMIT;\n")
print('Generated bounded recovery: four definitions, one ACL, two checks, one index; 60-second dispatch_deadline preserved.')
