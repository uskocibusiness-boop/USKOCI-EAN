#!/usr/bin/env python3
"""Reproduce the O-10 successor to qualified771. Offline; never attest/apply."""
from pathlib import Path
import hashlib
import json
import os
import re

HERE = Path(__file__).resolve().parent
PREIMAGE_SHA = '39ffd0ff1af07bb5f1e163044f04df2a6996046e8ab55a58e80e088d18a01d9a'
assert hashlib.sha256((HERE/'preimage.json').read_bytes()).hexdigest() == PREIMAGE_SHA
pre = json.loads((HERE/'preimage.json').read_text())
assert pre['scope'] == 'DERIVED_FROM_771_ISOLATED_NATIVE_PASS_NOT_CURRENT_HOSTED_LAB'
before = {f['schema']+'.'+f['name']: f for f in pre['functions']}
changed = {}

def replace(text, old, new):
    assert text.count(old) == 1, (old[:120], text.count(old))
    return text.replace(old, new)

def statement(text):
    return text.rstrip().removesuffix(';')+';\n'

def body(text):
    return re.search(r'AS \$function\$([\s\S]*)\$function\$', text)[1]

def digest(text):
    return hashlib.md5(text.encode()).hexdigest()

# Preserved pins are as authoritative as changed routines. Python read_text()
# performs universal-newline translation, so it cannot harvest SQL function
# bodies: the qualified source intentionally contains seven CRLFs in one
# unchanged helper. Decode exact bytes and verify every preimage before emitting
# SQL. No runtime definition is normalized or rewritten to fit a bad pin.
baseline_root = Path(os.environ.get('USKOCI_RETENTION_BASELINE_ROOT', HERE.parents[2]))
baseline_bytes = (baseline_root / 'scripts/lab/fresh-install-20261211/ci/run-49140327354/isolated-candidate-application.sql').read_bytes()
assert hashlib.sha256(baseline_bytes).hexdigest() == pre['applicationSqlSha256']
baseline_source = baseline_bytes.decode('utf-8')
for key, row in before.items():
    matches = list(re.finditer(r'^CREATE OR REPLACE FUNCTION ' + re.escape(key)
        + r'\([\s\S]*?AS \$function\$[\s\S]*?\$function\$;', baseline_source, re.M))
    assert len(matches) == 1, ('QUALIFIED_PREIMAGE_IDENTITY', key)
    exact_definition = matches[0][0][:-1] + '\n'
    assert row['definition'] == exact_definition, ('QUALIFIED_PREIMAGE_DEFINITION', key)
    assert row['body_md5'] == digest(body(exact_definition)), ('QUALIFIED_PREIMAGE_BODY', key)
    assert row['body_chars'] == len(body(exact_definition)), ('QUALIFIED_PREIMAGE_BODY_LENGTH', key)
    assert row['pinned_definition_md5'] == digest(exact_definition), ('QUALIFIED_PREIMAGE_DEFINITION_HASH', key)

def quote(value):
    return "'"+value.replace("'", "''")+"'"

def signature(row):
    args = ','.join(arg.strip().split(' ',1)[1] for arg in row['identity_arguments'].split(',') if arg.strip())
    return f"{row['schema']}.{row['name']}({args})"

def inject(text, addition):
    original=body(text)
    hit=re.search(r'\bbegin\b',original,re.I)
    assert hit
    result=original[:hit.end()]+'\n'+addition+original[hit.end():]
    return replace(text,original,result)

permit=""" IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;
"""
for name in ('guard_need_write','set_updated_at','ai_task_review_immutable','reject_need_publication_decision_mutation',
             'guard_ai_fact_write','guard_need_edit_base_marker','guard_retention_ai_origin','dispatch_match_fact_capture_v1',
             'guard_remaining_search_close_fields'):
    key='private.'+name
    changed[key]=inject(before[key]['definition'],permit)

