#!/usr/bin/env python3
"""Exact closure follow-on after group media; offline, no readiness activation."""
from pathlib import Path
import hashlib,json,re
from pglast import parse_sql

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[3]
PRE=HERE.parent/'lifecycle-preimage.json'
assert hashlib.sha256(PRE.read_bytes()).hexdigest()=='2b8b965ab76d1ddbc9f4655d1dfd3519657e5ab92a4e00f14c7cf8cfdf40ded9'
capture=json.loads(PRE.read_text());assert capture['project']=='fvyqqudqvizjrxaflhex'
functions={f['signature']:f for f in capture['functions']}
start='public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)'
claim='public.rpc_claim_account_closure_action_service(uuid,uuid)'
dispatch='public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)'

def replace(text,old,new):
 assert text.count(old)==1,(old,text.count(old))
 return text.replace(old,new)
def body(text):
 return re.search(r'AS \$function\$([\s\S]*)\$function\$',text)[1]
def collect(owner):
 return f"""insert into private.closure_actions_v5(generation,account_id,kind,bucket,object_path)
 select e.generation,{owner},'STORAGE_DELETE',x.bucket,x.path from (
  select bucket_id bucket,name path from storage.objects where split_part(name,'/',1)={owner}::text
  union select 'profile-media',storage_path from private.owned_media_assets where account_id={owner} and storage_path is not null
  union select 'profile-media',storage_path from private.agreement_photo_uploads_v5 where account_id={owner} and storage_path is not null
  union select 'agreement-voice',storage_path from private.agreement_voice_uploads_v1 where account_id={owner} and storage_path is not null
  union select case kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end,storage_path from private.group_media_uploads_v5 where account_id={owner} and storage_path is not null
  union select 'data-export-artifacts',object_path from private.data_export_artifacts where account_id={owner}) x
 where x.bucket not in('profile-media','agreement-voice') or not private.closure_erasure_media_protected_v5({owner},x.path)
 on conflict(generation,bucket,object_path) do nothing;"""

old=functions[start]['definition']
match=re.search(r"insert into private.closure_actions_v5\(generation,account_id,kind,bucket,object_path\)[\s\S]*?where x.bucket<>'profile-media' or not private.closure_erasure_media_protected_v5\(u,x.path\);",old)
assert match
changed={start:replace(old,match[0],collect('u'))}
old=functions[claim]['definition']
anchor='update private.closure_executions_v5 set last_checked_at=clock_timestamp() where account_id=e.account_id;'
changed[claim]=replace(old,anchor,anchor+"""
 -- A scoped evidence hold can defer an owned object at start. When that hold
 -- is legitimately resolved, schedule its same-path deletion before reopening
 -- relational steps. The unique generation/bucket/path identity preserves all
 -- prior VERIFIED and unknown outcomes and never creates a second dispatch.
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1'
 and not private.closure_auth_dispatched_v5(e.account_id) then
 """+collect('e.account_id')+"\n end if;")
old=functions[dispatch]['definition']
changed[dispatch]=replace(old,"a.kind='STORAGE_DELETE' and a.bucket='profile-media' and private.closure_erasure_media_protected_v5", "a.kind='STORAGE_DELETE' and a.bucket in('profile-media','agreement-voice') and private.closure_erasure_media_protected_v5")
definitions='\n\n'.join(sql.rstrip().removesuffix(';')+';' for sql in changed.values())+'\n'
original='\n\n'.join(functions[s]['definition'].rstrip().removesuffix(';')+';' for s in changed)+'\n'
(HERE/'definitions.sql').write_text(definitions)
(HERE/'rollback-definitions.sql').write_text(original)
pins=[{k: functions[s][k] for k in ('signature','sourceMd5','owner','acl')} for s in changed]
post=[{**p,'sourceMd5':hashlib.md5(body(changed[p['signature']]).encode()).hexdigest()} for p in pins]

def guard(items,code):
 data=json.dumps(items,separators=(',',':')).replace("'","''")
 return f"""DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('{data}'::jsonb)e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM e->>'owner'
 OR p.proacl::text IS DISTINCT FROM e->>'acl') THEN RAISE EXCEPTION '{code}';END IF;END $pins$;\n"""
