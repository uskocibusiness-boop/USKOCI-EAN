'use strict';
// Exact qualified 797 business source in the existing relational fixture.
// This is a source reproduction, not a new native/HTTP/Storage qualification.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const root = '/workspace/scratch/06877eab8578/worktrees/retention-native-integration';
const archive = '/workspace/scratch/06877eab8578/retention-ci/run-49153325199/proofs/isolated-candidate-application.sql';
const {database,statements,sha256} = require(path.join(root,'scripts/lab/need-retention-20261213/fixtures/database.cjs'));
const md5 = x => crypto.createHash('md5').update(x).digest('hex');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const output = {status:'IN_PROGRESS',scope:'QUALIFIED_797_SOURCE_REPRODUCTION_NOT_NATIVE_PROOF',
 sourceRun:49153325199,sourceSha:'4316cf2d10f67f2cace74f082bcdb7bb645f7985',
 applicationSha256:sha256(fs.readFileSync(archive)),cases:[],
 boundaries:{hostedMutation:false,externalCalls:false,businessFunctionStubs:false,
 managedPlatform:'Existing PGlite Auth/Storage table seams; not physical evidence',
 storageActionSeed:'Explicit post-HTTP VERIFIED metadata fixture; no object absence attestation claimed'}};
assert.equal(output.applicationSha256,'d544cbc36d37d6b07058cc6b7851618fef05f1ddf75e1b02d2aadfdfef085547');
async function main(){
 const db=await database();
 const val=async(sql,args=[]) => (await db.query(sql,args)).rows[0]?.value;
 try{
  const expected=statements(fs.readFileSync(archive,'utf8')).filter(s=>/^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) /.test(s)).map(s=>{
   const name=s.match(/^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) ([^(]+)/)[1];
   const body=s.match(/\bAS (\$(?:function|procedure)\$)([\s\S]*?)\1/)[2];
   return `${name}:${md5(body)}`;
  }).sort();
  const actual=(await db.query(`SELECT n.nspname||'.'||p.proname||':'||md5(p.prosrc) value
   FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname IN('public','private','rls_private') ORDER BY 1`)).rows.map(x=>x.value);
  assert.equal(expected.length,797);assert.deepEqual(actual,expected);
  output.exactBusinessBodies=797;
  await db.exec('BEGIN; SET LOCAL uskoci.r01.bootstrap=\'LOCAL_ONLY\';');
  await db.exec(fs.readFileSync(path.join(root,'scripts/lab/need-retention-20261213/fixtures/policy.sql'),'utf8'));
  await db.exec(fs.readFileSync(path.join(root,'scripts/lab/need-retention-20261213/fixtures/scenario-setup.sql'),'utf8'));
  await db.exec(`SELECT pg_temp.o10_enable_source();
   INSERT INTO private.closure_erasure_source_v5(singleton,sha256) VALUES(true,private.closure_source_digest_v5());`);
  for(const mode of ['ordinaryResult','markerWithExtraPrivatePayload']){
   await db.exec('SAVEPOINT case_scope');
   const a=id(9101),need=id(9201),session=id(9301),asset=id(9401);
   await db.query('SELECT pg_temp.o10_account($1)',[a]);
   await db.query('INSERT INTO auth.sessions(id,user_id) VALUES($1,$2)',[session,a]);
   await db.query('SELECT pg_temp.o10_need($1,$2)',[need,a]);
   await db.query("SELECT pg_temp.o10_terminal($1,clock_timestamp()-interval '31 days')",[need]);
   await db.query("SELECT pg_temp.o10_auth($1,'service_role')",[a]);
   const claim=await val('SELECT public.rpc_claim_retention_job($1) value',[a]);
   assert.equal(claim.kind,'CLAIMED');assert.equal(claim.dataset,'NEED_TERMINAL_UNAGREED');
   const purge=await val('SELECT public.rpc_execute_retention_job($1,$2) value',[claim.jobId,claim.attemptId]);
   assert.equal(purge.status,'SUCCEEDED');assert.equal(purge.deletedNeed,true);
   const before=await val('SELECT to_jsonb(t) value FROM private.retention_jobs t WHERE id=$1',[claim.jobId]);
   if(mode==='markerWithExtraPrivatePayload'){
    await db.query(`UPDATE private.retention_jobs SET source_scope=NULL,
     result=jsonb_build_object('erasedBy','AF-D22','privatePayload','synthetic private content',
       'objectPath',$2::text) WHERE id=$1`,[claim.jobId,`${a}/v5/${asset}/${'a'.repeat(64)}.jpg`]);
   }
   await db.query(`INSERT INTO private.retention_storage_actions(job_id,account_id,asset_id,bucket,object_path,
    state,first_dispatched_at,dispatched_at,verified_at)
    VALUES($1,$2,$3,'profile-media',$4,'VERIFIED',clock_timestamp(),clock_timestamp(),clock_timestamp())`,
    [claim.jobId,a,asset,`${a}/v5/${asset}/${'b'.repeat(64)}.jpg`]);
   await db.query("SELECT set_config('request.jwt.claims',$1,true)",
    [JSON.stringify({sub:a,role:'authenticated',session_id:session})]);
   await val('SELECT public.rpc_prepare_account_closure($1,0,$2) value',[a,crypto.randomUUID()]);
   const reviewed=await val('SELECT public.rpc_review_account_closure_execution($1) value',[a]);
   assert.equal(reviewed.ready,true);
   const started=await val('SELECT public.rpc_start_account_closure_execution($1,$2,$3,$4,$5) value',
    [a,reviewed.requestId,reviewed.revision,crypto.randomUUID(),reviewed.policySha256]);
   assert.equal(started.state,'EXECUTING');
   await db.query("SELECT pg_temp.o10_auth($1,'service_role')",[a]);
   const action=await val('SELECT public.rpc_claim_account_closure_action_service($1,$2) value',[a,started.generation]);
   assert.equal(action.kind,'RELATIONAL_REDACT');
   const admitted=await val('SELECT public.rpc_dispatch_account_closure_action_service($1,$2,$3,$4) value',
    [a,started.generation,action.actionId,action.attemptId]);assert.equal(admitted.admitted,true);
   let result,iterations=0;
   do{
    assert.ok(++iterations<=150);
    result=await val('SELECT public.rpc_redact_account_closure_step_service($1,$2,$3,$4) value',
     [a,started.generation,action.actionId,action.attemptId]);
   }while(result.state!=='VERIFIED');
   const after=await val('SELECT to_jsonb(t) value FROM private.retention_jobs t WHERE id=$1',[claim.jobId]);
   const unchanged=Object.keys(before).filter(k=>!['source_scope','mutation_certificate','result','updated_at'].includes(k));
   assert.deepEqual(Object.fromEntries(unchanged.map(k=>[k,after[k]])),Object.fromEntries(unchanged.map(k=>[k,before[k]])));
   const counts=await val(`SELECT jsonb_build_object('jobs',(SELECT count(*) FROM private.retention_jobs WHERE dataset='NEED_TERMINAL_UNAGREED'),
    'actions',(SELECT count(*) FROM private.retention_storage_actions),'storage',(SELECT count(*) FROM storage.objects),
    'certificates',(SELECT count(*) FROM private.closure_redaction_certificate_v5),
    'remainingJobPatch',(SELECT private.closure_redaction_patch_v5('private.retention_jobs',to_jsonb(j),$1,$2) IS NOT NULL
      FROM private.retention_jobs j WHERE id=$3)) value`,[a,started.generation,claim.jobId]);
   const shape={sourceScopeNull:after.source_scope===null,mutationCertificateNull:after.mutation_certificate===null,
    resultExactMarker:JSON.stringify(after.result)===JSON.stringify({erasedBy:'AF-D22'}),
    resultFieldNames:Object.keys(after.result).sort(),identityStatePolicyAndSourceHashUnchanged:true,
    status:after.status,phase:after.phase,conversationIdNull:after.conversation_id===null,
    needRemoved:await val('SELECT NOT EXISTS(SELECT 1 FROM public.needs WHERE id=$1) value',[need])};
   output.cases.push({name:mode,actualPrepareReviewStartClaimDispatchRedact:true,relationalState:result.state,
    iterations,counts,shape,unsafeMarkerSupersetSurvives:mode!=='ordinaryResult'&&!shape.resultExactMarker});
   await db.exec('ROLLBACK TO SAVEPOINT case_scope; RELEASE SAVEPOINT case_scope;');
  }
  await db.exec('SELECT pg_temp.o10_restore_source();ROLLBACK;');
  output.status='SOURCE_REPRODUCED';
 }finally{await db.close();fs.writeFileSync(path.join(__dirname,'source-probe.json'),JSON.stringify(output,null,2)+'\n');}
 console.log(JSON.stringify(output,null,2));
}
main().catch(e=>{console.error(e.message);process.exitCode=1;});
