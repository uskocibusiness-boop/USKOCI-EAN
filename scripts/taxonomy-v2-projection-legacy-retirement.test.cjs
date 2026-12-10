'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const source = fs.readFileSync(path.join(root, 'supabase/schema/current/private.taxonomy_review_candidate_projection_v2__bb83432f7d52dae0.sql'), 'utf8');
const candidate = fs.readFileSync(path.join(__dirname, 'sql/taxonomy_v2_projection_legacy_retirement_20261210.candidate.sql'), 'utf8');
const start = candidate.indexOf('CREATE OR REPLACE FUNCTION private.taxonomy_review_candidate_projection_v2(');
const end = candidate.indexOf('END $function$;', start);
assert.ok(start > 0 && end > start, 'full static function definition exists');
const replacement = candidate.slice(start, end + 'END $function$;'.length);
const owner = '00000000-0000-4000-8000-000000000001';
const conversation = '00000000-0000-4000-8000-000000000002';
const category = '00000000-0000-4000-8000-000000000003';
const fingerprint = 'a'.repeat(64);
const service = 'Popravka bicikla';
const modes = [{ service, mode: 'ON_SITE' }];

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA auth; CREATE SCHEMA extensions;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT '${owner}'::uuid$$;
    CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION private.taxonomy_normalize_v1(text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT lower(btrim($1))$$;
    CREATE FUNCTION private.taxonomy_catalog_snapshot_v2() RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('snapshot',jsonb_build_object('version',1),'catalogFingerprint','${fingerprint}')$$;
    CREATE FUNCTION private.ai_task_review_source(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION private.taxonomy_need_classification_digest_v2(uuid,uuid) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'same-service'$$;
    CREATE FUNCTION private.taxonomy_handoff_valid_v1(jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT true$$;
    CREATE FUNCTION private.worker_ai_service_mode_context_v1(uuid,uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{"savedServices":[]}'::jsonb$$;
    CREATE TABLE public.ai_conversations(id uuid,account_id uuid,purpose text);
    CREATE TABLE private.worker_ai_sessions(account_id uuid,conversation_id uuid,candidate jsonb,revision integer,base_hash text);
    CREATE TABLE private.work_taxonomy_categories(id uuid,state text,node_kind text,canonical_key text);
    CREATE TABLE private.work_taxonomy_category_modes(category_id uuid,execution_scope text);
    CREATE TABLE private.work_taxonomy_gemini_turn_hints_v1(
      id uuid,purpose text,account_id uuid,conversation_id uuid,source_fingerprint text,
      catalog_version bigint,catalog_resolution jsonb,proposals jsonb,created_at timestamptz default now());
  `);
  await db.query("INSERT INTO public.ai_conversations VALUES($1,$2,'NEED_INTAKE')", [conversation, owner]);
  await db.query("INSERT INTO private.work_taxonomy_categories VALUES($1,'ESTABLISHED','ROOT','root'),($2,'ESTABLISHED','SERVICE','popravka bicikla')", [owner, category]);
  await db.query("INSERT INTO private.work_taxonomy_category_modes VALUES($1,'ON_SITE')", [category]);
  return db;
}

async function project(db) {
  return (await db.query('SELECT private.taxonomy_review_candidate_projection_v2($1,$2::jsonb,$3::jsonb,$4,$5) AS v',
    ['NEED_SERVICE', JSON.stringify([service]), JSON.stringify(modes), owner, conversation])).rows[0].v;
}

test('candidate is fenced and pinned to the exact current function', async () => {
  assert.match(candidate, /TAXONOMY_V2_PROJECTION_SOURCE_ONLY_INTEGRATED_R10_REQUIRED/);
  assert.match(candidate, /CATALOG_TREE_V2_REQUIRED/);
  assert.ok(candidate.includes(crypto.createHash('md5').update(source).digest('hex')));
  const normalized = replacement.replace(/\r\n/g, '\n');
  const typedBranch = normalized.slice(normalized.indexOf('\nBEGIN\n'), normalized.lastIndexOf('\n END IF;') + '\n END IF;'.length);
  assert.ok(source.replace(/\r\n/g, '\n').includes(typedBranch), 'the active V2 execution branch is unchanged');
  assert.doesNotMatch(replacement, /taxonomy_review_exact_projection_v1|taxonomy_risk_triage_v1|taxonomy_resolved_turn_proposals_v1/);
  const db = await fixture();
  try {
    await db.exec(source);
    await assert.rejects(db.exec(candidate), /TAXONOMY_V2_PROJECTION_SOURCE_ONLY_INTEGRATED_R10_REQUIRED/);
    assert.equal((await project(db)).status, 'PENDING_CLASSIFICATION');
  } finally { await db.close(); }
});

test('typed V2 projection retains pending and signed ID behavior without legacy fallback', async () => {
  const db = await fixture();
  try {
    await db.exec(source);
    const beforePending = await project(db);
    await db.exec(replacement);
    assert.deepEqual(await project(db), beforePending);
    const proposal = { schema: 'CATALOG_PROPOSAL_V2', version: 1,
      catalogFingerprint: fingerprint, action: 'REUSE_EXISTING', service,
      mode: 'ON_SITE', categoryId: category };
    await db.query(`INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
      (id,purpose,account_id,conversation_id,source_fingerprint,catalog_version,catalog_resolution,proposals)
      VALUES($1,'NEED_SERVICE',$2,$3,$4,1,$5::jsonb,$6::jsonb)`,
      ['00000000-0000-4000-8000-000000000004', owner, conversation, 'ab'.repeat(32),
        JSON.stringify({ schema: 'CATALOG_CAPTURE_V2', state: 'RESOLVED', catalogFingerprint: fingerprint,
          classificationInputDigest: 'same-service' }), JSON.stringify([proposal])]);
    const ready = await project(db);
    assert.equal(ready.status, 'READY');
    assert.deepEqual(ready.classificationCandidates, [proposal]);
    await db.exec(source);
    assert.deepEqual(await project(db), ready);
    await db.exec(replacement);
    await db.query("UPDATE private.work_taxonomy_categories SET state='RETIRED' WHERE id=$1", [category]);
    assert.equal((await project(db)).status, 'PENDING_CLASSIFICATION');
    await db.query("DELETE FROM private.work_taxonomy_categories WHERE node_kind='ROOT'");
    await assert.rejects(project(db), /CATALOG_TREE_V2_REQUIRED/);
  } finally { await db.close(); }
});
