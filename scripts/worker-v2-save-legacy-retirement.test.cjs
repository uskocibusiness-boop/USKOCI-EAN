'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const snapshot = fs.readFileSync(path.join(root,
  'supabase/schema/current/public.rpc_save_worker_ai_review__d848990f935b2315.sql'), 'utf8');
const candidate = fs.readFileSync(path.join(__dirname,
  'sql/worker_v2_review_activation_integrated_20261211.candidate.sql'), 'utf8');
const saveDefinition = candidate.match(/CREATE OR REPLACE FUNCTION public\.rpc_save_worker_ai_review\([\s\S]*?end \$function\$;/)?.[0];
assert.ok(saveDefinition, 'integrated package contains the complete V2-only Worker Save definition');
const owner = '00000000-0000-4000-8000-000000000001';
const other = '00000000-0000-4000-8000-000000000099';
const profile = '00000000-0000-4000-8000-000000000002';
const conversation = '00000000-0000-4000-8000-000000000003';
const review = '00000000-0000-4000-8000-000000000004';
const request = '00000000-0000-4000-8000-000000000005';
const category = '00000000-0000-4000-8000-000000000006';
const service = 'Popravka bicikla';
const digest = 'ab'.repeat(32);
const worker = { displayName: 'Radnik', bio: '', skills: [service], workAreas: [],
  location: { operatingCountryCode: null, city: '', radiusKm: 15, approximatePosition: null } };

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA auth; CREATE SCHEMA extensions;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT '${owner}'::uuid$$;
    CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS
      $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION private.closure_assert_open(uuid) RETURNS void LANGUAGE sql AS $$SELECT$$;
    CREATE FUNCTION private.worker_ai_source_hash(uuid) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'base'$$;
    CREATE FUNCTION private.taxonomy_handoff_valid_v1(jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT true$$;
    CREATE FUNCTION private.taxonomy_need_mixed_declared_v2(uuid) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT false$$;
    CREATE FUNCTION private.taxonomy_need_scope_admitted_v2(uuid,text) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT true$$;
    CREATE FUNCTION private.accounts_same_world(uuid,uuid) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT true$$;
    CREATE FUNCTION private.worker_ai_initial(uuid) RETURNS jsonb LANGUAGE sql STABLE AS
      $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION private.worker_ai_service_mode_context_v1(uuid,uuid) RETURNS jsonb LANGUAGE sql STABLE AS
      $$SELECT '{"savedServices":[]}'::jsonb$$;
    CREATE FUNCTION private.worker_location_document(uuid) RETURNS jsonb LANGUAGE sql STABLE AS
      $$SELECT jsonb_build_object('profileId',$1,'accountId','${owner}','revision','fixture',
        'operatingCountryCode',null,'city','','radiusKm',15,'approximatePosition',null)$$;
    CREATE FUNCTION public.rpc_save_worker_location(text,jsonb,boolean) RETURNS void LANGUAGE plpgsql AS
      $$BEGIN RAISE EXCEPTION 'UNEXPECTED_LOCATION_WRITE'; END$$;
    CREATE FUNCTION private.complete_worker_profile_v1(uuid,uuid,text) RETURNS void LANGUAGE plpgsql AS
      $$BEGIN RAISE EXCEPTION 'UNEXPECTED_ACTIVATION'; END$$;
    CREATE FUNCTION private.worker_provider_capacity_review_v1(uuid,uuid,jsonb) RETURNS jsonb LANGUAGE sql STABLE AS
      $$SELECT $3$$;
    CREATE FUNCTION private.provider_service_capacity_snapshot_v1(uuid,uuid) RETURNS jsonb LANGUAGE sql STABLE AS
      $$SELECT jsonb_build_object('capacity','PRIVATE')$$;
    CREATE TABLE private.worker_ai_sessions(account_id uuid,conversation_id uuid,profile_id uuid,
      revision integer,base_hash text,candidate jsonb,safety text,open_request_id uuid);
    CREATE TABLE private.worker_ai_reviews(id uuid,account_id uuid,conversation_id uuid,
      revision integer,base_hash text,envelope jsonb,expires_at timestamptz);
    CREATE TABLE private.worker_ai_saves(review_id uuid,account_id uuid,client_request_id uuid,
      receipt jsonb,created_at timestamptz DEFAULT clock_timestamp());
    CREATE TABLE private.worker_ai_turns(conversation_id uuid,state text);
    CREATE TABLE private.work_taxonomy_categories(id uuid,state text,node_kind text);
    CREATE TABLE private.work_taxonomy_control(singleton boolean,catalog_version bigint);
    CREATE TABLE private.work_taxonomy_worker_bindings_v1(owner_account_id uuid,source_review_id uuid,
      request_key uuid,result jsonb);
    CREATE TABLE private.validate_calls(reviewed jsonb);
    CREATE TABLE private.commit_calls(review_id uuid);
    CREATE TABLE private.fail_bind(fail boolean);
    INSERT INTO private.fail_bind VALUES(false);
    CREATE TABLE public.app_profiles(id uuid,account_id uuid,kind text,profile_status text,
      display_name text,bio text,skills text[],tools text[] DEFAULT '{}',vehicles text[] DEFAULT '{}',
      licenses text[] DEFAULT '{}',team_capacity integer DEFAULT 1);
    CREATE TABLE public.ai_conversations(id uuid,account_id uuid,purpose text,status text,completed_at timestamptz);
    CREATE TABLE public.marketplace_responses(id uuid,worker_account_id uuid,worker_profile_id uuid,
      need_id uuid,current_version integer,submitted_against_need_revision integer,response_kind text,
      status text,withdrawn_at timestamptz,submitted_at timestamptz);
    CREATE TABLE public.needs(id uuid,revision integer,category_id uuid,requester_account_id uuid);
    CREATE TABLE private.response_application_snapshots(response_id uuid,response_version integer,
      worker_profile_id uuid,provider_capacity_category_id uuid,execution_scope text);
    CREATE FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
      BEGIN
        IF $1->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
          OR $2 IS DISTINCT FROM 'WORKER_CAPABILITY'
          OR $1#>>'{proposals,0,categoryId}' IS DISTINCT FROM '${category}'
          OR $3#>>'{0,mode}' IS DISTINCT FROM 'REMOTE'
          OR (SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton) < ($1->>'catalogVersion')::bigint
          OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE id='${category}'::uuid AND state='ESTABLISHED') THEN
          RAISE EXCEPTION 'BAD_TYPED_CAPTURE';
        END IF;
        INSERT INTO private.validate_calls VALUES($3);
        RETURN $1;
      END$$;
    CREATE FUNCTION private.taxonomy_commit_signed_capture_v2(uuid,uuid,text,uuid) RETURNS jsonb
      LANGUAGE plpgsql AS $$
      DECLARE plans jsonb;
      BEGIN
        INSERT INTO private.commit_calls VALUES($4);
        SELECT envelope->'classificationCandidates' INTO plans FROM private.worker_ai_reviews WHERE id=$4;
        RETURN jsonb_build_object('status','COMMITTED_V2','items',plans);
      END$$;
    CREATE FUNCTION private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid) RETURNS jsonb
      LANGUAGE plpgsql AS $$
      DECLARE result jsonb;
      BEGIN
        IF (SELECT fail FROM private.fail_bind) THEN RAISE EXCEPTION 'BIND_FAIL'; END IF;
        result:=jsonb_build_object('status','BOUND_WORKER_SERVICES_V2',
          'workerProfileId',$4,'serviceModeCount',1);
        INSERT INTO private.work_taxonomy_worker_bindings_v1 VALUES($1,$3,$2,result);
        RETURN result;
      END$$;
  `);
  await db.query("INSERT INTO private.work_taxonomy_categories VALUES($1,'ESTABLISHED','ROOT')", [category]);
  await db.exec('INSERT INTO private.work_taxonomy_control VALUES(true,1)');
  await db.query("INSERT INTO public.app_profiles(id,account_id,kind,profile_status,display_name,bio,skills) VALUES($1,$2,'WORKER','DRAFT','Radnik','',$3::text[])",
    [profile, owner, [service]]);
  await db.query("INSERT INTO public.ai_conversations VALUES($1,$2,'PROFILE','OPEN',null)",
    [conversation, owner]);
  await db.query("INSERT INTO private.worker_ai_sessions VALUES($1,$2,$3,1,'base',$4::jsonb,'ALLOW',null)",
    [owner, conversation, profile, JSON.stringify(worker)]);
  const envelope = { profile: worker, profileId: profile, accountId: owner,
    conversationId: conversation, reviewId: review, revision: 1, activate: false,
    classificationCatalogSchema: 'CATALOG_TREE_V2', classificationCatalogVersion: 1,
    classificationCatalogFingerprint: 'f'.repeat(64), classificationState: 'READY',
    classificationCandidates: [{ service, mode: 'REMOTE', categoryId: category }],
    reviewedServiceModes: [{ service, mode: 'REMOTE' }],
    reviewedProviderCapacities: [{ service, capacity: 'PRIVATE' }],
    providerCapacityPolicy: 'SIGNED_PROVIDER_CAPACITY_V1', canAccept: true,
    missingRequired: [], displayedContentDigest: digest };
  await db.query("INSERT INTO private.worker_ai_reviews VALUES($1,$2,$3,1,'base',$4::jsonb,now()+interval '1 hour')",
    [review, owner, conversation, JSON.stringify(envelope)]);
  await db.exec(snapshot);
  return db;
}

async function save(db, reviewId = review, requestId = request) {
  return (await db.query('SELECT public.rpc_save_worker_ai_review($1,$2,$3) AS value',
    [reviewId, digest, requestId])).rows[0].value;
}

async function count(db, table) {
  return (await db.query(`SELECT count(*)::integer AS n FROM private.${table}`)).rows[0].n;
}

test('integrated source-only package pins the exact Save preimage and full definition', async () => {
  assert.match(candidate, /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
  assert.ok(candidate.includes(crypto.createHash('md5').update(snapshot).digest('hex')));
  assert.doesNotMatch(saveDefinition, /v_v2|rpc_taxonomy_commit_reviewed_batch_service|taxonomy_admission_fingerprint_v1/);
  const db = await fixture();
  try {
    await assert.rejects(db.exec(candidate), /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
    await db.exec(saveDefinition);
  } finally { await db.close(); }
});

test('V2 Save is atomic and replays only its signed V2 binding', async () => {
  const db = await fixture();
  try {
    await db.exec(saveDefinition);
    await db.exec('UPDATE private.fail_bind SET fail=true');
    await assert.rejects(save(db), /BIND_FAIL/);
    assert.equal(await count(db, 'worker_ai_saves'), 0);
    assert.equal(await count(db, 'commit_calls'), 0);
    assert.equal(await count(db, 'validate_calls'), 0);
    assert.equal((await db.query('SELECT status FROM public.ai_conversations')).rows[0].status, 'OPEN');
    await db.exec('UPDATE private.fail_bind SET fail=false');
    const receipt = await save(db);
    assert.equal(receipt.authoritative, true);
    assert.equal(receipt.profileStatus, 'DRAFT');
    assert.equal(await count(db, 'worker_ai_saves'), 1);
    assert.equal(await count(db, 'commit_calls'), 1);
    assert.equal(await count(db, 'validate_calls'), 1);
    await db.exec("UPDATE private.worker_ai_sessions SET safety='BLOCK'");
    assert.deepEqual(await save(db), receipt, 'completed V2 receipt remains idempotent');
    assert.equal(await count(db, 'commit_calls'), 1);
    await db.query("INSERT INTO private.worker_ai_reviews VALUES($1,$2,$3,1,'base',$4::jsonb,now()+interval '1 hour')",
      ['00000000-0000-4000-8000-000000000007', owner, conversation,
        JSON.stringify({ classificationCatalogSchema: 'CATALOG_TREE_V2', displayedContentDigest: digest })]);
    await assert.rejects(save(db, '00000000-0000-4000-8000-000000000007'),
      /WORKER_AI_REQUEST_CONFLICT/);
    await db.exec('DELETE FROM private.work_taxonomy_worker_bindings_v1');
    await assert.rejects(save(db), /WORKER_CAPACITY_REVIEW_REQUIRED/,
      'receipt replay still requires the committed V2 binding');
    assert.equal(await count(db, 'commit_calls'), 1);
  } finally { await db.close(); }
});

test('an unrelated catalog version increase preserves a valid signed Worker Save',async()=>{
  const db=await fixture();
  try {
    await db.exec(saveDefinition);
    await db.exec('UPDATE private.work_taxonomy_control SET catalog_version=2');
    const receipt=await save(db);
    assert.equal(receipt.authoritative,true);
    assert.equal(await count(db,'validate_calls'),1);
    assert.equal(await count(db,'worker_ai_saves'),1);
  } finally { await db.close(); }
});

test('a changed referenced catalog identity still blocks Worker Save',async()=>{
  const db=await fixture();
  try {
    await db.exec(saveDefinition);
    await db.exec("UPDATE private.work_taxonomy_control SET catalog_version=2");
    await db.query("INSERT INTO private.work_taxonomy_categories VALUES($1,'ESTABLISHED','ROOT')",[other]);
    await db.query("UPDATE private.work_taxonomy_categories SET state='RETIRED' WHERE id=$1",[category]);
    await assert.rejects(save(db),/BAD_TYPED_CAPTURE/);
    assert.equal(await count(db,'worker_ai_saves'),0);
  } finally { await db.close(); }
});

test('legacy receipt replay and foreign review are rejected before any mutation', async () => {
  const db = await fixture();
  try {
    await db.exec(saveDefinition);
    await db.exec("UPDATE private.worker_ai_sessions SET safety='BLOCK'");
    await assert.rejects(save(db), /WORKER_AI_STALE/);
    assert.equal(await count(db, 'worker_ai_saves'), 0);
    await db.exec("UPDATE private.worker_ai_sessions SET safety='ALLOW'");
    await db.exec("UPDATE private.worker_ai_reviews SET envelope=envelope-'classificationCatalogSchema'");
    await db.query("INSERT INTO private.worker_ai_saves(review_id,account_id,client_request_id,receipt) VALUES($1,$2,$3,$4::jsonb)",
      [review, owner, request, JSON.stringify({ saved: true, authoritative: true })]);
    await db.query("INSERT INTO private.work_taxonomy_worker_bindings_v1 VALUES($1,$2,$3,$4::jsonb)",
      [owner, review, request, JSON.stringify({ status: 'BOUND_WORKER_SERVICES' })]);
    await assert.rejects(save(db), /WORKER_AI_STALE/);
    assert.equal(await count(db, 'commit_calls'), 0);
    await db.query("UPDATE private.worker_ai_reviews SET account_id=$1", [other]);
    await assert.rejects(save(db), /WORKER_AI_DENIED/);
  } finally { await db.close(); }
});

test('pre-cutover signed profile facts are rejected before Save writes', async () => {
  const db = await fixture();
  try {
    await db.exec(saveDefinition);
    for (const retired of ['tools','vehicles','licenses','teamCapacity','availability']) {
      const oldProfile = JSON.stringify({ ...worker, [retired]: retired==='teamCapacity' ? 1 : retired==='availability' ? {} : [] });
      await db.query('UPDATE private.worker_ai_sessions SET candidate=$1::jsonb', [oldProfile]);
      await db.query("UPDATE private.worker_ai_reviews SET envelope=jsonb_set(envelope,'{profile}',$1::jsonb)", [oldProfile]);
      await assert.rejects(save(db), /WORKER_AI_STALE/, retired);
      assert.equal(await count(db, 'worker_ai_saves'), 0);
      assert.equal(await count(db, 'commit_calls'), 0);
    }
  } finally { await db.close(); }
});

test('signed V2 application-origin Save keeps its live task admission checks', async () => {
  const db = await fixture();
  try {
    await db.exec(saveDefinition);
    const initial = { ...worker, skills: [] };
    await db.exec(`CREATE OR REPLACE FUNCTION private.worker_ai_initial(uuid) RETURNS jsonb
      LANGUAGE sql STABLE AS $$SELECT '${JSON.stringify(initial)}'::jsonb$$`);
    await db.query("UPDATE public.app_profiles SET profile_status='ACTIVE',skills='{}'::text[] WHERE id=$1", [profile]);
    await db.query('UPDATE private.worker_ai_sessions SET open_request_id=$1', [request]);
    await db.query("INSERT INTO public.needs VALUES($1,1,$2,$3)",
      ['00000000-0000-4000-8000-000000000008', category, other]);
    await db.query(`INSERT INTO public.marketplace_responses
      (id,worker_account_id,worker_profile_id,need_id,current_version,
       submitted_against_need_revision,response_kind,status,submitted_at)
      VALUES($1,$2,$3,$4,1,1,'OFFER','SUBMITTED',now())`,
    [request, owner, profile, '00000000-0000-4000-8000-000000000008']);
    await db.query("INSERT INTO private.response_application_snapshots VALUES($1,1,$2,$3,'REMOTE')",
      [request, profile, category]);
    const origin = { schema: 'APPLICATION_SERVICE_SOURCE_V2', applicationId: request,
      applicationVersion: 1, needId: '00000000-0000-4000-8000-000000000008',
      needRevision: 1, categoryId: category, service, applicationScope: 'REMOTE',
      selectedModes: [{ service, mode: 'REMOTE' }], capacity: 'PRIVATE', previousRevision: 0 };
    await db.query("UPDATE private.worker_ai_reviews SET envelope=envelope||jsonb_build_object('applicationServiceSource',$1::jsonb)",
      [JSON.stringify({ ...origin, applicationVersion: 2 })]);
    await assert.rejects(save(db), /APPLICATION_SERVICE_TASK_CHANGED/);
    assert.equal(await count(db, 'worker_ai_saves'), 0);
    await db.query("UPDATE private.worker_ai_reviews SET envelope=jsonb_set(envelope,'{applicationServiceSource}',$1::jsonb)",
      [JSON.stringify(origin)]);
    const receipt = await save(db);
    assert.equal(receipt.profileStatus, 'ACTIVE');
    assert.equal(receipt.authoritative, true);
    assert.equal(await count(db, 'worker_ai_saves'), 1);
  } finally { await db.close(); }
});
