'use strict';

// Local relational regression, not native Supabase/Storage qualification.
// The same assertions run against immutable795 (RED) and the three reviewed
// successor definitions (GREEN). No business function is replaced by a stub.
const { test, before, after, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const fixture = require('../need-retention-20261213/fixtures/database.cjs');
const root = path.resolve(__dirname, '../../..');
const read = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const preimage = JSON.parse(read('preimage.json'));
const mode = process.env.USKOCI_AI_SECURITY_MODE || 'BASELINE';
assert.ok(['BASELINE', 'CANDIDATE'].includes(mode));
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = id(90101), B = id(90102);
let db, expectedSource;
const observed = [];
const value = async (sql, args = []) => (await db.query(sql, args)).rows[0]?.value;
const auth = async (account = A, role = 'service_role') => value(
  "SELECT set_config('request.jwt.claims',$1,true) AS value", [JSON.stringify({ sub: account, role })]);
const count = async conversation => value('SELECT count(*)::integer AS value FROM public.ai_conversations WHERE id=$1', [conversation]);
const claim = async (account = A) => value('SELECT public.rpc_claim_retention_job($1) AS value', [account]);
const execute = async claimed => value('SELECT public.rpc_execute_retention_job($1,$2) AS value', [claimed.jobId, claimed.attemptId]);
const hold = async (conversation, active, revision, key = 'ai90-conversation-hold', account = A) => value(
  'SELECT public.rpc_set_retention_hold($1,$2,$3,$4,$5) AS value', [account, conversation, key, active, revision]);

async function sourceState() {
  return (await db.query(`SELECT n.nspname||'.'||p.proname AS name,
    pg_get_function_identity_arguments(p.oid) AS args,pg_get_functiondef(p.oid) AS definition,
    pg_get_userbyid(p.proowner) AS owner,p.proacl::text AS acl
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname IN ('public','private','rls_private') ORDER BY 1,2`)).rows;
}

before(async () => {
  const archivePath = process.env.USKOCI_AI_SECURITY_795_SQL || path.join(root, preimage.applicationSql);
  const nativeBytes = fs.readFileSync(archivePath);
  assert.equal(sha(nativeBytes), preimage.applicationSqlSha256, 'exact native795 artifact');
  const nativeDefinitions = fixture.statements(nativeBytes.toString('utf8'))
    .filter(s => /^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) /.test(s));
  assert.equal(nativeDefinitions.length, 795);
  db = await fixture.database();
  const profileDir = path.resolve(__dirname, '../profile-retired-final-20261213');
  for (const [name, expected] of [
    ['definitions.sql', '1ebdd3b4fc10f3060716db4768f71fa4698e105517ca6be0999b52c22adc3400'],
    ['schema-forward.sql', 'b61a037894e5f37b8d3b9e70f4b46b26d64177b80382837956d185005cecc416'],
  ]) {
    const bytes = fs.readFileSync(path.join(profileDir, name));
    assert.equal(sha(bytes), expected, 'same reviewed SQL004 input');
    await db.exec(bytes.toString('utf8'));
  }
  const actual = await sourceState();
  assert.equal(actual.length, 795);
  const expectedBodies = nativeDefinitions.map(s => [
    s.match(/^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) ([^(]+)/)[1],
    md5(s.match(/\bAS (\$(?:function|procedure)\$)([\s\S]*?)\1/)[2]),
  ]).map(x => x.join(':')).sort();
  const actualBodies = actual.map(r => `${r.name}:${md5(r.definition.match(/\bAS (\$(?:function|procedure)\$)([\s\S]*?)\1/)[2])}`).sort();
  assert.deepEqual(actualBodies, expectedBodies, 'all795 exact native business bodies; no substitute handlers');
  for (const row of preimage.routines) {
    const actualRow = actual.find(r => r.name === row.name);
    assert.equal(actualRow.definition, row.definition, 'full original function definition');
    assert.equal(sha(actualRow.definition), row.definitionSha256);
    assert.equal(actualRow.owner, row.owner);
    assert.equal(actualRow.acl, row.aclText);
  }
  assert.equal(await value('SELECT private.retention_ai_source_ready() AS value'), false);
  if (mode === 'CANDIDATE') {
    const manifest = JSON.parse(read('manifest.json'));
    const definitions = read('definitions.sql');
    assert.equal(sha(definitions), manifest.files['definitions.sql']);
    assert.equal(manifest.preimageSha256, sha(read('preimage.json')));
    await db.exec(definitions);
    const after = await sourceState();
    assert.equal(after.length, 795);
    const allowed = new Set(preimage.routines.map(r => r.name));
    for (const row of after) {
      const previous = actual.find(r => r.name === row.name && r.args === row.args);
      assert.ok(previous);
      assert.equal(row.owner, previous.owner); assert.equal(row.acl, previous.acl);
      if (!allowed.has(row.name)) assert.deepEqual(row, previous, 'unrelated function source and metadata unchanged');
      else assert.equal(sha(row.definition), manifest.changed.find(x => x.name === row.name).afterDefinitionSha256);
    }
  }
  expectedSource = await sourceState();
  observed.push({ name: 'sourceAdmission', mode, applicationFunctions: expectedSource.length,
    nativeSqlSha256: sha(nativeBytes), originalBodiesExact: true,
    changedSignatures: mode === 'CANDIDATE' ? preimage.routines.map(r => r.signature) : [],
    sourceReadiness: await value('SELECT private.retention_ai_source_ready() AS value') });
});

