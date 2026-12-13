'use strict';

// Relational regression over the actual qualified 797 application. Persisted
// historical QA/response/attempt snapshots are fixture inputs. Real emit_event,
// matching-history triggers, canonical cancellation, hold RPCs and the bounded
// retention executor remain unchanged. No external provider or native proof is
// claimed by this PGlite test; the existing loader documents platform seams.
const { test, before, after, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { database, applyCandidate, candidateSources, statements, sha256 } = require('./fixtures/database.cjs');

const root = path.resolve(__dirname, '../../..');
const baselineCommit = 'e41f87b7a998a1536f6246ceb825155d518673d8';
const baselineManifestSha = 'f6ddb34a989d493144b7b1365f6a039185d2ca2e85241d81c699d0ab47394359';
const originalSqlSha = 'b713565238c12b80ac8dcfcb2003e6eff5ee6415975daa77de3ac29740715999';
const archivePath = 'scripts/lab/fresh-install-20261211/ci/run-49156096781/proofs/isolated-candidate-application.sql';
const immutableBaseline = process.env.USKOCI_TASK_SCOPE_BASELINE === '1';
assert.ok([undefined, '1'].includes(process.env.USKOCI_TASK_SCOPE_BASELINE));
const reviewedNames = new Set([
  'private.retention_need_scope_snapshot', 'private.retention_need_relations',
  'private.retention_need_scope', 'private.retention_need_row_blocker',
  'private.execute_need_retention_job',
]);
const body = sql => sql.match(/\bAS (\$(?:function|procedure)\$)([\s\S]*?)\1/)[2];
const functionName = sql => sql.match(/^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) ([^(]+)/)[1];
const md5 = s => crypto.createHash('md5').update(s).digest('hex');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = id(10101), B = id(10102), C = id(10103), N = id(10201), OTHER = id(10202);
const proof = { schemaVersion: 'USKOCI_TASK_SCOPE_AND_INHERITED_HOLD_REGRESSION_V1',
  mode: immutableBaseline ? 'IMMUTABLE_E41_797_BASELINE_RED' : 'REVIEWED_SCOPE_HOLD_SUCCESSOR',
  baselineCommit, originalSqlSha256: originalSqlSha, originalNativeRun: 49156096781,
  scope: 'RELATIONAL_SOURCE_EXECUTION_NOT_NATIVE_OR_HOSTED_QUALIFICATION', cases: [],
  boundaries: { hostedCalls: false, paidCalls: false, businessFunctionStubs: false,
    historicalInputs: 'Persisted QA, response and push-attempt rows with all real constraints/triggers enabled',
    actualWriters: ['private.emit_event', 'private.dispatch_match_fact_capture_v1', 'public.rpc_cancel_need',
      'public.rpc_set_retention_hold', 'public.rpc_claim_retention_job', 'public.rpc_execute_retention_job'],
    platform: 'Existing qualified-source PGlite loader; managed Auth/Storage tables and fail-closed PostGIS seams',
    retryClock: 'After an actual hold release, only private next_attempt_at is made historically due; the real claim rotates the attempt and the stale attempt must be denied',
    sourceAdmission: 'Existing exact-local-seal-only temporary admission with full original-source restoration' } };
let db;
const value = async (sql, args = []) => (await db.query(sql, args)).rows[0]?.value;
const call = (name, args = []) => value(`SELECT ${name}(${args.map((_, i) => '$' + (i + 1)).join(',')}) AS value`, args);
const readFile = name => fs.readFileSync(path.join(__dirname, 'fixtures', name), 'utf8');
const safeResult = r => Object.fromEntries(['status', 'phase', 'code', 'rowsChanged', 'deletedNeed', 'locationErased']
  .filter(k => k in r).map(k => [k, r[k]]));

function originalPackage() {
  const prefix = 'scripts/lab/need-retention-20261213/';
  const fromGit = name => execFileSync('git', ['show', baselineCommit + ':' + prefix + name],
    { cwd: root, maxBuffer: 10 * 1024 * 1024 });
  const bytes = fromGit('manifest.json');
  assert.equal(sha256(bytes), baselineManifestSha, 'immutable e41 package identity');
  const manifest = JSON.parse(bytes), files = {};
  for (const [name, pin] of Object.entries(manifest.files)) {
    const b = fromGit(name); assert.equal(sha256(b), pin, name); files[name] = b;
  }
  return { manifest, manifestSha256: sha256(bytes), files };
}

before(async () => {
  const original = fs.readFileSync(path.join(root, archivePath));
  assert.equal(sha256(original), originalSqlSha, 'immutable successful native 797 application');
  const functions = statements(original.toString('utf8')).filter(s => /^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) /.test(s));
  assert.equal(functions.length, 797);
  const input = immutableBaseline ? originalPackage() : candidateSources();
  db = await database({ overlay: false });
  await applyCandidate(db, input);
  const expected = new Map(functions.map(s => [functionName(s) + ':' + md5(body(s)), true]));
  const deltas = [];
  for (const row of input.manifest.changed.concat(input.manifest.added)) {
    const next = row.afterDefinition || row.definition;
    if (!next) continue;
    const name = functionName(next), hash = md5(body(next));
    const previous = functions.find(s => functionName(s) === name);
    if (previous && md5(body(previous)) !== hash) {
      assert.ok(!immutableBaseline && reviewedNames.has(name), 'only five reviewed scope/hold routines may differ: ' + name);
      expected.delete(name + ':' + md5(body(previous))); expected.set(name + ':' + hash, true);
      deltas.push({ name, beforeBodyMd5: md5(body(previous)), afterBodyMd5: hash });
    }
  }
  const actual = (await db.query(`SELECT n.nspname||'.'||p.proname||':'||md5(p.prosrc) AS value
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname IN('public','private','rls_private') ORDER BY 1`)).rows.map(r => r.value);
  assert.deepEqual(actual, [...expected.keys()].sort(), 'all 797 application bodies, without business replacements');
  proof.exactApplicationBodies = actual.length; proof.manifestSha256 = input.manifestSha256;
  proof.reviewedSourceDelta = deltas;
});

