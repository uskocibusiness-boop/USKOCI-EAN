'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const sqlDir = path.join(__dirname, 'sql');
const snapshotDir = path.join(root, 'supabase/schema/current');
const manifest = JSON.parse(fs.readFileSync(path.join(snapshotDir, 'manifest.json'), 'utf8'));
const packageSql = fs.readFileSync(path.join(sqlDir, 'worker_v2_review_activation_integrated_20261211.candidate.sql'), 'utf8');
const integrated = packageSql.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/, '');
const rollbackSql = fs.readFileSync(path.join(sqlDir, 'worker_v2_review_activation_integrated_20261211.rollback.sql'), 'utf8');
const rollback = rollbackSql.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/, '');
const withdrawalSql = fs.readFileSync(path.join(sqlDir,
  'worker_last_service_signed_withdrawal_20261211.candidate.sql'), 'utf8');
const withdrawal = withdrawalSql.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/, '');
const workerNameForward = fs.readFileSync(path.join(root, 'scripts/lab/worker-name-review-20261213/forward.sql'), 'utf8');
const workerNameSave = workerNameForward.match(/CREATE OR REPLACE FUNCTION public\.rpc_save_worker_ai_review\([\s\S]*?\$function\$;/)?.[0];
assert.ok(workerNameSave, 'one complete Worker Save definition');
const availabilitySql = fs.readFileSync(path.join(sqlDir,
  'worker_legacy_availability_rpc_retirement_20261211.candidate.sql'), 'utf8');
const availabilityRollbackSql = fs.readFileSync(path.join(sqlDir,
  'worker_legacy_availability_rpc_retirement_20261211.rollback.sql'), 'utf8');
const unfenced = sql => sql.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/, '');
const stages = [
  ['export', 'private.data_export_worker_candidate_v5__27b8d16c4e993446.sql'],
  ['source', 'private.worker_ai_source__fb621adc7cf28b31.sql'],
  ['initial', 'private.worker_ai_initial__d5eb6a31064585a6.sql'],
  ['document', 'private.worker_ai_document__e4e2601047e90602.sql'],
  ['owned read', 'public.rpc_read_worker_ai_taxonomy__4b71e4c95e2c59d9.sql'],
  ['context', 'private.worker_ai_service_mode_context_v1__6a538c502ed8e737.sql'],
  ['projection', 'private.taxonomy_review_candidate_projection_v2__bb83432f7d52dae0.sql'],
  ['ordinary', 'public.rpc_prepare_worker_ai_review_taxonomy__dd9797ee820e200c.sql'],
  ['confirmed', 'public.rpc_prepare_worker_ai_review_taxonomy_confirmed__82fdb3d56680ef9b.sql'],
  ['activation', 'private.complete_worker_profile_v1__8a0e79778ffb80b8.sql'],
  ['save', 'public.rpc_save_worker_ai_review__d848990f935b2315.sql'],
  ['application offer', 'public.rpc_worker_service_from_application__2d69dc39d42e8fb6.sql'],
];
const account = '00000000-0000-4000-8000-000000000001';
const profile = '00000000-0000-4000-8000-000000000002';
const conversation = '00000000-0000-4000-8000-000000000003';
const rootId = '00000000-0000-4000-8000-000000000004';
const category = '00000000-0000-4000-8000-000000000005';
const service = 'Popravka bicikla';
const fingerprint = 'f'.repeat(64);

function signatureOf(definition) {
  const match = definition.match(/CREATE(?: OR REPLACE)? FUNCTION ([\w.]+)\(([\s\S]*?)\)\s*RETURNS/i);
  assert.ok(match, 'complete function header');
  const args = match[2].split(',').map(arg => arg.trim().replace(/\s+DEFAULT[\s\S]*$/i, '').split(/\s+/).slice(1).join(' '));
  return `${match[1]}(${args.join(',')})`;
}

