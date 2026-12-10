'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const source = fs.readFileSync(path.join(root, 'supabase/schema/current/private.complete_worker_profile_v1__8a0e79778ffb80b8.sql'), 'utf8');
const candidate = fs.readFileSync(path.join(__dirname, 'sql/worker_v2_activation_legacy_retirement_20261210.candidate.sql'), 'utf8');
const start = candidate.indexOf('CREATE OR REPLACE FUNCTION private.complete_worker_profile_v1(');
const end = candidate.indexOf('$function$;', start);
assert.ok(start > 0 && end > start);
const replacement = candidate.slice(start, end + '$function$;'.length);
const account = '00000000-0000-4000-8000-000000000001';
const profile = '00000000-0000-4000-8000-000000000002';
const review = '00000000-0000-4000-8000-000000000003';
const conversation = '00000000-0000-4000-8000-000000000004';
const rootId = '00000000-0000-4000-8000-000000000005';
const service = 'Popravka bicikla';
const digest = 'ab'.repeat(32);

async function fixture({ mode = 'REMOTE', city = '', schema = 'CATALOG_TREE_V2', badDigest = false,
  badCapture = false, missingRoot = false } = {}) {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA auth; CREATE SCHEMA extensions;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT '${account}'::uuid$$;
    CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION private.worker_remote_only_activation_ready_v1(uuid,text[]) RETURNS boolean LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_REMOTE_BYPASS_CALLED'; END$$;
    CREATE FUNCTION private.worker_remote_review_ready_v1(jsonb) RETURNS boolean LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_REMOTE_REVIEW_CALLED'; END$$;
    CREATE FUNCTION private.taxonomy_admission_fingerprint_v1() RETURNS text LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_FINGERPRINT_CALLED'; END$$;
    CREATE FUNCTION private.validate_worker_areas_v1(jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$SELECT '[]'::jsonb$$;
    CREATE FUNCTION private.taxonomy_handoff_valid_v1(jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT true$$;
    CREATE FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
      BEGIN IF $1->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2' OR $2 IS DISTINCT FROM 'WORKER_CAPABILITY'
        OR jsonb_array_length($1->'proposals') <> jsonb_array_length($3)
        OR $1#>>'{proposals,0,categoryId}' IS DISTINCT FROM '${rootId}' THEN
        RAISE EXCEPTION 'BAD_V2_CAPTURE'; END IF; RETURN $1; END$$;
    CREATE TABLE public.app_profiles(id uuid,account_id uuid,kind text,profile_status text,
      display_name text,city text,skills text[]);
    CREATE TABLE private.worker_ai_reviews(id uuid,account_id uuid,conversation_id uuid,revision integer,
      base_hash text,envelope jsonb,expires_at timestamptz);
    CREATE TABLE private.worker_ai_sessions(conversation_id uuid,account_id uuid,profile_id uuid,
      revision integer,base_hash text,candidate jsonb,safety text);
    CREATE TABLE private.worker_ai_turns(conversation_id uuid,state text);
    CREATE TABLE private.work_taxonomy_categories(id uuid,state text,node_kind text);
    CREATE TABLE private.work_taxonomy_control(singleton boolean,catalog_version bigint);
  `);
  const candidateProfile = { displayName: 'Test radnik', skills: [service], workAreas: [] };
  const envelope = { profile: candidateProfile, profileId: profile, accountId: account,
    reviewId: review, conversationId: conversation, revision: 1, activate: true,
    canAccept: true, classificationCatalogSchema: schema,
    classificationCandidates: [{ service, mode, categoryId: badCapture ? account : rootId }],
    reviewedServiceModes: [{ service, mode }], classificationCatalogVersion: 1,
    classificationCatalogFingerprint: 'f'.repeat(64), displayedContentDigest: badDigest ? 'bad' : digest };
  await db.query('INSERT INTO public.app_profiles VALUES($1,$2,$3,$4,$5,$6,$7::text[])',
    [profile, account, 'WORKER', 'DRAFT', 'Test radnik', city, [service]]);
  await db.query('INSERT INTO private.worker_ai_sessions VALUES($1,$2,$3,1,$4,$5::jsonb,$6)',
    [conversation, account, profile, 'base', JSON.stringify(candidateProfile), 'ALLOW']);
  await db.query('INSERT INTO private.worker_ai_reviews VALUES($1,$2,$3,1,$4,$5::jsonb,now()+interval \'1 hour\')',
    [review, account, conversation, 'base', JSON.stringify(envelope)]);
  if (!missingRoot) await db.query("INSERT INTO private.work_taxonomy_categories VALUES($1,'ESTABLISHED','ROOT')", [rootId]);
  await db.exec('INSERT INTO private.work_taxonomy_control VALUES(true,1)');
  await db.exec(source);
  return db;
}

async function activate(db) {
  await db.query('SELECT private.complete_worker_profile_v1($1,$2,$3)', [profile, review, digest]);
  return (await db.query('SELECT profile_status FROM public.app_profiles WHERE id=$1', [profile])).rows[0].profile_status;
}

test('source-only fence and complete definition keep legacy helpers out of V2 activation', async () => {
  assert.match(candidate, /WORKER_V2_ACTIVATION_SOURCE_ONLY_INTEGRATED_R10_REQUIRED/);
  assert.match(candidate, /WORKER_V2_ACTIVATION_PREIMAGE_MISMATCH/);
  assert.ok(candidate.includes(crypto.createHash('md5').update(source).digest('hex')));
  assert.doesNotMatch(replacement, /worker_remote_only_activation_ready_v1|worker_remote_review_ready_v1|taxonomy_admission_fingerprint_v1/);
  const db = await fixture();
  try {
    await assert.rejects(db.exec(candidate), /WORKER_V2_ACTIVATION_SOURCE_ONLY_INTEGRATED_R10_REQUIRED/);
    assert.equal(await activate(db), 'ACTIVE');
  } finally { await db.close(); }
});

test('typed V2 activation preserves review, location and atomicity checks', async () => {
  for (const input of [
    { mode: 'REMOTE', city: '', expected: 'ACTIVE' },
    { mode: 'ON_SITE', city: 'Novi Sad', expected: 'ACTIVE' },
    { mode: 'ON_SITE', city: '', error: /WORKER_AI_STALE/ },
    { mode: 'REMOTE', schema: 'LEGACY_V1', error: /WORKER_AI_STALE/ },
    { mode: 'REMOTE', badDigest: true, error: /WORKER_AI_DENIED/ },
    { mode: 'REMOTE', badCapture: true, error: /BAD_V2_CAPTURE/ },
    { mode: 'REMOTE', missingRoot: true, error: /CATALOG_TREE_V2_REQUIRED/ },
  ]) {
    const db = await fixture(input);
    try {
      await db.exec(replacement);
      if (input.error) {
        await assert.rejects(activate(db), input.error);
        assert.equal((await db.query('SELECT profile_status FROM public.app_profiles')).rows[0].profile_status, 'DRAFT');
      } else {
        assert.equal(await activate(db), input.expected);
      }
    } finally { await db.close(); }
  }
});