after(async () => {
  if (db) await db.close();
  if (process.env.USKOCI_AI_SECURITY_PROOF) fs.writeFileSync(process.env.USKOCI_AI_SECURITY_PROOF,
    JSON.stringify({ mode, scope: 'LOCAL_PGLITE_RELATIONAL_REGRESSION_NOT_NATIVE_OR_HOSTED',
      sourceCommit: preimage.sourceCommit, nativeRun: preimage.qualifiedRun,
      nativeSqlSha256: preimage.applicationSqlSha256, observed }, null, 2) + '\n');
});
beforeEach(async () => {
  await db.exec('BEGIN');
  await db.exec(fs.readFileSync(path.resolve(__dirname, '../need-retention-20261213/fixtures/scenario-setup.sql'), 'utf8'));
  await db.exec(fs.readFileSync(path.resolve(__dirname, '../need-retention-20261213/fixtures/policy.sql'), 'utf8'));
  await value('SELECT pg_temp.o10_account($1) AS value', [A]);
  await value('SELECT pg_temp.o10_account($1) AS value', [B]);
  await auth();
});
afterEach(async () => {
  await db.exec('ROLLBACK');
  assert.deepEqual(await sourceState(), expectedSource, 'all795 complete source/owner/ACL restored after fixture');
  assert.equal(await value('SELECT private.retention_ai_source_ready() AS value'), false);
  assert.equal(await value('SELECT count(*)::integer AS value FROM public.ai_conversations'), 0);
});

async function conversation(cid, { safety = 'ALLOW', messageAgeDays = 91, abandonedDays = 31,
  account = A, durableMedia = false, abandoned = true } = {}) {
  await auth(account);
  await db.query(`INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
    VALUES($1,$2,'NEED_INTAKE','OPEN','NEED_FACT_V2')`, [cid, account]);
  // Historical synthetic message input, through every real ownership/origin
  // trigger. The caller cannot choose an execution clock or retention period.
  await db.query(`INSERT INTO public.ai_messages(id,conversation_id,account_id,role,body,safety,created_at)
    VALUES($1,$2,$3,'USER','Synthetic historical AI security fixture',$4,
      clock_timestamp()-make_interval(days=>$5))`, [id(Number(cid.slice(-12)) + 1000), cid, account, safety, messageAgeDays]);
  if (durableMedia) {
    const cancelled = await value('SELECT public.rpc_cancel_media_upload($1,$2) AS value', [cid, id(Number(cid.slice(-12)) + 2000)]);
    assert.equal(cancelled.cancelled, true);
  }
  if (!abandoned) return;
  const original = await value("SELECT pg_get_functiondef('private.guard_retention_ai_origin()'::regprocedure) AS value");
  assert.equal(original.split('clock_timestamp()').length, 3, 'exact two server abandonment-clock calls');
  const historical = original.replaceAll('clock_timestamp()', `(clock_timestamp()-make_interval(days=>${abandonedDays}))`);
  try {
    await db.exec(historical);
    await db.query("UPDATE public.ai_conversations SET status='ABANDONED' WHERE id=$1", [cid]);
  } finally {
    await db.exec(original);
    assert.equal(await value("SELECT pg_get_functiondef('private.guard_retention_ai_origin()'::regprocedure) AS value"), original);
  }
}

