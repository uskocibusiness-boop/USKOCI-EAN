'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const root = path.resolve(__dirname, '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const candidate = read('scripts/sql/taxonomy_risk_triage_semantic_cleanup_20261210.candidate.sql');
const manifest = JSON.parse(read('supabase/schema/current/manifest.json'));
const current = name => read('supabase/schema/current/' + manifest.entries.find(row => row.name === name).file) + ';';
const definition = name => {
  const start = candidate.indexOf(`CREATE OR REPLACE FUNCTION private.${name}(`);
  assert.ok(start >= 0, `the coordinated candidate contains ${name}`);
  return candidate.slice(start, candidate.indexOf('$function$;', start) + '$function$;'.length);
};
const rootId = '00000000-0000-4000-8000-000000000001';
const decision = label => ({ service: label, mode: 'ON_SITE', action: 'CREATE_NEW_BRANCH',
  categoryId: '', parentId: rootId, path: [{ kind: 'SERVICE', label, modes: ['ON_SITE'] }], ambiguityPrompt: '' });

async function fixture() {
  const db = new PGlite();
  await db.exec(`CREATE SCHEMA private;
    CREATE TABLE private.work_taxonomy_control(singleton boolean PRIMARY KEY,catalog_version bigint,updated_at timestamptz);
    INSERT INTO private.work_taxonomy_control VALUES(true,1,now());
    CREATE TABLE private.work_taxonomy_categories(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),canonical_key text UNIQUE,
      label text,parent_id uuid,state text,source text,catalog_version bigint,node_kind text);
    INSERT INTO private.work_taxonomy_categories(id,canonical_key,label,state,catalog_version,node_kind)
      VALUES('${rootId}','root','Root','ESTABLISHED',1,'ROOT');
    CREATE TABLE private.work_taxonomy_category_modes(category_id uuid,execution_scope text,source_ref text,PRIMARY KEY(category_id,execution_scope));
    CREATE TABLE private.work_taxonomy_aliases(normalized_key text);
    CREATE TABLE private.work_taxonomy_audit(action text,category_id uuid,normalized_key text,catalog_version bigint,source_ref text);
    CREATE TABLE private.work_taxonomy_risk_rules(pattern text,decision text,enabled boolean);
  `);
  for (const name of ['taxonomy_normalize_v1', 'taxonomy_lock_bound_catalog_v2']) await db.exec(current(name));
  for (const name of ['taxonomy_catalog_snapshot_v2', 'taxonomy_validate_capture_v2', 'taxonomy_apply_reviewed_capture_v2'])
    await db.exec(definition(name));
  return db;
}
const snapshot = async db => (await db.query('SELECT private.taxonomy_catalog_snapshot_v2() value')).rows[0].value;
const apply = async (db, capture) => (await db.query(
  'SELECT private.taxonomy_apply_reviewed_capture_v2($1::jsonb,$2,$3::jsonb,$4::uuid) value',
  [JSON.stringify(capture), capture.purpose,
    JSON.stringify(capture.proposals.map(({ service, mode }) => ({ service, mode }))), rootId],
)).rows[0].value;

test('V2 JavaScript admits reviewed wording without a lexical veto in full snapshots and proposals', async () => {
  const { validateBoundCatalogTreeV2, validateBoundCatalogProposalV2 } = await import('../supabase/functions/_shared/catalogTreeV2.mjs');
  for (const label of ['Ostalo', 'Остало']) {
    const envelope = { schema: 'CATALOG_TREE_V2', catalogFingerprint: 'a'.repeat(64),
      snapshot: { version: 1, rootId, nodes: [{ id: rootId, parentId: null, kind: 'ROOT', label: 'Root', modes: [] }] } };
    const tree = validateBoundCatalogTreeV2(envelope);
    const d = decision(label);
    assert.equal(validateBoundCatalogProposalV2(tree, { schema: 'CATALOG_PROPOSAL_V2', version: 1,
      catalogFingerprint: envelope.catalogFingerprint, action: d.action, mode: d.mode, parentId: rootId, path: d.path }).path[0].label, label);
    const serviceId = '00000000-0000-4000-8000-000000000002';
    envelope.snapshot.nodes.push({ id: serviceId, parentId: rootId, ...d.path[0] });
    assert.equal(validateBoundCatalogTreeV2(envelope).byId.get(serviceId).label, label);
  }
});