key='private.guard_need_write'
changed[key]=inject(changed[key],""" IF TG_OP='INSERT' OR NEW.public_photo_paths IS DISTINCT FROM OLD.public_photo_paths THEN
  PERFORM private.retention_assert_media_path_available(p) FROM unnest(NEW.public_photo_paths) p;
 END IF;
""")
key='private.guard_ai_fact_schema'
changed[key]=inject(before[key]['definition'],""" IF NEW.fact_key='need.public_photo_paths' AND jsonb_typeof(NEW.fact_value)='array' THEN
  PERFORM private.retention_assert_media_path_available(p) FROM jsonb_array_elements_text(NEW.fact_value) p;
 END IF;
""")
key='private.guard_profile_write'
changed[key]=inject(before[key]['definition'],""" IF TG_OP='INSERT' OR NEW.avatar_path IS DISTINCT FROM OLD.avatar_path THEN
  IF NEW.avatar_path IS NOT NULL THEN PERFORM private.retention_assert_media_path_available(NEW.avatar_path);END IF;
 END IF;
 IF TG_OP='INSERT' OR NEW.portfolio IS DISTINCT FROM OLD.portfolio THEN
  PERFORM private.retention_assert_media_path_available(v#>>'{}')
  FROM jsonb_path_query(to_jsonb(NEW.portfolio),'$.** ? (@.type() == "string")') v
  WHERE v#>>'{}' ~ '^[a-f0-9-]{36}/v5/[a-f0-9-]{36}/[a-f0-9]{64}\\.jpg$';
 END IF;
""")
key='private.guard_media_evidence_asset_v5'
changed[key]=inject(before[key]['definition'],""" IF TG_OP='UPDATE' AND NEW.storage_path IS NOT NULL
 AND (NEW.scope,NEW.conversation_id,NEW.profile_id,NEW.storage_path) IS DISTINCT FROM (OLD.scope,OLD.conversation_id,OLD.profile_id,OLD.storage_path)
 THEN PERFORM private.retention_assert_media_path_available(NEW.storage_path);END IF;
""")
key='public.rpc_record_need_publication_decision_service'
changed[key]=replace(before[key]['definition'],
 '  if not private.media_refs_ready(v_need.requester_account_id,v_need.public_photo_paths) then',
 '  perform private.retention_assert_media_path_available(path) from unnest(v_need.public_photo_paths) path;\n'
 '  if not private.media_refs_ready(v_need.requester_account_id,v_need.public_photo_paths) then')
key='private.support_capture_media_v5'
changed[key]=replace(before[key]['definition'],
 "  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(m.id,m.account_id,'SUPPORT_CASE',cid,ver)",
 "  perform private.retention_assert_media_path_available(m.storage_path);\n"
 "  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(m.id,m.account_id,'SUPPORT_CASE',cid,ver)")

# Preserve every structural readiness requirement and the old unattested final
# seal. Only the exact reviewed trigger body pins follow their new definitions.
readiness_pin_updates=[]
key='private.retention_ai_source_ready'
value=before[key]['definition']
for dependency in ('guard_ai_fact_write','guard_need_edit_base_marker','guard_retention_ai_origin','guard_ai_fact_schema'):
    full='private.'+dependency
    old=before[full]['body_md5'];new_md5=digest(body(changed[full]))
    value=replace(value,old,new_md5)
    readiness_pin_updates.append({'function':full,'beforeBodyMd5':old,'afterBodyMd5':new_md5})
changed[key]=value

key='private.retention_execution_binding'
changed[key]=replace(before[key]['definition'],"if m-ARRAY['schemaVersion'","if m-'needTerminal'-ARRAY['schemaVersion'")

key='private.claim_retention_job'
value=before[key]['definition']
value=replace(value,' select * into scan from private.retention_scan_cursors where scope_id=scope for update;',
 """ select * into scan from private.retention_scan_cursors where scope_id=scope for update;
 if scan.next_dataset='NEED_TERMINAL_UNAGREED' then
  v:=private.claim_need_retention_job(p_account_id);
  if v->>'kind'='CLAIMED' then
   update private.retention_scan_cursors set next_dataset='AI_ABANDONED_UNBOUND' where scope_id=scope;return v;
  end if;
 end if;""")
