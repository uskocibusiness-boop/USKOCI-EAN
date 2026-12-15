const test = require('node:test');
const assert = require('node:assert/strict');

test('compact tree hierarchy and model supplied identity remain bound to the catalog', async () => {
  const {
    formatFullCatalogHierarchy,
    indexFullCatalog,
    buildFullTreeTaxonomyProposals,
    buildWorkerFullTreeTaxonomyProposals,
    taskTaxonomyMode,
  } = await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const { singlePassTaxonomyInstruction, singlePassCapturePlan } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');

  const sampleNodes = [
    { categoryId: 'root-craft', parentId: null, label: 'Zanatske usluge', isLeaf: false, modes: ['ON_SITE'], aliases: [] },
    { categoryId: 'cat-lawn', parentId: 'root-craft', label: 'Košenje trave', isLeaf: true, modes: ['ON_SITE'], aliases: ['kosenje dvorista', 'kosenje'] },
    { categoryId: 'cat-paint', parentId: 'root-craft', label: 'Krečenje', isLeaf: true, modes: ['ON_SITE'], aliases: ['krecenje stana', 'moleraj'] },
    { categoryId: 'root-digital', parentId: null, label: 'Digitalne usluge', isLeaf: false, modes: ['REMOTE'], aliases: [] },
    { categoryId: 'cat-translate', parentId: 'root-digital', label: 'Prevođenje', isLeaf: true, modes: ['REMOTE'], aliases: ['prevod tekstova'] },
  ];

  const catalog = indexFullCatalog(42, 'sha-test-catalog', sampleNodes, true);

  // 1. Verify compact formatted hierarchy
  const formatted = formatFullCatalogHierarchy(catalog);
  assert.ok(formatted.includes('[root-craft ON_SITE] Zanatske usluge'));
  assert.ok(formatted.includes('  [cat-lawn LEAF ON_SITE] Košenje trave ~ kosenje dvorista, kosenje'));
  assert.ok(formatted.includes('  [cat-paint LEAF ON_SITE] Krečenje ~ krecenje stana, moleraj'));
  assert.ok(formatted.includes('[root-digital REMOTE] Digitalne usluge'));
  assert.ok(formatted.includes('  [cat-translate LEAF REMOTE] Prevođenje ~ prevod tekstova'));

  // 2. Verify instruction text includes the compact hierarchy
  const instruction = singlePassTaxonomyInstruction(catalog, 'NEED_SERVICE');
  assert.ok(instruction.includes('[cat-lawn LEAF ON_SITE] Košenje trave'));

  // 3. A model decision may reuse an alias, but the server does not infer the
  // identity from the alias when the model omitted taxonomyDecisions.
  const effCategory = 'kosenje dvorista';
  const effGeo = { mode: 'STATIONARY' };
  const effMode = taskTaxonomyMode(effGeo);
  assert.equal(effMode, 'ON_SITE');

  const matchingLeaf = sampleNodes[1];
  assert.equal(matchingLeaf.categoryId, 'cat-lawn');

  const effectiveDecisions = [{
    service: effCategory.trim(),
    mode: effMode,
    action: matchingLeaf.modes.includes(effMode) ? 'REUSE_EXISTING' : 'EXTEND_MODE',
    categoryId: matchingLeaf.categoryId,
    parentId: '',
    proposedPath: [],
    ambiguityPrompt: '',
    reason: `Zadržana potvrđena kategorija „${effCategory.trim()}“ iz prethodnog koraka razgovora.`,
  }];

  const builtTaxonomy = await buildFullTreeTaxonomyProposals({
    suppliedCatalog: catalog,
    suppliedDecisions: effectiveDecisions,
    items: [{ service: effCategory, mode: effMode }],
    conversationId: 'c1234567-0000-0000-0000-000000000001',
    draftRevision: 3,
  });

  assert.ok(builtTaxonomy);
  assert.equal(builtTaxonomy.proposals.length, 1);
  assert.equal(builtTaxonomy.proposals[0].categoryId, 'cat-lawn');
  assert.equal(builtTaxonomy.proposals[0].action, 'REUSE_EXISTING');

  const plan = singlePassCapturePlan(builtTaxonomy, catalog);
  assert.ok(plan);
  assert.equal(plan.catalogVersion, 42);
  assert.equal(plan.proposals.length, 1);
  assert.equal(plan.anchors.length, 2); // cat-lawn and root-craft

  // 4. Verify worker interview preserved identities when needsWorkerTree is false
  const workerBuilt = await buildWorkerFullTreeTaxonomyProposals({
    skills: ['Košenje trave', 'Krečenje'],
    messages: [],
    serviceModeContext: {
      savedServices: [
        { service: 'Košenje trave', mode: 'ON_SITE', categoryId: 'cat-lawn' },
        { service: 'Krečenje', mode: 'ON_SITE', categoryId: 'cat-paint' },
      ],
      draftServices: [],
      unresolvedServices: [],
    },
    conversationId: 'c1234567-0000-0000-0000-000000000002',
    draftRevision: 5,
    suppliedCatalog: catalog,
    suppliedDecisions: [], // Empty decisions because tree was bypassed!
  });

  assert.ok(workerBuilt);
  assert.equal(workerBuilt.proposals.length, 2);
  assert.equal(workerBuilt.proposals[0].categoryId, 'cat-lawn');
  assert.equal(workerBuilt.proposals[1].categoryId, 'cat-paint');

  const workerPlan = singlePassCapturePlan(workerBuilt, catalog);
  assert.ok(workerPlan);
  assert.equal(workerPlan.proposals.length, 2);
  assert.equal(workerPlan.anchors.length, 3); // cat-lawn, cat-paint, root-craft
});

