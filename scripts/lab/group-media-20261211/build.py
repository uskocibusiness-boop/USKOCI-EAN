#!/usr/bin/env python3
"""Rebuild MB07/O27 exactly from fresh LAB function preimages; no connection or mutation."""
import json,pathlib,re,hashlib
root=pathlib.Path(__file__).resolve().parent
pre=json.loads((root/'live-preimage.json').read_text())
def canonical_signature(signature):
 # pg_get_function_identity_arguments preserves parameter names; regprocedure
 # and DROP FUNCTION require only types. A finite type grammar keeps multiword
 # PostgreSQL types intact and refuses unknown syntax instead of guessing.
 m=re.fullmatch(r'([a-z_][a-z0-9_]*\.[a-z_][a-z0-9_]*)\((.*)\)',signature.strip(),re.I)
 if not m:raise ValueError('Unsupported routine identity: '+signature)
 types=[]
 type_pattern=r'(?:timestamp(?: with(?:out)? time zone)?|timestamptz|uuid|text|integer|bigint|boolean|jsonb|json|numeric|(?:private|public)\.[a-z_][a-z0-9_]*|agreements)(?:\[\])?'
 for argument in m.group(2).split(',') if m.group(2).strip() else []:
  item=re.fullmatch(r'(?:(?:[a-z_][a-z0-9_]*|"(?:[^\"]|\"\")+")\s+)?('+type_pattern+r')',re.sub(r'\s+',' ',argument.strip()),re.I)
  if not item:raise ValueError('Unsupported routine argument: '+argument)
  types.append(item.group(1).lower())
 return m.group(1).lower()+'('+','.join(types)+')'
# Validate every captured identity, including preserved functions, once. The
# original named signatures/definitions stay intact in live-preimage.json.
canonical_pre={x['signature']:canonical_signature(x['signature']) for x in pre}
byname={x['signature'].split('(')[0]:x for x in pre}
changed={}
def source(name):return byname[name]['definition']
def replace(s,old,new):
 assert s.count(old)==1,(old[:120],s.count(old))
 return s.replace(old,new)
def save(name,text):changed[name]=text
candidate=(root.parents[1]/'sql/group_photo_v5_20261211.candidate.sql').read_text()
writer=candidate[candidate.index('create function private.group_message_write_v5'):candidate.index('create or replace function public.rpc_read_group_messages_v5')]
writer=writer.replace('group_photo_uploads_v5','group_media_uploads_v5').replace('p_photo_asset_id','p_media_asset_id').replace('photo_asset_id','media_asset_id').replace('rpc_send_group_photo_message_v5','rpc_send_group_media_message_v5').replace("return receipt||jsonb_build_object('photoAssetId',p_media_asset_id);","return receipt;")
receipt=replace(source('private.group_message_receipt_v5'),"'authoritative',true);","'authoritative',true)||case when m.media_asset_id is null then '{}'::jsonb else jsonb_build_object('mediaAssetId',m.media_asset_id) end;")
save('private.group_message_receipt_v5',receipt)
reader=replace(source('public.rpc_read_group_messages_v5'),"'mine',x.sender_account_id=u) order by x.sequence)","'mine',x.sender_account_id=u)||case when x.media_asset_id is null then '{}'::jsonb else jsonb_build_object('media',(select private.group_media_metadata_v5(a) from private.group_media_uploads_v5 a where a.id=x.media_asset_id and a.attached_message_id=x.id and a.state='READY')) end order by x.sequence)")
save('public.rpc_read_group_messages_v5',reader)
can_send=replace(source('private.group_can_send_v5'),"and (g.requester_account_id=u", "and exists(select 1 from private.group_memberships_v5 live where live.group_id=g.id and live.ended_sequence is null and not private.closure_account_restricted(live.account_id) and not private.safety_pair_blocked(live.account_id,g.requester_account_id))\n and (g.requester_account_id=u")
save('private.group_can_send_v5',can_send)