async function admit() {
  await auth();
  assert.equal((await value('SELECT private.retention_execution_binding() AS value')).retentionSeconds, 2592000);
  await value('SELECT pg_temp.o10_enable_source() AS value');
}
async function rejectWithSavepoint(sql, args, expected) {
  await db.exec('SAVEPOINT ai90_negative');
  try { await assert.rejects(db.query(sql, args), expected); }
  finally { await db.exec('ROLLBACK TO SAVEPOINT ai90_negative; RELEASE SAVEPOINT ai90_negative'); }
}
async function finish(claimed, cid, label) {
  assert.equal(claimed.kind, 'CLAIMED', label);
  assert.equal(claimed.dataset, 'AI_ABANDONED_UNBOUND');
  const result = await execute(claimed);
  assert.equal(result.status, 'SUCCEEDED', JSON.stringify(result));
  assert.equal(result.deletedConversation, true); assert.equal(result.deletedMessages, 1);
  assert.equal(await count(cid), 0);
  assert.equal(await value('SELECT count(*)::integer AS value FROM public.ai_messages WHERE conversation_id=$1', [cid]), 0);
  const replay = await execute(claimed);
  assert.deepEqual(replay, { ...result, idempotentReplay: true });
  return result;
}

test('ordinary unbound abandonment remains a positive actual claim/execute/replay control', async () => {
  const cid = id(90201); await conversation(cid); await admit();
  await finish(await claim(), cid, 'ordinary AI retention remains executable');
  observed.push({ name: 'ordinaryPositiveControl', actualExecutor: true, deletedMessages: 1, replay: true });
});

for (const safety of ['REVIEW', 'BLOCK']) test(`${safety} expires after its90d safety period and the30d observed abandonment`, async () => {
  const cid = id(safety === 'REVIEW' ? 90202 : 90203);
  await conversation(cid, { safety }); await admit();
  const retainedOrigin = await value('SELECT retention_unbound_origin AS value FROM public.ai_conversations WHERE id=$1', [cid]);
  const claimed = await claim();
  observed.push({ name: `aged${safety}`, retainedOrigin, claimKind: claimed.kind,
    messageAgeDays: 91, observedAbandonmentAgeDays: 31 });
  await finish(claimed, cid, `aged${safety} must not become permanent merely through its classifier flag`);
});

test('unexpired safety evidence and young abandonment remain while an eligible sibling progresses', async () => {
  const recentFlag = id(90204), recentAbandon = id(90205), sibling = id(90206), foreign = id(90207);
  await conversation(recentFlag, { safety: 'REVIEW', messageAgeDays: 89 });
  await conversation(recentAbandon, { safety: 'BLOCK', abandonedDays: 29 });
  await conversation(sibling); await conversation(foreign, { account: B });
  const profilesBefore = await value('SELECT jsonb_agg(to_jsonb(p) ORDER BY id) AS value FROM public.app_profiles p');
  await admit();
  await finish(await claim(), sibling, 'ineligible security rows do not starve eligible sibling');
  assert.equal((await claim()).kind, 'NONE');
  for (const cid of [recentFlag, recentAbandon, foreign]) assert.equal(await count(cid), 1);
  assert.deepEqual(await value('SELECT jsonb_agg(to_jsonb(p) ORDER BY id) AS value FROM public.app_profiles p'), profilesBefore);
  observed.push({ name: 'periodAndAccountScope', under90Retained: true, under30Retained: true,
    unheldEligibleSiblingDeleted: true, otherAccountAndProfilesUnchanged: true });
});