after(async () => {
  if (db) await db.close();
  if (process.env.USKOCI_TASK_SCOPE_PROOF) {
    assert.ok(path.isAbsolute(process.env.USKOCI_TASK_SCOPE_PROOF));
    fs.writeFileSync(process.env.USKOCI_TASK_SCOPE_PROOF, JSON.stringify(proof, null, 2) + '\n');
  }
});
beforeEach(async () => {
  await db.exec('BEGIN');
  await db.exec(readFile('policy.sql'));
  await db.exec(readFile('scenario-setup.sql'));
  await call('pg_temp.o10_enable_source');
});
afterEach(async () => {
  try {
    await call('pg_temp.o10_restore_source');
    assert.equal(await value('SELECT private.retention_ai_source_ready() AS value'), false);
  } finally { await db.exec('ROLLBACK'); }
});

async function base() {
  for (const account of [A, B, C]) await call('pg_temp.o10_account', [account]);
  await call('pg_temp.o10_need', [N, A]); await call('pg_temp.o10_need', [OTHER, A]);
  await db.query(`INSERT INTO public.need_sensitive(need_id,exact_address,access_notes)
    VALUES($1,'Synthetic task private address','Synthetic task access'),($2,'Other private address','Other access')`, [N, OTHER]);
}
async function profile(account) {
  const p = await value("SELECT id AS value FROM public.app_profiles WHERE account_id=$1 AND kind='WORKER'", [account]);
  assert.ok(p, 'real Auth trigger created the worker profile'); return p;
}
async function unchangedOther() {
  return value(`SELECT jsonb_build_object('need',(SELECT to_jsonb(n) FROM public.needs n WHERE id=$1),
    'sensitive',(SELECT to_jsonb(s) FROM public.need_sensitive s WHERE need_id=$1),
    'profiles',(SELECT jsonb_agg(to_jsonb(p) ORDER BY id) FROM public.app_profiles p WHERE account_id=ANY($2::uuid[]))) AS value`,
  [OTHER, [A, B, C]]);
}
async function terminalAndClaim() {
  await db.query("SELECT pg_temp.o10_terminal($1,clock_timestamp()-interval '31 days')", [N]);
  await call('pg_temp.o10_auth', [A, 'service_role']);
  const claimed = await call('public.rpc_claim_retention_job', [A]);
  assert.equal(claimed.kind, 'CLAIMED'); assert.equal(claimed.dataset, 'NEED_TERMINAL_UNAGREED');
  assert.equal(claimed.phase, 'RETENTION_END'); return claimed;
}
const execute = claimed => call('public.rpc_execute_retention_job', [claimed.jobId, claimed.attemptId]);
async function recoverAfterHold(claim, observed) {
  const replay = await execute(claim);
  assert.equal(replay.status, 'WAITING'); assert.equal(replay.idempotentReplay, true,
    'the completed attempt retains its exact WAITING receipt even after hold release');
  // Explicit scheduling-time fixture only. Do not erase the result or rotate
  // attempt identity by SQL: those changes belong to the actual claim RPC.
  assert.equal(await value(`UPDATE private.retention_jobs
    SET next_attempt_at=clock_timestamp()-interval '1 second'
    WHERE id=$1 AND status='WAITING' RETURNING true AS value`, [claim.jobId]), true);
  const next = await call('public.rpc_claim_retention_job', [A]);
  assert.equal(next.kind, 'CLAIMED'); assert.equal(next.jobId, claim.jobId);
  assert.notEqual(next.attemptId, claim.attemptId);
  await db.exec('SAVEPOINT stale_retention_attempt');
  await assert.rejects(execute(claim), /RETENTION_ATTEMPT_STALE/);
  await db.exec('ROLLBACK TO SAVEPOINT stale_retention_attempt; RELEASE SAVEPOINT stale_retention_attempt');
  observed.retry = { sameAttemptReceiptPreserved: true, historicalQueueDueFixture: true,
    sameJobNewClaimAttempt: true, staleAttemptDenied: true };
  return execute(next);
}
async function hold(account, active) {
  await call('pg_temp.o10_auth', [A, 'service_role']);
  return call('public.rpc_set_retention_hold', [account, null, 'task-scope-regression', active, active ? 0 : 1]);
}
async function event(needId, entityType, entityId, recipient, eventType, key) {
  return call('private.emit_event', [recipient, recipient === A ? 'REQUESTER' : 'WORKER', eventType,
    entityType, entityId, 1, 'Task update', 'Synthetic task notification', key, 'NORMAL',
    { needId, ...(entityType === 'CLARIFICATION' ? { questionId: entityId } : {}) }, null]);
}
async function attempt(eventId) {
  const delivery = await value("SELECT id AS value FROM public.notification_deliveries WHERE event_id=$1 AND channel='PUSH'", [eventId]);
  assert.ok(delivery, 'actual emit_event creates its push delivery');
  await db.query("UPDATE public.notification_deliveries SET state='FAILED_FINAL' WHERE id=$1", [delivery]);
  const attemptId = await value(`INSERT INTO public.notification_push_attempts(delivery_id,attempt_no,provider,outcome,transport_state,send_count)
    VALUES($1,1,'EXPO','FATAL','FINAL',1) RETURNING id AS value`, [delivery]);
  return { delivery, attemptId };
}
async function response(needId, worker, responseId, withVersion = true) {
  await call('pg_temp.o10_auth', [worker]);
  await db.query(`INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,
    response_kind,status,submitted_against_need_revision,current_version,covered_slots,price_rsd,scope_note,bounded_message,price_basis)
    VALUES($1,$2,$3,$4,'OFFER','NOT_SELECTED',1,1,1,1000,'Synthetic task-only response','Synthetic note','TOTAL')`,
  [responseId, needId, worker, await profile(worker)]);
  if (withVersion) await db.query(`INSERT INTO public.marketplace_response_versions(response_id,version,need_revision,price_rsd,
    covered_slots,scope_note,content_hash,price_basis)
    VALUES($1,1,1,1000,1,'Synthetic version text',$2,'TOTAL')`, [responseId, 'e'.repeat(64)]);
}