test('specific language lessons keep distinct service identities through need and worker taxonomy proposals', async () => {
  const { indexFullCatalog, buildFullTreeTaxonomyProposals, buildWorkerFullTreeTaxonomyProposals } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const { singlePassTaxonomyInstruction } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const family = '00000000-0000-4000-8000-000000000802';
  const english = '00000000-0000-4000-8000-000000000803';
  const french = '00000000-0000-4000-8000-000000000804';
  const familyOnly = indexFullCatalog(12, 'catalog-before', [
    { categoryId: family, parentId: null, label: 'Časovi stranih jezika', isLeaf: true, modes: ['REMOTE'], aliases: [] },
  ], true);
  const needInstruction = singlePassTaxonomyInstruction(familyOnly, 'NEED_SERVICE');
  const workerInstruction = singlePassTaxonomyInstruction(familyOnly, 'WORKER_CAPABILITY');
  for (const instruction of [needInstruction, workerInstruction]) {
    assert.match(instruction, /Keep separate competencies even within the same profession/);
    assert.match(instruction, /equivalent synonyms may reuse the same specific leaf/);
    assert.match(instruction, /CREATE_CHILD with the concrete reusable service/);
  }
  const chinese = 'Časovi kineskog jezika';
  const newNeed = await buildFullTreeTaxonomyProposals({
    suppliedCatalog: familyOnly,
    suppliedDecisions: [{ service: chinese, mode: 'REMOTE', action: 'CREATE_CHILD', categoryId: '', parentId: family,
      proposedPath: [chinese], ambiguityPrompt: '', reason: 'Kineski jezik zahteva drugačiju nastavnu sposobnost.' }],
    items: [{ service: chinese, mode: 'REMOTE' }], conversationId: 'need-language', draftRevision: 1,
  });
  assert.equal(newNeed.proposals.length, 1);
  assert.equal(newNeed.proposals[0].parentId, family);
  assert.deepEqual(newNeed.proposals[0].proposedPath, [chinese]);

  const specific = indexFullCatalog(13, 'catalog-after', [
    { categoryId: family, parentId: null, label: 'Časovi stranih jezika', isLeaf: false, modes: ['REMOTE'], aliases: [] },
    { categoryId: english, parentId: family, label: 'Časovi engleskog jezika', isLeaf: true, modes: ['REMOTE'], aliases: [] },
    { categoryId: french, parentId: family, label: 'Časovi francuskog jezika', isLeaf: true, modes: ['REMOTE'], aliases: [] },
  ], true);
  const worker = await buildWorkerFullTreeTaxonomyProposals({
    skills: ['Časovi engleskog jezika', 'Časovi francuskog jezika'], messages: [],
    serviceModeContext: { savedServices: [
      { service: 'Časovi engleskog jezika', mode: 'REMOTE', categoryId: english },
      { service: 'Časovi francuskog jezika', mode: 'REMOTE', categoryId: french },
    ], draftServices: [], unresolvedServices: [] },
    conversationId: 'worker-languages', draftRevision: 2, suppliedCatalog: specific, suppliedDecisions: [],
  });
  assert.deepEqual(worker.proposals.map(p => p.categoryId), [english, french]);
  assert.ok(worker.proposals.every(p => p.categoryId !== family));
});

