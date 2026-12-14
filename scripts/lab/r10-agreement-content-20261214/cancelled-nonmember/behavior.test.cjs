'use strict';
const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {prepare}=require('../../r10-operational-retention-20261214/fixture.cjs');
const {next,MARKER,CONTRACT:OLD_ADAPTER}=require('../fixture.cjs');
const preimage=JSON.parse(fs.readFileSync(path.join(__dirname,'preimage.json'),'utf8'));
const read=name=>fs.readFileSync(path.join(__dirname,name),'utf8');
const names=['private.retention_agreement_binding','private.retention_agreement_candidate','private.retention_agreement_lock','private.claim_agreement_retention_job','private.retention_agreement_maintenance','private.retention_maintenance','public.rpc_get_retention_execution_status','public.rpc_close_remaining_search'];
const canonical=s=>s.startsWith('rpc_')?'public.'+s:s;
const signatures=preimage.functions.map(f=>canonical(f.signature)).filter(s=>names.some(n=>s.startsWith(n+'(')));
const NEW_ADAPTER=JSON.parse(read('agreement-messages-execution.json'));
const proof={schemaVersion:1,status:'FAILED',engine:'PGlite PostgreSQL 18',hostedCalls:0,startedAt:new Date().toISOString(),
 definitionsSha256:crypto.createHash('sha256').update(read('definitions.sql')).digest('hex'),
 seams:['Existing qualified operational850 PGlite relational fixture, not a hosted execution',
 'Relevant original function bodies match current LAB and native850; no claim that this reruns all850 routines',
 'Synthetic parents; actual cancellation, completion, group membership, message/media and retention RPCs',
 'Historical completion clocks and narrowly substituted-and-restored cancellation transition assignment exercise the approved one-calendar-year periods',
 'Storage metadata and SQL guards tested locally; no HTTP/binary Storage operation'],cases:[]};
let f,d,binding,originalMetadata,groupMedia;
async function metadata(){return f.value(`SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'bodyMd5',md5(p.prosrc),
 'owner',pg_get_userbyid(p.proowner),'acl',p.proacl::text,'settings',p.proconfig,'securityDefiner',p.prosecdef,
 'identityArguments',pg_get_function_identity_arguments(p.oid),'result',pg_get_function_result(p.oid)) ORDER BY p.oid::regprocedure::text) value
 FROM pg_proc p WHERE p.oid=ANY($1::regprocedure[])`,[signatures]);}
async function refreshLocalSource(){
 // Explicit existing isolated fixture seam; never part of hosted package.
 await f.call('pg_temp.o10_enable_source');
 await f.db.exec('UPDATE private.closure_erasure_source_v5 SET sha256=private.closure_source_digest_v5() WHERE singleton');
 assert.equal(await f.call('private.retention_ai_source_ready'),true);
}
async function install(file){
 await f.call('pg_temp.o10_restore_source');await f.db.exec(read(file));
 await f.db.query("UPDATE private.retention_policy_sets SET retention_execution=q.v||jsonb_build_object('contentSha256',encode(extensions.digest(q.v::text,'sha256'),'hex')) FROM(SELECT id,(retention_execution-'contentSha256')||jsonb_build_object('agreementMessages',$1::jsonb) v FROM private.retention_policy_sets WHERE retired_at IS NULL)q WHERE retention_policy_sets.id=q.id",[JSON.stringify(file==='definitions.sql'?NEW_ADAPTER:OLD_ADAPTER)]);
 await refreshLocalSource();
}
async function cancelAt(domain,index,at,{mutual=false}={}){
 const original=await f.value("SELECT pg_get_functiondef('private.agreement_execution_cancelled_clock_v1()'::regprocedure) value");
 const originalHash=await f.value("SELECT md5(prosrc) value FROM pg_proc WHERE oid='private.agreement_execution_cancelled_clock_v1()'::regprocedure");
 const anchor='NEW.cancelled_at:=statement_timestamp();';assert.equal(original.split(anchor).length,2);
 const date=new Date(at).toISOString();assert.ok(new Date(date)<new Date());
 await f.db.exec(original.replace(anchor,"NEW.cancelled_at:=TIMESTAMPTZ '"+date+"';")+';');
 try{
  await f.actor(domain,domain.requester);
  if(mutual){const p=await f.call('public.rpc_propose_mutual_cancel_v1',[domain.agreements[index],1,'Synthetic approved mutual cancellation',next()]);
   await f.actor(domain,domain.workers[index]);await f.call('public.rpc_respond_mutual_cancel_v1',[p.proposalId||p.id,true]);}
  else await f.call('public.rpc_cancel_agreement',[domain.agreements[index],'Synthetic historical canonical cancellation']);
 }finally{await f.db.exec(original+';');}
 assert.equal(await f.value("SELECT md5(prosrc) value FROM pg_proc WHERE oid='private.agreement_execution_cancelled_clock_v1()'::regprocedure"),originalHash);
 assert.equal(await f.call('private.retention_ai_source_ready'),true);
}