value=replace(value,"   return jsonb_build_object('kind','CLAIMED','jobId',j.id", "   update private.retention_scan_cursors set next_dataset='NEED_TERMINAL_UNAGREED' where scope_id=scope;\n   return jsonb_build_object('kind','CLAIMED','jobId',j.id")
value=replace(value," return jsonb_build_object('kind','NONE');\nend", """ if scan.next_dataset='AI_ABANDONED_UNBOUND' then
  v:=private.claim_need_retention_job(p_account_id);
  if v->>'kind'='CLAIMED' then return v;end if;
 end if;
 return jsonb_build_object('kind','NONE');
end""")
changed[key]=value
key='private.execute_retention_job'
changed[key]=inject(before[key]['definition'],""" IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=p_job_id AND dataset='NEED_TERMINAL_UNAGREED') THEN
  RETURN private.execute_need_retention_job(p_job_id,p_attempt_id);
 END IF;
""")
key='private.retention_maintenance'
changed[key]="""CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE i integer;j jsonb;r jsonb;deleted integer:=0;needs integer:=0;deferred integer:=0;
BEGIN
 FOR i IN 1..greatest(1,least(coalesce(p_batch,25),25)) LOOP
  j:=private.claim_retention_job();IF j->>'kind'<>'CLAIMED' THEN EXIT;END IF;
  r:=private.execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
  IF r->>'status'='SUCCEEDED' THEN
   IF j->>'dataset'='NEED_TERMINAL_UNAGREED' THEN needs:=needs+1;ELSE deleted:=deleted+1;END IF;
  ELSE deferred:=deferred+1;END IF;
 END LOOP;
 RETURN jsonb_build_object('deletedConversations',deleted,'deletedNeeds',needs,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','storageCleanup','TASK_OWNED_MEDIA_ONLY');
END $function$
"""

key='private.edge_worker_tick_v5'
changed[key]=replace(before[key]['definition'],
 "        private.closure_erasure_binding_v5() is not null\n        and exists (select 1 from private.closure_executions_v5 e where e.state = 'EXECUTING'))",
 "        (private.closure_erasure_binding_v5() is not null\n        and exists (select 1 from private.closure_executions_v5 e where e.state = 'EXECUTING'))\n"
 "        or (private.retention_need_binding() is not null and coalesce(private.retention_ai_source_ready(),false)\n"
 "        and exists(select 1 from private.retention_storage_actions where state<>'VERIFIED')))" )

key='public.rpc_get_retention_execution_status'
changed[key]="""CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;n jsonb;s boolean;unsupported jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000';END IF;
 b:=private.retention_execution_binding();n:=private.retention_need_binding();s:=coalesce(private.retention_ai_source_ready(),false);
 SELECT coalesce(jsonb_agg(code ORDER BY code),'[]'::jsonb) INTO unsupported FROM private.retention_data_classes
  WHERE active AND code NOT IN('AI_VOLATILE','NEED_PUBLIC');
 RETURN jsonb_build_object('engineVersion','O10_RETENTION_V2','executionAdmitted',s AND (b IS NOT NULL OR n IS NOT NULL),
  'policyVersion',b->>'policyVersion','datasets',jsonb_build_array(
   jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',s AND b IS NOT NULL,
    'reason',CASE WHEN b IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','NEED_TERMINAL_UNAGREED','dataClass','NEED_PUBLIC','action','DELETE','ready',s AND n IS NOT NULL,
    'reason',CASE WHEN n IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END)),
  'unsupportedDataClasses',unsupported,'storageCleanup','TASK_OWNED_MEDIA_ONLY');
END $function$
"""

key='public.rpc_read_task'
changed[key]=replace(before[key]['definition'],"    'updated_at', n.updated_at,", "    'updated_at', n.updated_at,\n"
 "    'data_retention',jsonb_build_object('terminalAt',n.retention_terminal_at,'clockSource',n.retention_terminal_clock_source,\n"
 "      'locationErasedAt',n.retention_location_erased_at,'contentErasedAt',n.retention_content_erased_at),")