test('legacy Need builder retains Gemini identity and path labels despite different user wording', async () => {
  const { indexFullCatalog, buildFullTreeTaxonomyProposals } = await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const catalog = indexFullCatalog(7, 'snapshot', [
    { categoryId: 'root', parentId: null, label: 'Radovi', isLeaf: false, modes: [], aliases: [] },
    { categoryId: 'service', parentId: 'root', label: 'Krečenje', isLeaf: true, modes: ['ON_SITE'], aliases: [] },
  ], true);
  const base = { service: 'Molerski radovi', mode: 'ON_SITE', categoryId: 'service', parentId: '', proposedPath: [],
    ambiguityPrompt: '', reason: 'Gemini je izabrao postojeću uslugu za opisani posao.' };
  const reuse = await buildFullTreeTaxonomyProposals({ suppliedCatalog: catalog,
    suppliedDecisions: [{ ...base, action: 'REUSE_EXISTING' }], items: [{ service: 'Treba mi da okrečite dnevnu sobu', mode: 'ON_SITE' }] });
  assert.equal(reuse.proposals[0].categoryId, 'service');
  assert.equal(reuse.proposals[0].service, 'Treba mi da okrečite dnevnu sobu');
  const create = await buildFullTreeTaxonomyProposals({ suppliedCatalog: catalog,
    suppliedDecisions: [{ ...base, action: 'CREATE_CHILD', categoryId: '', parentId: 'service', proposedPath: ['Dekorativno farbanje zidova'] }],
    items: [{ service: 'Treba mi da okrečite dnevnu sobu', mode: 'ON_SITE' }] });
  assert.deepEqual(create.proposals[0].proposedPath, ['Dekorativno farbanje zidova']);
});

function fullCatalogFixture(version, label = 'Krečenje', stamp = 'a'.repeat(64)) {
  const rootId = '00000000-0000-4000-8000-000000000001';
  const serviceId = '00000000-0000-4000-8000-000000000002';
  return { ok: true, data: { schema: 'CATALOG_TREE_V2', catalogFingerprint: stamp,
    snapshot: { version, rootId, nodes: [
      { id: rootId, parentId: null, kind: 'ROOT', label: 'USKOČI', modes: [] },
      { id: serviceId, parentId: rootId, kind: 'SERVICE', label, modes: ['ON_SITE'] },
    ] } } };
}

// Explicit full-snapshot fallback retains its own TTL and cancellation tests.
// Production calls the conditional path, covered below with no override.
const fullSnapshot = (load, rpc, signal) => load(rpc, signal, {conditionalSnapshot:false});