test('canonical CLARIFICATION emitter copies are erased with their question and preserve another task', { timeout: 180000 }, async () => {
  await base();
  const targetQ = id(10301), otherQ = id(10302), targetEvents = [], otherEvents = [];
  for (const [needId, question, list] of [[N, targetQ, targetEvents], [OTHER, otherQ, otherEvents]]) {
    await db.query(`INSERT INTO private.preselection_qa_questions(id,need_id,need_revision,asker_account_id,
      question_text,question_fingerprint,status) VALUES($1,$2,1,$3,'Synthetic historical question',$4,'ANSWERED_PUBLIC')`,
    [question, needId, B, sha256(Buffer.from(question))]);
    await db.query(`INSERT INTO private.preselection_qa_answer_versions(question_id,answer_version,answer_text,
      answer_fingerprint,answered_by_account_id) VALUES($1,1,'Synthetic historical answer',$2,$3)`,
    [question, sha256(Buffer.from('answer:' + question)), A]);
    list.push(await event(needId, 'CLARIFICATION', question, A, 'CLARIFICATION_CREATED', question + ':created'));
    list.push(await event(needId, 'CLARIFICATION', question, B, 'CLARIFICATION_ANSWERED', question + ':answered'));
    for (const eventId of list) await attempt(eventId);
  }
  const before = await unchangedOther(); const claim = await terminalAndClaim(); const result = await execute(claim);
  const observed = { case: 'clarificationQuestionCopies', result: safeResult(result),
    questionsRemaining: await value('SELECT count(*)::int AS value FROM private.preselection_qa_questions WHERE id=$1', [targetQ]),
    targetEvents: await value('SELECT count(*)::int AS value FROM public.user_activity_events WHERE id=ANY($1::uuid[])', [targetEvents]),
    targetDeliveries: await value('SELECT count(*)::int AS value FROM public.notification_deliveries WHERE event_id=ANY($1::uuid[])', [targetEvents]),
    targetAttempts: await value(`SELECT count(*)::int AS value FROM public.notification_push_attempts p JOIN public.notification_deliveries d ON d.id=p.delivery_id WHERE d.event_id=ANY($1::uuid[])`, [targetEvents]),
    otherEvents: await value('SELECT count(*)::int AS value FROM public.user_activity_events WHERE id=ANY($1::uuid[])', [otherEvents]),
    otherTaskAndProfilesUnchanged: JSON.stringify(await unchangedOther()) === JSON.stringify(before) };
  proof.cases.push(observed);
  assert.equal(observed.questionsRemaining, 0); assert.equal(observed.otherEvents, 2); assert.equal(observed.otherTaskAndProfilesUnchanged, true);
  assert.deepEqual([observed.targetEvents, observed.targetDeliveries, observed.targetAttempts], [0, 0, 0], 'CLARIFICATION questionId must follow actual task retention scope');
  assert.equal(result.status, 'SUCCEEDED'); observed.status = 'PASS';
});

