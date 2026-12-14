'use strict';
const fs = require('node:fs');
const assert = require('node:assert/strict');
const path = require('node:path');
const {prepare,next}=require('./fixture.cjs');
(async()=>{
 let f;const proof={schemaVersion:1,status:'FAILED',startedAt:new Date().toISOString(),engine:'PGlite PostgreSQL 18',hostedCalls:0,sourceEdits:false,scope:'Existing exact completed-only group predicate; cancelled Agreement that never had membership',seams:['Existing 797→812 isolated fixture; current 850 group/candidate definitions are byte-compared separately','Synthetic guarded parents, real group triggers, cancellation/completion/remaining-search RPCs','Canonical completed_at moved to 2020 only to test elapsed policy period','No media deletion or hosted claim']};
 try {
  f=await prepare();
  const query=f.db.query.bind(f.db);let cancelledBeforeGroup=false;
  f.db.query=async(sql,params,...rest)=>{
   const result=await query(sql,params,...rest);
   if(!cancelledBeforeGroup && sql.startsWith('INSERT INTO private.connection_activations(')){
    cancelledBeforeGroup=true;
    assert.equal(await f.value('SELECT count(*)::int value FROM private.group_conversations_v5 WHERE need_id=$1',[params[2]]),0);
    await f.call('public.rpc_cancel_agreement',[params[4],'Synthetic prior cancellation before any shared group exists']);
    assert.equal(await f.value('SELECT count(*)::int value FROM private.group_conversations_v5 WHERE need_id=$1',[params[2]]),0);
   }
   return result;
  };
  const d=await f.domain(3);f.db.query=query;
  assert.equal(cancelledBeforeGroup,true);assert.ok(d.group);
  const members=await f.value('SELECT jsonb_agg(agreement_id ORDER BY agreement_id) value FROM private.group_memberships_v5 WHERE group_id=$1',[d.group]);
  assert.equal(members.length,2);assert.ok(!members.includes(d.agreements[0]));
  assert.equal(await f.value('SELECT private.group_member_v5(g,$2::uuid) value FROM private.group_conversations_v5 g WHERE g.id=$1',[d.group,d.workers[0]]),false);
  await f.actor(d,d.workers[1]);
  const sent=await f.call('public.rpc_send_group_message_v5',[d.workers[1],d.group,next(),'Synthetic current group content']);assert.ok(sent.messageId);
  await f.actor(d,d.requester);
  const close=await f.call('public.rpc_close_remaining_search',[d.need,1,'r10-cancelled-nonmember:'+next(),'Enough actual participants']);assert.equal(close.remainingSearchClosed,true);
  await f.complete(d,1,'2020-02-29T12:00:00.000Z');await f.complete(d,2,'2020-03-02T08:00:00.000Z');
  assert.equal(await f.value('SELECT status value FROM public.needs WHERE id=$1',[d.need]),'COMPLETED');
  const privateCandidate=await f.call('private.retention_agreement_candidate',[d.agreements[1],null,d.workers[1]]);
  assert.equal(privateCandidate.due,true);
  const sharedCandidate=await f.call('private.retention_agreement_candidate',[null,d.group,d.workers[1]]);assert.equal(sharedCandidate,null);
  const states=await f.value("SELECT jsonb_agg(jsonb_build_object('agreementStatus',a.status,'executionState',x.state,'completedAt',x.completed_at,'groupMembership',EXISTS(SELECT 1 FROM private.group_memberships_v5 m WHERE m.group_id=$2 AND m.agreement_id=a.id)) ORDER BY a.id) value FROM public.agreements a JOIN public.agreement_execution x ON x.agreement_id=a.id WHERE a.need_id=$1",[d.need,d.group]);
  const fingerprints=await f.value("SELECT jsonb_object_agg(p.oid::regprocedure::text,md5(p.prosrc)) value FROM pg_proc p WHERE p.oid=ANY(ARRAY['private.retention_agreement_candidate(uuid,uuid,uuid)'::regprocedure,'private.retention_agreement_lock(uuid,uuid,uuid)'::regprocedure,'private.group_sync_agreement_v5(public.agreements)'::regprocedure,'private.group_member_v5(private.group_conversations_v5,uuid)'::regprocedure,'private.closure_redaction_relations_v5()'::regprocedure])");
  const retained=await f.value("SELECT NOT('private.group_memberships_v5'=ANY(private.closure_redaction_relations_v5())) value");assert.equal(retained,true);
  proof.status='REPRODUCED';proof.cancelledBeforeGroup=true;proof.groupMemberships=2;proof.cancelledAccountHadGroupAccess=false;proof.needStatus='COMPLETED';proof.agreements=states;proof.existingPrivateCompletedCandidateDue=true;proof.sharedCandidate=sharedCandidate;proof.expectedExistingGroupClock='2020-03-02T08:00:00.000Z';proof.expectedExistingOneCalendarYearDeadline='2021-03-02T08:00:00.000Z';proof.groupMembershipLedgerPreservedByClosure=true;proof.functionBodyMd5=fingerprints;
 }catch(error){proof.error={name:error.name,message:error.message,code:error.code};throw error;}
 finally{if(f){await f.db.exec('ROLLBACK');await f.db.close();proof.rolledBack=true;proof.closed=true;}proof.finishedAt=new Date().toISOString();fs.writeFileSync(path.join(__dirname,'cancelled-nonmember-reproduction.json'),JSON.stringify(proof,null,2)+'\n');console.log(JSON.stringify(proof,null,2));}
})().catch(error=>{console.error(error.stack);process.exitCode=1;});