test('full catalog RAM snapshot is immutable, reused and shares a single cold read', async () => {
  const { loadFullCatalogTree: loadSnapshot, invalidateCatalogCache, preparedCatalogEnvelope } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  let reads = 0;
  const rpc = async name => { assert.equal(name, 'rpc_taxonomy_fetch_snapshot_v1'); reads++; return fullCatalogFixture(1); };
  try {
    const [a, b] = await Promise.all([fullSnapshot(loadSnapshot, rpc), fullSnapshot(loadSnapshot, rpc)]);
    assert.equal(a, b);
    assert.equal(reads, 1);
    assert.equal(await fullSnapshot(loadSnapshot, rpc), a);
    assert.equal(reads, 1);
    assert.ok(Object.isFrozen(a.categories));
    assert.ok(Object.isFrozen(a.categories[1]));
    assert.ok(Object.isFrozen(a.categories[1].modes));
    assert.equal(preparedCatalogEnvelope(a).schema, 'CATALOG_TREE_V2');
    assert.throws(() => a.categories[1].modes.push('REMOTE'), TypeError);
  } finally { invalidateCatalogCache(); }
});

test('failed full catalog snapshot cannot fall back to retired paged query', async () => {
  const { loadFullCatalogTree: loadSnapshot, invalidateCatalogCache } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  try {
    for (const reply of [new Error('snapshot unavailable'), { catalogVersion: 4, catalogFingerprint: 'a'.repeat(32),
      count: 2, categories: [] }]) {
      invalidateCatalogCache();
      const calls = [];
      await assert.rejects(fullSnapshot(loadSnapshot, async name => {
        calls.push(name);
        if (reply instanceof Error) throw reply;
        return reply;
      }), reply instanceof Error ? /snapshot unavailable/ : /FULL_CATALOG_SNAPSHOT_INVALID/);
      assert.deepEqual(calls, ['rpc_taxonomy_fetch_snapshot_v1']);
    }
  } finally { invalidateCatalogCache(); }
});

test('verified V1 full snapshot remains available without paged query for older deployments', async () => {
  const { loadFullCatalogTree: loadSnapshot, invalidateCatalogCache } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  const calls = [];
  try {
    const catalog = await fullSnapshot(loadSnapshot, async name => {
      calls.push(name);
      return { catalogVersion: 4, catalogFingerprint: 'a'.repeat(32), count: 1,
        categories: [{ categoryId: 'legacy', parentId: null, label: 'Krečenje', isLeaf: true,
          modes: ['ON_SITE'], aliases: [] }] };
    });
    assert.equal(catalog.categories[0].label, 'Krečenje');
    assert.deepEqual(calls, ['rpc_taxonomy_fetch_snapshot_v1']);
  } finally { invalidateCatalogCache(); }
});

test('R06 frozen V1 catalog remains recoverable without a live legacy query', async () => {
  const { restorePreparedCatalog, preparedCatalogEnvelope } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const frozen = { catalogVersion: 1, catalogFingerprint: 'a'.repeat(32),
    categories: [{ categoryId: 'old-service', label: 'Lektura tekstova', parentId: null,
      isLeaf: true, aliases: [], modes: ['REMOTE'] }] };
  const restored = restorePreparedCatalog(frozen);
  assert.equal(restored.verifiedComplete, true);
  assert.deepEqual(preparedCatalogEnvelope(restored), frozen);
});

test('invalidated in-flight catalog cannot overwrite the newer snapshot or clear its pending load', async () => {
  const { loadFullCatalogTree: loadSnapshot, invalidateCatalogCache } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  let releaseOld, releaseNew, newReads = 0;
  const oldRpc = () => new Promise(resolve => { releaseOld = resolve; });
  const newRpc = () => { newReads++; return new Promise(resolve => { releaseNew = resolve; }); };
  try {
    const old = fullSnapshot(loadSnapshot, oldRpc);
    invalidateCatalogCache();
    const newer = fullSnapshot(loadSnapshot, newRpc);
    releaseOld(fullCatalogFixture(1));
    await new Promise(resolve => setImmediate(resolve));
    const third = fullSnapshot(loadSnapshot, newRpc);
    assert.equal(newReads, 1);
    releaseNew(fullCatalogFixture(2, 'Krečenje zidova'));
    const [a, b, c] = await Promise.all([old, newer, third]);
    assert.equal(a, b); assert.equal(b, c);
    assert.equal(c.catalogVersion, 2);
    assert.equal(c.categories[1].label, 'Krečenje zidova');
    assert.equal(await fullSnapshot(loadSnapshot, newRpc), c);
    assert.equal(newReads, 1);
  } finally { invalidateCatalogCache(); }
});