target="""DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5) OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS TRUE OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_REQUIRES_EMPTY_UNBOUND_LAB';END IF;
END $target$;
"""
runtime=json.loads((HERE.parent/'manifest.json').read_text())
runtime_pins=runtime['changedFunctions']+runtime['preservedFunctions']
runtime_guard=guard(runtime_pins,'CLOSURE_LIFECYCLE_INSTALLED_RUNTIME_DRIFT')
cohort_data=json.dumps(runtime['cohortFunctions'],separators=(',',':')).replace("'","''")
runtime_guard+=f"""DO $cohort$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('{cohort_data}'::jsonb)e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5')
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_PRODUCER_BODY_DRIFT';END IF;
END $cohort$;
"""
baseline="""DO $baseline$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM '58ea7b41ff6892005f6202a4dc8b5249b352e52e5d91f0341b43d3ab5a00005b'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '8d439bef4be45c02a3df1bec4cfc937671616b16bbcd95797f896e0675201eb3'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM 'cc7f277b869b5ba1015e5d30ac6013fe8950d80a87e40bf250ce2641ecd00a95'
 OR jsonb_array_length(private.data_export_dataset_catalog())<>76
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_INSTALLED_COHORT_CHANGED';END IF;
END $baseline$;
"""
header="-- Generated offline; exact existing LAB only. No readiness/source-certificate activation.\nBEGIN;\nSET LOCAL search_path=pg_catalog;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n"
preflight=target+baseline+runtime_guard+guard(pins,'CLOSURE_LIFECYCLE_PREIMAGE_DRIFT')
postcheck=guard(post,'CLOSURE_LIFECYCLE_POSTIMAGE_DRIFT')+runtime_guard+"""DO $resolvable$ BEGIN
 IF private.closure_source_digest_v5() IS NULL OR private.closure_erasure_program_digest_v5() IS NULL
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_POST_SOURCE_NOT_RESOLVABLE';END IF;
END $resolvable$;
"""
business=(ROOT/'scripts/lab/group-media-20261211/behavioral-probe.sql').read_text()
# This fixture adds the legitimate explicitly empty scope note to synthetic
# agreement terms at creation. The existing historical-attribution protection
# remains intact; an absent unknown note is not treated as an empty note.
business=replace(business,"'executionScope','REMOTE');","'executionScope','REMOTE','scope_note','');")
fixture_sources=['technical-fixture.sql','export-probe.sql','retention-probe.sql','closure-probe.sql']
fixture_text={name:(HERE/name).read_text() for name in fixture_sources}
pin_fixture=fixture_text['technical-fixture.sql'].split('-- Prepared by real AI pin RPCs.',1)[1]
pin_fixture='-- Prepared by real AI pin RPCs.'+pin_fixture
pin_fixture=pin_fixture.replace('00000000-0000-4000-8000-00000000bb02','00000000-0000-4000-8000-00000000bb04').replace('00000000-0000-4000-8000-00000000bb12','00000000-0000-4000-8000-00000000bb14').replace('00000000-0000-4000-8000-00000000fc11','00000000-0000-4000-8000-00000000fc31').replace("'pinReview'","'sqlOnlyPinReview'")
fixture_text['closure-probe.sql']=replace(fixture_text['closure-probe.sql'],'-- SQL_ONLY_PIN_FIXTURE\n',pin_fixture+'\n')
fixtures=business+(HERE.parent/'policy-probe.sql').read_text()+''.join(fixture_text[name] for name in fixture_sources)
native=(header+preflight+definitions+postcheck+original+guard(pins,'CLOSURE_LIFECYCLE_ROLLBACK_DRIFT')+baseline+
 definitions+postcheck+'SAVEPOINT all_lifecycle_fixture;\n'+fixtures+'\nRESET ROLE;\nROLLBACK TO SAVEPOINT all_lifecycle_fixture;\n'+target+postcheck+
 "SELECT 'LIFECYCLE_FIXTURES_REMOVED_AND_READINESS_RESTORED' AS qualification;\nROLLBACK;\n")