test('task-only M02 latest history 13/14 and NEED_SERVICE 7 is purged while worker and other-task facts remain', { timeout: 180000 }, async () => {
  await base();
  const targetReview = id(10401), otherReview = id(10402), workerReview = id(10403), heldReview = id(10404);
  const targetBatch = id(10501), otherBatch = id(10502), workerBatch = id(10503), heldBatch = id(10504), heldConversation = id(10604);
  const batchKeys = {};
  for (const [needId, review, batch, conv, withBinding] of [[N, targetReview, targetBatch, id(10601), true],
    [OTHER, otherReview, otherBatch, id(10602), true], [N, heldReview, heldBatch, heldConversation, false]]) {
    await db.query(`INSERT INTO public.ai_conversations(id,account_id,purpose,status,bound_need_id,fact_schema_version)
      VALUES($1,$2,'NEED_INTAKE','OPEN',$3,'NEED_FACT_V2')`, [conv, A, needId]);
    await db.query(`INSERT INTO private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,
      source_hash,policy_binding,envelope,expires_at)
      SELECT $1,$2,$3,id,$4,'{}','{"schema":"synthetic-history"}',clock_timestamp()+interval '1 hour'
      FROM public.app_profiles WHERE account_id=$2 AND kind='REQUESTER'`, [review, A, conv, 'd'.repeat(64)]);
    if (withBinding) await db.query(`INSERT INTO private.work_taxonomy_need_bindings_v1(owner_account_id,request_key,source_review_id,need_id,
      need_revision,category_id,catalog_version,result) VALUES($1,$2,$3,$4,1,$5,1,'{}')`, [A, batch, review, needId, id(10701)]);
    batchKeys[batch] = await insertBatch(batch, review, 'NEED_SERVICE');
  }
  batchKeys[workerBatch] = await insertBatch(workerBatch, workerReview, 'WORKER_CAPABILITY');
  await response(N, B, id(10801), false); await response(OTHER, B, id(10802), false);
  for (const needId of [N, OTHER]) await db.query(`INSERT INTO public.opportunity_deliveries(worker_account_id,worker_profile_id,need_id,need_revision,status)
    VALUES($1,$2,$3,1,'EXPIRED')`, [B, await profile(B), needId]);
  // A real DELETE trigger leaves a payload-null tombstone. Claim must retain
  // the proven review/conversation binding before ordinary GC prunes the older
  // positive image; a later conversation hold must still protect this key.
  await db.query('DELETE FROM private.work_taxonomy_review_batches_v1 WHERE id=$1', [heldBatch]);
  const claim = await terminalAndClaim();
  await call('private.dispatch_match_fact_gc_v1', [500]);
  await call('public.rpc_set_retention_hold', [A, heldConversation, 'task-m02-conversation-hold', true, 0]);
  const heldFact = await value(`SELECT jsonb_agg(to_jsonb(f) ORDER BY revision) AS value
    FROM private.dispatch_match_facts_v1 f WHERE source_kind=7 AND entity_key=$1`, [batchKeys[heldBatch]]);
  assert.equal(heldFact.length, 1); assert.equal(heldFact[0].deleted, true); assert.equal(heldFact[0].payload, null);
  const keepKeys = [batchKeys[otherBatch], batchKeys[workerBatch]];
  const retainedBefore = await preservedFacts(keepKeys), before = await unchangedOther();
  const targetBefore = await targetFacts(batchKeys[targetBatch]);
  assert.deepEqual(targetBefore.map(x => x.source_kind), [7, 13, 14], 'all three latest facts arise from actual capture triggers');
  const result = await execute(claim); const gc = await call('private.dispatch_match_fact_gc_v1', [500]);
  const targetAfter = await targetFacts(batchKeys[targetBatch]);
  const observed = { case: 'm02LatestTaskCopies', result: safeResult(result), gcStatus: gc.status,
    targetKindsBefore: targetBefore.map(x => x.source_kind), targetKindsAfter: targetAfter.map(x => x.source_kind),
    targetFactCountAfter: targetAfter.length,
    heldConversationTombstoneUnchanged: JSON.stringify(await value(`SELECT jsonb_agg(to_jsonb(f) ORDER BY revision) AS value
      FROM private.dispatch_match_facts_v1 f WHERE source_kind=7 AND entity_key=$1`, [batchKeys[heldBatch]])) === JSON.stringify(heldFact),
    otherTaskAndWorkerFactsUnchanged: JSON.stringify(await preservedFacts(keepKeys)) === JSON.stringify(retainedBefore),
    otherTaskAndProfilesUnchanged: JSON.stringify(await unchangedOther()) === JSON.stringify(before) };
  proof.cases.push(observed);
  assert.equal(observed.otherTaskAndWorkerFactsUnchanged, true); assert.equal(observed.otherTaskAndProfilesUnchanged, true);
  assert.equal(observed.heldConversationTombstoneUnchanged, true, 'the exact conversation hold must survive a payload-null journal tombstone');
  assert.equal(targetAfter.length, 0, 'ordinary GC retaining each latest key cannot substitute for explicit task-owned retention');
  assert.equal(result.status, 'WAITING');
  await call('public.rpc_set_retention_hold', [A, heldConversation, 'task-m02-conversation-hold', false, 1]);
  const released = await recoverAfterHold(claim, observed); observed.afterConversationHoldRelease = safeResult(released);
  assert.equal(released.status, 'SUCCEEDED');
  assert.equal(await value('SELECT count(*)::int AS value FROM private.dispatch_match_facts_v1 WHERE source_kind=7 AND entity_key=$1', [batchKeys[heldBatch]]), 0);
  observed.status = 'PASS';
});