# Every newly stored user-owned row is admitted into the ordinary erasure inventory.
save('private.closure_redaction_relations_v5',replace(source('private.closure_redaction_relations_v5'),"'private.agreement_voice_uploads_v1'","'private.agreement_voice_uploads_v1','private.group_media_uploads_v5'"))
save('private.closure_redaction_scope_v5',replace(source('private.closure_redaction_scope_v5'),"'private.agreement_voice_uploads_v1'","'private.agreement_voice_uploads_v1','private.group_media_uploads_v5'"))
patch=replace(source('private.closure_redaction_patch_v5'),"if r='private.agreement_voice_uploads_v1' then","if r='private.group_media_uploads_v5' then\n   if t->>'dispatch_state'='DISPATCHING' and (t->>'dispatch_deadline')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;\n   if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;\n   if exists(select 1 from storage.objects where bucket_id=case t->>'kind' when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;\n   return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);\n  end if;\n  if r='private.agreement_voice_uploads_v1' then")
patch=replace(patch,"elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.');","elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','media_asset_id',null);")
save('private.closure_redaction_patch_v5',patch)
block=replace(source('private.closure_blockers_v5'),"or exists(select 1 from private.agreement_voice_uploads_v1 where account_id=a and dispatch_state='DISPATCHING')","or exists(select 1 from private.agreement_voice_uploads_v1 where account_id=a and dispatch_state='DISPATCHING')\n or exists(select 1 from private.group_media_uploads_v5 where account_id=a and dispatch_state='DISPATCHING' and dispatch_deadline>statement_timestamp())")
save('private.closure_blockers_v5',block)
protect=replace(source('private.closure_erasure_media_protected_v5'),"union all select id from private.agreement_photo_uploads_v5 where account_id=a and storage_path=p","union all select id from private.agreement_photo_uploads_v5 where account_id=a and storage_path=p\n union select id from private.group_media_uploads_v5 where account_id=a and storage_path=p")
save('private.closure_erasure_media_protected_v5',protect)
# Existing voice guard remains authoritative for private chat, while the new group guard owns only its explicit namespace.
save('private.agreement_voice_storage_guard_v1',replace(source('private.agreement_voice_storage_guard_v1'),"if old.bucket_id <> 'agreement-voice' then","if old.bucket_id <> 'agreement-voice' or split_part(old.name,'/',2)='group-voice-v5' then"))
catalog=source('private.data_export_dataset_catalog')
entry=[dict(key='ownGroupMedia',fields=['id','groupId','messageId','kind','state','width','height','durationMs','byteSize','createdAt','cancelledAt','bytesIncluded'],dataClass='MEDIA_OBJECTS',ownershipFilter='t.account_id=REQUEST_ACCOUNT')]
catalog=catalog.rsplit(' $function$',1)[0]+(" || '"+json.dumps(entry,separators=(',',':'))+"'::jsonb $function$")
save('private.data_export_dataset_catalog',catalog)
snapshot=replace(source('private.data_export_snapshot'),"select 'ownAgreementVoice',","select 'ownGroupMedia',jsonb_build_object('id',t.id,'groupId',t.group_id,'messageId',t.attached_message_id,'kind',t.kind,'state',t.state,'width',t.width,'height',t.height,'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.admitted_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.group_media_uploads_v5 t where t.account_id=p_account_id\nunion all\nselect 'ownAgreementVoice',")
save('private.data_export_snapshot',snapshot)
# Support captures the exact attachment selected with the message; it never widens to the whole group.
support=source('private.support_reference_v5')
needle="content:=jsonb_build_object('groupId',gm.group_id,'sequence',gm.sequence::text,'body',gm.body,'createdAt',gm.created_at,'mine',gm.sender_account_id=a);"
support=replace(support,needle,needle+"\n  if gm.media_asset_id is not null then\n   perform pg_advisory_xact_lock(private.media_evidence_key_v5(gm.sender_account_id));\n   if not exists(select 1 from private.group_media_uploads_v5 p where p.id=gm.media_asset_id and p.attached_message_id=gm.id and p.state='READY') then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;\n   content:=content||jsonb_build_object('media',(select jsonb_build_array(private.group_media_metadata_v5(p)||jsonb_build_object('sha256',p.sanitized_sha256)) from private.group_media_uploads_v5 p where p.id=gm.media_asset_id));\n  end if;")
save('private.support_reference_v5',support)
capture=replace(source('private.support_capture_media_v5'),'p private.agreement_photo_uploads_v5;begin','p private.agreement_photo_uploads_v5;gm private.group_media_uploads_v5;begin')
capture=replace(capture,"if snapshot->>'kind'='AGREEMENT_MESSAGE' then","if snapshot->>'kind'='GROUP_MESSAGE' then\n   select * into gm from private.group_media_uploads_v5 where id=(x->>'assetId')::uuid and attached_message_id=(snapshot->>'id')::uuid;\n   if not found then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;\n   perform pg_advisory_xact_lock(private.media_evidence_key_v5(gm.account_id));\n   if gm.state<>'READY' or gm.sanitized_sha256 is distinct from x->>'sha256' or not exists(select 1 from storage.objects where bucket_id=case gm.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=gm.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;\n   insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(gm.id,gm.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;\n   continue;\n  end if;\n  if snapshot->>'kind'='AGREEMENT_MESSAGE' then")
save('private.support_capture_media_v5',capture)
service=replace(source('public.rpc_support_media_service_v5'),'p private.agreement_photo_uploads_v5;begin','p private.agreement_photo_uploads_v5;gm private.group_media_uploads_v5;begin')
service=replace(service,"select * into p from private.agreement_photo_uploads_v5 where id=p_asset_id", "select * into gm from private.group_media_uploads_v5 where id=p_asset_id and state='READY' and attached_message_id is not null;\n if found then\n  if c.account_id<>p_account_id then insert into private.support_operator_audit_v5(actor_account_id,action,case_id,grant_revision) values(p_account_id,'MEDIA_READ',c.id,g);end if;\n  if not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;\n  return jsonb_build_object('assetId',gm.id,'caseId',c.id,'bucket',case gm.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end,'path',gm.storage_path,'sha256',gm.sanitized_sha256,'contentType',case gm.kind when 'PHOTO' then 'image/jpeg' else 'audio/mp4' end,'byteSize',gm.byte_size,'authoritative',true);\n end if;\n select * into p from private.agreement_photo_uploads_v5 where id=p_asset_id")
save('public.rpc_support_media_service_v5',service)
(root/'derived.sql').write_text(writer+'\n'+'\n\n'.join(t+';' for t in changed.values())+'\n')
# Parent composes closure_source_digest once across all parallel packages. It must include the list below before requalification.
new_signatures=['private.group_media_metadata_v5(private.group_media_uploads_v5)','private.group_media_document_v5(private.group_media_uploads_v5)','private.group_message_write_v5(uuid,uuid,uuid,text,uuid)','private.group_media_message_guard_v5()','private.group_media_link_guard_v5()','private.group_media_storage_guard_v5()','public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)','public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)','public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)']
new_signatures=[canonical_signature(signature) for signature in new_signatures]
(root/'privacy-source-signatures.json').write_text(json.dumps(new_signatures,indent=2)+'\n')
# No fake export/closure binding is introduced. Changed source and catalog invalidate old proofs.
selected={**{k:byname[k] for k in changed},'public.rpc_send_group_message_v5':byname['public.rpc_send_group_message_v5']}
pins=[]
for x in selected.values():
 sig=canonical_pre[x['signature']]
 pins.append(dict(signature=sig,definition_md5=hashlib.md5(x['definition'].encode()).hexdigest(),owner=x['owner'],acl=x['acl']))