# A retired private source has an explicit read outcome, including when a
# scoped security/hold copy legitimately remains inaccessible in storage.
for key,anchor,cid in (
 ('private.ai_need_turn_status'," if p_client_request_id is null then",'c.id'),
 ('private.ai_location_turn_document',None,'p_conversation_id'),
 ('public.rpc_get_need_location_review',"  return private.need_location_review_document(p_conversation_id);",'p_conversation_id')):
    original=before[key]['definition']
    if anchor is None:
        # This projection delegates to the canonical status function above.
        assert 'private.ai_need_turn_status(' in original
        continue
    guard=f""" IF EXISTS(SELECT 1 FROM private.retention_jobs j WHERE j.dataset='NEED_TERMINAL_UNAGREED'
 AND {cid}=ANY(private.retention_need_ids(j.source_scope,'conversations'))) THEN
  RAISE EXCEPTION 'TASK_PRIVATE_SOURCE_RETIRED' USING ERRCODE='55000';END IF;
"""
    changed[key]=replace(original,anchor,guard+anchor)

for key,anchor in (
 ('public.rpc_ai_need_review_v2',"  if v_conv.purpose<>'NEED_INTAKE' then"),
 ('public.rpc_get_ai_confirmed_pin_state',"  if not exists(select 1 from private.ai_confirmed_pin_pending")):
    changed[key]=replace(before[key]['definition'],anchor,
      "  IF NOT rls_private.retention_need_source_visible(p_conversation_id) THEN RAISE EXCEPTION 'TASK_PRIVATE_SOURCE_RETIRED' USING ERRCODE='55000';END IF;\n"+anchor)

key='private.data_export_dataset_catalog'
new_datasets=[
 {'key':'ownRetentionJobs','fields':['id','needId','conversationId','dataset','phase','status','dueAt','lastCode','createdAt','updatedAt'],
  'dataClass':'COMMAND_LEDGERS','ownershipFilter':'t.account_id=REQUEST_ACCOUNT'},
 {'key':'ownRetentionStorageActions','fields':['id','jobId','assetId','state','createdAt','firstDispatchedAt','verifiedAt'],
  'dataClass':'COMMAND_LEDGERS','ownershipFilter':'t.account_id=REQUEST_ACCOUNT'}]
original=before[key]['definition'];end=original.rfind('$function$')
prefix=original[:end].rstrip().removesuffix(';')
changed[key]=prefix+' || '+quote(json.dumps(new_datasets,separators=(',',':')))+'::jsonb; '+original[end:]
key='private.data_export_snapshot'
changed[key]=replace(before[key]['definition'],'),\n projected as (',"""
 union all select 'ownRetentionJobs',jsonb_build_object('id',t.id,'needId',t.need_id,'conversationId',t.conversation_id,
  'dataset',t.dataset,'phase',t.phase,'status',t.status,'dueAt',t.due_at,'lastCode',t.last_code,'createdAt',t.created_at,'updatedAt',t.updated_at)
  from private.retention_jobs t where t.account_id=p_account_id
 union all select 'ownRetentionStorageActions',jsonb_build_object('id',t.id,'jobId',t.job_id,'assetId',t.asset_id,'state',t.state,
  'createdAt',t.created_at,'firstDispatchedAt',t.first_dispatched_at,'verifiedAt',t.verified_at)
  from private.retention_storage_actions t where t.account_id=p_account_id),
 projected as (""")
key='private.closure_redaction_relations_v5'
changed[key]=replace(before[key]['definition'],"'private.retention_jobs'","'private.retention_storage_actions','private.retention_jobs'")
key='private.closure_redaction_scope_v5'
changed[key]=inject(before[key]['definition']," IF r='private.retention_storage_actions' THEN RETURN 't.account_id=$1';END IF;\n")
key='private.closure_redaction_patch_v5'
changed[key]=inject(before[key]['definition'],""" IF r='private.retention_storage_actions' THEN
  IF t->>'account_id' IS DISTINCT FROM a::text THEN RETURN NULL;END IF;
  IF private.closure_erasure_media_protected_v5(a,t->>'object_path') THEN RETURN NULL;END IF;
  IF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='profile-media' AND name=t->>'object_path')
   THEN RAISE EXCEPTION 'ERASURE_STORAGE_NOT_CLEAN';END IF;
  RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 END IF;
""")
changed[key]=replace(changed[key]," elsif r='private.retention_holds' then", " elsif r='private.retention_jobs' then p:=jsonb_build_object('source_scope',null,'mutation_certificate',null);\n elsif r='private.retention_holds' then")