test('one cancelled catalog reader does not poison a second live reader', async () => {
  const { loadFullCatalogTree: loadSnapshot, invalidateCatalogCache } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  let release, reads = 0;
  const cancelled = new AbortController(), live = new AbortController();
  try {
    const first = fullSnapshot(loadSnapshot, () => new Promise(resolve => { release = resolve; }), cancelled.signal);
    const firstRejected = assert.rejects(first, /FULL_CATALOG_ABORTED/);
    const second = fullSnapshot(loadSnapshot, async () => { reads++; return fullCatalogFixture(3); }, live.signal);
    cancelled.abort();
    release(fullCatalogFixture(2));
    await firstRejected;
    assert.equal((await second).catalogVersion, 3);
    assert.equal(reads, 1);
  } finally { invalidateCatalogCache(); }
});


function conditionalCatalogFixture(contentStamp, snapshot = null) {
  return { schemaVersion: 'TAXONOMY_CATALOG_CONDITIONAL_SNAPSHOT_V1',
    contentStamp, notModified: snapshot === null, snapshot };
}

test('conditional catalog fetch sends full tree only when content changes, including label-only edits', async () => {
  const { loadFullCatalogTree, invalidateCatalogCache } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  const requests = [];
  let fullTransfers = 0, stamp = 'a'.repeat(64), snapshot = fullCatalogFixture(1, 'Krečenje', stamp).data;
  const rpc = async (name, args) => {
    assert.equal(name, 'rpc_taxonomy_fetch_snapshot_if_changed_v1');
    requests.push(args.p_known_content_stamp);
    if (args.p_known_content_stamp === stamp) return conditionalCatalogFixture(stamp);
    fullTransfers++;
    return conditionalCatalogFixture(stamp, snapshot);
  };
  try {
    const [a, b] = await Promise.all([loadFullCatalogTree(rpc),
      loadFullCatalogTree(rpc)]);
    assert.equal(a, b); assert.equal(fullTransfers, 1);
    assert.deepEqual(requests, [null]);
    assert.equal(await loadFullCatalogTree(rpc), a);
    assert.equal(fullTransfers, 1); assert.deepEqual(requests, [null, stamp]);
    stamp = 'b'.repeat(64);
    snapshot = fullCatalogFixture(1, 'Krečenje zidova', stamp).data;
    const changed = await loadFullCatalogTree(rpc);
    assert.notEqual(changed, a);
    assert.equal(changed.catalogVersion, a.catalogVersion);
    assert.notEqual(changed.catalogFingerprint, a.catalogFingerprint);
    assert.equal(fullTransfers, 2);
    assert.equal(changed.categories[1].label, 'Krečenje zidova');
  } finally { invalidateCatalogCache(); }
});

test('invalid conditional reply cannot reuse a typed V2 cache or start legacy paging', async () => {
  const { loadFullCatalogTree, invalidateCatalogCache } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  try {
    const old = await loadFullCatalogTree(async () => conditionalCatalogFixture('a'.repeat(64), fullCatalogFixture(1).data));
    const calls = [];
    const rpc = async name => {
      calls.push(name);
      return name === 'rpc_taxonomy_fetch_snapshot_if_changed_v1'
        ? conditionalCatalogFixture('b'.repeat(64)) : fullCatalogFixture(2);
    };
    await assert.rejects(loadFullCatalogTree(rpc), /FULL_CATALOG_TYPED_UNAVAILABLE/);
    assert.equal(old.catalogVersion, 1);
    assert.deepEqual(calls, ['rpc_taxonomy_fetch_snapshot_if_changed_v1']);
    await assert.rejects(loadFullCatalogTree(async name => name === 'rpc_taxonomy_fetch_snapshot_if_changed_v1'
      ? conditionalCatalogFixture('c'.repeat(64)) : { catalogVersion: 3, categories: [] }), /FULL_CATALOG_TYPED_UNAVAILABLE/);
  } finally { invalidateCatalogCache(); }
});