(root/'preflight-pins.json').write_text(json.dumps(pins,indent=2)+'\n')
print('Generated derived SQL:',len(changed),'modified functions;',len(new_signatures),'new privacy sources.')
header="""-- Generated by build.py from fresh LAB preimages; LAB fvyqqudqvizjrxaflhex only.
-- Native metadata fixtures are not physical-device or actual Storage-byte evidence.
BEGIN;
SET LOCAL lock_timeout='10s';
SET LOCAL statement_timeout='60s';
SET LOCAL search_path=pg_catalog,public;
SELECT pg_advisory_xact_lock(hashtextextended('USKOCI_GROUP_MEDIA_20261211',0));
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres' OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'GROUP_MEDIA_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM private.group_messages_v5)
  OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state='EXECUTING') OR EXISTS(SELECT 1 FROM public.data_export_requests WHERE status IN('REQUESTED','PROCESSING'))
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'GROUP_MEDIA_REQUIRES_EMPTY_UNBOUND_LAB';END IF;
 IF to_regclass('private.group_media_uploads_v5') IS NOT NULL OR to_regclass('private.group_photo_uploads_v5') IS NOT NULL THEN RAISE EXCEPTION 'GROUP_MEDIA_ALREADY_PRESENT';END IF;
END $target$;
"""
pins_json=json.dumps(pins,separators=(',',':')).replace("'","''")
header+="DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('"+pins_json+"'::jsonb) v LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature') WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM v->>'definition_md5' OR p.proacl::text IS DISTINCT FROM v->>'acl' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner') THEN RAISE EXCEPTION 'GROUP_MEDIA_PREIMAGE_DRIFT';END IF;END $pins$;\n"
full=(root/'core.sql').read_text()+'\n'+(root/'derived.sql').read_text()+'\n'+(root/'guards.sql').read_text()
(root/'forward.sql').write_text(header+full+'\nCOMMIT;\n')
# Restoration is lossless only while no group media exists. Otherwise use a reviewed data-preserving forward repair.
rollback="""-- Empty-data rollback only. Never erase an accepted attachment to roll back code.
BEGIN;
SET LOCAL lock_timeout='10s';
DO $rollback$ BEGIN
 IF current_user<>'postgres' OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'GROUP_MEDIA_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM private.group_media_uploads_v5) OR EXISTS(SELECT 1 FROM storage.objects WHERE split_part(name,'/',2) IN('group-photo-v5','group-voice-v5')) OR EXISTS(SELECT 1 FROM private.group_messages_v5 WHERE media_asset_id IS NOT NULL) THEN RAISE EXCEPTION 'GROUP_MEDIA_ROLLBACK_HAS_DATA';END IF;
END $rollback$;
DROP TRIGGER group_media_message_guard_v5 ON private.group_messages_v5;
DROP TRIGGER group_media_link_guard_v5 ON private.group_messages_v5;
DROP TRIGGER group_media_storage_guard_v5 ON storage.objects;
DROP POLICY group_media_no_client_v5 ON storage.objects;
"""
rollback+='\n'.join(x['definition']+';' for x in selected.values())+'\n'
for sig in reversed(new_signatures):rollback+='DROP FUNCTION '+sig+';\n'
rollback+="ALTER TABLE private.group_messages_v5 DROP CONSTRAINT group_messages_v5_content_check;\nALTER TABLE private.group_messages_v5 DROP COLUMN media_asset_id;\nALTER TABLE private.group_messages_v5 ADD CONSTRAINT group_messages_v5_body_check CHECK(char_length(body) between 1 and 2000 and body=btrim(body));\nDROP TABLE private.group_media_uploads_v5;\nUPDATE private.closure_dataset_catalog_v5 SET relations=array_remove(relations,'private.group_media_uploads_v5') WHERE data_class='MEDIA_OBJECTS';\nCOMMIT;\n"
# metadata helper is referenced by document: reversed signature order drops document before metadata; writer before table.
(root/'rollback.sql').write_text(rollback)
(root/'domain.sql').write_text((root/'core.sql').read_text()+'\n'+writer+'\n'+receipt+';\n'+reader+';\n'+can_send+';\n')
if (root/'behavioral-probe.sql').exists():
 (root/'native-rollback-probe.sql').write_text(header+full+'\n'+(root/'behavioral-probe.sql').read_text()+'\nROLLBACK;\n')