async function insertBatch(batch, review, purpose) {
  await db.query(`INSERT INTO private.work_taxonomy_review_batches_v1(id,owner_account_id,request_key,purpose,source_review_id,
    review_digest,plans_digest,plans,catalog_version,result)
    VALUES($1,$2,$1,$3,$4,$5,$5,'[{"synthetic":"plan"}]',1,'{"schema":"WORK_TAXONOMY_REVIEW_BATCH_V1","status":"COMMITTED","items":[]}')`,
  [batch, A, purpose, review, 'b'.repeat(64)]);
  return value('SELECT private.dispatch_match_fact_key_v1(7::smallint,to_jsonb(b)) AS value FROM private.work_taxonomy_review_batches_v1 b WHERE id=$1', [batch]);
}
const targetFacts = key => (db.query(`SELECT source_kind,entity_key,deleted,payload FROM private.dispatch_match_facts_v1
  WHERE (source_kind IN(13,14) AND need_id=$1) OR (source_kind=7 AND entity_key=$2) ORDER BY source_kind,revision`, [N, key])).then(r => r.rows);
const preservedFacts = keys => value(`SELECT jsonb_agg(to_jsonb(f) ORDER BY revision) AS value FROM private.dispatch_match_facts_v1 f
  WHERE need_id=$1 OR (source_kind=7 AND entity_key=ANY($2::text[]))`, [OTHER, keys]);