# A JSON replacement column is complete only when its entire value matches.
# Containment would accept AF-D22 results with private payload still attached,
# or taxonomy plans that retain entries despite an empty-object/array patch.
exact_patch="NOT EXISTS(SELECT 1 FROM jsonb_each(p) x WHERE t->x.key IS DISTINCT FROM x.value)"
changed[key]=replace(changed[key],'t@>p',exact_patch)
key='private.closure_taxonomy_patch_v1'
changed[key]=replace(before[key]['definition'],'t@>p',exact_patch)

# Parse explicit new routines, admitting only the reviewed simple signatures.
# SQL is installed with deferred body resolution and immediately restored to on.
new={}
for filename in ('runtime.sql','scope.sql','storage.sql'):
    for hit in re.finditer(r'CREATE OR REPLACE FUNCTION ([\w.]+)\(([^\n]*)\)[\s\S]*?AS \$function\$[\s\S]*?\$function\$;', (HERE/filename).read_text()):
        name,args=hit[1],hit[2]
        assert name not in before and name not in new,name
        types=[]
        for arg in args.split(',') if args.strip() else []:
            no_default=re.split(r'\s+DEFAULT\s+',arg.strip(),flags=re.I)[0]
            types.append(no_default.split(' ',1)[1].replace('timestamptz','timestamp with time zone'))
        sig=name+'('+','.join(types)+')'
        new[name]={'signature':sig,'definition':hit[0]+'\n'}

normalize=lambda s:re.sub(r'\s+','',s)
cohort=sorted(set(signature(before[k]) for k in changed if k not in('private.closure_source_digest_v5','private.closure_erasure_program_digest_v5','private.retention_ai_source_ready'))|set(v['signature'] for v in new.values()))
for key,anchor in (
 ('private.closure_source_digest_v5','from unnest(array['),
 ('private.closure_erasure_program_digest_v5','with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[\n')):
    original=before[key]['definition']
    admitted={normalize(s) for s in re.findall(r"'((?:public|private)\.[^']+\))'",original)}
    extra=[s for s in cohort if normalize(s) not in admitted]
    value=replace(original,anchor,anchor+''.join(quote(s)+',' for s in extra))
    if key.endswith('closure_source_digest_v5'):
        value=replace(value,'having count(*)=181',f'having count(*)={181+len(extra)}')
    changed[key]=value

acl=''
for name,f in new.items():
    sig=f['signature'];public=name.startswith('public.')
    acl+=f'ALTER FUNCTION {sig} OWNER TO postgres;\nREVOKE ALL ON FUNCTION {sig} FROM PUBLIC,anon,authenticated,service_role;\n'
    if public:acl+=f'GRANT EXECUTE ON FUNCTION {sig} TO service_role;\n'
    elif name.startswith('rls_private.'):acl+=f'GRANT EXECUTE ON FUNCTION {sig} TO authenticated;\n'
triggers="""CREATE TRIGGER z_retention_need_terminal_clock BEFORE INSERT OR UPDATE ON public.needs
 FOR EACH ROW EXECUTE FUNCTION private.retention_need_terminal_clock();
CREATE TRIGGER retention_storage_write_fence BEFORE INSERT OR UPDATE ON storage.objects
 FOR EACH ROW EXECUTE FUNCTION private.retention_storage_write_fence();
"""
for table,column in (('ai_conversations','id'),('ai_messages','conversation_id'),('ai_structured_facts','conversation_id'),('ai_action_proposals','conversation_id')):
    triggers+=f'CREATE POLICY retention_task_private_source_visible ON public.{table} AS RESTRICTIVE FOR SELECT TO authenticated USING(rls_private.retention_need_source_visible({column}));\n'
definitions='SET LOCAL check_function_bodies=off;\n'+''.join(statement(f['definition']) for f in new.values())+''.join(statement(sql) for sql in changed.values())+acl+triggers+'SET LOCAL check_function_bodies=on;\n'
(HERE/'definitions.sql').write_text(definitions)