print('Built forward/rollback/domain; no source digest or legal binding fabricated.')

# Read-only readiness and postimage proofs are generated from these exact bodies.
pin_guard=header[header.index('DO $pins$'):]
(root/'preflight.sql').write_text(header+"SELECT jsonb_build_object('status','GROUP_MEDIA_PREFLIGHT_READY','projectRef','fvyqqudqvizjrxaflhex','changedFunctions',"+str(len(selected))+",'newFunctions',"+str(len(new_signatures))+");\nROLLBACK;\n")
expected=[]
signatures={x['signature'].split('(')[0]:x['signature'] for x in pins}
signatures.update({x.split('(')[0]:x for x in new_signatures})
for m in re.finditer(r'(?ims)^create(?:\s+or\s+replace)?\s+function\s+([\w.]+)\s*\((.*?)\)\s+returns\b(.*?)\bas\s+(\$\w*\$)(.*?)\4\s*;',full):
 name=m.group(1);assert name in signatures,name
 expected.append({'signature':signatures[name],'sourceMd5':hashlib.md5(m.group(5).encode()).hexdigest()})
assert len(expected)==len(selected)+len(new_signatures),(len(expected),len(selected),len(new_signatures))
expected_json=json.dumps(expected,separators=(',',':')).replace("'","''")
check="""DO $postimage$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'GROUP_MEDIA_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('"""+expected_json+"""'::jsonb)e LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5' OR pg_get_userbyid(p.proowner)<>'postgres') THEN RAISE EXCEPTION 'GROUP_MEDIA_POSTIMAGE_DRIFT';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='private.group_media_uploads_v5'::regclass AND relrowsecurity)
  OR has_table_privilege('anon','private.group_media_uploads_v5','SELECT') OR has_table_privilege('authenticated','private.group_media_uploads_v5','SELECT')
  OR has_function_privilege('authenticated','public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)','EXECUTE')
  OR has_function_privilege('authenticated','public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)','EXECUTE')
  OR NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='group_media_no_client_v5' AND permissive='RESTRICTIVE') THEN RAISE EXCEPTION 'GROUP_MEDIA_AUTHORIZATION_DRIFT';END IF;
END $postimage$;
"""
(root/'readback.sql').write_text("BEGIN READ ONLY;\nSET LOCAL statement_timeout='60s';\n"+check+"""SELECT jsonb_build_object('status','LAB_GROUP_MEDIA_INSTALLED','projectRef','fvyqqudqvizjrxaflhex',
 'functions',(SELECT jsonb_agg(jsonb_build_object('signature',e->>'signature','sourceMd5',md5(p.prosrc),'definitionMd5',md5(pg_get_functiondef(p.oid)),'acl',p.proacl::text,'owner',pg_get_userbyid(p.proowner),'securityDefiner',p.prosecdef,'config',p.proconfig) ORDER BY e->>'signature')
  FROM jsonb_array_elements('"""+expected_json+"""'::jsonb)e JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')),
 'authUsers',(SELECT count(*) FROM auth.users),'storageObjects',(SELECT count(*) FROM storage.objects),'groupMediaRows',(SELECT count(*) FROM private.group_media_uploads_v5),
 'sourceDigest',private.closure_source_digest_v5(),'erasureDigest',private.closure_erasure_program_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),
 'privacyBindings',jsonb_build_object('closure',private.closure_binding_v5(),'erasure',private.closure_erasure_binding_v5(),'export',private.data_export_policy_binding(),'retention',private.retention_execution_binding()),
 'qualification','SQL_SOURCE_AND_AUTHORIZATION_ONLY_NOT_PROVIDER_OR_DEVICE') AS group_media_readback;\nCOMMIT;\n""")