test('real V2 SQL reader accepts writer postflight and the next Need/Worker capture preserves binding', async () => {
  const { singlePassCapturePlanV2, singlePassTaxonomyInstructionV2 } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const { restorePreparedCatalog } = await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  for (const [purpose, label] of [['NEED_SERVICE', 'Ostalo'], ['WORKER_CAPABILITY', 'Остало'],
    ['NEED_SERVICE', 'C++'], ['WORKER_CAPABILITY', 'Node.js'], ['WORKER_CAPABILITY', 'UI/UX'], ['NEED_SERVICE', 'B2B']]) {
    const db = await fixture();
    try {
      const before = await snapshot(db), d = decision(label);
      const create = singlePassCapturePlanV2({ envelope: before, purpose,
        expectedItems: [{ service: label, mode: d.mode }], decisions: [d] });
      assert.ok(create, 'the reviewed competence reaches the same SQL writer');
      const result = await apply(db, create);
      assert.equal(result.createdCount, 1);
      const after = await snapshot(db), categoryId = result.items[0].categoryId;
      assert.equal(result.catalogFingerprint, after.catalogFingerprint);
      assert.notEqual(after.catalogFingerprint, before.catalogFingerprint);
      assert.equal(after.snapshot.version, 2);
      assert.equal(restorePreparedCatalog(after).categories.find(row => row.categoryId === categoryId).label, label);
      assert.ok(singlePassTaxonomyInstructionV2(after, purpose).includes(label));
      const args = { envelope: after, purpose, expectedItems: [{ service: label, mode: d.mode }],
        decisions: [{ ...d, action: 'REUSE_EXISTING', categoryId, parentId: '', path: [] }] };
      const next = singlePassCapturePlanV2(args);
      assert.ok(next, 'the next owned turn can reuse the reviewed service');
      assert.equal((await apply(db, next)).createdCount, 0);
      assert.equal((await snapshot(db)).catalogFingerprint, after.catalogFingerprint);
      assert.equal(singlePassCapturePlanV2({ ...args, decisions: [{ ...args.decisions[0], categoryId: rootId }] }), null);
      assert.equal(singlePassCapturePlanV2({ ...args, decisions: [{ ...args.decisions[0], mode: 'REMOTE' }] }), null);
      const future = structuredClone(next);
      future.catalogVersion += 1; future.proposals[0].version += 1;
      await assert.rejects(apply(db, future), /CATALOG_V2_BINDING_INVALID/);
      assert.equal((await snapshot(db)).catalogFingerprint, after.catalogFingerprint);
    } finally { await db.close(); }
  }
});