old_relations=pre['closureCommandLedgerPreimage']['relations']
new_relations=old_relations+['private.retention_storage_actions']
reference_raw=(HERE/'closure-dataset-catalog.preimage.json').read_bytes()
assert hashlib.sha256(reference_raw).hexdigest()==pre['closureReferenceSourceSha256']
reference_before=json.loads(reference_raw)
assert len(reference_before)==15 and sum(len(row['relations']) for row in reference_before)==126
assert next(row for row in reference_before if row['data_class']=='COMMAND_LEDGERS')==pre['closureCommandLedgerPreimage']
reference_after=[dict(row,relations=new_relations) if row['data_class']=='COMMAND_LEDGERS' else row for row in reference_before]
(HERE/'closure-dataset-catalog.json').write_text(json.dumps(reference_after,ensure_ascii=False,indent=2)+'\n')
reference_descriptor={'beforeFile':'closure-dataset-catalog.preimage.json','afterFile':'closure-dataset-catalog.json',
 'beforeSha256':hashlib.sha256(reference_raw).hexdigest(),'afterSha256':hashlib.sha256((HERE/'closure-dataset-catalog.json').read_bytes()).hexdigest(),
 'dataClasses':15,'beforeRelations':126,'afterRelations':127,'addedRelation':'private.retention_storage_actions','dataClass':'COMMAND_LEDGERS'}
catalog_update="UPDATE private.closure_dataset_catalog_v5 SET relations=ARRAY["+','.join(quote(x) for x in new_relations)+"] WHERE data_class='COMMAND_LEDGERS';\n"
(HERE/'reference-forward.sql').write_text(catalog_update)
schema=(HERE/'schema.sql').read_text()+catalog_update
target="""DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'NEED_RETENTION_WRONG_TARGET';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'NEED_RETENTION_REQUIRES_UNBOUND_SOURCE';END IF;
END $target$;
"""

def pins(post):
    lines=[]
    for key,f in before.items():
        sig=signature(f);md=digest(body(changed[key])) if post and key in changed else f['body_md5']
        attrs=(f" AND p.prokind={quote(f['kind'])} AND p.proretset={str(f['returns_set']).lower()}"
               f" AND p.proisstrict={str(f['strict']).lower()} AND p.proleakproof={str(f['leakproof']).lower()}"
               f" AND p.proparallel={quote(f['parallel'])} AND p.procost={f['cost']} AND p.prorows={f['rows']}"
               f" AND p.pronargdefaults={f['default_argument_count']} AND p.prosupport=0"
               f" AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)={quote(f['language'])}"
               f" AND pg_get_function_result(p.oid)={quote(f['returns'])}"
               f" AND md5(pg_get_function_arguments(p.oid))={quote(f['pinned_arguments_md5'])}")
        assert f['support_function'] is None
        lines.append(f"IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure({quote(sig)}) AND md5(p.prosrc)={quote(md)} AND pg_get_userbyid(p.proowner)={quote(f['owner'])} AND p.proacl::text IS NOT DISTINCT FROM {quote(f['acl']) if f['acl'] else 'NULL'} AND p.prosecdef={str(f['security_definer']).lower()} AND p.provolatile={quote(f['volatility'])} AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']{attrs}) THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL={quote(sig)};END IF;")
    for name,f in new.items():
        sig=f['signature'];expected_acl='{postgres=X/postgres,service_role=X/postgres}' if name.startswith('public.') else ('{postgres=X/postgres,authenticated=X/postgres}' if name.startswith('rls_private.') else '{postgres=X/postgres}')
        if post:
            lines.append(f"IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure({quote(sig)}) AND md5(p.prosrc)={quote(digest(body(f['definition'])))} AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text={quote(expected_acl)}) THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL={quote(sig)};END IF;")
        else:
            lines.append(f"IF to_regprocedure({quote(sig)}) IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;")
    expected=new_relations if post else old_relations
    lines.append("IF (SELECT relations FROM private.closure_dataset_catalog_v5 WHERE data_class='COMMAND_LEDGERS') IS DISTINCT FROM ARRAY["+','.join(quote(x) for x in expected)+"]::text[] THEN RAISE EXCEPTION 'NEED_RETENTION_DATASET_CATALOG_DRIFT';END IF;")
    reference=reference_after if post else reference_before
    lines.append("IF (SELECT jsonb_agg(to_jsonb(t) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 t) IS DISTINCT FROM (SELECT jsonb_agg(v ORDER BY v->>'data_class') FROM jsonb_array_elements("+quote(json.dumps(reference,ensure_ascii=False,separators=(',',':')))+"::jsonb) v) THEN RAISE EXCEPTION 'NEED_RETENTION_FULL_DATASET_CATALOG_DRIFT';END IF;")
    return 'DO $pins$ BEGIN\n'+'\n'.join(lines)+'\nEND $pins$;\n'

