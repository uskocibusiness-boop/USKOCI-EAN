'use strict';
const { test, before, after, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { prepareDatabase, helpers, id, CONTRACT, APPLICATION_SHA } = require('./fixture.cjs');
assert.ok([undefined,'1'].includes(process.env.USKOCI_CONSENT_BASELINE));
const green = process.env.USKOCI_CONSENT_BASELINE !== '1';
assert.ok([undefined,'1'].includes(process.env.USKOCI_CONSENT_COMBINED));
const combined = process.env.USKOCI_CONSENT_COMBINED === '1';
assert.ok(!combined || green, 'immutable RED cannot include successor definitions');
const A=id(9601), B=id(9602);
let db,h;
const proof={mode:combined?'COMBINED_R10_SUCCESSOR':green?'REVIEWED_CONSENT_COMPONENT':'IMMUTABLE_795_RED',nativeRun:49173065999,
  qualifiedApplicationSha256:APPLICATION_SHA,cases:[],businessFunctionStubs:false,
  scope:'PGLITE_RELATIONAL_REGRESSION_NOT_NATIVE_CONCURRENCY_OR_HTTP',
  seams:['Existing managed Auth/Storage/PostGIS fixture','Auth deletion metadata followed by actual completion/finalize RPCs',
    'Time-only historical closedAt/acceptedAt fixture after actual canonical CLOSED',
    'Exact source-seal-only readiness substitution with full restoration']};
before(async()=>{const prepared=await prepareDatabase(green,{combined});db=prepared.db;h=helpers(db);proof.actual795Metadata=prepared.baselineFunctionCount;});
after(async()=>{if(db)await db.close();if(process.env.USKOCI_CONSENT_PROOF){assert.ok(path.isAbsolute(process.env.USKOCI_CONSENT_PROOF));fs.writeFileSync(process.env.USKOCI_CONSENT_PROOF,JSON.stringify(proof,null,2)+'\n');}});
beforeEach(async()=>{await h.policy(green);});
afterEach(async()=>{try{await db.exec("SET LOCAL timezone='UTC'");await h.call('pg_temp.o10_restore_source');}finally{await db.exec('ROLLBACK');}});
const due=()=>h.value("SELECT (((clock_timestamp() AT TIME ZONE 'UTC')-interval '3 years'-interval '1 hour') AT TIME ZONE 'UTC') value");
const remaining=account=>h.value('SELECT count(*)::int value FROM public.account_legal_acceptance_events WHERE account_id=$1',[account]);

test('actual closed account acceptance expires through existing maintenance after three calendar years',async()=>{
  const closed=await h.closedAccount(A,await due());
  const originals=await h.value(`SELECT jsonb_build_object('documents',(SELECT jsonb_agg(to_jsonb(d) ORDER BY id) FROM private.legal_document_versions d),
    'closure',(SELECT to_jsonb(e) FROM private.closure_executions_v5 e WHERE account_id=$1)) value`,[A]);
  const result=await h.call('private.retention_maintenance',[25]);
  const left=await remaining(A);
  proof.cases.push({case:'actualClosedDue',actualRedactionSteps:closed.iterations,afterMaintenance:left,result});
  assert.equal(left,0,'the approved3-calendar-year legal acceptance must actually be deleted');
  assert.equal(result.legalConsent.deletedAcceptances,1);
  assert.deepEqual(await h.value(`SELECT jsonb_build_object('documents',(SELECT jsonb_agg(to_jsonb(d) ORDER BY id) FROM private.legal_document_versions d),
    'closure',(SELECT to_jsonb(e) FROM private.closure_executions_v5 e WHERE account_id=$1)) value`,[A]),originals,'no blanket legal/closure deletion');
});

test('a closed account cannot create a new acceptance while a genuine earlier request remains replayable',async()=>{
  await h.closedAccount(A,null);
  await h.auth(A);
  const old=await h.call('public.rpc_accept_legal_bundle',[`consent_${A.replaceAll('-','')}_0`]);
  assert.equal(old.idempotentReplay,true);
  await db.exec('SAVEPOINT closed_writer');
  let error;
  try{await h.call('public.rpc_accept_legal_bundle',['closed_account_new_request']);}catch(e){error=e;}
  proof.cases.push({case:'closedWriterFence',newAcceptanceRejected:!!error,code:error?.code||null});
  await db.exec('ROLLBACK TO SAVEPOINT closed_writer');
  assert.ok(error&&/ACCOUNT_CLOSING/.test(error.message),'canonical closure must fence a new legal acceptance');
  assert.equal(await remaining(A),1);
});

test('calendar anniversary, leap-day normalization and session timezone do not collapse into1095days',{skip:!green},async()=>{
  const calendar=await h.value(`SELECT jsonb_build_array(
   (((TIMESTAMPTZ '2023-03-01T12:00:00Z' AT TIME ZONE 'UTC')+interval '3 years') AT TIME ZONE 'UTC')='2026-03-01T12:00:00Z'::timestamptz,
   (((TIMESTAMPTZ '2024-02-29T12:00:00Z' AT TIME ZONE 'UTC')+interval '3 years') AT TIME ZONE 'UTC')='2027-02-28T12:00:00Z'::timestamptz,
   TIMESTAMPTZ '2023-03-01T12:00:00Z'+interval '1095 days'<TIMESTAMPTZ '2026-03-01T12:00:00Z') value`);
  assert.deepEqual(calendar,[true,true,true]);
  const future=await h.value("SELECT (((clock_timestamp() AT TIME ZONE 'UTC')-interval '3 years'+interval '1 hour') AT TIME ZONE 'UTC') value");
  await h.closedAccount(A,future);
  await db.exec("SET LOCAL timezone='Pacific/Kiritimati'");
  assert.equal((await h.call('private.retention_maintenance',[25])).legalConsent.deletedAcceptances,0);
  assert.equal(await remaining(A),1,'the exact anniversary has not passed');
  await h.historicalClock(A,await due());
  const late=await h.call('private.retention_maintenance',[25]);
  proof.cases.push({case:'calendarAdmission',result:late.legalConsent,
    sourceReady:await h.value('SELECT private.retention_ai_source_ready() value'),
    legalBinding:await h.value('SELECT private.retention_legal_consent_binding() IS NOT NULL value')});
  assert.equal(late.legalConsent.deletedAcceptances,1,JSON.stringify(late.legalConsent));
  assert.equal(await remaining(A),0,'an explicit-offset canonical receipt works in another session timezone');
  proof.cases.push({case:'calendar',fixedLeapVectors:calendar,sessionTimezone:'Pacific/Kiritimati',beforeAnniversaryRetained:true,afterAnniversaryDeleted:true});
});

test('actual account hold preserves only its owner and release permits the same maintenance owner',{skip:!green},async()=>{
  const at=await due();await h.closedAccount(A,at);await h.closedAccount(B,at);
  await h.auth(A,'service_role');
  const hold=await h.call('public.rpc_set_retention_hold',[A,null,'consent_scope_hold',true,0]);
  assert.equal(hold.active,true);
  const result=await h.call('private.retention_maintenance',[1]);
  assert.equal(result.legalConsent.deletedAcceptances,1);
  assert.equal(await remaining(A),1);assert.equal(await remaining(B),0,'held older owner cannot hide the other due owner');
  await h.call('public.rpc_set_retention_hold',[A,null,'consent_scope_hold',false,hold.revision]);
  assert.equal((await h.call('private.retention_maintenance',[1])).legalConsent.deletedAcceptances,1);
  assert.equal(await remaining(A),0);
  proof.cases.push({case:'realHoldAndRelease',heldOwnerPreserved:true,unheldOtherOwnerDeleted:true,releaseDeleted:true});
});

test('only final consistent canonical closure clocks authorize deletion; malformed rows do not hide unrelated work',{skip:!green},async()=>{
  const at=await due();await h.closedAccount(A,at);await h.closedAccount(B,at);
  for(const mutation of [
    "UPDATE private.closure_executions_v5 SET state='EXECUTING',closed_at=NULL,receipt=NULL WHERE account_id=$1",
    "UPDATE private.account_closure_requests SET closed_at=closed_at+interval '1 second' WHERE account_id=$1",
    "WITH changed AS (UPDATE private.closure_executions_v5 SET receipt=jsonb_set(receipt,'{closedAt}','\"not a date\"') WHERE account_id=$1 RETURNING account_id,receipt) UPDATE private.account_closure_requests r SET execution_receipt=c.receipt FROM changed c WHERE r.account_id=c.account_id",
    "WITH changed AS (UPDATE private.closure_executions_v5 SET receipt=jsonb_set(receipt,'{authoritative}','false') WHERE account_id=$1 RETURNING account_id,receipt) UPDATE private.account_closure_requests r SET execution_receipt=c.receipt FROM changed c WHERE r.account_id=c.account_id",
  ]){
    await db.exec('SAVEPOINT invalid_closure');await db.query(mutation,[A]);
    assert.equal((await h.call('private.retention_maintenance',[25])).legalConsent.deletedAcceptances,1);
    assert.equal(await remaining(A),1);assert.equal(await remaining(B),0);
    await db.exec('ROLLBACK TO SAVEPOINT invalid_closure');
  }
  proof.cases.push({case:'canonicalClosure',deniedMalformedVariants:4,otherDueOwnerContinued:true});
});

test('interrupted transaction restores actual deletions and audit; bounded retry and repeat report real counts',{skip:!green},async()=>{
  await h.closedAccount(A,await due(),27);
  await db.exec('SAVEPOINT interrupted');
  assert.equal((await h.call('private.retention_maintenance',[25])).legalConsent.deletedAcceptances,25);
  assert.equal(await remaining(A),2);
  await db.exec('ROLLBACK TO SAVEPOINT interrupted');
  assert.equal(await remaining(A),27);
  assert.equal(await h.value("SELECT count(*)::int value FROM private.marketplace_audit_log WHERE event_type='RETENTION_LEGAL_CONSENT_DELETED'"),0);
  assert.equal((await h.call('private.retention_maintenance',[25])).legalConsent.deletedAcceptances,25);
  assert.equal((await h.call('private.retention_maintenance',[25])).legalConsent.deletedAcceptances,2);
  assert.equal((await h.call('private.retention_maintenance',[25])).legalConsent.deletedAcceptances,0);
  assert.equal(await remaining(A),0);
  proof.cases.push({case:'atomicAndBounded',rolledBackRows:25,restoredRows:27,retryDeleted:[25,2,0],fabricatedReplayReceipt:false});
});

test('strict current policy and exactsource admission cannot be replaced by a shorter period or changed function',{skip:!green},async()=>{
  await h.closedAccount(A,await due());
  for(const contract of [{...CONTRACT,calendarYears:2},{...CONTRACT,calendarZone:'Europe/Belgrade'},
    {...CONTRACT,retentionSeconds:94608000},null]){
    await db.exec('SAVEPOINT wrong_policy');await h.contract(contract);
    const result=await h.call('private.retention_maintenance',[25]);
    assert.equal(result.legalConsent.code,'POLICY_NOT_READY');assert.equal(await remaining(A),1);
    await db.exec('ROLLBACK TO SAVEPOINT wrong_policy');
  }
  const exact=await h.value("SELECT pg_get_functiondef('private.retention_legal_consent_maintenance(integer)'::regprocedure) value");
  await db.exec(exact.replace('DECLARE b jsonb;','DECLARE b jsonb; -- altered reviewed source\n'));
  assert.equal(await h.value('SELECT private.retention_ai_source_ready() value'),false,'new executor is covered by the actual source inventory');
  assert.equal((await h.call('private.retention_maintenance',[25])).legalConsent.code,'SOURCE_NOT_READY');
  assert.equal(await remaining(A),1);await db.exec(exact);
  assert.equal(await h.value('SELECT private.retention_ai_source_ready() value'),true);
  const status=await h.call('public.rpc_get_retention_execution_status');
  assert.equal(status.engineVersion,'R10_RETENTION_V3');assert.equal(status.datasets[2].dataset,'LEGAL_CONSENT_CLOSED');assert.equal(status.datasets[2].ready,true);
  proof.cases.push({case:'strictAdmission',rejectedPolicyVariants:4,changedExecutorDenied:true,exactSourceRestored:true});
});