test('Worker draft revalidates after an unrelated real SQL write and reaches the same reviewed writer', async () => {
  const { singlePassCapturePlanV2, singlePassCapturePlan } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const { restorePreparedCatalog, buildWorkerFullTreeTaxonomyProposals } = await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const { readWorkerServiceModeContext } = await import('../supabase/functions/_shared/workerServiceModeContext.mjs');
  const db = await fixture();
  const capture = (envelope, decisions) => singlePassCapturePlanV2({ envelope, purpose: 'WORKER_CAPABILITY',
    expectedItems: decisions.map(({ service, mode }) => ({ service, mode })), decisions });
  try {
    const established = await apply(db, capture(await snapshot(db), [decision('Molerski radovi')]));
    const categoryId = established.items[0].categoryId;
    const before = await snapshot(db);
    const oldCapture = capture(before, [decision('Obrada dijamanata'), {
      service: 'Molerski radovi', mode: 'REMOTE', action: 'EXTEND_MODE', categoryId, parentId: '', path: [], ambiguityPrompt: '',
    }]);
    const skills = oldCapture.proposals.map(p => p.service);
    const serviceModeContext = readWorkerServiceModeContext({ revision: 3, candidate: { skills }, serviceModeContext: {
      schemaVersion: 'WORKER_SERVICE_MODE_CONTEXT_V1', revision: 3, savedServices: [], unresolvedServices: [],
      draftServices: oldCapture.proposals.map(p => ({ service: p.service, mode: p.mode, categoryId: p.categoryId ?? null, proposal: p })),
    } });
    await apply(db, capture(before, [decision('Pletenje korpi')]));
    const after = await snapshot(db), catalog = restorePreparedCatalog(after);
    assert.equal(after.snapshot.version, before.snapshot.version + 1);
    assert.notEqual(after.catalogFingerprint, before.catalogFingerprint);
    const built = await buildWorkerFullTreeTaxonomyProposals({ skills, serviceModeContext,
      serviceModeChangesJson: '[]', suppliedDecisions: [], suppliedCatalog: catalog, draftRevision: 4 });
    const continued = singlePassCapturePlan(built, catalog);
    assert.ok(continued, 'the fresh reader must preserve structurally valid owned drafts');
    assert.deepEqual(await snapshot(db), after, 'draft revalidation performs no catalog write');
    assert.deepEqual(continued.proposals.map(({ version, catalogFingerprint, ...p }) => p),
      oldCapture.proposals.map(({ version, catalogFingerprint, ...p }) => p));
    const result = await apply(db, continued);
    assert.equal(result.createdCount, 1);
    assert.equal(result.items.find(item => item.service === 'Molerski radovi').categoryId, categoryId);
    const final = await snapshot(db);
    assert.ok(final.snapshot.nodes.find(node => node.id === categoryId).modes.includes('REMOTE'));
    assert.equal(final.snapshot.nodes.filter(node => node.label === 'Obrada dijamanata').length, 1);
  } finally { await db.close(); }
});