def body(sql):
 return re.sub(r'(?m)^(?:BEGIN;|COMMIT;)\s*$','',sql)
(root/'native-replay-probe.sql').write_text("BEGIN;\n"+body((root/'forward.sql').read_text())+'\n'+body(rollback)+'\n'+pin_guard+
 "DO $restored$ BEGIN IF to_regclass('private.group_media_uploads_v5') IS NOT NULL OR EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='private.group_messages_v5'::regclass AND attname='media_asset_id' AND NOT attisdropped) THEN RAISE EXCEPTION 'GROUP_MEDIA_ROLLBACK_NOT_RESTORED';END IF;END $restored$;\n"+
 body((root/'forward.sql').read_text())+'\n'+check+'\n'+(root/'behavioral-probe.sql').read_text()+'\nROLLBACK;\n')
# pg_proc.prosrc hashes the function body's exact line endings. Normalize the
# generated artifacts before hashing so Windows and CI produce the same pins.
for name in ('derived.sql','domain.sql','forward.sql','rollback.sql','native-rollback-probe.sql','native-replay-probe.sql','preflight.sql','readback.sql','preflight-pins.json','privacy-source-signatures.json'):
 path=root/name
 path.write_text(path.read_text(encoding='utf-8'),encoding='utf-8',newline='\n')