test('response-version rows inherit the held worker while unheld copies and purpose-end private data progress', { timeout: 180000 }, async () => {
  await base(); const heldResponse = id(10901), unheldResponse = id(10902), otherResponse = id(10903);
  await response(N, B, heldResponse); await response(N, C, unheldResponse); await response(OTHER, C, otherResponse);
  const otherVersion = await value('SELECT to_jsonb(v) AS value FROM public.marketplace_response_versions v WHERE response_id=$1', [otherResponse]);
  const before = await unchangedOther(); const claim = await terminalAndClaim(); await hold(B, true);
  const result = await execute(claim);
  const observed = { case: 'inheritedResponseWorkerHold', result: safeResult(result),
    heldParent: await value('SELECT count(*)::int AS value FROM public.marketplace_responses WHERE id=$1', [heldResponse]),
    heldVersion: await value('SELECT count(*)::int AS value FROM public.marketplace_response_versions WHERE response_id=$1', [heldResponse]),
    unheldVersions: await value('SELECT count(*)::int AS value FROM public.marketplace_response_versions WHERE response_id=$1', [unheldResponse]),
    privateLocationRows: await value('SELECT count(*)::int AS value FROM public.need_sensitive WHERE need_id=$1', [N]),
    otherVersionUnchanged: JSON.stringify(await value('SELECT to_jsonb(v) AS value FROM public.marketplace_response_versions v WHERE response_id=$1', [otherResponse])) === JSON.stringify(otherVersion),
    otherTaskAndProfilesUnchanged: JSON.stringify(await unchangedOther()) === JSON.stringify(before) };
  proof.cases.push(observed);
  assert.equal(observed.heldParent, 1); assert.equal(observed.unheldVersions, 0); assert.equal(observed.privateLocationRows, 0);
  assert.equal(observed.otherVersionUnchanged, true); assert.equal(observed.otherTaskAndProfilesUnchanged, true);
  assert.equal(observed.heldVersion, 1, 'worker hold must reach the exact response child without direct owner UUID');
  await hold(B, false); const released = await recoverAfterHold(claim, observed);
  observed.afterHoldRelease = safeResult(released); assert.equal(released.status, 'SUCCEEDED');
  assert.equal(await value('SELECT count(*)::int AS value FROM public.marketplace_response_versions WHERE response_id=$1', [heldResponse]), 0);
  observed.status = 'PASS';
});