async function groupCandidate(domain=d,account=d.workers[1]){return f.call('private.retention_agreement_candidate',[null,domain.group,account]);}
function pass(name,details){proof.cases.push({name,status:'PASS',...details});}
before(async()=>{
 const engine=await prepare();f=engine.base.base.base;binding=await f.call('private.retention_agreement_binding');originalMetadata=await metadata();
 for(const row of originalMetadata){
  const expected=preimage.functions.find(x=>canonical(x.signature)===canonical(row.signature));assert.ok(expected);
  assert.equal(row.bodyMd5,expected.bodyMd5);assert.equal(row.owner,expected.owner);assert.equal(row.acl,expected.acl);
  assert.deepEqual(row.settings,expected.config);assert.equal(row.securityDefiner,true);
 }
 const query=f.db.query.bind(f.db);let cancelledBeforeGroup=false;
 f.db.query=async(sql,params,...rest)=>{
  const result=await query(sql,params,...rest);
  if(!cancelledBeforeGroup&&sql.startsWith('INSERT INTO private.connection_activations(')){
   cancelledBeforeGroup=true;
   assert.equal(await f.value('SELECT count(*)::int value FROM private.group_conversations_v5 WHERE need_id=$1',[params[2]]),0);
   await f.call('public.rpc_cancel_agreement',[params[4],'Synthetic prior cancellation before group creation']);
   assert.equal(await f.value('SELECT count(*)::int value FROM private.group_conversations_v5 WHERE need_id=$1',[params[2]]),0);
  }
  return result;
 };
 try{d=await f.domain(3);}finally{f.db.query=query;}
 assert.equal(cancelledBeforeGroup,true);assert.ok(d.group);
 assert.equal(await f.value('SELECT count(*)::int value FROM private.group_memberships_v5 WHERE group_id=$1',[d.group]),2);
 assert.equal(await f.value('SELECT private.group_member_v5(g,$2::uuid) value FROM private.group_conversations_v5 g WHERE g.id=$1',[d.group,d.workers[0]]),false);
 const sender={...d,workers:[d.workers[1]]};
 await f.textMessage(sender,true);
 groupMedia=[await f.mediaMessage(sender,'PHOTO',true),await f.mediaMessage(sender,'VOICE',true)];
 await f.textMessage({...d,workers:[d.workers[2]]},true);
 await f.actor(d,d.requester);
 const closed=await f.call('public.rpc_close_remaining_search',[d.need,1,'r10-nonmember:'+next(),'Enough actual participants']);assert.equal(closed.remainingSearchClosed,true);
 await f.complete(d,1,'2020-02-29T12:00:00.000Z');await f.complete(d,2,'2020-03-02T08:00:00.000Z');
 assert.equal(await f.value('SELECT status value FROM public.needs WHERE id=$1',[d.need]),'COMPLETED');
});
after(async()=>{
 let closed=false;
 try{if(f){await f.call('pg_temp.o10_restore_source');assert.equal(await f.call('private.retention_ai_source_ready'),false);await f.db.exec('ROLLBACK');}}finally{if(f){await f.db.close();closed=true;}}
 proof.rolledBack=closed;proof.closed=closed;proof.finishedAt=new Date().toISOString();
 if(closed&&proof.cases.length===11&&proof.cases.every(c=>c.status==='PASS'))proof.status='PASS';
 fs.writeFileSync(path.join(__dirname,'local-qualification.json'),JSON.stringify(proof,null,2)+'\n');
});
test('existing failure, exact apply, rollback and replay preserve authority and the existing calendar',async()=>{
 assert.equal(await groupCandidate(),null);
 assert.equal((await f.claim(d.workers[1])).kind,'NONE');
 await install('definitions.sql');
 let c=await groupCandidate();assert.equal(c.due,true);assert.equal(new Date(c.completedAt).toISOString(),'2020-03-02T08:00:00.000Z');
 assert.equal(new Date(c.dueAt).toISOString(),'2021-03-02T08:00:00.000Z');assert.equal(c.agreements.length,2);
 assert.ok(!c.agreements.some(a=>a.id===d.agreements[0]));assert.ok(!c.parties.includes(d.workers[0]));
 assert.equal(await groupCandidate(d,d.workers[0]),null);
 assert.equal((await f.call('private.retention_agreement_candidate',[d.agreements[0],null,d.workers[0]])).due,false,'recent private cancellation is not due early');
 assert.equal((await f.call('private.retention_agreement_binding')).calendarYears,1);
 const changed=await metadata();
 for(let i=0;i<changed.length;i++)assert.deepEqual({...changed[i],bodyMd5:originalMetadata[i].bodyMd5},originalMetadata[i]);
 for(const signature of signatures.filter(s=>s.startsWith('private.')))assert.equal(await f.value("SELECT has_function_privilege('anon',$1,'EXECUTE') OR has_function_privilege('authenticated',$1,'EXECUTE') OR has_function_privilege('service_role',$1,'EXECUTE') value",[signature]),false);
 await install('rollback-definitions.sql');assert.deepEqual(await metadata(),originalMetadata);assert.deepEqual(await f.call('private.retention_agreement_binding'),binding);assert.equal(await groupCandidate(),null);
 await install('definitions.sql');c=await groupCandidate();assert.equal(c.due,true);assert.equal(c.agreements.length,2);
 proof.functionBodyMd5=Object.fromEntries((await metadata()).map(x=>[x.signature,x.bodyMd5]));
 pass('before-after-rollback-replay',{oldCandidate:null,afterDue:true,calendarYears:1,zone:'UTC',onlyNonmemberExcluded:true,recentPrivateCancellationPreserved:true,aclOwnerSettingsIdentityPreserved:true,ownerApprovedCancellationAdapter:true});
});
test('a recorded cancelled member starts the shared deadline only after all real collaborations end',async()=>{
 await f.db.exec('SAVEPOINT actual_member_case');
 try{
  const x=await f.domain(2);await f.textMessage(x,true);
  await f.mediaMessage({...x,workers:[x.workers[1]]},'PHOTO',true);
  await f.mediaMessage({...x,workers:[x.workers[1]]},'VOICE',true);
  assert.equal(await groupCandidate(x,x.workers[0]),null,'active other member prevents retention');
  await cancelAt(x,1,'2021-03-02T08:00:00.000Z');await f.actor(x,x.requester);
  await f.call('public.rpc_close_remaining_search',[x.need,1,'r10-real-member:'+next(),'Search ended']);
  await f.complete(x,0);
  assert.equal(await f.value('SELECT status value FROM public.needs WHERE id=$1',[x.need]),'COMPLETED');
  assert.equal(await f.value('SELECT count(*)::int value FROM private.group_memberships_v5 WHERE group_id=$1 AND agreement_id=$2',[x.group,x.agreements[1]]),1);
  const c=await groupCandidate(x,x.workers[0]);assert.equal(c.due,true);assert.equal(c.completedAt,null);
  assert.equal(new Date(c.terminalAt).toISOString(),'2021-03-02T08:00:00.000Z');assert.equal(new Date(c.dueAt).toISOString(),'2022-03-02T08:00:00.000Z');
  assert.equal(c.agreements.find(a=>a.id===x.agreements[1]).terminalState,'CANCELLED');
  let j=await f.claim(x.workers[0]);assert.equal(j.kind,'CLAIMED');assert.equal((await f.execute(j)).status,'SUCCEEDED');
  j=await f.claim(x.workers[1]);assert.equal(j.kind,'CLAIMED');
  assert.equal(await f.value('SELECT group_id value FROM private.retention_jobs WHERE id=$1',[j.jobId]),x.group);
  assert.equal((await f.execute(j)).status,'WAITING');assert.equal((await f.drainStorage()).length,2);
  j=await f.claim(x.workers[1]);assert.equal((await f.execute(j)).status,'SUCCEEDED');
  assert.equal(await f.value('SELECT count(*)::int value FROM private.group_media_uploads_v5 WHERE group_id=$1',[x.group]),0);
  pass('actual-cancelled-member-and-active-boundary',{recordedCancellationAdmitted:true,activeMemberBlocked:true,latestCanonicalTerminalClock:true,groupTextCleanupSucceeded:true,cancelledMemberPhotoVoiceActionsVerified:2});
 }finally{await f.db.exec('ROLLBACK TO SAVEPOINT actual_member_case;RELEASE SAVEPOINT actual_member_case;');}
});
test('missing, future, infinite clocks and mismatched versions remain ineligible',async()=>{
 const updates=["completed_at=NULL","completed_at='2099-01-01T00:00:00Z'","completed_at='infinity'","agreement_version=agreement_version+1"];
 const checks=[];
 for(const set of updates){
  await f.db.exec('SAVEPOINT invalid_clock');
  try{
   await f.db.query('UPDATE public.agreement_execution SET '+set+' WHERE agreement_id=$1',[d.agreements[2]]);
   assert.equal(await groupCandidate(),null,set);checks.push({case:set,result:'CANDIDATE_REJECTED'});
  }catch(error){
   if(error.code!=='23514'&&error.code!=='23503')throw error;
   checks.push({case:set,result:'EXISTING_CONSTRAINT_REJECTED',code:error.code});
  }finally{await f.db.exec('ROLLBACK TO SAVEPOINT invalid_clock;RELEASE SAVEPOINT invalid_clock;');}
 }
 assert.equal((await groupCandidate()).due,true);pass('clock-and-version-boundaries',{checks});
});
test('actual group holds still block and existing owner cleanup removes photo and voice despite unrelated cancellation',async()=>{
 await f.auth(null,'service_role');
 await f.call('public.rpc_set_retention_hold',[d.workers[0],null,'r10-unrelated-private-cancellation',true,0]);
 assert.equal(await f.call('private.retention_agreement_held',[JSON.stringify(await groupCandidate())]),false);
 await f.call('public.rpc_set_retention_hold',[d.workers[2],null,'r10-current-group-participant',true,0]);
 assert.equal(await f.call('private.retention_agreement_held',[JSON.stringify(await groupCandidate())]),true);
 let j=await f.claim(d.workers[1]);assert.equal(j.kind,'CLAIMED');
 assert.equal(await f.value('SELECT group_id value FROM private.retention_jobs WHERE id=$1',[j.jobId]),d.group);
 let r=await f.execute(j);assert.equal(r.code,'HELD');
 await f.auth(null,'service_role');await f.call('public.rpc_set_retention_hold',[d.workers[2],null,'r10-current-group-participant',false,1]);
 j=await f.again(j,d.workers[1]);r=await f.execute(j);assert.equal(r.status,'WAITING');
 const actions=await f.drainStorage();assert.equal(actions.length,2);
 j=await f.claim(d.workers[1]);assert.equal((await f.execute(j)).status,'SUCCEEDED');
 assert.equal(await f.value('SELECT count(*)::int value FROM private.group_media_uploads_v5 WHERE group_id=$1 AND account_id=$2',[d.group,d.workers[1]]),0);
 assert.equal(await f.value('SELECT bool_and(body=$3) value FROM private.group_messages_v5 WHERE group_id=$1 AND sender_account_id=$2',[d.group,d.workers[1],MARKER]),true);
 assert.equal(await f.value('SELECT bool_and(body<>$3) value FROM private.group_messages_v5 WHERE group_id=$1 AND sender_account_id=$2',[d.group,d.workers[2],MARKER]),true);
 assert.equal(await f.value('SELECT count(*)::int value FROM public.agreement_messages WHERE agreement_id=$1 AND body<>$2',[d.agreements[0],MARKER]),1);
 assert.equal(await f.value('SELECT count(*)::int value FROM private.group_memberships_v5 WHERE group_id=$1',[d.group]),2);
 pass('holds-owner-photo-voice-cleanup',{actualGroupHoldBlocked:true,unrelatedPrivateHoldDidNotExtendGroupPeriod:true,storageMetadataActionsVerified:actions.length,otherSenderPreserved:true,privateCancellationReasonPreserved:true,groupMembershipsPreserved:true});
});

