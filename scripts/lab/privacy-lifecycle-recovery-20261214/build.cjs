'use strict';
// Offline builder. --projection emits a SELECT-only forecast for the exact LAB
// catalog; its captured result pins all postimage digests before any deployment.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const here=__dirname,read=p=>fs.readFileSync(path.join(here,p),'utf8').replace(/\r\n/g,'\n');
const before=JSON.parse(read('preimage.json')),sql=read('definitions.sql');
const md5=s=>crypto.createHash('md5').update(s).digest('hex');
const sha=s=>crypto.createHash('sha256').update(s).digest('hex');
const quote=s=>"'"+s.replace(/'/g,"''")+"'";
const body=s=>s.match(/AS \$function\$([\s\S]*?)\$function\$/)[1];
const definition=name=>before.functions.find(f=>f.signature.startsWith(name+'('));
const definitions=[...sql.matchAll(/CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?\$function\$;/g)].map(m=>{
 const name=m[1],old=definition(name.replace(/^public\./,''))||definition(name);
 if(!old)throw Error('UNEXPECTED_FUNCTION '+name);
 return {...old,signature:old.signature.startsWith('private.')?old.signature:'public.'+old.signature,definition:m[0].replace(/;$/,'')+'\n',before:old.definition};
});
if(definitions.length!==5||new Set(definitions.map(f=>f.signature)).size!==5)throw Error('EXACT_FIVE_REPLACEMENTS_REQUIRED');
const ready=definition('private.retention_ai_source_ready');
function put(file,value){
 if(process.argv.includes('--check')){if(read(file)!==value)throw Error('GENERATED_FILE_DRIFT '+file);}
 else fs.writeFileSync(path.join(here,file),value);
}
const digestCase='CASE p.oid '+definitions.map(f=>'WHEN '+quote(f.signature)+'::regprocedure THEN '+quote(md5(body(f.definition)))).join(' ')+' ELSE md5(p.prosrc) END';
const project=f=>body(f.definition).trim().replace(/;$/,'').replaceAll('md5(p.prosrc)',digestCase);
const schema=project(definition('private.closure_schema_digest_v5_139'));
const erasure=project(definition('private.closure_erasure_program_digest_v5'));
const source=project(definition('private.closure_source_digest_v5'))
 .replace('private.closure_schema_digest_v5_139()','(SELECT digest FROM projected_schema)')
 .replace('private.closure_erasure_program_digest_v5()','(SELECT digest FROM projected_erasure)');
const projection=`-- Read-only prediction: substitute ONLY the five reviewed function bodies.\nBEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\nSET LOCAL search_path=pg_catalog;\nWITH projected_schema(digest) AS (${schema}),\nprojected_erasure(digest) AS (${erasure}),\nprojected_source(digest) AS (${source})\nSELECT jsonb_build_object('capturedAt',clock_timestamp(),'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),\n 'definitionsSha256',${quote(sha(sql))},\n 'before',jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5()),\n 'after',jsonb_build_object('sourceDigest',(SELECT digest FROM projected_source),'schemaDigest',(SELECT digest FROM projected_schema),'erasureDigest',(SELECT digest FROM projected_erasure))) AS projection;\nROLLBACK;\n`;
put('projection.sql',projection);
if(process.argv.includes('--projection'))process.exit(0);
const projected=JSON.parse(read('projection.json'));
if(projected.projectRef!=='fvyqqudqvizjrxaflhex'||projected.definitionsSha256!==sha(sql)
 ||['sourceDigest','schemaDigest','erasureDigest'].some(k=>projected.before[k]!==before[k]||!/^[a-f0-9]{64}$/.test(projected.after[k])))throw Error('EXACT_READ_ONLY_PROJECTION_REQUIRED');
const postReady=ready.definition.replace("private.closure_source_digest_v5()='"+before.sourceDigest+"'","private.closure_source_digest_v5()='"+projected.after.sourceDigest+"'");
if(postReady===ready.definition)throw Error('READINESS_LITERAL_NOT_FOUND');
const changed=[...definitions,{...ready,definition:postReady,before:ready.definition}];
const header=`SET LOCAL search_path=pg_catalog;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='60s';\nDO $target$ BEGIN\n IF current_user<>'postgres' OR current_setting('server_version_num')::integer/10000<>17\n OR current_setting('check_function_bodies')<>'on'\n OR NOT has_table_privilege('postgres','auth.users','SELECT') OR NOT has_table_privilege('postgres','auth.users','UPDATE')\n OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1\n OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')\n THEN RAISE EXCEPTION 'PRIVACY_RECOVERY_WRONG_TARGET';END IF;\nEND $target$;\n`;
const locks=`SELECT pg_advisory_xact_lock(hashtextextended('uskoci:operational850:source-admission',0));\nLOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions,\n private.processor_map_sets,private.processor_provider_inventory,private.closure_source_v5,private.closure_erasure_source_v5,\n private.retention_jobs,private.retention_storage_actions,private.closure_executions_v5,private.closure_actions_v5,\n public.data_export_requests,private.data_export_artifacts IN SHARE ROW EXCLUSIVE MODE;\nLOCK TABLE storage.objects IN SHARE MODE;\n`;
function guard(after){
 const d=after?projected.after:before;
 const rows=changed.map(f=>'('+quote(f.signature)+','+quote(md5(body(after?f.definition:f.before)))+','+quote(f.acl)+','+quote(f.owner)+')').join(',\n');
 return `DO $guard$ BEGIN\n IF private.closure_source_digest_v5() IS DISTINCT FROM ${quote(d.sourceDigest)}\n OR private.closure_schema_digest_v5_139() IS DISTINCT FROM ${quote(d.schemaDigest)}\n OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM ${quote(d.erasureDigest)}\n OR private.retention_ai_source_ready() IS DISTINCT FROM true\n OR private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'\n OR private.closure_erasure_binding_v5()->>'provenance' IS DISTINCT FROM 'OWNER_AF_D22'\n OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb\n OR private.closure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NULL\n OR (SELECT count(*) FROM private.closure_source_v5)<>0\n OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1\n OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM ${quote(d.sourceDigest)}\n OR EXISTS(SELECT 1 FROM (VALUES ${rows}) x(signature,body_md5,acl,owner) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)\n WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl\n OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR NOT p.prosecdef\n OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])\n THEN RAISE EXCEPTION 'PRIVACY_RECOVERY_${after?'POSTIMAGE':'PREIMAGE'}_DRIFT';END IF;\nEND $guard$;\n`;
}
const seal=(oldHash,newHash)=>`UPDATE private.closure_erasure_source_v5 SET sha256=${quote(newHash)} WHERE singleton AND sha256=${quote(oldHash)};\n`;
const finish=(after)=>`SELECT jsonb_build_object('kind','PRIVACY_RECOVERY_${after?'APPLIED':'RESTORED'}','sourceDigest',private.closure_source_digest_v5(),\n 'sourceReady',private.retention_ai_source_ready(),'eventErasureBound',private.closure_erasure_binding_v5() IS NOT NULL) AS result;\nCOMMIT;\n`;
put('preflight.sql','-- Read-only; aborts on any captured source/privilege/target drift.\nBEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\n'+header+guard(false)+"SELECT jsonb_build_object('kind','PRIVACY_RECOVERY_PREFLIGHT_PASS','observedAt',clock_timestamp(),'sourceDigest',private.closure_source_digest_v5(),'sourceReady',private.retention_ai_source_ready()) AS preflight;\nROLLBACK;\n");
put('forward.sql','-- One atomic LAB-only function patch and exact projected source reseal. No policy, ledger, cron or external mutation.\nBEGIN;\n'+header+locks+guard(false)+changed.map(f=>f.definition.trimEnd()+';\n').join('\n')+seal(before.sourceDigest,projected.after.sourceDigest)+guard(true)+finish(true));
put('rollback.sql','-- Restores exact captured functions and source seal. Does not undo completed Auth/Storage operations or ledger progress.\nBEGIN;\n'+header+locks+guard(true)+changed.map(f=>f.before.trimEnd()+';\n').join('\n')+seal(projected.after.sourceDigest,before.sourceDigest)+guard(false)+finish(false));
const apply=changed.map(f=>f.definition.trimEnd()+';\n').join('\n')+seal(before.sourceDigest,projected.after.sourceDigest)+guard(true);
const restore=changed.map(f=>f.before.trimEnd()+';\n').join('\n')+seal(projected.after.sourceDigest,before.sourceDigest)+guard(false);
put('native-rehearsal.sql','-- Native PG17 delta only. One transaction, explicit rollback/replay and final ROLLBACK.\n-- Holds normal package locks; run only after independent hosted fixtures finish. No external calls.\n-- Synthetic row changes roll back; normal sequence allocations may still advance.\nBEGIN;\n'+header+locks+guard(false)+apply+
 "SELECT 'NATIVE_FORWARD_EXACT_POSTIMAGE_PASS' AS phase;\n"+read('native-behavior.sql')+guard(true)+restore+"SELECT 'NATIVE_EXPLICIT_ROLLBACK_EXACT_PREIMAGE_PASS' AS phase;\n"+apply+
 "SELECT jsonb_build_object('phase','NATIVE_REPLAY_EXACT_POSTIMAGE_PASS','observedAt',clock_timestamp(),'backendPid',pg_backend_pid(),'serverVersion',version(),\n 'explicitRollbackPreimageVerified',true,'finalTransaction','ROLLBACK','sourceDigest',private.closure_source_digest_v5(),\n 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),\n 'sourceReady',private.retention_ai_source_ready(),'eventErasureBound',private.closure_erasure_binding_v5() IS NOT NULL) AS proof;\nROLLBACK;\n");
put('readback.sql','-- Read-only; exact installed postimage and authority checks. No secret values or personal rows.\nBEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\n'+header+guard(true)+`SELECT jsonb_build_object('observedAt',clock_timestamp(),'sourceDigest',private.closure_source_digest_v5(),\n 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),\n 'sourceReady',private.retention_ai_source_ready(),'eventErasureBound',private.closure_erasure_binding_v5() IS NOT NULL,\n 'exportBound',private.data_export_policy_binding() IS NOT NULL,\n 'closureExecuting',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING'),\n 'exportTerminal',(SELECT count(*) FROM private.data_export_artifacts WHERE cleanup_deleted IS TRUE AND cleanup_next_at IS NULL),\n 'exportRetryPending',(SELECT count(*) FROM private.data_export_artifacts WHERE cleanup_deleted IS DISTINCT FROM true OR cleanup_next_at IS NOT NULL)) AS readback;\nROLLBACK;\n`);
put('rollback-definitions.sql',definitions.map(f=>f.before.trimEnd()+';\n').join('\n'));
let hostedApplication=null;
if(fs.existsSync(path.join(here,'hosted-application.json'))){
 const evidence=JSON.parse(read('hosted-application.json'));
 const result=JSON.parse(evidence.readback.content[0].text).result;
 const envelope=result.match(/\n(\[.*\])\n<\/untrusted-data-/s);
 const observed=envelope&&JSON.parse(envelope[1])[0]?.readback;
 if(evidence.projectRef!==projected.projectRef||evidence.status!=='APPLIED_AND_EXACT_READBACK_NATIVE_REHEARSAL_PASS'
  ||!observed||observed.sourceReady!==true||['sourceDigest','schemaDigest','erasureDigest'].some(k=>observed[k]!==projected.after[k]))throw Error('HOSTED_APPLICATION_EVIDENCE_MISMATCH');
 hostedApplication={evidenceFile:'hosted-application.json',migration:evidence.migration,observedAt:observed.observedAt,sourceCommit:evidence.sourceCommit};
}
put('manifest.json',JSON.stringify({package:'PRIVACY_LIFECYCLE_RECOVERY_20261214',projectRef:projected.projectRef,capturedAt:before.capturedAt,
 definitionsSha256:sha(sql),before:projected.before,after:projected.after,
 changedFunctions:changed.map(f=>({signature:f.signature,preBodyMd5:md5(body(f.before)),postBodyMd5:md5(body(f.definition)),acl:f.acl,owner:f.owner})),
 newRoutines:0,newTables:0,newTriggers:0,newQueues:0,policyChanges:false,edgeChanges:false,hostedApplied:hostedApplication!==null,hostedApplication,
 projectionMethod:'SELECT-only existing digest functions with five exact candidate prosrc substitutions; same hosted OIDs and metadata',
 rollback:'Exact code/source restoration; completed external effects and ledger history remain intact'},null,2)+'\n');
