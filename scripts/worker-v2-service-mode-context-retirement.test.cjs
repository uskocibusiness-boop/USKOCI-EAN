'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const source = fs.readFileSync(path.join(root,
  'supabase/schema/current/private.worker_ai_service_mode_context_v1__6a538c502ed8e737.sql'), 'utf8');
const candidate = fs.readFileSync(path.join(__dirname,
  'sql/worker_v2_review_activation_integrated_20261211.candidate.sql'), 'utf8');
const contextDefinition = candidate.match(/CREATE OR REPLACE FUNCTION private\.worker_ai_service_mode_context_v1\([\s\S]*?END \$function\$;/)?.[0];
assert.ok(contextDefinition, 'integrated package contains the complete Worker context definition');
const owner = '00000000-0000-4000-8000-000000000001';
const profile = '00000000-0000-4000-8000-000000000002';
const conversation = '00000000-0000-4000-8000-000000000003';
const category = '00000000-0000-4000-8000-000000000004';
const rootId = '00000000-0000-4000-8000-000000000005';
const review = '00000000-0000-4000-8000-000000000006';
const request = '00000000-0000-4000-8000-000000000007';
const hintId = '00000000-0000-4000-8000-000000000008';
const service = 'Popravka bicikla';
const digest = 'ab'.repeat(32);

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA extensions;
    CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION private.worker_ai_source_hash(uuid) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'base'$$;
    CREATE FUNCTION private.taxonomy_normalize_v1(text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT lower(btrim($1))$$;
    CREATE FUNCTION private.taxonomy_handoff_valid_v1(jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT true$$;
    CREATE FUNCTION private.taxonomy_category_path_valid_v1(uuid) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT true$$;
    CREATE FUNCTION private.taxonomy_service_path_witness_v2(uuid,text) RETURNS TABLE
      (depth integer,category_id uuid,mode_supported boolean,path_fingerprint text)
      LANGUAGE sql STABLE AS $$SELECT 0,$1,true,'path'::text$$;
    CREATE TABLE private.worker_ai_sessions(account_id uuid,conversation_id uuid,profile_id uuid,
      base_hash text,candidate jsonb,revision integer);
    CREATE TABLE public.app_profiles(id uuid,account_id uuid,kind text,profile_status text,skills text[]);
    CREATE TABLE private.work_taxonomy_categories(id uuid,state text,node_kind text,
      canonical_key text,label text,parent_id uuid);
    CREATE TABLE private.work_taxonomy_category_modes(category_id uuid,execution_scope text);
    CREATE TABLE private.work_taxonomy_aliases(category_id uuid,normalized_key text);
    CREATE TABLE private.worker_ai_saves(account_id uuid,review_id uuid,client_request_id uuid,
      receipt jsonb,created_at timestamptz);
    CREATE TABLE private.worker_ai_reviews(id uuid,account_id uuid,envelope jsonb,
      created_at timestamptz,expires_at timestamptz,base_hash text);
    CREATE TABLE private.taxonomy_confirmed_worker_modes_v1(worker_account_id uuid,active boolean,
      source_review_id uuid,source_request_key uuid,category_id uuid,execution_scope text,
      confirmed_at timestamptz,handoff jsonb);
    CREATE TABLE private.work_taxonomy_worker_capabilities(category_id uuid,worker_account_id uuid,
      excluded boolean,origin text,confirmed_at timestamptz,updated_at timestamptz);
    CREATE TABLE private.work_taxonomy_worker_bindings_v1(owner_account_id uuid,profile_id uuid,
      source_review_id uuid,request_key uuid,bound_at timestamptz,result jsonb,catalog_version bigint);
    CREATE TABLE private.work_taxonomy_review_batches_v1(owner_account_id uuid,source_review_id uuid,
      request_key uuid,purpose text,result jsonb,catalog_version bigint,plans jsonb,review_digest text);
    CREATE TABLE private.worker_execution_mode_choices(worker_profile_id uuid,worker_account_id uuid,
      consent_source text,confirmed_at timestamptz,modes text[]);
    CREATE TABLE private.work_taxonomy_gemini_turn_hints_v1(id uuid,purpose text,account_id uuid,
      conversation_id uuid,source_fingerprint text,catalog_version bigint,catalog_resolution jsonb,
      proposals jsonb,created_at timestamptz);
  `);
  await db.query('INSERT INTO private.worker_ai_sessions VALUES($1,$2,$3,$4,$5::jsonb,1)',
    [owner, conversation, profile, 'base', JSON.stringify({ skills: [service] })]);
  await db.query("INSERT INTO public.app_profiles VALUES($1,$2,'WORKER','DRAFT',$3::text[])",
    [profile, owner, [service]]);
  await db.query("INSERT INTO private.work_taxonomy_categories VALUES($1,'ESTABLISHED','ROOT','root','Root',null),($2,'ESTABLISHED','SERVICE','popravka bicikla',$3,$1)",
    [rootId, category, service]);
  await db.query("INSERT INTO private.work_taxonomy_category_modes VALUES($1,'REMOTE')", [category]);
  await db.exec(source);
  return db;
}

async function context(db, account = owner) {
  return (await db.query('SELECT private.worker_ai_service_mode_context_v1($1,$2) AS value',
    [account, conversation])).rows[0].value;
}

async function signedSave(db) {
  const confirmedAt = new Date().toISOString();
  const plan = { service, mode: 'REMOTE', categoryId: category };
  const envelope = { profileId: profile, accountId: owner, reviewId: review,
    profile: { skills: [service] }, canAccept: true, classificationCatalogSchema: 'CATALOG_TREE_V2',
    classificationState: 'READY', classificationCandidates: [plan],
    reviewedServiceModes: [{ service, mode: 'REMOTE' }], displayedContentDigest: digest };
  const receipt = { profileId: profile, accountId: owner, reviewId: review, profileStatus: 'DRAFT',
    saved: true, authoritative: true };
  const batch = { status: 'COMMITTED_V2', schema: 'CATALOG_REVIEW_BATCH_V2', requiresBinding: true,
    items: [{ service, mode: 'REMOTE', categoryId: category, pathFingerprint: 'path' }] };
  const binding = { status: 'BOUND_WORKER_SERVICES_V2', workerProfileId: profile, serviceModeCount: 1 };
  await db.query("INSERT INTO private.worker_ai_reviews VALUES($1,$2,$3::jsonb,now()-interval '2 minutes',now()+interval '1 hour','base')",
    [review, owner, JSON.stringify(envelope)]);
  await db.query("INSERT INTO private.worker_ai_saves VALUES($1,$2,$3,$4::jsonb,now()-interval '1 minute')",
    [owner, review, request, JSON.stringify(receipt)]);
  await db.query("INSERT INTO private.taxonomy_confirmed_worker_modes_v1 VALUES($1,true,$2,$3,$4,'REMOTE',$5::timestamptz,null)",
    [owner, review, request, category, confirmedAt]);
  await db.query("INSERT INTO private.work_taxonomy_worker_capabilities VALUES($1,$2,false,'WORKER_CONFIRMED',$3::timestamptz,$3::timestamptz)",
    [category, owner, confirmedAt]);
  await db.query("INSERT INTO private.work_taxonomy_worker_bindings_v1 VALUES($1,$2,$3,$4,$5::timestamptz,$6::jsonb,1)",
    [owner, profile, review, request, confirmedAt, JSON.stringify(binding)]);
  await db.query("INSERT INTO private.work_taxonomy_review_batches_v1 VALUES($1,$2,$3,'WORKER_CAPABILITY',$4::jsonb,1,$5::jsonb,$6)",
    [owner, review, request, JSON.stringify(batch), JSON.stringify([plan]), digest]);
  await db.query("INSERT INTO private.worker_execution_mode_choices VALUES($1,$2,'EXPLICIT_PROFILE_REVIEW',now(),ARRAY['REMOTE'])",
    [profile, owner]);
}

test('integrated full definition keeps typed drafts and rejects stale owner/root context', async () => {
  assert.match(candidate, /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
  assert.ok(candidate.includes(crypto.createHash('md5').update(source).digest('hex')));
  assert.doesNotMatch(contextDefinition, /taxonomy_review_exact_projection_v1|taxonomy_risk_triage_v1|work_taxonomy_turn_hints_resolved_v1/);
  const db = await fixture();
  try {
    await assert.rejects(db.exec(candidate), /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
    await db.exec(contextDefinition);
    assert.deepEqual((await context(db)).unresolvedServices, [service]);
    const proposal = { schema: 'CATALOG_PROPOSAL_V2', version: 1,
      catalogFingerprint: 'f'.repeat(64), action: 'CREATE_CHILD', service,
      mode: 'REMOTE', parentId: rootId, path: [{ label: service }] };
    await db.query(`INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
      (id,purpose,account_id,conversation_id,source_fingerprint,catalog_version,catalog_resolution,proposals)
      VALUES($1,'WORKER_CAPABILITY',$2,$3,$4,1,$5::jsonb,$6::jsonb)`,
    [hintId, owner, conversation, digest,
      JSON.stringify({ schema: 'CATALOG_CAPTURE_V2', state: 'RESOLVED', catalogFingerprint: 'f'.repeat(64) }),
      JSON.stringify([proposal])]);
    const draft = await context(db);
    assert.deepEqual(draft.savedServices, []);
    assert.deepEqual(draft.unresolvedServices, []);
    assert.deepEqual(draft.draftServices[0].proposal, proposal);
    await assert.rejects(context(db, '00000000-0000-4000-8000-000000000099'), /WORKER_AI_NOT_EDITABLE/);
    await db.exec("DELETE FROM private.work_taxonomy_categories WHERE node_kind='ROOT'");
    await assert.rejects(context(db), /CATALOG_TREE_V2_REQUIRED/);
  } finally { await db.close(); }
});

test('signed V2 batch and binding survive, while stale digest cannot create saved consent', async () => {
  const db = await fixture();
  try {
    await signedSave(db);
    await db.exec(contextDefinition);
    const saved = await context(db);
    assert.deepEqual(saved.savedServices, [{ service, mode: 'REMOTE', categoryId: category }]);
    assert.deepEqual(saved.unresolvedServices, []);
    await db.exec("UPDATE private.worker_ai_reviews SET envelope=jsonb_set(envelope,'{displayedContentDigest}','\"bad\"'::jsonb)");
    const rejected = await context(db);
    assert.deepEqual(rejected.savedServices, []);
    assert.deepEqual(rejected.unresolvedServices, [service]);
  } finally { await db.close(); }
});

test('owned SQL draft context survives an unrelated catalog version in the next Edge capture', async () => {
  const { singlePassCapturePlan } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const { restorePreparedCatalog, buildWorkerFullTreeTaxonomyProposals } = await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const { readWorkerServiceModeContext } = await import('../supabase/functions/_shared/workerServiceModeContext.mjs');
  const db = await fixture();
  try {
    await db.exec(contextDefinition);
    const proposal = { schema: 'CATALOG_PROPOSAL_V2', version: 1, catalogFingerprint: 'a'.repeat(64),
      service, mode: 'REMOTE', action: 'REUSE_EXISTING', categoryId: category };
    await db.query(`INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
      VALUES($1,'WORKER_CAPABILITY',$2,$3,$4,1,$5::jsonb,$6::jsonb,now())`,
    [hintId, owner, conversation, digest, JSON.stringify({ schema: 'CATALOG_CAPTURE_V2', state: 'RESOLVED',
      catalogFingerprint: proposal.catalogFingerprint }), JSON.stringify([proposal])]);
    const readback = readWorkerServiceModeContext({ revision: 1, candidate: { skills: [service] }, serviceModeContext: await context(db) });
    const catalog = restorePreparedCatalog({ schema: 'CATALOG_TREE_V2', catalogFingerprint: 'b'.repeat(64),
      snapshot: { version: 2, rootId, nodes: [
        { id: rootId, parentId: null, kind: 'ROOT', label: 'Root', modes: [] },
        { id: category, parentId: rootId, kind: 'SERVICE', label: service, modes: ['REMOTE'] },
        { id: '00000000-0000-4000-8000-000000000099', parentId: rootId, kind: 'SERVICE', label: 'Pletenje korpi', modes: ['ON_SITE'] },
      ] } });
    const built = await buildWorkerFullTreeTaxonomyProposals({ skills: [service], serviceModeContext: readback,
      serviceModeChangesJson: '[]', suppliedDecisions: [], suppliedCatalog: catalog, draftRevision: 2 });
    const next = singlePassCapturePlan(built, catalog);
    assert.ok(next, 'the real owned SQL proposal reaches the next typed capture');
    assert.deepEqual(next.proposals, [{ ...proposal, version: 2, catalogFingerprint: catalog.catalogFingerprint }]);
    assert.deepEqual(readback.savedServices, [], 'carrying draft intent never grants saved authority');
    assert.deepEqual((await context(db)).draftServices, readback.draftServices, 'pure Edge revalidation leaves the source receipt intact');
  } finally { await db.close(); }
});