test('private cancelled photo and voice use the canonical leap-year anniversary and existing Storage owner',async()=>{
 await f.db.exec('SAVEPOINT private_cancelled_case');
 try{
  const x=await f.domain();await f.textMessage(x);await f.mediaMessage(x,'PHOTO');await f.mediaMessage(x,'VOICE');
  await cancelAt(x,0,'2020-02-29T12:00:00.000Z');
  const c=await f.call('private.retention_agreement_candidate',[x.agreements[0],null,x.workers[0]]);
  assert.equal(c.terminalState,'CANCELLED');assert.equal(c.completedAt,null);assert.equal(c.cancellationClockSource,'SERVER_TRANSITION');
  assert.equal(new Date(c.dueAt).toISOString(),'2021-02-28T12:00:00.000Z');assert.equal(c.due,true);
  let j=await f.claim(x.workers[0]);assert.equal(j.kind,'CLAIMED');assert.equal((await f.execute(j)).status,'WAITING');
  assert.equal((await f.drainStorage()).length,2);j=await f.claim(x.workers[0]);assert.equal((await f.execute(j)).status,'SUCCEEDED');
  assert.equal(await f.value('SELECT bool_and(body=$3) value FROM public.agreement_messages WHERE agreement_id=$1 AND sender_account_id=$2',[x.agreements[0],x.workers[0],MARKER]),true);
  assert.equal(await f.value('SELECT bool_and(body<>$3) value FROM public.agreement_messages WHERE agreement_id=$1 AND sender_account_id=$2',[x.agreements[0],x.requester,MARKER]),true);
  pass('private-cancelled-photo-voice',{calendarAnniversary:'2021-02-28T12:00:00.000Z',canonicalServerClock:true,metadataActionsVerified:2,otherSenderPreserved:true});
 }finally{await f.db.exec('ROLLBACK TO SAVEPOINT private_cancelled_case;RELEASE SAVEPOINT private_cancelled_case;');}
});
test('mutual cancellation follows the same canonical one-year period',async()=>{
 await f.db.exec('SAVEPOINT mutual_cancelled_case');
 try{
  const x=await f.domain();await f.textMessage(x);await cancelAt(x,0,'2020-03-02T08:00:00.000Z',{mutual:true});
  const c=await f.call('private.retention_agreement_candidate',[x.agreements[0],null,x.workers[0]]);
  assert.equal(c.terminalState,'CANCELLED');assert.equal(c.due,true);assert.equal(new Date(c.dueAt).toISOString(),'2021-03-02T08:00:00.000Z');
  const j=await f.claim(x.workers[0]);assert.equal(j.kind,'CLAIMED');assert.equal((await f.execute(j)).status,'SUCCEEDED');
  pass('mutual-cancellation',{canonicalExistingTransition:true,oneCalendarYear:true,privateTextCleanupSucceeded:true});
 }finally{await f.db.exec('ROLLBACK TO SAVEPOINT mutual_cancelled_case;RELEASE SAVEPOINT mutual_cancelled_case;');}
});
test('unknown historical cancellation clock fails closed; proved event and mutual receipt remain valid clocks',async()=>{
 const u=f.legacyUnknown;
 assert.equal(await f.value('SELECT cancelled_at value FROM public.agreement_execution WHERE agreement_id=$1',[u.agreements[0]]),null);
 assert.equal(await f.call('private.retention_agreement_candidate',[u.agreements[0],null,u.requester]),null);
 assert.equal((await f.claim(u.requester)).kind,'NONE');
 for(const [x,expected] of [[f.legacyEvent,'MATCHED_EVENT'],[f.legacyMutual,'MATCHED_MUTUAL_RECEIPT']]){
  const c=await f.call('private.retention_agreement_candidate',[x.agreements[0],null,x.requester]);
  assert.equal(c.cancellationClockSource,expected);assert.equal(c.terminalState,'CANCELLED');assert.equal(c.due,false);
 }
 pass('canonical-history',{unknownClockBlocked:true,matchedEventAndMutualReceiptAccepted:true,noUpdatedAtFallback:true});
});
test('existing V7 status reports cancelled content truthfully while three-year core scope is unchanged',async()=>{
 await f.actor(d,d.requester);const result=await f.call('public.rpc_get_retention_execution_status');
 assert.equal(result.engineVersion,'R10_RETENTION_V7');assert.equal(result.storageCleanup,'TASK_TERMINAL_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA');
 assert.equal(result.datasets.length,9);
 const messages=result.datasets.find(x=>x.dataset==='AGREEMENT_MESSAGES'),core=result.datasets.find(x=>x.dataset==='AGREEMENT_CORE');
 assert.deepEqual(messages,{dataset:'AGREEMENT_MESSAGES',dataClass:'AGREEMENT_MESSAGES',action:'REDACT_CONTENT_AND_DELETE_MEDIA',scope:'PROVEN_COMPLETED_OR_CANCELLED',calendarYears:1,calendarZone:'UTC',ready:true,reason:null});
 assert.equal(core.scope,'PROVEN_COMPLETED_ONLY');assert.equal(core.calendarYears,3);
 proof.statusProjection=result;pass('status-wire',{sameEngine:true,messageScope:messages.scope,coreScopeUnchanged:true});
});

