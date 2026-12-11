'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const snapshotDir = path.join(__dirname, '../supabase/schema/current');
const read = file => fs.readFileSync(path.join(snapshotDir, file), 'utf8');
const packageSql = fs.readFileSync(path.join(__dirname,
  'sql/worker_v2_review_activation_integrated_20261211.candidate.sql'), 'utf8');
const documentSql = packageSql.match(/CREATE OR REPLACE FUNCTION private\.worker_ai_document\(cid uuid\)[\s\S]*?\$function\$;/)?.[0];
const readerSql = packageSql.match(/CREATE OR REPLACE FUNCTION public\.rpc_read_worker_ai_taxonomy\(p_conversation_id uuid\)[\s\S]*?\$function\$;/)?.[0];
assert.ok(documentSql && readerSql, 'the final package supplies both complete read definitions');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const account = id(1), other = id(2), conversation = id(3), profile = id(4), otherConversation = id(5);

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA auth; CREATE SCHEMA extensions;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
      SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
    CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$
      SELECT current_setting('request.jwt.claim.role',true)$$;
    CREATE FUNCTION private.closure_assert_open(uuid) RETURNS void LANGUAGE sql AS $$SELECT$$;
    CREATE FUNCTION private.worker_ai_source_hash(uuid) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'base'$$;
    CREATE FUNCTION private.worker_ai_turn_document(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.worker_ai_initial(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION private.worker_ai_patch(jsonb,jsonb,uuid,uuid,boolean) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT $1||$2$$;
    CREATE FUNCTION private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT $1$$;
    CREATE FUNCTION private.worker_ai_service_mode_context_v1(uuid,uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('accountId',$1,'conversationId',$2)$$;
    CREATE FUNCTION private.worker_provider_capacity_context_v1(uuid,uuid,jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT $3$$;
    CREATE FUNCTION extensions.gen_random_uuid() RETURNS uuid LANGUAGE sql VOLATILE AS $$SELECT pg_catalog.gen_random_uuid()$$;
    CREATE TABLE private.worker_ai_sessions(conversation_id uuid PRIMARY KEY,account_id uuid,profile_id uuid,
      open_request_id uuid,revision integer DEFAULT 0,base_hash text,candidate jsonb,safety text DEFAULT 'ALLOW',
      provider_capacity_draft jsonb DEFAULT '{}',created_at timestamptz DEFAULT now());
    CREATE TABLE private.worker_ai_reviews(id uuid PRIMARY KEY,account_id uuid,conversation_id uuid,
      revision integer,base_hash text,envelope jsonb,expires_at timestamptz,created_at timestamptz);
    CREATE TABLE private.worker_ai_saves(review_id uuid PRIMARY KEY,account_id uuid,receipt jsonb,created_at timestamptz);
    CREATE TABLE private.worker_ai_turns(turn_id uuid,conversation_id uuid,account_id uuid,state text,
      created_at timestamptz,cancelled_at timestamptz,user_message_id uuid);
    CREATE TABLE public.ai_conversations(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),account_id uuid,
      status text DEFAULT 'OPEN',purpose text,completed_at timestamptz);
    CREATE TABLE public.app_profiles(id uuid PRIMARY KEY,account_id uuid,kind text,profile_status text);
    CREATE TABLE public.ai_messages(id uuid,conversation_id uuid,role text,body text,sequence_no integer);
  `);
  await db.exec(documentSql);
  await db.exec(readerSql);
  for (const file of [
    'public.rpc_read_worker_ai__1617338e88545a58.sql',
    'public.rpc_open_worker_ai__b52798fe32c091d9.sql',
    'public.rpc_patch_worker_ai__ebbdb24f0d3b4592.sql',
    'public.rpc_abandon_worker_ai__2734633d032b2101.sql',
    'public.rpc_read_worker_ai_context_service__4933273f83c2235c.sql',
  ]) await db.exec(read(file));
  await db.exec(`REVOKE ALL ON FUNCTION private.worker_ai_document(uuid) FROM PUBLIC,anon,authenticated,service_role;
    REVOKE ALL ON FUNCTION public.rpc_read_worker_ai_taxonomy(uuid) FROM PUBLIC,anon,authenticated,service_role;
    GRANT EXECUTE ON FUNCTION public.rpc_read_worker_ai_taxonomy(uuid) TO authenticated,service_role;`);
  for (const [aid, cid, pid] of [[account,conversation,profile],[other,otherConversation,id(6)]]) {
    await db.query("INSERT INTO public.ai_conversations(id,account_id,purpose) VALUES($1,$2,'PROFILE')", [cid,aid]);
    await db.query("INSERT INTO public.app_profiles VALUES($1,$2,'WORKER','DRAFT')", [pid,aid]);
    await db.query(`INSERT INTO private.worker_ai_sessions(conversation_id,account_id,profile_id,open_request_id,revision,base_hash,candidate)
      VALUES($1,$2,$3,$1,1,'base','{"displayName":"Radnik","skills":[]}')`, [cid,aid,pid]);
  }
  await identity(db, account);
  return db;
}

async function identity(db, aid, role = 'authenticated') {
  await db.query("SELECT set_config('request.jwt.claim.sub',$1,false),set_config('request.jwt.claim.role',$2,false)", [aid ?? '',role]);
}

async function review(db, n, { typed = true, classified = true, saved = false, owner = account,
  cid = conversation, receiptOwner = owner, created = n } = {}) {
  const envelope = { reviewId:id(n), accountId:owner, conversationId:cid,
    ...(classified ? {classificationState:'READY'} : {}),
    ...(typed ? {classificationCatalogSchema:'CATALOG_TREE_V2'} : {}) };
  await db.query(`INSERT INTO private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,created_at)
    VALUES($1,$2,$3,1,'base',$4::jsonb,'2026-12-11'::timestamptz+$5*interval '1 second')`,
  [id(n),owner,cid,JSON.stringify(envelope),created]);
  if (saved) await db.query(`INSERT INTO private.worker_ai_saves VALUES($1,$2,$3::jsonb,now())`,
    [id(n),receiptOwner,JSON.stringify({reviewId:id(n),accountId:receiptOwner,saved:true})]);
  return envelope;
}

async function document(db, name = 'public.rpc_read_worker_ai_taxonomy', cid = conversation) {
  return (await db.query(`SELECT ${name}($1) AS doc`, [cid])).rows[0].doc;
}

test('a saved V1 classification cannot shadow a fresh V2 review or supply its receipt', async () => {
  const db = await fixture();
  try {
    await review(db, 10, {typed:false,saved:true});
    await review(db, 11, {typed:false,classified:false,saved:true});
    const expected = await review(db, 12);
    const result = await document(db);
    assert.deepEqual(result.review, expected);
    assert.equal(result.saved, null, 'unrelated V1 receipt must not be attached to an unsaved V2 review');
    assert.deepEqual(await document(db, 'private.worker_ai_document'), result);
  } finally { await db.close(); }
});

test('all snapshot wrappers return no legacy review when no V2 review exists', async () => {
  const db = await fixture();
  try {
    await review(db, 10, {typed:false,classified:false,saved:true});
    await review(db, 11, {typed:false,saved:true});
    for (const name of ['public.rpc_read_worker_ai_taxonomy','public.rpc_read_worker_ai','public.rpc_open_worker_ai']) {
      const result = await document(db, name);
      assert.equal(result.review, null, name);
      assert.equal(result.saved, null, name);
    }
    const patched = (await db.query("SELECT public.rpc_patch_worker_ai($1,1,'{\"displayName\":\"Novo ime\"}') AS doc", [conversation])).rows[0].doc;
    assert.equal(patched.review, null);
    assert.equal(patched.saved, null);
    const abandoned = await document(db, 'public.rpc_abandon_worker_ai');
    assert.equal(abandoned.review, null);
    assert.equal(abandoned.saved, null);
    assert.equal(abandoned.status, 'ABANDONED');
  } finally { await db.close(); }
});

test('multiple V2 reviews preserve saved-first ordering and pair the exact owned receipt', async () => {
  const db = await fixture();
  try {
    await review(db, 20, {saved:true});
    const expected = await review(db, 21, {saved:true});
    await review(db, 22);
    await review(db, 23, {saved:true,receiptOwner:other});
    await review(db, 24, {saved:true,owner:other});
    await review(db, 25, {saved:true,cid:otherConversation});
    const result = await document(db);
    assert.deepEqual(result.review, expected);
    assert.deepEqual(result.saved, {reviewId:id(21),accountId:account,saved:true});
    await db.exec('DELETE FROM private.worker_ai_saves');
    const latest = await document(db);
    assert.equal(latest.review.reviewId, id(23));
    assert.equal(latest.saved, null);
  } finally { await db.close(); }
});

test('owned readers retain authentication and service context strips review and saved', async () => {
  const db = await fixture();
  try {
    await review(db, 30, {saved:true});
    await identity(db, null);
    await assert.rejects(document(db), /AUTH_REQUIRED/);
    await identity(db, other);
    await assert.rejects(document(db), /WORKER_AI_DENIED/);
    await identity(db, account);
    await assert.rejects(db.query('SELECT public.rpc_read_worker_ai_context_service($1,$2)', [account,conversation]), /SERVICE_ROLE_REQUIRED/);
    await identity(db, null, 'service_role');
    await assert.rejects(db.query('SELECT public.rpc_read_worker_ai_context_service($1,$2)', [other,conversation]), /WORKER_AI_DENIED/);
    const context = (await db.query('SELECT public.rpc_read_worker_ai_context_service($1,$2) AS doc', [account,conversation])).rows[0].doc;
    assert.equal(Object.hasOwn(context, 'review'), false);
    assert.equal(Object.hasOwn(context, 'saved'), false);
    assert.equal(context.accountId, account);
    assert.deepEqual(context.serviceModeContext, {accountId:account,conversationId:conversation});
    const acl = (await db.query(`SELECT has_function_privilege('anon','public.rpc_read_worker_ai_taxonomy(uuid)','EXECUTE') anon,
      has_function_privilege('authenticated','public.rpc_read_worker_ai_taxonomy(uuid)','EXECUTE') owner,
      has_function_privilege('authenticated','private.worker_ai_document(uuid)','EXECUTE') helper,
      has_function_privilege('service_role','private.worker_ai_document(uuid)','EXECUTE') service_helper`)).rows[0];
    assert.deepEqual(acl, {anon:false,owner:true,helper:false,service_helper:false});
  } finally { await db.close(); }
});