test('both handlers use automatic conditional refresh without a rollout flag', () => {
  const fs = require('node:fs'), path = require('node:path');
  for (const handler of ['uskoci-ai-interview','uskoci-worker-interview']) {
    const source = fs.readFileSync(path.join(__dirname,'../supabase/functions',handler,'index.ts'),'utf8');
    assert.match(source, /loadFullCatalogTree\(/);
    assert.doesNotMatch(source, /USKOCI_AI_CATALOG_CONDITIONAL_SNAPSHOT|conditionalSnapshot:\s*false/);
  }
});

test('conditional SQL candidate detects content changes without modifying the admission identity', async () => {
  const fs = require('node:fs'), path = require('node:path');
  const { PGlite } = require('@electric-sql/pglite');
  const candidate = fs.readFileSync(path.join(__dirname,'sql/ai_catalog_conditional_snapshot_20261201.candidate.sql'),'utf8');
  assert.match(candidate, /AI_CATALOG_CONDITIONAL_SNAPSHOT_SOURCE_ONLY/);
  const apply = candidate.slice(candidate.indexOf('BEGIN;\nCREATE OR REPLACE FUNCTION'));
  assert.ok(apply.startsWith('BEGIN;'));
  const db = new PGlite();
  try {
    await db.exec(`
      CREATE SCHEMA private; CREATE SCHEMA auth;
      CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
      CREATE TABLE private.work_taxonomy_control(singleton boolean PRIMARY KEY,catalog_version bigint);
      CREATE TABLE private.work_taxonomy_categories(id uuid PRIMARY KEY,canonical_key text,label text,parent_id uuid,state text,catalog_version bigint);
      CREATE TABLE private.work_taxonomy_category_modes(category_id uuid,execution_scope text);
      CREATE TABLE private.work_taxonomy_aliases(category_id uuid,locale text,normalized_key text,label text);
      CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $jwt$
        SELECT coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb
      $jwt$;
      INSERT INTO private.work_taxonomy_control VALUES (true,17);
      INSERT INTO private.work_taxonomy_categories VALUES ('00000000-0000-4000-8000-000000000001','krecenje','Krečenje',NULL,'ESTABLISHED',17);
      INSERT INTO private.work_taxonomy_category_modes VALUES ('00000000-0000-4000-8000-000000000001','ON_SITE');
      INSERT INTO private.work_taxonomy_aliases VALUES ('00000000-0000-4000-8000-000000000001','sr','moleraj','Moleraj');
      CREATE FUNCTION public.rpc_taxonomy_fetch_snapshot_v1(p_generation integer DEFAULT 1) RETURNS jsonb LANGUAGE sql STABLE AS $snap$
        SELECT jsonb_build_object('catalogVersion',catalog_version,'catalogFingerprint',repeat('a',32),
          'count',1,'categories',jsonb_build_array(jsonb_build_object('label',(SELECT label FROM private.work_taxonomy_categories LIMIT 1))))
        FROM private.work_taxonomy_control WHERE singleton
      $snap$;
    `);
    await db.exec(apply);
    await db.query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({role:'service_role'})]);
    const read = async known => (await db.query('select public.rpc_taxonomy_fetch_snapshot_if_changed_v1($1) as result',[known])).rows[0].result;
    const cold = await read(null);
    assert.match(cold.contentStamp,/^[0-9a-f]{64}$/); assert.equal(cold.notModified,false);
    const same = await read(cold.contentStamp);
    assert.deepEqual(same,{schemaVersion:'TAXONOMY_CATALOG_CONDITIONAL_SNAPSHOT_V1',contentStamp:cold.contentStamp,notModified:true,snapshot:null});
    await db.exec("update private.work_taxonomy_categories set label='Krečenje zidova'");
    const label = await read(cold.contentStamp);
    assert.notEqual(label.contentStamp,cold.contentStamp);
    assert.equal(label.snapshot.catalogVersion,cold.snapshot.catalogVersion);
    assert.equal(label.snapshot.catalogFingerprint,cold.snapshot.catalogFingerprint);
    await db.exec("update private.work_taxonomy_aliases set label='MOLERAJ'");
    const alias = await read(label.contentStamp);
    assert.notEqual(alias.contentStamp,label.contentStamp);
    await db.exec("insert into private.work_taxonomy_category_modes values ('00000000-0000-4000-8000-000000000001','REMOTE')");
    const mode = await read(alias.contentStamp);
    assert.notEqual(mode.contentStamp,alias.contentStamp);
    await db.exec("update private.work_taxonomy_control set catalog_version=18");
    const version = await read(mode.contentStamp);
    assert.equal(version.snapshot.catalogVersion,18);
    assert.notEqual(version.contentStamp,mode.contentStamp);
    await assert.rejects(read('bad'),/TAXONOMY_CONDITIONAL_SNAPSHOT_INVALID/);
    // The unchanged path must not even invoke the full snapshot function.
    await db.exec(`CREATE OR REPLACE FUNCTION public.rpc_taxonomy_fetch_snapshot_v1(p_generation integer DEFAULT 1)
      RETURNS jsonb LANGUAGE plpgsql STABLE AS $snap$ BEGIN RAISE EXCEPTION 'FULL_SNAPSHOT_CALLED'; END; $snap$;`);
    assert.equal((await read(version.contentStamp)).notModified,true);
    await assert.rejects(read(null),/FULL_SNAPSHOT_CALLED/);
    const grants = (await db.query("select has_function_privilege('service_role','public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)','execute') as service, has_function_privilege('anon','public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)','execute') as anon, has_function_privilege('authenticated','public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)','execute') as authenticated")).rows[0];
    assert.deepEqual(grants,{service:true,anon:false,authenticated:false});
    await db.query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({role:'authenticated'})]);
    await assert.rejects(read(version.contentStamp),/TAXONOMY_CONDITIONAL_SNAPSHOT_DENIED/);
  } finally { await db.close(); }
});