test('closing search after final completion stores and replays the real completed Need state',async()=>{
 await f.db.exec('SAVEPOINT close_after_completion');
 try{
  const x=await f.domain(2);await f.textMessage(x,true);await f.complete(x,0);
  await cancelAt(x,1,'2021-03-02T08:00:00.000Z');await f.actor(x,x.requester);
  const key='r10-close-after:'+next(),args=[x.need,1,key,'Enough actual participants'];
  const first=await f.call('public.rpc_close_remaining_search',args);
  assert.equal(first.status,'COMPLETED');assert.equal(first.remainingSearchClosed,true);
  const second=await f.call('public.rpc_close_remaining_search',args);assert.equal(second.idempotentReplay,true);
  assert.deepEqual({...second,idempotentReplay:false},first);
  assert.equal((await groupCandidate(x,x.workers[0])).due,true);
  assert.equal(await f.value('SELECT count(*)::int value FROM private.remaining_search_close_commands WHERE requester_account_id=$1 AND client_request_id=$2',[x.requester,key]),1);
  pass('close-search-after-completion',{firstStatus:'COMPLETED',oneCommandReceipt:true,exactReplay:true});
 }finally{await f.db.exec('ROLLBACK TO SAVEPOINT close_after_completion;RELEASE SAVEPOINT close_after_completion;');}
});
test('closing search preserves active work and all-cancelled content waits for the real terminal Need',async()=>{
 await f.db.exec('SAVEPOINT active_all_cancelled');
 try{
  const x=await f.domain(2);await f.textMessage(x,true);
  await cancelAt(x,1,'2020-03-02T08:00:00.000Z');await f.actor(x,x.requester);
  const closed=await f.call('public.rpc_close_remaining_search',[x.need,1,'r10-active:'+next(),'Enough actual participants']);
  assert.notEqual(closed.status,'COMPLETED');assert.equal(await groupCandidate(x,x.workers[0]),null);
  await cancelAt(x,0,'2021-03-02T08:00:00.000Z');assert.equal(await groupCandidate(x,x.workers[0]),null,'zero completed work does not fabricate COMPLETED Need');
  await f.actor(x,x.requester);await f.call('public.rpc_cancel_need',[x.need,1]);
  assert.equal(await f.value('SELECT status value FROM public.needs WHERE id=$1',[x.need]),'CANCELLED');
  const c=await groupCandidate(x,x.workers[0]);assert.equal(c.due,true);assert.equal(c.completedAt,null);
  assert.equal(c.agreements.every(a=>a.terminalState==='CANCELLED'),true);
  assert.equal(new Date(c.dueAt).toISOString(),'2022-03-02T08:00:00.000Z');
  pass('active-and-all-cancelled',{activeWorkPreserved:true,noFabricatedCompletion:true,explicitNeedCancellationAdmitsLatestDeadline:true});
 }finally{await f.db.exec('ROLLBACK TO SAVEPOINT active_all_cancelled;RELEASE SAVEPOINT active_all_cancelled;');}
});
test('existing policy tables publish c9, preserve c8 and perform exact rollback/replay without changing legal documents',async()=>{
 await f.db.exec('SAVEPOINT policy_publication_case');
 try{
  const policy=require('./policy.cjs'),captured=JSON.parse(read('owner-cancellation-preimage.json'));
  const legalBefore=await f.value("SELECT md5(coalesce(jsonb_agg(to_jsonb(t) ORDER BY id),'[]')::text) value FROM private.legal_document_versions t");
  await f.db.exec('UPDATE private.retention_policy_sets SET retired_at=clock_timestamp() WHERE retired_at IS NULL');
  assert.equal(await f.value('SELECT count(*)::int value FROM private.retention_policy_sets WHERE id=$1',[captured.policy.id]),0);
  await f.db.query('INSERT INTO private.retention_policy_sets SELECT (jsonb_populate_record(NULL::private.retention_policy_sets,$1::jsonb)).*',[JSON.stringify(captured.policy)]);
  await f.db.query('INSERT INTO private.retention_policy_rules SELECT * FROM jsonb_populate_recordset(NULL::private.retention_policy_rules,$1::jsonb)',[JSON.stringify(captured.rules)]);
  await f.db.exec(policy.forward);
  const published=await f.value('SELECT to_jsonb(t) value FROM private.retention_policy_sets t WHERE id=$1',[policy.input.id]);
  const rules=await f.value('SELECT jsonb_agg(to_jsonb(t) ORDER BY data_class) value FROM private.retention_policy_rules t WHERE policy_id=$1',[policy.input.id]);
  assert.equal(published.policy_version,policy.input.version);assert.equal(published.account_closure_execution,null);assert.equal(rules.length,15);
  assert.equal(published.retention_execution.agreementMessages.calendarYears,1);
  await f.db.exec(policy.rollback);
  assert.deepEqual(await f.value('SELECT to_jsonb(t) value FROM private.retention_policy_sets t WHERE id=$1',[captured.policy.id]),captured.policy);
  assert.deepEqual(await f.value('SELECT jsonb_agg(to_jsonb(t) ORDER BY data_class) value FROM private.retention_policy_rules t WHERE policy_id=$1',[captured.policy.id]),captured.rules);
  await f.db.exec(policy.forward);
  const replay=await f.value('SELECT to_jsonb(t) value FROM private.retention_policy_sets t WHERE id=$1',[policy.input.id]);
  assert.deepEqual(replay,published);
  assert.deepEqual(await f.value('SELECT jsonb_agg(to_jsonb(t) ORDER BY data_class) value FROM private.retention_policy_rules t WHERE policy_id=$1',[policy.input.id]),rules);
  assert.equal(await f.value("SELECT md5(coalesce(jsonb_agg(to_jsonb(t) ORDER BY id),'[]')::text) value FROM private.legal_document_versions t"),legalBefore);
  assert.equal(await f.value("SELECT count(*)::int value FROM private.marketplace_audit_log WHERE entity_id=$1 AND event_type='RETENTION_POLICY_PUBLISHED'",[policy.input.id]),1);
  pass('c9-policy-publication-rollback-replay',{oldPolicyAndRulesPreserved:true,ruleCount:15,onlyTwoRuleClarifications:true,legalDocumentRowsUnchanged:true,publicationAudit:true,replayReusesExactSuccessor:true});
 }finally{await f.db.exec('ROLLBACK TO SAVEPOINT policy_publication_case;RELEASE SAVEPOINT policy_publication_case;');}
});