scripts={
 'preflight.sql':header+preflight+"SELECT 'CLOSURE_LIFECYCLE_PREFLIGHT_READY' AS result;\nROLLBACK;\n",
 'forward.sql':header+preflight+definitions+postcheck+target+'COMMIT;\n',
 'rollback.sql':header+target+postcheck+original+guard(pins,'CLOSURE_LIFECYCLE_ROLLBACK_DRIFT')+target+'COMMIT;\n',
 'readback.sql':header.replace('BEGIN;','BEGIN READ ONLY;')+target+postcheck+"SELECT jsonb_build_object('status','CLOSURE_LIFECYCLE_SOURCE_INSTALLED','source',private.closure_source_digest_v5(),'erasure',private.closure_erasure_program_digest_v5(),'retentionReady',private.retention_ai_source_ready(),'erasureBinding',private.closure_erasure_binding_v5(),'authUsers',(SELECT count(*) FROM auth.users),'storageObjects',(SELECT count(*) FROM storage.objects)) AS readback;\nROLLBACK;\n",
 'native-rollback-probe.sql':native,
}
for name,sql in scripts.items():parse_sql(sql);(HERE/name).write_text(sql)
manifest={'projectRef':'fvyqqudqvizjrxaflhex','status':'GENERATED_REPRODUCIBLE_SOURCE_PACKAGE',
 'preimageSha256':hashlib.sha256(PRE.read_bytes()).hexdigest(),'sourceCapturedAt':capture['capturedAt'],
 'before':pins,'after':post,'newFunctions':0,'readinessChanged':False,'sourceCertificatesWritten':False,
 'alreadyInOuterSourceInventory':True,'edgeSource':'supabase/functions/uskoci-account-closure-worker/closure.ts',
 'syntheticNativeSeams':{'temporaryExactSourceSeal':True,'redactionCertificates':'CREATED_ONLY_BY_REAL_REDACTION_RPC',
 'storage':'MANAGED_DIRECT_DELETE_REFUSAL_AND_API_REQUIRED_BOUNDARY_NO_MEDIA_CLEANUP',
 'auth':'REAL_SQL_COMPLETION_GUARDS_SYNTHETIC_AUTH_READBACK_ONLY_ON_NO_STORAGE_ACCOUNT',
 'policy':'EXPLICIT_SYNTHETIC_DOCUMENT_AND_PERIODS_ROLLED_BACK','externalProviderCalls':False},
 'nativeExecutionEvidenceFile':'native-execution.json','fullR10Qualified':False,
 'priorFullAttempt':{'file':'native-full-storage-attempt.sql','sha256':'7200f85d2e7eeb57c83be8c0b964566eaa3b0b20ac8b00a7cf9ae4b257335652','status':'FAILED_ROLLED_BACK','code':'42501','function':'storage.protect_delete()','reason':'Direct deletion from storage tables is not allowed. Use the Storage API instead.'},
 'fixtureInputs':{name:hashlib.sha256((HERE/name).read_bytes()).hexdigest() for name in fixture_sources},
 'edgeSha256':hashlib.sha256((ROOT/'supabase/functions/uskoci-account-closure-worker/closure.ts').read_bytes()).hexdigest(),
 'files':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(HERE.glob('*.sql'))}}
evidence_file=HERE/'native-execution.json'
if evidence_file.exists():
 evidence=json.loads(evidence_file.read_text())
 exact=all(evidence.get(key)==manifest['files'][name] for key,name in (
  ('forwardSha256','forward.sql'),('probeSha256','native-rollback-probe.sql'),('readbackSha256','readback.sql')))
 manifest['recordedNativeEvidence']={'file':'native-execution.json',
  'sha256':hashlib.sha256(evidence_file.read_bytes()).hexdigest(),
  'status':evidence.get('status'),'migration':evidence.get('migration'),
  'matchesGeneratedSql':exact,
  'scope':'RECORDED_BOUNDED_SQL_EXECUTION_NOT_STORAGE_AUTH_HTTP_OR_FULL_R10'}
(HERE/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(json.dumps({'changedFunctions':len(changed),'newFunctions':0,'readinessChanged':False}))