header="BEGIN;\nSET LOCAL search_path=pg_catalog;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n"
def shape(post):
    routines=771+len(new) if post else 771
    relations=170 if post else 169
    return f"""DO $shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>{routines}
 THEN RAISE EXCEPTION 'NEED_RETENTION_ROUTINE_SHAPE_MISMATCH';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>{relations}
 THEN RAISE EXCEPTION 'NEED_RETENTION_RELATION_SHAPE_MISMATCH';END IF;
END $shape$;
"""

preflight=target+pins(False)+shape(False)
postflight=pins(True)+target+shape(True)
readback="""SELECT jsonb_build_object('status','NEED_RETENTION_SOURCE_INSTALLED_NOT_ACTIVATED',
 'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),'retentionAiSourceReady',private.retention_ai_source_ready(),
 'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL
  AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL);
"""
(HERE/'preflight.sql').write_text(header+preflight+'ROLLBACK;\n')
(HERE/'forward.sql').write_text(header+preflight+schema+definitions+postflight+readback+'COMMIT;\n')
(HERE/'readback.sql').write_text(header.replace('BEGIN;','BEGIN READ ONLY;')+postflight+readback+'ROLLBACK;\n')

rollback_schema="""DROP TRIGGER retention_storage_write_fence ON storage.objects;
DROP TRIGGER z_retention_need_terminal_clock ON public.needs;
DROP TABLE private.retention_storage_actions;
ALTER TABLE private.retention_scan_cursors DROP COLUMN next_dataset;
ALTER TABLE private.retention_jobs DROP CONSTRAINT retention_jobs_mutation_certificate_check,
 DROP CONSTRAINT retention_jobs_subject_check,DROP CONSTRAINT retention_jobs_need_id_key,
 DROP CONSTRAINT retention_jobs_dataset_check,DROP CONSTRAINT retention_jobs_attempt_number_check,
 DROP CONSTRAINT retention_jobs_status_check,DROP CONSTRAINT retention_jobs_last_code_check,
 DROP COLUMN need_id,DROP COLUMN phase,DROP COLUMN source_scope,DROP COLUMN mutation_certificate;
ALTER TABLE private.retention_jobs ALTER COLUMN conversation_id SET NOT NULL;
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_dataset_check CHECK(dataset='AI_ABANDONED_UNBOUND'),
 ADD CONSTRAINT retention_jobs_attempt_number_check CHECK(attempt_number>=1 AND attempt_number<=5),
 ADD CONSTRAINT retention_jobs_status_check CHECK(status IN('CLAIMED','SUCCEEDED','BLOCKED','FAILED')),
 ADD CONSTRAINT retention_jobs_last_code_check CHECK(last_code IN('HELD','POLICY_CHANGED','SOURCE_CHANGED','LEASE_EXPIRED','EXECUTION_FAILED'));
ALTER TABLE public.needs DROP COLUMN retention_terminal_at,DROP COLUMN retention_terminal_clock_source,
 DROP COLUMN retention_location_erased_at,DROP COLUMN retention_content_erased_at;
"""
rollback_policies=''.join(f'DROP POLICY retention_task_private_source_visible ON public.{table};\n' for table in ('ai_conversations','ai_messages','ai_structured_facts','ai_action_proposals'))
rollback_guard="""DO $data$ BEGIN IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='NEED_TERMINAL_UNAGREED')
 OR EXISTS(SELECT 1 FROM private.retention_storage_actions)
 OR EXISTS(SELECT 1 FROM public.needs WHERE retention_terminal_at IS NOT NULL OR retention_location_erased_at IS NOT NULL OR retention_content_erased_at IS NOT NULL)
 THEN RAISE EXCEPTION 'NEED_RETENTION_ROLLBACK_HAS_REAL_DATA';END IF;END $data$;
"""
restored='SET LOCAL check_function_bodies=off;\n'+''.join(statement(before[k]['definition']) for k in changed)
restored+='UPDATE private.closure_dataset_catalog_v5 SET relations=ARRAY['+','.join(quote(x) for x in old_relations)+"] WHERE data_class='COMMAND_LEDGERS';\n"
restored+=rollback_policies+'DROP TRIGGER retention_storage_write_fence ON storage.objects;\nDROP TRIGGER z_retention_need_terminal_clock ON public.needs;\n'
restored+=''.join(f"DROP FUNCTION {f['signature']};\n" for f in reversed(list(new.values())))+rollback_schema.replace('DROP TRIGGER retention_storage_write_fence ON storage.objects;\n','').replace('DROP TRIGGER z_retention_need_terminal_clock ON public.needs;\n','')+'SET LOCAL check_function_bodies=on;\n'
(HERE/'rollback.sql').write_text(header+postflight+rollback_guard+restored+preflight+'COMMIT;\n')