test('real scoped hold release, postclaim hold, immutable result and recovered attempt retain their semantics', async () => {
  const held = id(90208), sibling = id(90209);
  await conversation(held, { safety: 'REVIEW' }); await conversation(sibling); await admit();
  assert.equal((await hold(held, true, 0)).revision, 1);
  await finish(await claim(), sibling, 'conversation hold only protects its own conversation');
  assert.equal((await claim()).kind, 'NONE'); assert.equal(await count(held), 1);
  assert.equal((await hold(held, false, 1)).revision, 2);
  const first = await claim(); assert.equal(first.kind, 'CLAIMED');
  assert.equal((await hold(held, true, 2)).revision, 3);
  const blocked = await execute(first);
  assert.equal(blocked.status, 'BLOCKED'); assert.equal(blocked.code, 'HELD');
  assert.equal(await count(held), 1);
  assert.equal((await hold(held, false, 3)).revision, 4);
  assert.deepEqual(await execute(first), { ...blocked, idempotentReplay: true });
  // Only the scheduling timestamp is a historical fixture. Recovery must use
  // the real claim writer; result/attempt identity are never manually cleared.
  await db.query("UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp()-interval '1 second' WHERE id=$1", [first.jobId]);
  const recovered = await claim(); assert.equal(recovered.kind, 'CLAIMED');
  assert.equal(recovered.jobId, first.jobId); assert.notEqual(recovered.attemptId, first.attemptId);
  await rejectWithSavepoint('SELECT public.rpc_execute_retention_job($1,$2)', [first.jobId, first.attemptId], /RETENTION_ATTEMPT_STALE/);
  await finish(recovered, held, 'released aged security conversation recovers through actual claim');
  observed.push({ name: 'holdRecovery', scopedHold: true, afterClaimHoldRechecked: true,
    blockedReceiptReplay: true, actualRecoveryClaim: true, staleAttemptDenied: true });
});

test('durable media and irrecoverable historical origin stay excluded; late writes invalidate a claimed source', async () => {
  const media = id(90210), unknown = id(90211), late = id(90212);
  await conversation(media, { safety: 'REVIEW', durableMedia: true });
  await conversation(unknown);
  // Irreversible FALSE may mean former business binding. A migration cannot
  // reinterpret such historical rows solely because today's links are empty.
  await db.query('UPDATE public.ai_conversations SET retention_unbound_origin=false WHERE id=$1', [unknown]);
  await conversation(late);
  await admit();
  assert.equal(await value('SELECT private.retention_ai_candidate($1) AS value', [media]), null);
  assert.equal(await value('SELECT private.retention_ai_candidate($1) AS value', [unknown]), null);
  const claimed = await claim(); assert.equal(claimed.kind, 'CLAIMED');
  assert.equal(await value('SELECT conversation_id AS value FROM private.retention_jobs WHERE id=$1', [claimed.jobId]), late);
  await db.query("UPDATE public.ai_messages SET body='Late synthetic changed input' WHERE conversation_id=$1", [late]);
  const blocked = await execute(claimed);
  assert.equal(blocked.status, 'BLOCKED'); assert.equal(blocked.code, 'SOURCE_CHANGED');
  for (const cid of [media, unknown, late]) assert.equal(await count(cid), 1);
  assert.equal(await value('SELECT count(*)::integer AS value FROM private.owned_media_assets WHERE conversation_id=$1', [media]), 1);
  observed.push({ name: 'durableAndSourceGuards', realCancelledMediaExcluded: true,
    historicalFalseNeverReactivated: true, lateMutationDenied: true });
});
