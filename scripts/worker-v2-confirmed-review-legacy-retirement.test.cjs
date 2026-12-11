'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const source = fs.readFileSync(path.join(root, 'supabase/schema/current/public.rpc_prepare_worker_ai_review_taxonomy_confirmed__82fdb3d56680ef9b.sql'), 'utf8');
const candidate = fs.readFileSync(path.join(__dirname, 'sql/worker_v2_review_activation_integrated_20261211.candidate.sql'), 'utf8');
const start = candidate.indexOf('CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy_confirmed(');
const end = candidate.indexOf('$function$;', start);
assert.ok(start > 0 && end > start, 'complete function definition');
const replacement = candidate.slice(start, end + '$function$;'.length);
const account = '00000000-0000-4000-8000-000000000001';
const profile = '00000000-0000-4000-8000-000000000002';
const conversation = '00000000-0000-4000-8000-000000000003';
const review = '00000000-0000-4000-8000-000000000004';
const rootId = '00000000-0000-4000-8000-000000000005';
const category = '00000000-0000-4000-8000-000000000006';
const service = 'Popravka bicikla';

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA auth; CREATE SCHEMA extensions;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT '${account}'::uuid$$;
    CREATE FUNCTION private.closure_assert_open(uuid) RETURNS void LANGUAGE sql AS $$SELECT$$;
    CREATE FUNCTION private.worker_ai_source_hash(uuid) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'base'$$;
    CREATE FUNCTION private.worker_ai_initial(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT '{"displayName":"Test radnik","bio":"","skills":["${service}"],"location":{"operatingCountryCode":null,"city":"","radiusKm":15,"approximatePosition":null},"workAreas":[]}'::jsonb$$;
    CREATE FUNCTION extensions.gen_random_uuid() RETURNS uuid LANGUAGE sql VOLATILE AS $$SELECT '${review}'::uuid$$;
    CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION private.taxonomy_normalize_v1(text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT lower(btrim($1))$$;
    CREATE FUNCTION private.worker_ai_service_mode_context_v1(uuid,uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{"savedServices":[]}'::jsonb$$;
    CREATE FUNCTION private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_HANDOFF_CALLED'; END$$;
    CREATE FUNCTION private.worker_remote_review_ready_v1(jsonb) RETURNS boolean LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_REMOTE_READY_CALLED'; END$$;
    CREATE FUNCTION private.validate_worker_areas_v1(jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$SELECT '[]'::jsonb$$;
    CREATE FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
      BEGIN IF $1->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
        OR $2 IS DISTINCT FROM 'WORKER_CAPABILITY'
        OR jsonb_array_length($1->'proposals')<>jsonb_array_length($3)
        OR $1#>>'{proposals,0,categoryId}' IS DISTINCT FROM '${category}' THEN
        RAISE EXCEPTION 'BAD_TYPED_CAPTURE'; END IF; RETURN $1; END$$;
    CREATE FUNCTION private.worker_provider_capacity_review_v1(uuid,uuid,jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT $3$$;
    CREATE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean) RETURNS jsonb LANGUAGE sql AS $$
      SELECT '{"classificationState":"PENDING_CLASSIFICATION","canAccept":false}'::jsonb$$;
    CREATE TABLE private.worker_ai_sessions(conversation_id uuid,account_id uuid,profile_id uuid,
      revision integer,base_hash text,candidate jsonb,safety text);
    CREATE TABLE private.worker_ai_reviews(id uuid,account_id uuid,conversation_id uuid,
      revision integer,base_hash text,envelope jsonb,expires_at timestamptz);
    CREATE TABLE private.worker_ai_turns(conversation_id uuid,state text);
    CREATE TABLE private.work_taxonomy_categories(id uuid,state text,node_kind text);
    CREATE TABLE private.work_taxonomy_gemini_turn_hints_v1(id uuid,purpose text,account_id uuid,
      conversation_id uuid,proposals jsonb,created_at timestamptz);
    CREATE TABLE private.projection_override(status text);
    CREATE TABLE public.ai_conversations(id uuid,status text);
    CREATE TABLE public.app_profiles(id uuid,account_id uuid,kind text);
    CREATE FUNCTION private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)
    RETURNS jsonb LANGUAGE plpgsql STABLE AS $$
      DECLARE state text; plan jsonb;
      BEGIN SELECT status INTO state FROM private.projection_override LIMIT 1;
        IF state IS DISTINCT FROM 'READY' THEN RETURN jsonb_build_object('status','PENDING_CLASSIFICATION',
          'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
          'classificationCatalogVersion',null,'classificationCatalogFingerprint',null); END IF;
        SELECT jsonb_build_object('service',m->>'service','mode',m->>'mode','categoryId','${category}')
          INTO plan FROM jsonb_array_elements($3) m LIMIT 1;
        RETURN jsonb_build_object('status','READY','classificationCandidates',jsonb_build_array(plan),
          'reviewedServiceModes',$3,'classificationCatalogVersion',1,'classificationCatalogFingerprint',repeat('f',64));
      END$$;
  `);
  const worker = { displayName: 'Test radnik', bio: '', skills: [service], workAreas: [],
    location: { operatingCountryCode: null, city: '', radiusKm: 15, approximatePosition: null } };
  await db.query('INSERT INTO private.worker_ai_sessions VALUES($1,$2,$3,1,$4,$5::jsonb,$6)',
    [conversation, account, profile, 'base', JSON.stringify(worker), 'ALLOW']);
  await db.query("INSERT INTO public.ai_conversations VALUES($1,'OPEN')", [conversation]);
  await db.query("INSERT INTO public.app_profiles VALUES($1,$2,'WORKER')", [profile, account]);
  await db.query("INSERT INTO private.work_taxonomy_categories VALUES($1,'ESTABLISHED','ROOT')", [rootId]);
  await db.exec("INSERT INTO private.projection_override VALUES('READY')");
  await db.exec(source);
  return db;
}

async function prepare(db, mode = 'REMOTE', activate = true) {
  return (await db.query('SELECT public.rpc_prepare_worker_ai_review_taxonomy_confirmed($1,1,$2,$3::jsonb) AS v',
    [conversation, activate, JSON.stringify([{ service, mode }])])).rows[0].v;
}

test('source-only fence and exact preimage protect the full typed review definition', async () => {
  assert.match(candidate, /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
  assert.ok(candidate.includes(crypto.createHash('md5').update(source).digest('hex')));
  assert.match(replacement, /SECURITY DEFINER\s+SET search_path TO 'pg_catalog'/);
  assert.doesNotMatch(replacement, /taxonomy_preserve_review_handoff_v1|worker_remote_review_ready_v1|v_typed/);
  const db = await fixture();
  try {
    await assert.rejects(db.exec(candidate), /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
    assert.equal((await prepare(db)).classificationState, 'READY');
  } finally { await db.close(); }
});

test('typed confirmed review preserves explicit mode, no-city and pending admission behavior', async () => {
  const db = await fixture();
  try {
    const before = await prepare(db);
    await db.exec(replacement);
    const remote = await prepare(db);
    assert.equal(remote.classificationState, 'READY');
    assert.equal(remote.classificationCatalogSchema, 'CATALOG_TREE_V2');
    assert.equal(remote.canAccept, true);
    assert.deepEqual(remote.reviewedServiceModes, [{ service, mode: 'REMOTE' }]);
    assert.deepEqual(remote.classificationCandidates, before.classificationCandidates);
    const onsite = await prepare(db, 'ON_SITE');
    assert.equal(onsite.classificationState, 'READY');
    assert.equal(onsite.canAccept, false);
    assert.ok(onsite.missingRequired.includes('Mesto rada'));
    await assert.rejects(db.query('SELECT public.rpc_prepare_worker_ai_review_taxonomy_confirmed($1,1,true,$2::jsonb)',
      [conversation, '[]']), /WORKER_EXPLICIT_MODES_INVALID/);
    assert.equal((await db.query('SELECT count(*)::int AS n FROM private.worker_ai_reviews')).rows[0].n, 3);
    await db.exec("UPDATE private.projection_override SET status='PENDING_CLASSIFICATION'");
    const pending = await prepare(db);
    assert.equal(pending.classificationState, 'PENDING_CLASSIFICATION');
    assert.equal(pending.canAccept, false);
    assert.deepEqual(pending.classificationCandidates, []);
    await db.exec("DELETE FROM private.work_taxonomy_categories WHERE node_kind='ROOT'");
    await assert.rejects(prepare(db), /CATALOG_TREE_V2_REQUIRED/);
  } finally { await db.close(); }
});