changed_rows=[{'signature':signature(before[k]),'beforeBodyMd5':before[k]['body_md5'],'afterBodyMd5':digest(body(v)),
 'owner':before[k]['owner'],'acl':before[k]['acl'],'beforeDefinition':before[k]['definition'],'afterDefinition':v} for k,v in changed.items()]
added_rows=[{'signature':f['signature'],'bodyMd5':digest(body(f['definition'])),'owner':'postgres',
 'acl':'{postgres=X/postgres,service_role=X/postgres}' if name.startswith('public.') else ('{postgres=X/postgres,authenticated=X/postgres}' if name.startswith('rls_private.') else '{postgres=X/postgres}'),
 'definition':f['definition']} for name,f in new.items()]
catalog_delta={'scope':pre['scope'],'baseApplicationSha256':pre['applicationSqlSha256'],'beforeFunctionCount':771,
 'afterFunctionCount':771+len(new),'beforeRelationCount':169,'afterRelationCount':170,
 'changed':changed_rows,'added':added_rows,'schemaSql':schema,'triggersSql':triggers,
 'removedFunctions':[],'removedRelations':[],'readinessChanged':False,'readinessDefinitionChanged':True,
 'readinessPredicatePinsUpdated':readiness_pin_updates,'readinessActivated':False,'bindingsWritten':False,'referenceData':reference_descriptor}
(HERE/'source-catalog-delta.json').write_text(json.dumps(catalog_delta,ensure_ascii=False,indent=2)+'\n')
manifest={'status':'SOURCE_CANDIDATE_NOT_APPLIED','scope':pre['scope'],'preimageSha256':PREIMAGE_SHA,
 'qualifiedPreimageSource':pre['qualifiedSourceSha'],'qualifiedPreimageRun':pre['qualifiedRun'],
 'qualifiedApplicationSha256':pre['applicationSqlSha256'],'actualHostedFunctionCount':773,'referenceData':reference_descriptor,
 'beforeFunctionCount':771,'afterFunctionCount':771+len(new),'beforeRelationCount':169,'afterRelationCount':170,
 'readinessChanged':False,'readinessDefinitionChanged':True,'readinessActivated':False,
 'readinessPredicatePinsUpdated':readiness_pin_updates,'bindingsWritten':False,'changed':changed_rows,'added':added_rows,
 'files':{name:hashlib.sha256((HERE/name).read_bytes()).hexdigest() for name in (
  'preimage.json','closure-dataset-catalog.preimage.json','closure-dataset-catalog.json','reference-forward.sql','schema.sql','runtime.sql','scope.sql','storage.sql','build.py','definitions.sql',
  'preflight.sql','forward.sql','rollback.sql','readback.sql','source-catalog-delta.json')}}
(HERE/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({'changed':len(changed),'added':len(new),'functionCount':771+len(new),'relationCount':170}))