test('NEED reminder reuses an accepted identity only while its owned scope is current', async () => {
  const { needClassificationReminder } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const { indexFullCatalog } = await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const node = { categoryId:'00000000-0000-4000-8000-000000000001', label:'Krečenje', parentId:null,
    isLeaf:true, aliases:[], modes:['ON_SITE','REMOTE'] };
  const catalog = indexFullCatalog(1,'a'.repeat(32),[node],true);
  const prior={current:true,decisions:[{mode:'ON_SITE'},{mode:'REMOTE'}]};
  for (const mode of ['ON_SITE','REMOTE','BOTH']) {
    const prompt = needClassificationReminder('Krečenje',mode,catalog,true,prior);
    assert.match(prompt,/taxonomyDecisions=\[\]/);
    assert.match(prompt,/Sama promena cene, termina, mesta ili broja ljudi nije nova klasifikacija/);
    assert.match(prompt,/stvarnu promenu posla, obima, načina ili predaje/);
    assert.doesNotMatch(needClassificationReminder('Krečenje',mode,catalog,false,prior),/taxonomyDecisions=\[\]/);
    assert.doesNotMatch(needClassificationReminder('Krečenje',mode,catalog),/taxonomyDecisions=\[\]/);
  }
  assert.equal(needClassificationReminder('Krečenje','UNKNOWN',catalog),'');
  assert.doesNotMatch(needClassificationReminder('Krečenje','ON_SITE',catalog,true,{...prior,current:false}),/taxonomyDecisions=\[\]/);
});
