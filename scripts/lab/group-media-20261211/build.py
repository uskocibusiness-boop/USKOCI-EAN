#!/usr/bin/env python3
"""Rebuild MB07/O27 exactly from fresh LAB function preimages; no connection or mutation."""
import json,pathlib,re,hashlib
root=pathlib.Path(__file__).resolve().parent
pre=json.loads((root/'live-preimage.json').read_text())
pre.append(json.loads((root/'inbox-preimage.json').read_text()))
byname={x['signature'].split('(')[0]:x for x in pre}
changed={}
def source(name):return byname[name]['definition']
def replace(s,old,new):
 assert s.count(old)==1,(old[:120],s.count(old))
 return s.replace(old,new)
def save(name,text):changed[name]=text.rstrip()+'\n'
candidate=(root.parents[1]/'sql/group_photo_v5_20261211.candidate.sql').read_text()
writer=candidate[candidate.index('create function private.group_message_write_v5'):candidate.index('create or replace function public.rpc_read_group_messages_v5')]
writer=writer.replace('group_photo_uploads_v5','group_media_uploads_v5').replace('p_photo_asset_id','p_media_asset_id').replace('photo_asset_id','media_asset_id').replace('rpc_send_group_photo_message_v5','rpc_send_group_media_message_v5').replace("return receipt||jsonb_build_object('photoAssetId',p_media_asset_id);","return receipt;")
writer=replace(writer,"revoke all on function public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) from public,anon;","revoke all on function public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) from public,anon,authenticated,service_role;")
receipt=replace(source('private.group_message_receipt_v5'),"'authoritative',true);","'authoritative',true)||case when m.media_asset_id is null then '{}'::jsonb else jsonb_build_object('mediaAssetId',m.media_asset_id) end;")
save('private.group_message_receipt_v5',receipt)
reader=replace(source('public.rpc_read_group_messages_v5'),"'mine',x.sender_account_id=u) order by x.sequence)","'mine',x.sender_account_id=u)||case when x.media_asset_id is null then '{}'::jsonb else jsonb_build_object('media',(select private.group_media_metadata_v5(a) from private.group_media_uploads_v5 a where a.id=x.media_asset_id and a.attached_message_id=x.id and a.state='READY')) end order by x.sequence)")
save('public.rpc_read_group_messages_v5',reader)
can_send=replace(source('private.group_can_send_v5'),"and (g.requester_account_id=u", "and exists(select 1 from private.group_memberships_v5 live where live.group_id=g.id and live.ended_sequence is null and not private.closure_account_restricted(live.account_id) and not private.safety_pair_blocked(live.account_id,g.requester_account_id))\n and (g.requester_account_id=u")
save('private.group_can_send_v5',can_send)
inbox=replace(source('public.rpc_list_my_conversations_v1'),"'kind','TEXT','preview',nullif(left(btrim(m.body),240),'')", "'kind',coalesce(m.media_kind,'TEXT'),'preview',case when m.media_kind='VOICE' then null else nullif(left(btrim(m.body),240),'') end")
inbox=replace(inbox,'select x.id,x.created_at,x.sender_account_id,x.body from private.group_messages_v5 x',"select x.id,x.created_at,x.sender_account_id,x.body,media.kind media_kind from private.group_messages_v5 x\n      left join private.group_media_uploads_v5 media on media.id=x.media_asset_id and media.attached_message_id=x.id and media.state='READY'")
save('public.rpc_list_my_conversations_v1',inbox)