test('push-attempt rows inherit the held recipient while another recipient and task remain correctly scoped', { timeout: 180000 }, async () => {
  await base();
  const heldEvent = await event(N, 'NEED', N, B, 'NEED_REVISED', 'hold-recipient-target');
  const unheldEvent = await event(N, 'NEED', N, C, 'NEED_REVISED', 'unheld-recipient-target');
  const otherEvent = await event(OTHER, 'NEED', OTHER, B, 'NEED_REVISED', 'held-recipient-other-task');
  const held = await attempt(heldEvent), unheld = await attempt(unheldEvent), other = await attempt(otherEvent);
  const otherAttempt = await value('SELECT to_jsonb(p) AS value FROM public.notification_push_attempts p WHERE id=$1', [other.attemptId]);
  const before = await unchangedOther(); const claim = await terminalAndClaim(); await hold(B, true);
  const result = await execute(claim);
  const observed = { case: 'inheritedPushRecipientHold', result: safeResult(result),
    heldDelivery: await value('SELECT count(*)::int AS value FROM public.notification_deliveries WHERE id=$1', [held.delivery]),
    heldAttempt: await value('SELECT count(*)::int AS value FROM public.notification_push_attempts WHERE id=$1', [held.attemptId]),
    unheldAttempt: await value('SELECT count(*)::int AS value FROM public.notification_push_attempts WHERE id=$1', [unheld.attemptId]),
    privateLocationRows: await value('SELECT count(*)::int AS value FROM public.need_sensitive WHERE need_id=$1', [N]),
    otherAttemptUnchanged: JSON.stringify(await value('SELECT to_jsonb(p) AS value FROM public.notification_push_attempts p WHERE id=$1', [other.attemptId])) === JSON.stringify(otherAttempt),
    otherTaskAndProfilesUnchanged: JSON.stringify(await unchangedOther()) === JSON.stringify(before) };
  proof.cases.push(observed);
  assert.equal(observed.heldDelivery, 1); assert.equal(observed.unheldAttempt, 0); assert.equal(observed.privateLocationRows, 0);
  assert.equal(observed.otherAttemptUnchanged, true); assert.equal(observed.otherTaskAndProfilesUnchanged, true);
  assert.equal(observed.heldAttempt, 1, 'recipient hold must reach the exact delivery child without direct owner UUID');
  await hold(B, false); const released = await recoverAfterHold(claim, observed);
  observed.afterHoldRelease = safeResult(released); assert.equal(released.status, 'SUCCEEDED');
  assert.equal(await value('SELECT count(*)::int AS value FROM public.notification_push_attempts WHERE id=$1', [held.attemptId]), 0);
  observed.status = 'PASS';
});