function stageSql() {
  return stages.map(([name, snapshot]) => {
    const original = fs.readFileSync(path.join(snapshotDir, snapshot), 'utf8');
    const functionName = snapshot.split('__')[0];
    const definitions = [...integrated.matchAll(new RegExp(`CREATE OR REPLACE FUNCTION ${functionName.replaceAll('.', '\\.')}\\([\\s\\S]*?\\$function\\$;`, 'g'))];
    assert.equal(definitions.length, 1, `${name} has one complete definition in the package`);
    return { name, original, signature: signatureOf(original),
      metadata: manifest.entries.find(entry => entry.file === snapshot) };
  });
}

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA auth; CREATE SCHEMA extensions;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT '${account}'::uuid$$;
    CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{"role":"authenticated"}'::jsonb$$;
    CREATE FUNCTION private.closure_assert_open(uuid) RETURNS void LANGUAGE sql AS $$SELECT$$;
    CREATE FUNCTION private.worker_ai_source_hash(uuid) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'base'$$;
    CREATE FUNCTION private.worker_ai_turn_document(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.worker_saved_areas_v1(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '[]'::jsonb$$;
    CREATE FUNCTION private.worker_availability_document(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION private.worker_capacity_document(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{}'::jsonb$$;
    CREATE FUNCTION private.worker_location_document(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('profileId',$1,'accountId','${account}','revision','fixture',
        'operatingCountryCode',null,'city','','radiusKm',15,'approximatePosition',null)$$;
    CREATE FUNCTION extensions.gen_random_uuid() RETURNS uuid LANGUAGE sql VOLATILE AS $$SELECT pg_catalog.gen_random_uuid()$$;
    CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(repeat('ab',32),'hex')$$;
    CREATE FUNCTION private.taxonomy_normalize_v1(text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT lower(btrim($1))$$;
    CREATE FUNCTION private.taxonomy_catalog_snapshot_v2() RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('snapshot',jsonb_build_object('version',1),'catalogFingerprint','${fingerprint}')$$;
    CREATE FUNCTION private.taxonomy_handoff_valid_v1(jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT true$$;
    CREATE FUNCTION private.taxonomy_need_classification_digest_v2(uuid,uuid) RETURNS text LANGUAGE sql STABLE AS $$SELECT 'unused'$$;
    CREATE FUNCTION private.taxonomy_service_path_witness_v2(uuid,text) RETURNS TABLE
      (depth integer,category_id uuid,mode_supported boolean,path_fingerprint text)
      LANGUAGE sql STABLE AS $$SELECT 0,$1,true,'path'::text$$;
    CREATE FUNCTION private.validate_worker_areas_v1(jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$SELECT '[]'::jsonb$$;
    CREATE FUNCTION private.worker_provider_capacity_review_v1(uuid,uuid,jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT $3$$;
    CREATE FUNCTION private.provider_service_capacity_snapshot_v1(uuid,uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
      BEGIN IF $1->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
        OR $2 IS DISTINCT FROM 'WORKER_CAPABILITY'
        OR jsonb_array_length($1->'proposals')<>jsonb_array_length($3)
        OR $1#>>'{proposals,0,categoryId}' IS DISTINCT FROM '${category}'
        OR $3#>>'{0,mode}' IS DISTINCT FROM 'REMOTE' THEN
        RAISE EXCEPTION 'BAD_TYPED_CAPTURE'; END IF; RETURN $1; END$$;
    CREATE FUNCTION private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_HANDOFF_CALLED'; END$$;
    CREATE FUNCTION private.worker_remote_only_activation_ready_v1(uuid,text[]) RETURNS boolean LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_REMOTE_ACTIVATION_CALLED'; END$$;
    CREATE FUNCTION private.taxonomy_admission_fingerprint_v1() RETURNS text LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_FINGERPRINT_CALLED'; END$$;
    CREATE FUNCTION private.taxonomy_risk_triage_v1(text) RETURNS text LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_TRIAGE_CALLED'; END$$;
    CREATE FUNCTION private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'LEGACY_EXACT_CALLED'; END$$;
    CREATE TABLE private.worker_ai_sessions(conversation_id uuid,account_id uuid,profile_id uuid,
      revision integer,base_hash text,candidate jsonb,safety text,open_request_id uuid);
    CREATE TABLE private.worker_ai_reviews(id uuid PRIMARY KEY,account_id uuid,conversation_id uuid,
      revision integer,base_hash text,envelope jsonb,expires_at timestamptz,created_at timestamptz DEFAULT clock_timestamp());
    CREATE TABLE private.worker_ai_saves(account_id uuid,review_id uuid,client_request_id uuid,
      receipt jsonb,created_at timestamptz DEFAULT clock_timestamp());
    CREATE TABLE private.worker_ai_turns(conversation_id uuid,state text,turn_id uuid,created_at timestamptz);
    CREATE TABLE private.work_taxonomy_categories(id uuid,state text,node_kind text,canonical_key text,
      label text,parent_id uuid);
    CREATE TABLE private.work_taxonomy_category_modes(category_id uuid,execution_scope text);
    CREATE TABLE private.work_taxonomy_control(singleton boolean,catalog_version bigint,updated_at timestamptz);
    CREATE TABLE private.work_taxonomy_gemini_turn_hints_v1(id uuid,purpose text,account_id uuid,
      conversation_id uuid,source_fingerprint text,catalog_version bigint,catalog_resolution jsonb,
      proposals jsonb,created_at timestamptz);
    CREATE TABLE private.work_taxonomy_worker_bindings_v1(owner_account_id uuid,profile_id uuid,
      source_review_id uuid,request_key uuid,bound_at timestamptz,result jsonb,catalog_version bigint);
    CREATE TABLE private.work_taxonomy_review_batches_v1(owner_account_id uuid,source_review_id uuid,
      request_key uuid,purpose text,result jsonb,catalog_version bigint,plans jsonb,plans_digest text,review_digest text);
    CREATE TABLE private.worker_execution_mode_choices(worker_profile_id uuid PRIMARY KEY,worker_account_id uuid,
      consent_source text,confirmed_at timestamptz,updated_at timestamptz,modes text[],
      CONSTRAINT valid_worker_execution_modes CHECK (modes=ARRAY['ON_SITE']::text[]
        OR modes=ARRAY['REMOTE']::text[] OR modes=ARRAY['ON_SITE','REMOTE']::text[]));
    CREATE TABLE private.taxonomy_confirmed_worker_modes_v1(worker_account_id uuid,active boolean,
      source_review_id uuid,source_request_key uuid,category_id uuid,execution_scope text,
      confirmed_at timestamptz,handoff jsonb);
    CREATE TABLE private.work_taxonomy_worker_capabilities(category_id uuid,worker_account_id uuid,
      excluded boolean,allow_related_offers boolean,origin text,confirmed_at timestamptz,updated_at timestamptz);
    CREATE TABLE private.work_taxonomy_related_acceptances(worker_account_id uuid,source_category_id uuid);
    CREATE TABLE private.provider_capacity_declarations_v1(account_id uuid,category_id uuid,capacity text,
      revision integer,previous_revision integer,client_request_id uuid,declared_at timestamptz,declaration_scope text);
    CREATE TABLE public.ai_conversations(id uuid,status text,account_id uuid,purpose text,completed_at timestamptz);
    CREATE TABLE public.ai_messages(id uuid,conversation_id uuid,role text,body text,sequence_no integer);
    CREATE TABLE public.app_profiles(id uuid,account_id uuid,kind text,profile_status text,
      display_name text,bio text,city text,skills text[],tools text[],vehicles text[],
      licenses text[],team_capacity integer,updated_at timestamptz);
    CREATE TABLE public.marketplace_responses(id uuid,need_id uuid);
    CREATE TABLE public.needs(id uuid);
  `);
  const worker = { displayName: 'Test radnik', bio: '', skills: [service], workAreas: [],
    location: { operatingCountryCode: null, city: '', radiusKm: 15, approximatePosition: null } };
  await db.query('INSERT INTO private.worker_ai_sessions VALUES($1,$2,$3,1,$4,$5::jsonb,$6)',
    [conversation, account, profile, 'base', JSON.stringify(worker), 'ALLOW']);
  await db.query("INSERT INTO public.ai_conversations VALUES($1,'OPEN',$2,'PROFILE')", [conversation, account]);
  await db.query("INSERT INTO public.app_profiles(id,account_id,kind,profile_status,display_name,bio,city,skills) VALUES($1,$2,'WORKER','DRAFT','Test radnik','','',$3::text[])",
    [profile, account, [service]]);
  await db.query("INSERT INTO private.work_taxonomy_categories VALUES($1,'ESTABLISHED','ROOT','root'),($2,'ESTABLISHED','SERVICE','popravka bicikla')",
    [rootId, category]);
  await db.query("INSERT INTO private.work_taxonomy_category_modes VALUES($1,'REMOTE')", [category]);
  await db.exec('INSERT INTO private.work_taxonomy_control VALUES(true,1)');
  return db;
}

async function installSnapshot(db) {
  const sql = stageSql();
  for (const file of [
    'private.data_export_scalar_v5__0ebf4e5bf2abaab8.sql',
    'private.data_export_array_v5__be882fbd14e7900c.sql',
    'private.data_export_worker_areas_v5__31e5134f117e3af6.sql',
  ]) await db.exec(fs.readFileSync(path.join(snapshotDir, file), 'utf8'));
  await db.exec(fs.readFileSync(path.join(snapshotDir,
    'private.worker_remote_review_ready_v1__e33117382d84e797.sql'), 'utf8'));
  await db.exec('REVOKE ALL ON FUNCTION private.worker_remote_review_ready_v1(jsonb) FROM PUBLIC');
  for (const stage of sql) await db.exec(stage.original);
  for (const stage of sql) {
    await db.exec(`REVOKE ALL ON FUNCTION ${stage.signature} FROM PUBLIC,anon,authenticated,service_role`);
    for (const acl of stage.metadata.acl.filter(acl => acl.grantee !== 'postgres')) {
      await db.exec(`GRANT EXECUTE ON FUNCTION ${stage.signature} TO ${acl.grantee}`);
    }
  }
}

const availabilityNames = ['private.worker_availability_document',
  'public.rpc_get_worker_availability', 'public.rpc_save_worker_availability'];
const availabilitySignatures = ['private.worker_availability_document(uuid)',
  'public.rpc_get_worker_availability()', 'public.rpc_save_worker_availability(text,jsonb)'];

async function installAvailabilityPreimages(db) {
  await db.exec(`SET check_function_bodies = off;
    CREATE FUNCTION private.data_export_policy_binding() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.closure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.closure_erasure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.retention_execution_binding() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.retention_ai_source_ready() RETURNS boolean LANGUAGE sql AS $$SELECT false$$;`);
  for (const [index, name] of availabilityNames.entries()) {
    const entry = manifest.entries.find(row => `${row.schema}.${row.name}` === name);
    assert.ok(entry, name);
    await db.exec(fs.readFileSync(path.join(snapshotDir, entry.file), 'utf8'));
    await db.exec(`REVOKE ALL ON FUNCTION ${availabilitySignatures[index]}
      FROM PUBLIC, anon, authenticated, service_role, postgres`);
    for (const acl of entry.acl)
      await db.exec(`GRANT EXECUTE ON FUNCTION ${availabilitySignatures[index]} TO ${acl.grantee}`);
  }
}

async function availabilityState(db) {
  return (await db.query(`SELECT expected.signature,md5(pg_get_functiondef(p.oid)) md5,
    p.proacl::text acl,p.proowner::regrole::text owner FROM unnest($1::text[]) expected(signature)
    LEFT JOIN pg_proc p ON p.oid=to_regprocedure(expected.signature)
    ORDER BY expected.signature`, [availabilitySignatures])).rows;
}

const helperSignature = 'private.worker_remote_review_ready_v1(jsonb)';
const targetSignatures = [...stageSql().map(stage => stage.signature), helperSignature];
async function routineState(db) {
  return (await db.query(`SELECT expected.signature,md5(pg_get_functiondef(p.oid)) AS md5,
    p.proowner::regrole::text AS owner,p.proacl::text AS acl,
    p.prosecdef AS definer,p.provolatile AS volatility,p.proconfig AS config
    FROM unnest($1::text[]) expected(signature)
    LEFT JOIN pg_proc p ON p.oid=to_regprocedure(expected.signature)
    ORDER BY expected.signature`, [targetSignatures])).rows;
}

async function replayWorkerDefinitions(db, files) {
  // Function-body lineage only: do not call this a full migration replay.
  // Whole-package data, dependencies, trigger and R10 effects need native replay.
  for (const file of files) {
    const sql = fs.readFileSync(path.join(sqlDir, file), 'utf8');
    for (const match of sql.matchAll(/CREATE(?: OR REPLACE)? FUNCTION [\w.]+\([\s\S]*?AS \$function\$[\s\S]*?\$function\$/gi)) {
      if (targetSignatures.includes(signatureOf(match[0]))) {
        await db.exec(match[0].replace(/^CREATE FUNCTION/i, 'CREATE OR REPLACE FUNCTION') + ';');
      }
    }
  }
}

async function readyReview(db) {
  const proposal = { schema: 'CATALOG_PROPOSAL_V2', version: 1, catalogFingerprint: fingerprint,
    action: 'REUSE_EXISTING', service, mode: 'REMOTE', categoryId: category };
  await db.query(`INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
    (id,purpose,account_id,conversation_id,source_fingerprint,catalog_version,catalog_resolution,proposals)
    VALUES(pg_catalog.gen_random_uuid(),'WORKER_CAPABILITY',$1,$2,$3,1,$4::jsonb,$5::jsonb)`,
  [account, conversation, 'ab'.repeat(32), JSON.stringify({ schema: 'CATALOG_CAPTURE_V2',
    state: 'RESOLVED', catalogFingerprint: fingerprint }), JSON.stringify([proposal])]);
  const result = (await db.query('SELECT public.rpc_prepare_worker_ai_review_taxonomy($1,1,true) AS doc',
    [conversation])).rows[0].doc;
  return { profile: result.profile, canAccept: result.canAccept,
    classificationState: result.classificationState, reviewedServiceModes: result.reviewedServiceModes };
}

test('staged typed projection, ordinary review, confirmed review and activation replay together', async () => {
  const db = await fixture();
  try {
    assert.notEqual(packageSql, integrated, 'package has an execution fence');
    assert.match(packageSql, /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
    assert.match(packageSql, /WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: private\.worker_ai_service_mode_context_v1/);
    assert.match(packageSql, /WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: public\.rpc_save_worker_ai_review/);
    assert.match(packageSql, /WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: public\.rpc_worker_service_from_application/);
    const helperReferences = fs.readdirSync(snapshotDir).filter((file) => file.endsWith('.sql') &&
      fs.readFileSync(path.join(snapshotDir, file), 'utf8').includes('worker_remote_review_ready_v1(')).sort();
    assert.deepEqual(helperReferences, [
      'private.complete_worker_profile_v1__8a0e79778ffb80b8.sql',
      'private.worker_remote_review_ready_v1__e33117382d84e797.sql',
      'public.rpc_prepare_worker_ai_review_taxonomy__dd9797ee820e200c.sql',
      'public.rpc_prepare_worker_ai_review_taxonomy_confirmed__82fdb3d56680ef9b.sql',
    ]);
    await installSnapshot(db);
    await assert.rejects(db.exec(packageSql), /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
    await db.exec(integrated);
    const initial = (await db.query('SELECT private.worker_ai_initial($1) AS doc', [account])).rows[0].doc;
    assert.deepEqual(Object.keys(initial).sort(), ['bio','displayName','location','skills','workAreas']);
    const exported = (await db.query('SELECT private.data_export_worker_candidate_v5($1::jsonb) AS doc',
      [JSON.stringify({ ...initial, tools: ['retired'], availability: { availableNow: true } })])).rows[0].doc;
    assert.deepEqual(Object.keys(exported).sort(), ['bio','displayName','location','skills','workAreas']);
    const appOffer = (await db.query(`SELECT pg_get_functiondef(
      'public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text)'::regprocedure) AS sql`)).rows[0].sql;
    assert.doesNotMatch(appOffer, /equipmentPolicy|PRESERVE_LEGACY_NO_WRITE_V1/);
    await assert.rejects(db.query(`SELECT public.rpc_worker_service_from_application(
      '00000000-0000-4000-8000-000000000099'::uuid,NULL,NULL,1,false,ARRAY[]::text[],NULL,NULL,NULL,NULL)`),
      /AUTH_ACCOUNT_CHANGED/);
    assert.equal((await db.query("SELECT to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') AS oid")).rows[0].oid, null);
    await assert.rejects(db.exec(integrated), /WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH/);
    await db.exec('ROLLBACK');

    const pending = (await db.query('SELECT public.rpc_prepare_worker_ai_review_taxonomy($1,1,true) AS doc',
      [conversation])).rows[0].doc;
    assert.equal(pending.classificationState, 'PENDING_CLASSIFICATION');
    assert.equal(pending.canAccept, false);

    const proposal = { schema: 'CATALOG_PROPOSAL_V2', version: 1, catalogFingerprint: fingerprint,
      action: 'REUSE_EXISTING', service, mode: 'REMOTE', categoryId: category };
    await db.query(`INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
      (id,purpose,account_id,conversation_id,source_fingerprint,catalog_version,catalog_resolution,proposals)
      VALUES(pg_catalog.gen_random_uuid(),'WORKER_CAPABILITY',$1,$2,$3,1,$4::jsonb,$5::jsonb)`,
    [account, conversation, 'ab'.repeat(32),
      JSON.stringify({ schema: 'CATALOG_CAPTURE_V2', state: 'RESOLVED', catalogFingerprint: fingerprint }),
      JSON.stringify([proposal])]);

    const ordinary = (await db.query('SELECT public.rpc_prepare_worker_ai_review_taxonomy($1,1,true) AS doc',
      [conversation])).rows[0].doc;
    assert.equal(ordinary.classificationState, 'READY');
    assert.equal(ordinary.canAccept, true);
    assert.deepEqual(Object.keys(ordinary.profile).sort(), ['bio','displayName','location','skills','workAreas']);
    assert.equal(Object.hasOwn(ordinary,'equipmentPolicy'), false);
    assert.deepEqual(ordinary.reviewedServiceModes, [{ service, mode: 'REMOTE' }]);
    // The confirmed RPC calls the ordinary RPC on a pending projection. That
    // continuity review must not authorize a different explicit mode.
    const changedMode = (await db.query('SELECT public.rpc_prepare_worker_ai_review_taxonomy_confirmed($1,1,true,$2::jsonb) AS doc',
      [conversation, JSON.stringify([{ service, mode: 'ON_SITE' }])])).rows[0].doc;
    assert.equal(changedMode.classificationState, 'PENDING_CLASSIFICATION');
    assert.equal(changedMode.canAccept, false);
    await assert.rejects(db.query('SELECT private.complete_worker_profile_v1($1,$2,$3)',
      [profile, changedMode.reviewId, changedMode.displayedContentDigest]), /WORKER_AI_STALE/);
    assert.equal((await db.query('SELECT profile_status FROM public.app_profiles WHERE id=$1',
      [profile])).rows[0].profile_status, 'DRAFT');
    const confirmed = (await db.query('SELECT public.rpc_prepare_worker_ai_review_taxonomy_confirmed($1,1,true,$2::jsonb) AS doc',
      [conversation, JSON.stringify([{ service, mode: 'REMOTE' }])])).rows[0].doc;
    assert.equal(confirmed.classificationState, 'READY');
    assert.equal(confirmed.canAccept, true);
    assert.equal(Object.hasOwn(confirmed,'equipmentPolicy'), false);
    assert.deepEqual(confirmed.classificationCandidates, ordinary.classificationCandidates);
    assert.notEqual(confirmed.reviewId, ordinary.reviewId);
    assert.match(confirmed.displayedContentDigest, /^[a-f0-9]{64}$/);

    await db.query('SELECT private.complete_worker_profile_v1($1,$2,$3)',
      [profile, confirmed.reviewId, confirmed.displayedContentDigest]);
    const status = (await db.query('SELECT profile_status FROM public.app_profiles WHERE id=$1', [profile])).rows[0];
    assert.equal(status.profile_status, 'ACTIVE');
    assert.equal((await db.query('SELECT count(*)::int AS n FROM private.worker_ai_reviews')).rows[0].n, 5);
  } finally { await db.close(); }
});

test('signed removal of the final Worker service revokes matching rights without touching history', async () => {
  const db = await fixture();
  try {
    await installSnapshot(db);
    await db.exec(integrated);
    for (const file of [
      'private.taxonomy_lock_bound_catalog_v2__*.sql',
      'private.taxonomy_apply_reviewed_capture_v2__*.sql',
      'private.sync_worker_skills_to_taxonomy_capabilities__*.sql',
    ]) {
      const matches = fs.readdirSync(snapshotDir).filter(name =>
        name.startsWith(file.slice(0, file.indexOf('__'))) && name.endsWith('.sql'));
      assert.equal(matches.length, 1, file);
      await db.exec(fs.readFileSync(path.join(snapshotDir, matches[0]), 'utf8'));
    }
    await db.exec(`
      CREATE FUNCTION private.closure_taxonomy_profile_erasing_v1(uuid) RETURNS boolean
        LANGUAGE sql STABLE AS $$SELECT false$$;
    `);
    await db.exec(fs.readFileSync(path.join(snapshotDir,
      'private.worker_profile_sync_taxonomy_capabilities_trg_fn__ce49f3f70e255530.sql'), 'utf8'));
    await db.exec(`CREATE TRIGGER worker_profile_sync_taxonomy_capabilities_trg
      AFTER UPDATE OF skills ON public.app_profiles FOR EACH ROW
      EXECUTE FUNCTION private.worker_profile_sync_taxonomy_capabilities_trg_fn()`);
    await db.exec(withdrawal);
    await db.exec(workerNameSave);
    await db.query(`INSERT INTO public.app_profiles(id,account_id,kind,profile_status,display_name,bio,city,skills)
      VALUES(pg_catalog.gen_random_uuid(),$1,'REQUESTER','ACTIVE','Test radnik','','',ARRAY[]::text[])`, [account]);
    await db.exec(`CREATE TRIGGER worker_capacity_bind_trg
      AFTER INSERT ON private.work_taxonomy_worker_bindings_v1 FOR EACH ROW
      EXECUTE FUNCTION private.worker_provider_capacity_bind_review_v1()`);
    await db.query(`UPDATE public.app_profiles SET profile_status='ACTIVE' WHERE id=$1`, [profile]);
    await db.query(`INSERT INTO private.work_taxonomy_worker_capabilities
      (category_id,worker_account_id,excluded,allow_related_offers,origin,confirmed_at,updated_at)
      VALUES($1,$2,false,true,'WORKER_CONFIRMED',clock_timestamp(),clock_timestamp())`, [category, account]);
    await db.query(`INSERT INTO private.taxonomy_confirmed_worker_modes_v1
      (worker_account_id,active,category_id,execution_scope,confirmed_at)
      VALUES($1,true,$2,'REMOTE',clock_timestamp())`, [account, category]);
    await db.query(`INSERT INTO private.worker_execution_mode_choices
      (worker_profile_id,worker_account_id,modes,updated_at)
      VALUES($1,$2,ARRAY['REMOTE']::text[],clock_timestamp()-interval '1 hour')`, [profile, account]);
    await db.query(`INSERT INTO private.work_taxonomy_related_acceptances(worker_account_id,source_category_id)
      VALUES($1,$2)`, [account, category]);
    await db.exec(`CREATE TABLE public.fixture_agreements(worker_account_id uuid, immutable_fact text);
      CREATE TABLE public.fixture_reputation(worker_account_id uuid, rating integer);`);
    await db.query(`INSERT INTO public.fixture_agreements VALUES($1,'unchanged')`, [account]);
    await db.query(`INSERT INTO public.fixture_reputation VALUES($1,5)`, [account]);
    const candidate = { displayName: 'Test radnik', bio: '', skills: [], workAreas: [],
      location: { operatingCountryCode: null, city: '', radiusKm: 15, approximatePosition: null } };
    await db.query(`UPDATE private.worker_ai_sessions SET candidate=$1::jsonb WHERE conversation_id=$2`,
      [JSON.stringify(candidate), conversation]);
    await assert.rejects(db.exec(withdrawalSql), /AI01_LAST_SERVICE_SOURCE_ONLY_NATIVE_QUALIFICATION_REQUIRED/);
    const activation = (await db.query(`SELECT public.rpc_prepare_worker_ai_review_taxonomy($1,1,true) AS doc`,
      [conversation])).rows[0].doc;
    assert.equal(activation.canAccept, false);
    assert.ok(activation.missingRequired.includes('Veštine'));
    const explicitEmpty = (await db.query(`SELECT public.rpc_prepare_worker_ai_review_taxonomy_confirmed($1,1,false,'[]'::jsonb) AS doc`,
      [conversation])).rows[0].doc;
    assert.equal(explicitEmpty.classificationState, 'READY');
    assert.equal(explicitEmpty.canAccept, true);
    const review = (await db.query(`SELECT public.rpc_prepare_worker_ai_review_taxonomy($1,1,false) AS doc`,
      [conversation])).rows[0].doc;
    assert.equal(review.classificationState, 'READY');
    assert.equal(review.canAccept, true);
    assert.deepEqual(review.profile.skills, []);
    assert.deepEqual(review.classificationCandidates, []);
    assert.deepEqual(review.reviewedServiceModes, []);
    assert.deepEqual(review.reviewedProviderCapacities, []);
    const request = '00000000-0000-4000-8000-000000000007';
    await assert.rejects(db.query(`SELECT public.rpc_save_worker_ai_review($1,$2,$3)`,
      [review.reviewId, '0'.repeat(64), request]), /WORKER_AI_DENIED/);
    await db.query(`UPDATE public.app_profiles SET display_name='Novo ime' WHERE account_id=$1 AND kind='REQUESTER'`, [account]);
    await assert.rejects(db.query(`SELECT public.rpc_save_worker_ai_review($1,$2,$3)`,
      [review.reviewId, review.displayedContentDigest, request]), /WORKER_AI_STALE/);
    assert.equal((await db.query(`SELECT display_name FROM public.app_profiles WHERE id=$1`, [profile])).rows[0].display_name,
      'Test radnik', 'a stale review cannot overwrite the Worker name');
    await db.query(`UPDATE public.app_profiles SET display_name='Test radnik' WHERE account_id=$1 AND kind='REQUESTER'`, [account]);
    const saved = (await db.query(`SELECT public.rpc_save_worker_ai_review($1,$2,$3) AS receipt`,
      [review.reviewId, review.displayedContentDigest, request])).rows[0].receipt;
    assert.equal(saved.saved, true);
    const replay = (await db.query(`SELECT public.rpc_save_worker_ai_review($1,$2,$3) AS receipt`,
      [review.reviewId, review.displayedContentDigest, request])).rows[0].receipt;
    assert.deepEqual(replay, saved);
    const state = (await db.query(`SELECT p.skills,p.profile_status,m.modes,c.excluded,c.allow_related_offers,
      old.active,(SELECT count(*)::int FROM private.work_taxonomy_related_acceptances WHERE worker_account_id=$1) AS related_count,
      (SELECT count(*)::int FROM public.fixture_agreements WHERE worker_account_id=$1) AS agreement_count,
      (SELECT count(*)::int FROM public.fixture_reputation WHERE worker_account_id=$1) AS reputation_count
      FROM public.app_profiles p
      LEFT JOIN private.worker_execution_mode_choices m ON m.worker_profile_id=p.id
      JOIN private.work_taxonomy_worker_capabilities c ON c.worker_account_id=p.account_id
      JOIN private.taxonomy_confirmed_worker_modes_v1 old ON old.worker_account_id=p.account_id
      WHERE p.id=$2`, [account, profile])).rows[0];
    assert.deepEqual(state.skills, []);
    assert.equal(state.modes, null);
    assert.equal(state.excluded, true);
    assert.equal(state.allow_related_offers, false);
    assert.equal(state.active, false);
    assert.equal(state.related_count, 0);
    assert.equal(state.agreement_count, 1);
    assert.equal(state.reputation_count, 1);
  } finally { await db.close(); }
});

test('unexpected helper caller aborts the integrated transaction before retirement', async () => {
  const db = await fixture();
  try {
    await installSnapshot(db);
    await db.exec(`CREATE FUNCTION private.unexpected_remote_caller(jsonb) RETURNS boolean
      LANGUAGE sql AS $$SELECT private.worker_remote_review_ready_v1($1)$$`);
    await assert.rejects(db.exec(integrated), /WORKER_REMOTE_REVIEW_HELPER_STILL_REFERENCED/);
    await db.exec('ROLLBACK');
    assert.notEqual((await db.query("SELECT to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') AS oid")).rows[0].oid, null);
    assert.equal((await db.query(`SELECT md5(pg_get_functiondef(
      'public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) AS digest`)).rows[0].digest,
    '849ab0e7a7234886df50419867e7db93');
    assert.equal((await db.query(`SELECT md5(pg_get_functiondef(
      'private.data_export_worker_candidate_v5(jsonb)'::regprocedure)) AS digest`)).rows[0].digest,
    'dab482e2cf98b49813d13e79e9898db2', 'later Worker failure must roll the export replacement back too');
  } finally { await db.close(); }
});

test('context preimage drift aborts the package before any V2 replacement', async () => {
  const db = await fixture();
  try {
    await installSnapshot(db);
    await db.exec('ALTER FUNCTION private.worker_ai_service_mode_context_v1(uuid,uuid) SET search_path TO pg_catalog, private');
    await assert.rejects(db.exec(integrated),
      /WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: private.worker_ai_service_mode_context_v1/);
    await db.exec('ROLLBACK');
    assert.equal((await db.query(`SELECT md5(pg_get_functiondef(
      'public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) AS digest`)).rows[0].digest,
    '849ab0e7a7234886df50419867e7db93');
    assert.notEqual((await db.query("SELECT to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') AS oid")).rows[0].oid,
      null);
  } finally { await db.close(); }
});

test('Save preimage drift aborts the package before any V2 replacement', async () => {
  const db = await fixture();
  try {
    await installSnapshot(db);
    await db.exec('ALTER FUNCTION public.rpc_save_worker_ai_review(uuid,text,uuid) SET search_path TO pg_catalog, private');
    await assert.rejects(db.exec(integrated),
      /WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: public.rpc_save_worker_ai_review/);
    await db.exec('ROLLBACK');
    assert.equal((await db.query(`SELECT md5(pg_get_functiondef(
      'public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) AS digest`)).rows[0].digest,
    '849ab0e7a7234886df50419867e7db93');
    assert.notEqual((await db.query("SELECT to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') AS oid")).rows[0].oid,
      null);
  } finally { await db.close(); }
});

test('export privilege drift aborts the whole Worker package without replacing functions', async () => {
  const db = await fixture();
  try {
    await installSnapshot(db);
    await db.exec('GRANT EXECUTE ON FUNCTION private.data_export_worker_candidate_v5(jsonb) TO PUBLIC');
    await assert.rejects(db.exec(integrated), /WORKER_V2_EXPORT_METADATA_MISMATCH/);
    await db.exec('ROLLBACK');
    assert.equal((await db.query(`SELECT md5(pg_get_functiondef(
      'public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) AS digest`)).rows[0].digest,
    '849ab0e7a7234886df50419867e7db93');
    assert.equal((await db.query(`SELECT md5(pg_get_functiondef(
      'private.data_export_worker_candidate_v5(jsonb)'::regprocedure)) AS digest`)).rows[0].digest,
    'dab482e2cf98b49813d13e79e9898db2');
  } finally { await db.close(); }
});

test('reconstructed Worker definitions and captured upgrade converge through replay, full rollback and replay', async () => {
  const freshModule = await fixture();
  const upgrade = await fixture();
  try {
    await installSnapshot(freshModule);
    await installSnapshot(upgrade);
    const baseline = await routineState(upgrade);
    await replayWorkerDefinitions(freshModule, [
      'v2_integral_dev_20261208.sql',
      'classification_contract_v2_20261209.sql',
      'worker_service_limit_20261209.sql',
      'scope_witness_rationalization_20261209.sql',
      'dispatch_all_relevant_20261210.sql',
    ]);
    assert.deepEqual(await routineState(freshModule), baseline,
      'ordered final Worker writers must reproduce the captured preimages and ACLs');
    let target;
    let businessResult;
    for (const db of [freshModule, upgrade]) {
      const rowsBefore = (await db.query('SELECT to_jsonb(s) AS value FROM private.worker_ai_sessions s')).rows;
      await assert.rejects(db.exec(rollbackSql), /WORKER_V2_INTEGRATED_ROLLBACK_SOURCE_ONLY_R10_REQUIRED/);
      await db.exec(integrated);
      const state = await routineState(db);
      if (target) assert.deepEqual(state, target); else target = state;
      assert.equal(state.find(row => row.signature === helperSignature).md5, null);
      assert.deepEqual((await db.query('SELECT to_jsonb(s) AS value FROM private.worker_ai_sessions s')).rows, rowsBefore);
      const review = await readyReview(db);
      assert.equal(review.canAccept, true);
      assert.equal(review.classificationState, 'READY');
      assert.deepEqual(Object.keys(review.profile).sort(), ['bio','displayName','location','skills','workAreas']);
      if (businessResult) assert.deepEqual(review, businessResult); else businessResult = review;
      await db.exec(rollback);
      assert.deepEqual(await routineState(db), baseline, 'all twelve old bodies, helper and ACLs must return');
      assert.equal((await db.query("SELECT has_function_privilege('anon',$1,'EXECUTE') AS allowed",
        [helperSignature])).rows[0].allowed, false, 'recreated helper must not inherit PUBLIC execute');
      await db.exec(integrated);
      assert.deepEqual(await routineState(db), target, 'second replay has the identical final contract');
      assert.deepEqual(await readyReview(db), businessResult);
    }
  } finally { await freshModule.close(); await upgrade.close(); }
});

test('retired availability RPC chain cuts over after Worker V2 and restores exact preimages for replay', async () => {
  const db = await fixture();
  try {
    await installSnapshot(db);
    await installAvailabilityPreimages(db);
    const before = await availabilityState(db);
    for (const row of before) {
      const entry = manifest.entries.find(item => `${item.schema}.${item.name}` ===
        availabilityNames[availabilitySignatures.indexOf(row.signature)]);
      assert.ok(entry, row.signature);
      assert.equal(row.md5, entry.md5, row.signature);
      assert.equal(row.acl, entry.aclRaw, row.signature);
      assert.equal(row.owner, 'postgres');
    }
    await assert.rejects(db.exec(availabilitySql), /WORKER_AVAILABILITY_RPC_RETIREMENT_SOURCE_ONLY/);
    await assert.rejects(db.exec(availabilityRollbackSql), /WORKER_AVAILABILITY_RPC_ROLLBACK_SOURCE_ONLY/);
    await assert.rejects(db.exec(unfenced(availabilitySql)), /WORKER_AVAILABILITY_V2_PREREQUISITE_MISSING/);
    await db.exec('ROLLBACK');
    assert.deepEqual(await availabilityState(db), before);

    await db.exec(integrated);
    await db.exec('GRANT EXECUTE ON FUNCTION public.rpc_get_worker_availability() TO anon');
    await assert.rejects(db.exec(unfenced(availabilitySql)), /WORKER_AVAILABILITY_PREIMAGE_MISMATCH/);
    await db.exec('ROLLBACK');
    await db.exec('REVOKE ALL ON FUNCTION public.rpc_get_worker_availability() FROM anon');
    assert.deepEqual(await availabilityState(db), before);

    await db.exec(`CREATE SCHEMA cron; CREATE TABLE cron.job(command text);
      INSERT INTO cron.job VALUES ('SELECT public.rpc_get_worker_availability()')`);
    await assert.rejects(db.exec(unfenced(availabilitySql)), /WORKER_AVAILABILITY_CRON_CALLER/);
    await db.exec('ROLLBACK');
    assert.deepEqual(await availabilityState(db), before);
    await db.exec('DELETE FROM cron.job');

    await db.exec(`CREATE FUNCTION private.availability_late_caller() RETURNS void LANGUAGE plpgsql AS $$
      BEGIN PERFORM private.worker_availability_document(NULL::uuid); END $$`);
    await assert.rejects(db.exec(unfenced(availabilitySql)), /WORKER_AVAILABILITY_CALLER_REMAINS/);
    await db.exec('ROLLBACK');
    assert.deepEqual(await availabilityState(db), before,
      'postflight failure must roll back all three drops');
    await db.exec('DROP FUNCTION private.availability_late_caller()');

    for (let pass = 0; pass < 2; pass++) {
      await db.exec(unfenced(availabilitySql));
      assert.ok((await availabilityState(db)).every(row => row.md5 === null));
      await db.exec(unfenced(availabilityRollbackSql));
      assert.deepEqual(await availabilityState(db), before);
    }
    await db.exec(rollback);
  } finally { await db.close(); }
});

test('last-writer order rejects an obsolete mixed profile candidate and stale dispatch overwrite', async () => {
  const db = await fixture();
  try {
    await installSnapshot(db);
    const baseline = await routineState(db);
    await replayWorkerDefinitions(db, ['need_mixed_execution_profile_offer_candidate.sql']);
    await assert.rejects(db.exec(integrated), /WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: public.rpc_worker_service_from_application/);
    await db.exec('ROLLBACK');
    await installSnapshot(db);
    assert.deepEqual(await routineState(db), baseline);
    await db.exec(integrated);
    await replayWorkerDefinitions(db, ['dispatch_all_relevant_20261210.sql']);
    await assert.rejects(db.exec(rollback), /WORKER_V2_INTEGRATED_ROLLBACK_PREIMAGE_MISMATCH/);
    await db.exec('ROLLBACK');
    assert.equal((await routineState(db)).find(row => row.signature === helperSignature).md5, null);
  } finally { await db.close(); }
});

test('full Worker postflight failure rolls every replacement and helper retirement back', async () => {
  const db = await fixture();
  try {
    await installSnapshot(db);
    const before = await routineState(db);
    const corrupted = integrated.replace("'WORKER_PROFILE_RESTRICTED'", "'WRONG_RESTRICTED_ERROR'");
    assert.notEqual(corrupted, integrated);
    await assert.rejects(db.exec(corrupted), /WORKER_V2_INTEGRATED_POSTIMAGE_MISMATCH/);
    await db.exec('ROLLBACK');
    assert.deepEqual(await routineState(db), before);
    await db.exec(integrated);
    const applied = await routineState(db);
    await db.exec('GRANT EXECUTE ON FUNCTION public.rpc_save_worker_ai_review(uuid,text,uuid) TO anon');
    await assert.rejects(db.exec(rollback), /WORKER_V2_INTEGRATED_ROLLBACK_PREIMAGE_MISMATCH/);
    await db.exec('ROLLBACK');
    await db.exec('REVOKE ALL ON FUNCTION public.rpc_save_worker_ai_review(uuid,text,uuid) FROM anon');
    assert.deepEqual(await routineState(db), applied, 'failed rollback must leave other definitions untouched');
    await db.exec(rollback);
    assert.deepEqual(await routineState(db), before);
  } finally { await db.close(); }
});