# Every newly stored user-owned row is admitted into the ordinary erasure inventory.
save('private.closure_redaction_relations_v5',replace(source('private.closure_redaction_relations_v5'),"'private.agreement_voice_uploads_v1'","'private.agreement_voice_uploads_v1','private.group_media_uploads_v5'"))
save('private.closure_redaction_scope_v5',replace(source('private.closure_redaction_scope_v5'),"'private.agreement_voice_uploads_v1'","'private.agreement_voice_uploads_v1','private.group_media_uploads_v5'"))
patch=replace(source('private.closure_redaction_patch_v5'),"if r='private.agreement_voice_uploads_v1' then","if r='private.group_media_uploads_v5' then\n   if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;\n   if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;\n   if exists(select 1 from storage.objects where bucket_id=case t->>'kind' when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;\n   return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);\n  end if;\n  if r='private.agreement_voice_uploads_v1' then")
patch=replace(patch,"elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.');","elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','media_asset_id',null);")
save('private.closure_redaction_patch_v5',patch)
block=replace(source('private.closure_blockers_v5'),"or exists(select 1 from private.agreement_voice_uploads_v1 where account_id=a and dispatch_state='DISPATCHING')","or exists(select 1 from private.agreement_voice_uploads_v1 where account_id=a and dispatch_state='DISPATCHING')\n or exists(select 1 from private.group_media_uploads_v5 where account_id=a and dispatch_state='DISPATCHING')")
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
service=replace(service,"select * into p from private.agreement_photo_uploads_v5 where id=p_asset_id", "select * into gm from private.group_media_uploads_v5 where id=p_asset_id and state='READY' and attached_message_id is not null;\n if found then\n  if c.account_id<>p_account_id then insert into private.support_operator_audit_v5(actor_account_id,action,case_id,grant_revision) values(p_account_id,'MEDIA_READ',c.id,g);end if;\n  return jsonb_build_object('assetId',gm.id,'caseId',c.id,'bucket',case gm.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end,'path',gm.storage_path,'sha256',gm.sanitized_sha256,'contentType',case gm.kind when 'PHOTO' then 'image/jpeg' else 'audio/mp4' end,'byteSize',gm.byte_size,'authoritative',true);\n end if;\n select * into p from private.agreement_photo_uploads_v5 where id=p_asset_id")
save('public.rpc_support_media_service_v5',service)
(root/'derived.sql').write_text(writer+'\n'+'\n\n'.join(t+';' for t in changed.values())+'\n')
# Parent composes closure_source_digest once across all parallel packages. It must include the list below before requalification.
new_signatures=['private.group_media_metadata_v5(private.group_media_uploads_v5)','private.group_media_document_v5(private.group_media_uploads_v5)','private.group_message_write_v5(uuid,uuid,uuid,text,uuid)','private.group_media_message_guard_v5()','private.group_media_link_guard_v5()','private.group_media_storage_guard_v5()','public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)','public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)','public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)']
(root/'privacy-source-signatures.json').write_text(json.dumps(new_signatures,indent=2)+'\n')
# No fake export/closure binding is introduced. Changed source and catalog invalidate old proofs.
selected={**{k:byname[k] for k in changed},'public.rpc_send_group_message_v5':byname['public.rpc_send_group_message_v5']}
pins=[]
for x in selected.values():
 # pg_get_function_identity_arguments output contains argument names; to_regprocedure needs only types.
 sig=re.sub(r'\b[a-z_][a-z0-9_]*\s+(?=(?:uuid|text|boolean|integer|jsonb|private\.|timestamp))','',x['signature'])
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
full=(root/'core.sql').read_text()+'\n'+(root/'derived.sql').read_bytes().decode()+'\n'+(root/'guards.sql').read_text()
def body_parts(text):
 match=re.search(r'\bAS\s+(\$[a-z_]*\$)([\s\S]*?)\1',text,re.I)
 assert match,text[:100]
 return match
# Existing routines retain their native canonical headers and ACLs. New
# routines are pinned by body plus explicit argument/result/security metadata.
post_pins=[]
for name,x in selected.items():
 if name in changed:definition=changed[name]
 else:
  old=body_parts(x['definition']);new=body_parts(writer[writer.index('create or replace function '+name):])
  definition=x['definition'][:old.start(2)]+new.group(2)+x['definition'][old.end(2):]
 prior=next(p for p in pins if p['signature'].split('(')[0]==name)
 post_pins.append({**prior,'definition_md5':hashlib.md5(definition.encode()).hexdigest()})
new_pins=[]
for signature in new_signatures:
 name=signature.split('(')[0]
 match=re.search(r'create(?: or replace)? function\s+'+re.escape(name)+r'\((.*?)\)\s*returns\s+(\w+)\s+language\s+(\w+)\s+(.*?)\bas\s+(\$[a-z_]*\$)([\s\S]*?)\5',full,re.I|re.S)
 assert match,signature
 args,result,language,options,_,body=match.groups()
 names=[p.strip().split()[0] for p in args.split(',')] if args.strip() else None
 acl='{postgres=X/postgres}'
 if name.startswith('public.'):
  acl='{postgres=X/postgres,'+('authenticated' if name=='public.rpc_send_group_media_message_v5' else 'service_role')+'=X/postgres}'
 new_pins.append(dict(signature=signature,source_md5=hashlib.md5(body.encode()).hexdigest(),owner='postgres',acl=acl,
  argument_names=names,result_type=result,language=language,security_definer=bool(re.search(r'\bsecurity\s+definer\b',options,re.I)),
  volatility='i' if re.search(r'\bimmutable\b',options,re.I) else 's' if re.search(r'\bstable\b',options,re.I) else 'v',config=['search_path=pg_catalog']))
