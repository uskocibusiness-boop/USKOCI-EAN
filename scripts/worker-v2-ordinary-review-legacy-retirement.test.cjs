'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const source = fs.readFileSync(path.join(root, 'supabase/schema/current/public.rpc_prepare_worker_ai_review_taxonomy__dd9797ee820e200c.sql'), 'utf8');
const candidate = fs.readFileSync(path.join(__dirname, 'sql/worker_v2_review_activation_integrated_20261211.candidate.sql'), 'utf8');
const projectionCandidate = candidate;
function definition(sql, signature) {
  const start = sql.indexOf(`CREATE OR REPLACE FUNCTION ${signature}(`);
  const end = sql.indexOf('$function$;', start);
  assert.ok(start > 0 && end > start, `complete definition for ${signature}`);
  return sql.slice(start, end + '$function$;'.length);
}
const replacement = definition(candidate, 'public.rpc_prepare_worker_ai_review_taxonomy');
const typedProjection = definition(projectionCandidate, 'private.taxonomy_review_candidate_projection_v2');
const account = '00000000-0000-4000-8000-000000000001';
const profile = '00000000-0000-4000-8000-000000000002';
const conversation = '00000000-0000-4000-8000-000000000003';
const review = '00000000-0000-4000-8000-000000000004';
const rootId = '00000000-0000-4000-8000-000000000005';
const category = '00000000-0000-4000-8000-000000000006';
const service = 'Popravka bicikla';
const fingerprint = 'f'.repeat(64);
const proposal = { schema: 'CATALOG_PROPOSAL_V2', version: 1, catalogFingerprint: fingerprint,
  action: 'REUSE_EXISTING', service, mode: 'REMOTE', categoryId: category };

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA auth; CREATE SCHEMA extensions;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT '${account}'::uuid$$;
    CREATE FUNCTION private.closure_assert_open(uuid) RETURNS void LANGUAGE sql AS $$SELECT$$;
    CREATE FUNCTION private.worker_ai_source_hash(uuid) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'base'$$;
    CREATE FUNCTION private.worker_ai_initial(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT '{"displayName":"Test radnik","bio":"","skills":["${service}"],"location":{"operatingCountryCode":null,"city":"","radiusKm":15,"approximatePosition":null},"workAreas":[]}'::jsonb$$;
    CREATE FUNCTION public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text)
      RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION extensions.gen_random_uuid() RETURNS uuid LANGUAGE sql VOLATILE AS $$SELECT '${review}'::uuid$$;
    CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION private.taxonomy_normalize_v1(text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT lower(btrim($1))$$;
    CREATE FUNCTION private.taxonomy_catalog_snapshot_v2() RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('snapshot',jsonb_build_object('version',1),'catalogFingerprint','${fingerprint}')$$;
    CREATE FUNCTION private.taxonomy_handoff_valid_v1(jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT true$$;
    CREATE FUNCTION private.taxonomy_need_classification_digest_v2(uuid,uuid) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'unused'$$;
    CREATE FUNCTION private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_HANDOFF_CALLED'; END$$;
    CREATE FUNCTION private.worker_remote_review_ready_v1(jsonb) RETURNS boolean LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_REMOTE_READY_CALLED'; END$$;
    CREATE FUNCTION private.taxonomy_risk_triage_v1(text) RETURNS text LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_TRIAGE_CALLED'; END$$;
    CREATE FUNCTION private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_EXACT_CALLED'; END$$;
    CREATE FUNCTION private.validate_worker_areas_v1(jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$SELECT '[]'::jsonb$$;
    CREATE FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
      BEGIN IF $1->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
        OR $2 IS DISTINCT FROM 'WORKER_CAPABILITY'
        OR jsonb_array_length($1->'proposals')<>jsonb_array_length($3)
        OR $1#>>'{proposals,0,categoryId}' IS DISTINCT FROM '${category}' THEN
        RAISE EXCEPTION 'BAD_TYPED_CAPTURE'; END IF; RETURN $1; END$$;
    CREATE FUNCTION private.worker_provider_capacity_review_v1(uuid,uuid,jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT $3$$;
    CREATE TABLE private.context_override(doc jsonb);
    CREATE FUNCTION private.worker_ai_service_mode_context_v1(uuid,uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT doc FROM private.context_override LIMIT 1$$;
    CREATE TABLE private.worker_ai_sessions(conversation_id uuid,account_id uuid,profile_id uuid,
      revision integer,base_hash text,candidate jsonb,safety text);
    CREATE TABLE private.worker_ai_reviews(id uuid,account_id uuid,conversation_id uuid,
      revision integer,base_hash text,envelope jsonb,expires_at timestamptz);
    CREATE TABLE private.worker_ai_turns(conversation_id uuid,state text);
    CREATE TABLE private.work_taxonomy_categories(id uuid,state text,node_kind text,canonical_key text);
    CREATE TABLE private.work_taxonomy_category_modes(category_id uuid,execution_scope text);
    CREATE TABLE private.work_taxonomy_gemini_turn_hints_v1(id uuid,purpose text,account_id uuid,
      conversation_id uuid,source_fingerprint text,catalog_version bigint,catalog_resolution jsonb,
      proposals jsonb,created_at timestamptz);
    CREATE TABLE private.work_taxonomy_worker_bindings_v1(owner_account_id uuid,profile_id uuid);
    CREATE TABLE private.worker_execution_mode_choices(worker_profile_id uuid);
    CREATE TABLE private.taxonomy_confirmed_worker_modes_v1(worker_account_id uuid);
    CREATE TABLE private.work_taxonomy_worker_capabilities(worker_account_id uuid);
    CREATE TABLE public.ai_conversations(id uuid,status text,account_id uuid,purpose text);
    CREATE TABLE public.app_profiles(id uuid,account_id uuid,kind text);
  `);
  const worker = { displayName: 'Test radnik', bio: '', skills: [service], workAreas: [],
    location: { operatingCountryCode: null, city: '', radiusKm: 15, approximatePosition: null } };
  await db.query('INSERT INTO private.worker_ai_sessions VALUES($1,$2,$3,1,$4,$5::jsonb,$6)',
    [conversation, account, profile, 'base', JSON.stringify(worker), 'ALLOW']);
  await db.query("INSERT INTO public.ai_conversations VALUES($1,'OPEN',$2,'PROFILE')", [conversation, account]);
  await db.query("INSERT INTO public.app_profiles VALUES($1,$2,'WORKER')", [profile, account]);
  await db.query("INSERT INTO private.work_taxonomy_categories VALUES($1,'ESTABLISHED','ROOT','root'),($2,'ESTABLISHED','SERVICE','popravka bicikla')", [rootId, category]);
  await db.query("INSERT INTO private.work_taxonomy_category_modes VALUES($1,'REMOTE')", [category]);
  await db.query('INSERT INTO private.context_override VALUES($1::jsonb)', [JSON.stringify({ savedServices: [], draftServices: [] })]);
  await db.exec(typedProjection);
  await db.exec(source);
  return db;
}

async function hint(db) {
  await db.query(`INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
    (id,purpose,account_id,conversation_id,source_fingerprint,catalog_version,catalog_resolution,proposals)
    VALUES($1,'WORKER_CAPABILITY',$2,$3,$4,1,$5::jsonb,$6::jsonb)`,
    ['00000000-0000-4000-8000-000000000007', account, conversation, 'ab'.repeat(32),
      JSON.stringify({ schema: 'CATALOG_CAPTURE_V2', state: 'RESOLVED', catalogFingerprint: fingerprint }),
      JSON.stringify([proposal])]);
}
async function prepare(db, activate = true) {
  return (await db.query('SELECT public.rpc_prepare_worker_ai_review_taxonomy($1,1,$2) AS v',
    [conversation, activate])).rows[0].v;
}

test('full source-only definition is fenced and drops every V1 review fallback', async () => {
  assert.match(candidate, /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
  assert.ok(candidate.includes(crypto.createHash('md5').update(source).digest('hex')));
  assert.match(replacement, /SECURITY DEFINER\s+SET search_path TO 'pg_catalog'/);
  assert.doesNotMatch(replacement, /v_typed|v_retained|taxonomy_preserve_review_handoff_v1|worker_remote_review_ready_v1|taxonomy_review_exact_projection_v1|taxonomy_risk_triage_v1|work_taxonomy_turn_hints_resolved_v1/);
  const db = await fixture();
  try {
    await assert.rejects(db.exec(candidate), /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
    assert.equal((await prepare(db)).classificationState, 'PENDING_CLASSIFICATION');
  } finally { await db.close(); }
});

test('typed ordinary prepare keeps signed hint, saved ID, no-city and pending behavior', async () => {
  const db = await fixture();
  try {
    await hint(db);
    const before = await prepare(db);
    assert.equal(before.classificationState, 'READY');
    await db.exec(replacement);
    const ready = await prepare(db);
    assert.equal(ready.classificationCatalogSchema, 'CATALOG_TREE_V2');
    assert.equal(ready.canAccept, true);
    assert.match(ready.displayedContentDigest, /^[a-f0-9]{64}$/);
    assert.deepEqual(ready.classificationCandidates, before.classificationCandidates);
    assert.deepEqual(ready.reviewedServiceModes, [{ service, mode: 'REMOTE' }]);
    await db.exec('DELETE FROM private.work_taxonomy_gemini_turn_hints_v1');
    const pending = await prepare(db);
    assert.equal(pending.classificationState, 'PENDING_CLASSIFICATION');
    assert.equal(pending.canAccept, false);
    assert.deepEqual(pending.classificationCandidates, []);
    await db.query('UPDATE private.context_override SET doc=$1::jsonb',
      [JSON.stringify({ savedServices: [{ service, mode: 'REMOTE', categoryId: category }], draftServices: [] })]);
    const saved = await prepare(db);
    assert.equal(saved.classificationState, 'READY');
    assert.equal(saved.classificationCandidates[0].categoryId, category);
    await db.exec("UPDATE private.worker_ai_sessions SET safety='CLARIFY'");
    await assert.rejects(prepare(db), /WORKER_AI_NOT_EDITABLE/);
    await db.exec("UPDATE private.worker_ai_sessions SET safety='ALLOW'");
    await db.exec("DELETE FROM private.work_taxonomy_categories WHERE node_kind='ROOT'");
    await assert.rejects(prepare(db), /CATALOG_TREE_V2_REQUIRED/);
  } finally { await db.close(); }
});

test('preimage guard, ownership and capture failure keep review writes atomic', async () => {
  const db = await fixture();
  try {
    // The shipping file is intentionally fenced; exercise only its integrated
    // transaction after stripping that single source-only fence in the lab.
    const integrated = candidate.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/, '');
    await db.exec(replacement);
    await hint(db);
    await db.exec("UPDATE private.worker_ai_sessions SET account_id='00000000-0000-4000-8000-000000000099'");
    await assert.rejects(prepare(db), /WORKER_AI_DENIED/);
    assert.equal((await db.query('SELECT count(*)::int AS n FROM private.worker_ai_reviews')).rows[0].n, 0);
    await db.query('UPDATE private.worker_ai_sessions SET account_id=$1', [account]);
    await db.exec(`CREATE OR REPLACE FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb)
      RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'BAD_TYPED_CAPTURE'; END$$`);
    await assert.rejects(prepare(db), /BAD_TYPED_CAPTURE/);
    assert.equal((await db.query('SELECT count(*)::int AS n FROM private.worker_ai_reviews')).rows[0].n, 0);
    await assert.rejects(db.exec(integrated), /WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH/);
  } finally { await db.close(); }
});