# The LAB already has the first group-media cohort. This one-function,
# data-preserving upgrade installs the newer PROCESSING lease without replaying
# the empty-base package or touching another group's privacy definitions.
lease_pre=json.loads((root/'processing-lease-preimage.json').read_text(encoding='utf-8'))
lease_sig='public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)'
assert lease_pre['projectRef']=='fvyqqudqvizjrxaflhex' and lease_pre['signature']==lease_sig
assert lease_pre['owner']=='postgres' and lease_pre['acl']=='{postgres=X/postgres,service_role=X/postgres}'
assert lease_pre['source_md5']=='498782a64a82e1d7e1db28a289a7c342'
lease_match=re.search(r'(?ims)^create function public\.rpc_group_media_upload_service_v5\(.*?^end \$f\$;', (root/'core.sql').read_text(encoding='utf-8'))
assert lease_match, 'Upload RPC missing from core.sql'
lease_new=lease_match.group().replace('create function ', 'create or replace function ', 1)+'\n'
lease_post=next(x['sourceMd5'] for x in expected if x['signature']==lease_sig)
assert lease_post=='a6f9d59888bc29c7bee7543b16268227',lease_post
lease_old=lease_pre['definition'].rstrip()+(';\n' if not lease_pre['definition'].rstrip().endswith(';') else '\n')
lease_target="""DO $target$ BEGIN
 IF current_user<>'postgres' OR
 NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_WRONG_TARGET';END IF;
END $target$;
"""
def lease_pin(source_md5, label):
 return ("DO $pin$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_proc p "
  "WHERE p.oid='"+lease_sig+"'::regprocedure AND md5(p.prosrc)='"+source_md5+
  "' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') "
  "THEN RAISE EXCEPTION '"+label+"';END IF;END $pin$;\n")
lease_cohort=json.dumps([x for x in expected if x['signature']!=lease_sig],separators=(',',':')).replace("'","''")
lease_other=("DO $cohort$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('"+lease_cohort+
 "'::jsonb) e LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature') "
 "WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5') "
 "THEN RAISE EXCEPTION 'GROUP_MEDIA_OTHER_FUNCTION_DRIFT';END IF;END $cohort$;\n")
lease_forward=("BEGIN;\nSET LOCAL lock_timeout='10s';\nSET LOCAL statement_timeout='120s';\n"+
 lease_target+lease_other+lease_pin(lease_pre['source_md5'],'GROUP_MEDIA_PROCESSING_PREIMAGE_DRIFT')+
 lease_new+lease_pin(lease_post,'GROUP_MEDIA_PROCESSING_POSTIMAGE_DRIFT')+"COMMIT;\n")