(root/'postflight-pins.json').write_text(json.dumps({'existing':post_pins,'new':new_pins},indent=2)+'\n')
q=lambda obj:json.dumps(obj,separators=(',',':')).replace("'","''")
postflight="""DO $postflight$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('"""+q(post_pins)+"""'::jsonb) v LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
  WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM v->>'definition_md5' OR p.proacl::text IS DISTINCT FROM v->>'acl' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner') THEN RAISE EXCEPTION 'GROUP_MEDIA_POSTIMAGE_DRIFT';END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('"""+q(new_pins)+"""'::jsonb) v LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature') LEFT JOIN pg_language l ON l.oid=p.prolang
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM v->>'source_md5' OR p.proacl::text IS DISTINCT FROM v->>'acl'
  OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner' OR to_jsonb(p.proargnames) IS DISTINCT FROM nullif(v->'argument_names','null'::jsonb)
  OR pg_get_function_result(p.oid) IS DISTINCT FROM v->>'result_type' OR l.lanname IS DISTINCT FROM v->>'language'
  OR p.prosecdef IS DISTINCT FROM (v->>'security_definer')::boolean OR p.provolatile::text IS DISTINCT FROM v->>'volatility'
  OR to_jsonb(p.proconfig) IS DISTINCT FROM v->'config') THEN RAISE EXCEPTION 'GROUP_MEDIA_NEW_SOURCE_DRIFT';END IF;
 IF to_regclass('private.group_media_uploads_v5') IS NULL OR NOT(SELECT relrowsecurity FROM pg_class WHERE oid='private.group_media_uploads_v5'::regclass)
  OR has_table_privilege('authenticated','private.group_media_uploads_v5','SELECT') OR has_table_privilege('service_role','private.group_media_uploads_v5','SELECT')
  OR NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='private.group_messages_v5'::regclass AND attname='media_asset_id' AND atttypid='uuid'::regtype AND NOT attisdropped)
  OR (SELECT count(*) FROM pg_trigger WHERE tgname IN('group_media_message_guard_v5','group_media_link_guard_v5','group_media_storage_guard_v5') AND NOT tgisinternal AND tgenabled='O')<>3
  OR NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='storage.objects'::regclass AND polname='group_media_no_client_v5' AND NOT polpermissive AND polcmd='*')
  OR NOT EXISTS(SELECT 1 FROM private.closure_dataset_catalog_v5 WHERE data_class='MEDIA_OBJECTS' AND 'private.group_media_uploads_v5'=ANY(relations)) THEN RAISE EXCEPTION 'GROUP_MEDIA_SCHEMA_OR_ACL_DRIFT';END IF;
END $postflight$;
"""
(root/'postflight.sql').write_text(postflight)
(root/'forward.sql').write_text(header+full+'\n'+postflight+'\nCOMMIT;\n')
# Restoration is lossless only while no group media exists. Otherwise use a reviewed data-preserving forward repair.
rollback="""-- Empty-data rollback only. Never erase an accepted attachment to roll back code.
BEGIN;
SET LOCAL lock_timeout='10s';
DO $rollback$ BEGIN
 IF current_user<>'postgres' OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'GROUP_MEDIA_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM private.group_media_uploads_v5) OR EXISTS(SELECT 1 FROM storage.objects WHERE split_part(name,'/',2) IN('group-photo-v5','group-voice-v5')) OR EXISTS(SELECT 1 FROM private.group_messages_v5 WHERE media_asset_id IS NOT NULL) THEN RAISE EXCEPTION 'GROUP_MEDIA_ROLLBACK_HAS_DATA';END IF;
END $rollback$;
__POSTFLIGHT__
DROP TRIGGER group_media_message_guard_v5 ON private.group_messages_v5;
DROP TRIGGER group_media_link_guard_v5 ON private.group_messages_v5;
DROP TRIGGER group_media_storage_guard_v5 ON storage.objects;
DROP POLICY group_media_no_client_v5 ON storage.objects;
"""
rollback=rollback.replace('__POSTFLIGHT__',postflight)
rollback+='\n'.join(x['definition']+';' for x in selected.values())+'\n'
for sig in reversed(new_signatures):rollback+='DROP FUNCTION '+sig+';\n'
rollback+="ALTER TABLE private.group_messages_v5 DROP CONSTRAINT group_messages_v5_content_check;\nALTER TABLE private.group_messages_v5 DROP COLUMN media_asset_id;\nALTER TABLE private.group_messages_v5 ADD CONSTRAINT group_messages_v5_body_check CHECK(char_length(body)>=1 and char_length(body)<=2000 and body=btrim(body));\nDROP TABLE private.group_media_uploads_v5;\nUPDATE private.closure_dataset_catalog_v5 SET relations=array_remove(relations,'private.group_media_uploads_v5') WHERE data_class='MEDIA_OBJECTS';\n"
preimage_check=header[header.index('DO $pins$'):]
rollback+=preimage_check+"DO $restored$ BEGIN IF to_regclass('private.group_media_uploads_v5') IS NOT NULL OR EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='private.group_messages_v5'::regclass AND attname='media_asset_id' AND NOT attisdropped) THEN RAISE EXCEPTION 'GROUP_MEDIA_ROLLBACK_SCHEMA_REMAINS';END IF;END $restored$;\nCOMMIT;\n"
# metadata helper is referenced by document: reversed signature order drops document before metadata; writer before table.
(root/'rollback.sql').write_text(rollback)
(root/'domain.sql').write_text((root/'core.sql').read_text()+'\n'+writer+'\n'+receipt+';\n'+reader+';\n'+can_send+';\n'+inbox+';\n')
if (root/'behavioral-probe.sql').exists():
 capture="""CREATE TEMP TABLE group_media_schema_before ON COMMIT DROP AS SELECT private.closure_schema_digest_v5_139() AS digest,
 private.closure_source_digest_v5() AS source_digest,private.closure_erasure_program_digest_v5() AS erasure_digest,private.data_export_projection_sha_v5() AS export_digest;
DO $baseline$ BEGIN IF EXISTS(SELECT 1 FROM group_media_schema_before WHERE digest IS NULL OR source_digest IS NULL OR erasure_digest IS NULL OR export_digest IS NULL) THEN RAISE EXCEPTION 'GROUP_MEDIA_BASELINE_DIGEST_UNAVAILABLE';END IF;END $baseline$;
"""
 # Do not split/rejoin source lines: native pg_get_functiondef can retain CRLF
 # inside a body, and exact restoration must preserve those bytes too.
 rollback_body=re.sub(r'(?m)^BEGIN;\n','',rollback,count=1)
 assert rollback_body.endswith('COMMIT;\n')
 rollback_body=rollback_body[:-len('COMMIT;\n')]
 restored="""DO $reversible$ BEGIN
 IF EXISTS(SELECT 1 FROM group_media_schema_before WHERE digest IS DISTINCT FROM private.closure_schema_digest_v5_139()
  OR source_digest IS DISTINCT FROM private.closure_source_digest_v5() OR erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
  OR export_digest IS DISTINCT FROM private.data_export_projection_sha_v5()) THEN RAISE EXCEPTION 'GROUP_MEDIA_ROLLBACK_NOT_EXACT';END IF;
END $reversible$;
"""
 (root/'native-rollback-probe.sql').write_text(header+capture+full+'\n'+postflight+'\nSAVEPOINT group_media_behavior;\n'+(root/'behavioral-probe.sql').read_text()+
  '\nROLLBACK TO SAVEPOINT group_media_behavior;\nRELEASE SAVEPOINT group_media_behavior;\n'+rollback_body+restored+
  '\n-- Replay the same reviewed forward after exact restoration.\n'+full+'\n'+postflight+
  "SELECT jsonb_build_object('groupMediaNativeProbe','PASS','rollback','EXACT_PREIMAGE_AND_SCHEMA_RESTORED','replay','PASS','authUsers',(SELECT count(*) FROM auth.users),'storageObjects',(SELECT count(*) FROM storage.objects),'boundary','SQL_ROLES_METADATA_AND_SELECTED_SUPPORT_ONLY_NO_EDGE_OR_PHYSICAL_DEVICE') AS qualification;\nROLLBACK;\n")
(root/'readback.sql').write_text("BEGIN READ ONLY;\nSET LOCAL search_path=pg_catalog,public;\n"+postflight+"SELECT jsonb_build_object('groupMediaInstalled',true,'authUsers',(SELECT count(*) FROM auth.users),'storageObjects',(SELECT count(*) FROM storage.objects),'uploads',(SELECT count(*) FROM private.group_media_uploads_v5),'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),'exportDigest',private.data_export_projection_sha_v5()) AS readback;\nCOMMIT;\n")
print('Built forward/rollback/domain; no source digest or legal binding fabricated.')