test('two distinct signed Need/Worker reviews fulfill the same EXTEND_MODE once, with atomic receipt and replay', async () => {
  const { singlePassCapturePlanV2 } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
  for (const purpose of ['NEED_SERVICE', 'WORKER_CAPABILITY']) {
    const db = await fixture();
    try {
      await db.exec(`CREATE SCHEMA extensions;
        CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT sha256(convert_to($1,'UTF8'))$$;
        CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT sha256($1)$$;
        CREATE FUNCTION private.closure_assert_open(uuid) RETURNS void LANGUAGE sql AS $$SELECT null::void$$;
        CREATE TABLE private.worker_ai_reviews(id uuid PRIMARY KEY,account_id uuid,base_hash text,envelope jsonb,
          expires_at timestamptz,created_at timestamptz DEFAULT now()-interval '1 minute');
        CREATE TABLE private.worker_ai_saves(review_id uuid PRIMARY KEY,account_id uuid,client_request_id uuid,created_at timestamptz,receipt jsonb);
        CREATE TABLE private.ai_task_reviews(id uuid PRIMARY KEY,account_id uuid,policy_binding jsonb,envelope jsonb,
          expires_at timestamptz,created_at timestamptz DEFAULT now()-interval '1 minute');
        CREATE TABLE private.ai_task_review_commands(review_id uuid PRIMARY KEY,account_id uuid,client_request_id uuid,state text,created_at timestamptz);
        CREATE TABLE private.work_taxonomy_review_batches_v1(owner_account_id uuid,request_key uuid,purpose text,
          source_review_id uuid,review_digest text,plans_digest text,plans jsonb,catalog_version bigint,result jsonb,
          PRIMARY KEY(owner_account_id,request_key));`);
      for (const name of ['taxonomy_handoff_valid_v1', 'taxonomy_need_review_facts_v2', 'taxonomy_service_path_witness_v2', 'taxonomy_commit_signed_capture_v2'])
        await db.exec(current(name));
      const service = 'Molerski radovi', initial = await snapshot(db);
      const create = singlePassCapturePlanV2({ envelope: initial, purpose, expectedItems: [{ service, mode: 'ON_SITE' }], decisions: [decision(service)] });
      const categoryId = (await apply(db, create)).items[0].categoryId, before = await snapshot(db);
      const d = { service, mode: 'REMOTE', action: 'EXTEND_MODE', categoryId, parentId: '', path: [], ambiguityPrompt: '' };
      const capture = singlePassCapturePlanV2({ envelope: before, purpose, expectedItems: [{ service, mode: 'REMOTE' }], decisions: [d] });
      const plans = capture.proposals.map(p => ({ ...p, handoff: { required: false } }));
      const commit = async (n, owner = id(100 + n)) => (await db.query(
        'SELECT private.taxonomy_commit_signed_capture_v2($1,$2,$3,$4) value', [owner, id(300 + n), purpose, id(200 + n)],
      )).rows[0].value;
      for (const n of [1, 2]) {
        const owner = id(100 + n), reviewId = id(200 + n), request = id(300 + n), profileId = id(400 + n);
        const doc = { reviewId, accountId: owner, profileId, canAccept: true, classificationState: 'READY',
          classificationCatalogSchema: 'CATALOG_TREE_V2', classificationCatalogVersion: before.snapshot.version,
          classificationCatalogFingerprint: before.catalogFingerprint, classificationCandidates: plans,
          reviewedServiceModes: [{ service, mode: 'REMOTE' }], ...(purpose === 'WORKER_CAPABILITY'
            ? { profile: { skills: [service] } }
            : { publicProjection: [{ key: 'need.category', value: service, status: 'CONFIRMED' },
              { key: 'need.handoff', value: { required: false }, status: 'CONFIRMED' }], location: { geography: { mode: 'REMOTE' } } }) };
        const signExpression = purpose === 'WORKER_CAPABILITY' ? "$1::jsonb||jsonb_build_object('baseHash','base')"
          : "jsonb_build_object('envelope',$1::jsonb,'policy','{}'::jsonb)";
        const signed = (await db.query(`SELECT $1::jsonb||jsonb_build_object('displayedContentDigest',
          encode(extensions.digest((${signExpression})::text,'sha256'),'hex')) value`, [JSON.stringify(doc)])).rows[0].value;
        if (purpose === 'WORKER_CAPABILITY') {
          await db.query("INSERT INTO private.worker_ai_reviews(id,account_id,base_hash,envelope,expires_at) VALUES($1,$2,'base',$3,now()+interval '1 hour')",
            [reviewId, owner, signed]);
          await assert.rejects(commit(n), /CATALOG_V2_REVIEW_NOT_BOUND/);
          await db.query('INSERT INTO private.worker_ai_saves VALUES($1,$2,$3,now(),$4)', [reviewId, owner, request,
            { saved: true, authoritative: true, accountId: owner, reviewId, profileId, profileStatus: 'DRAFT' }]);
        } else {
          await db.query("INSERT INTO private.ai_task_reviews(id,account_id,policy_binding,envelope,expires_at) VALUES($1,$2,'{}',$3,now()+interval '1 hour')",
            [reviewId, owner, signed]);
          await assert.rejects(commit(n), /CATALOG_V2_REVIEW_NOT_BOUND/);
          await db.query("INSERT INTO private.ai_task_review_commands VALUES($1,$2,$3,'ACCEPTED',now())", [reviewId, owner, request]);
        }
        await assert.rejects(commit(n, id(999)), /CATALOG_V2_REVIEW_NOT_BOUND/);
        const table = purpose === 'WORKER_CAPABILITY' ? 'worker_ai_reviews' : 'ai_task_reviews';
        await db.query(`UPDATE private.${table} SET envelope=jsonb_set(envelope,'{classificationCandidates,0,categoryId}',to_jsonb($1::text)) WHERE id=$2`, [rootId, reviewId]);
        await assert.rejects(commit(n), /CATALOG_V2_REVIEW_NOT_BOUND/);
        await db.query(`UPDATE private.${table} SET envelope=$1 WHERE id=$2`, [signed, reviewId]);
      }
      const first = await commit(1), fulfilled = await snapshot(db);
      assert.equal(first.extendedCount, 1);
      assert.equal(fulfilled.snapshot.version, before.snapshot.version + 1);
      const auditCount = async () => (await db.query('SELECT count(*)::int n FROM private.work_taxonomy_audit')).rows[0].n;
      const beforeFailure = await auditCount();
      await db.exec(`ALTER TABLE private.work_taxonomy_review_batches_v1 ADD CONSTRAINT fixture_receipt_abort CHECK(owner_account_id<>'${id(102)}'::uuid)`);
      await assert.rejects(commit(2), /fixture_receipt_abort/, 'a fulfilled extension still must commit its signed receipt atomically');
      assert.equal(await auditCount(), beforeFailure, 'failed receipt rolls back the reuse audit');
      assert.deepEqual(await snapshot(db), fulfilled);
      await db.exec('ALTER TABLE private.work_taxonomy_review_batches_v1 DROP CONSTRAINT fixture_receipt_abort');
      const second = await commit(2);
      assert.equal(second.extendedCount, 0);
      assert.equal(second.createdCount, 0);
      assert.equal(second.items[0].categoryId, categoryId);
      assert.equal(second.capabilityAuthority, 'NONE');
      assert.equal(second.requiresBinding, true);
      assert.deepEqual(await snapshot(db), fulfilled, 'no catalog version or fingerprint churn for the completed operation');
      assert.equal((await db.query("SELECT count(*)::int n FROM private.work_taxonomy_category_modes WHERE category_id=$1 AND execution_scope='REMOTE'", [categoryId])).rows[0].n, 1);
      assert.deepEqual((await db.query('SELECT plans FROM private.work_taxonomy_review_batches_v1 WHERE owner_account_id=$1', [id(102)])).rows[0].plans, plans,
        'signed EXTEND_MODE intent is preserved without rewriting the review');
      const afterSecond = await auditCount();
      assert.deepEqual(await commit(2), second);
      assert.equal(await auditCount(), afterSecond, 'request replay never repeats writes');
      const currentCapture = singlePassCapturePlanV2({ envelope: fulfilled, purpose, expectedItems: [{ service, mode: 'REMOTE' }], decisions: [d] });
      assert.ok(currentCapture, 'current Edge admission accepts the exact fulfilled identity and mode');
      if (purpose === 'WORKER_CAPABILITY') {
        const mixed = singlePassCapturePlanV2({ envelope: fulfilled, purpose,
          expectedItems: [{ service, mode: 'REMOTE' }, { service: 'Pletenje korpi', mode: 'ON_SITE' }],
          decisions: [d, decision('Pletenje korpi')] });
        const result = await apply(db, mixed);
        assert.equal(result.createdCount, 1);
        assert.equal(result.extendedCount, 0);
        assert.equal(result.catalogVersion, fulfilled.snapshot.version + 1, 'a mixed batch versions only its actual new work');
      }
      const badId = structuredClone(currentCapture); badId.proposals[0].categoryId = rootId;
      await assert.rejects(apply(db, badId), /CATALOG_V2_SERVICE_MODE_INVALID/);
      await db.query("DELETE FROM private.work_taxonomy_category_modes WHERE category_id=$1 AND execution_scope='REMOTE'", [categoryId]);
      const missingMode = structuredClone(currentCapture); missingMode.proposals[0].action = 'REUSE_EXISTING';
      await assert.rejects(apply(db, missingMode), /CATALOG_V2_SERVICE_MODE_INVALID/);
    } finally { await db.close(); }
  }
});