lease_rollback=("BEGIN;\nSET LOCAL lock_timeout='10s';\n"+lease_target+
 "DO $empty$ BEGIN IF EXISTS(SELECT 1 FROM private.group_media_uploads_v5) "
 "OR EXISTS(SELECT 1 FROM storage.objects WHERE split_part(name,'/',2) IN('group-photo-v5','group-voice-v5')) "
 "THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_ROLLBACK_HAS_DATA';END IF;END $empty$;\n"+
 lease_pin(lease_post,'GROUP_MEDIA_PROCESSING_ROLLBACK_PREIMAGE_DRIFT')+
 lease_old+lease_pin(lease_pre['source_md5'],'GROUP_MEDIA_PROCESSING_ROLLBACK_DRIFT')+"COMMIT;\n")
lease_readback=("BEGIN READ ONLY;\n"+lease_target+lease_other+
 lease_pin(lease_post,'GROUP_MEDIA_PROCESSING_NOT_INSTALLED')+
 "SELECT jsonb_build_object('projectRef','fvyqqudqvizjrxaflhex','uploadSourceMd5',"
 "(SELECT md5(prosrc) FROM pg_proc WHERE oid='"+lease_sig+"'::regprocedure),"
 "'sourceDigest',private.closure_source_digest_v5(),"
 "'erasureDigest',private.closure_erasure_program_digest_v5(),"
 "'sourceBinding',private.closure_binding_v5(),"
 "'erasureBinding',private.closure_erasure_binding_v5(),"
 "'exportBinding',private.data_export_policy_binding(),"
 "'retentionBinding',private.retention_execution_binding()) AS processing_lease_readback;\nCOMMIT;\n")
def lease_body(sql):
 return re.sub(r'(?m)^(?:BEGIN(?: READ ONLY)?;|COMMIT;)\s*$', '', sql)
final_readback=lease_body((root.parent/'final-runtime-20261211/readback.sql').read_text(encoding='utf-8'))
group_readback=lease_body((root/'readback.sql').read_text(encoding='utf-8'))
lease_native=("BEGIN;\nSET LOCAL lock_timeout='10s';\nSET LOCAL statement_timeout='120s';\n"+
 lease_target+
 "DO $empty$ BEGIN IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) "
 "OR EXISTS(SELECT 1 FROM private.group_media_uploads_v5) "
 "THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_NATIVE_REQUIRES_EMPTY_LAB';END IF;END $empty$;\n"+
 lease_body(lease_forward)+lease_body(lease_rollback)+
 lease_pin(lease_pre['source_md5'],'GROUP_MEDIA_PROCESSING_ROLLBACK_DRIFT')+
 lease_body(lease_forward)+group_readback+final_readback+
 (root/'behavioral-probe.sql').read_text(encoding='utf-8')+"\nROLLBACK;\n")
for name,sql in [('processing-lease-forward.sql',lease_forward),
 ('processing-lease-rollback.sql',lease_rollback),
 ('processing-lease-readback.sql',lease_readback),
 ('processing-lease-native-probe.sql',lease_native)]:
 (root/name).write_text(sql,encoding='utf-8',newline='\n')

manifest={'package':'MB07_O27_GROUP_MEDIA','projectRef':'fvyqqudqvizjrxaflhex','status':'LAB_SQL_APPLIED_EXACT_READBACK_FEATURE_OFF','baseCommit':'0838907d6481eaa84b2d37cdc908dfe4194d2531',
 'modifiedFunctions':len(selected),'newFunctions':len(new_signatures),'newTables':['private.group_media_uploads_v5'],'expectedFunctions':expected,
 'files':{p.name:{'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted(root.iterdir()) if p.suffix in('.sql','.py','.json') and p.name not in('manifest.json','native-execution.json','local-verification.json')},
 'boundaries':['Base group-media SQL and PROCESSING lease are durably installed only on LAB','R10 export, erasure, source and retention bindings remain null','No authenticated Edge-to-Storage binary or physical S23/HONOR media proof; build flag remains off']}
(root/'manifest.json').write_text(json.dumps(manifest,indent=2,ensure_ascii=False)+'\n',encoding='utf-8',newline='\n')
print('Generated preflight/readback/rollback-replay and exact source manifest:',len(expected),'functions.')
