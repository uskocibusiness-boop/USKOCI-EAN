const test = require('node:test');
const assert = require('node:assert/strict');

test('compact tree hierarchy formatting and smart bypass synthesis', async () => {
  const {
    formatFullCatalogHierarchy,
    indexFullCatalog,
    buildFullTreeTaxonomyProposals,
    buildWorkerFullTreeTaxonomyProposals,
    taskTaxonomyMode,
  } = await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const { singlePassTaxonomyInstruction, singlePassCapturePlan, needCatalogIdentity } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');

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

  // 3. Verify synthesis of effectiveDecisions when tree is bypassed on follow-up turn
  const effCategory = 'kosenje dvorista';
  const effGeo = { mode: 'STATIONARY' };
  const effMode = taskTaxonomyMode(effGeo);
  assert.equal(effMode, 'ON_SITE');

  const { leaf: matchingLeaf, ambiguous } = needCatalogIdentity(catalog, effCategory);
  assert.equal(ambiguous, false);
  assert.equal(needCatalogIdentity(catalog, 'kosenje trave').leaf, null, 'unregistered lossy spelling is not an exact alias');
  const collision = indexFullCatalog(42, 'sha-test-catalog', [...sampleNodes,
    { categoryId: 'cat-other', parentId: null, label: 'Druga usluga', isLeaf: true, modes: ['REMOTE'], aliases: [effCategory] }], true);
  assert.deepEqual(needCatalogIdentity(collision, effCategory), { leaf: null, ambiguous: true });

  assert.ok(matchingLeaf, 'Matching leaf must be found');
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
    assert.match(instruction, /Teaching English and teaching French are separate competencies/);
    assert.match(instruction, /Translation and proofreading are different competencies/);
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

function fullCatalogFixture(version, label = 'Krečenje', alias = 'Moleraj') {
  return { ok: true, data: { catalogVersion: version, catalogFingerprint: 'a'.repeat(32), count: 2,
    categories: [
      { categoryId: 'root', parentId: null, label: 'Zanat', isLeaf: false, modes: ['ON_SITE'], aliases: [] },
      { categoryId: 'leaf', parentId: 'root', label, isLeaf: true, modes: ['ON_SITE'], aliases: [alias] },
    ] } };
}

test('full catalog RAM snapshot is immutable, reused and shares a single cold read', async () => {
  const { loadFullCatalogTree, invalidateCatalogCache, formatFullCatalogHierarchy } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  let reads = 0;
  const rpc = async name => { assert.equal(name, 'rpc_taxonomy_fetch_snapshot_v1'); reads++; return fullCatalogFixture(1); };
  try {
    const [a, b] = await Promise.all([loadFullCatalogTree(rpc), loadFullCatalogTree(rpc)]);
    assert.equal(a, b);
    assert.equal(reads, 1);
    assert.equal(await loadFullCatalogTree(rpc), a);
    assert.equal(reads, 1);
    assert.ok(Object.isFrozen(a.categories));
    assert.ok(Object.isFrozen(a.categories[1]));
    assert.ok(Object.isFrozen(a.categories[1].aliases));
    assert.equal(formatFullCatalogHierarchy(a), formatFullCatalogHierarchy({ verifiedComplete: true, categories: a.categories }));
    assert.throws(() => a.categories[1].aliases.push('invalid'), TypeError);
  } finally { invalidateCatalogCache(); }
});

test('invalidated in-flight catalog cannot overwrite the newer snapshot or clear its pending load', async () => {
  const { loadFullCatalogTree, invalidateCatalogCache, formatFullCatalogHierarchy } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  let releaseOld, releaseNew, newReads = 0;
  const oldRpc = () => new Promise(resolve => { releaseOld = resolve; });
  const newRpc = () => { newReads++; return new Promise(resolve => { releaseNew = resolve; }); };
  try {
    const old = loadFullCatalogTree(oldRpc);
    invalidateCatalogCache();
    const newer = loadFullCatalogTree(newRpc);
    releaseOld(fullCatalogFixture(1));
    await new Promise(resolve => setImmediate(resolve));
    const third = loadFullCatalogTree(newRpc);
    assert.equal(newReads, 1);
    releaseNew(fullCatalogFixture(2, 'Krečenje zidova', 'Molerisanje'));
    const [a, b, c] = await Promise.all([old, newer, third]);
    assert.equal(a, b); assert.equal(b, c);
    assert.equal(c.catalogVersion, 2);
    assert.match(formatFullCatalogHierarchy(c), /Molerisanje/);
    assert.equal(await loadFullCatalogTree(newRpc), c);
    assert.equal(newReads, 1);
  } finally { invalidateCatalogCache(); }
});

test('one cancelled catalog reader does not poison a second live reader', async () => {
  const { loadFullCatalogTree, invalidateCatalogCache } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  let release, reads = 0;
  const cancelled = new AbortController(), live = new AbortController();
  try {
    const first = loadFullCatalogTree(() => new Promise(resolve => { release = resolve; }), cancelled.signal);
    const firstRejected = assert.rejects(first, /FULL_CATALOG_ABORTED/);
    const second = loadFullCatalogTree(async () => { reads++; return fullCatalogFixture(3); }, live.signal);
    cancelled.abort();
    release(fullCatalogFixture(2));
    await firstRejected;
    assert.equal((await second).catalogVersion, 3);
    assert.equal(reads, 1);
  } finally { invalidateCatalogCache(); }
});

const conditionalCatalogOptions = { conditionalSnapshot: true };
function conditionalCatalogFixture(contentStamp, snapshot = null) {
  return { schemaVersion: 'TAXONOMY_CATALOG_CONDITIONAL_SNAPSHOT_V1',
    contentStamp, notModified: snapshot === null, snapshot };
}

test('conditional catalog fetch sends full tree only when content changes, including label-only edits', async () => {
  const { loadFullCatalogTree, invalidateCatalogCache, formatFullCatalogHierarchy } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  const requests = [];
  let fullTransfers = 0, stamp = 'a'.repeat(64), snapshot = fullCatalogFixture(1).data;
  const rpc = async (name, args) => {
    assert.equal(name, 'rpc_taxonomy_fetch_snapshot_if_changed_v1');
    requests.push(args.p_known_content_stamp);
    if (args.p_known_content_stamp === stamp) return conditionalCatalogFixture(stamp);
    fullTransfers++;
    return conditionalCatalogFixture(stamp, snapshot);
  };
  try {
    const [a, b] = await Promise.all([loadFullCatalogTree(rpc, undefined, conditionalCatalogOptions),
      loadFullCatalogTree(rpc, undefined, conditionalCatalogOptions)]);
    assert.equal(a, b); assert.equal(fullTransfers, 1);
    assert.deepEqual(requests, [null]);
    assert.equal(await loadFullCatalogTree(rpc, undefined, conditionalCatalogOptions), a);
    assert.equal(fullTransfers, 1); assert.deepEqual(requests, [null, stamp]);
    stamp = 'b'.repeat(64);
    snapshot = fullCatalogFixture(1, 'Krečenje zidova', 'Molerisanje').data;
    const changed = await loadFullCatalogTree(rpc, undefined, conditionalCatalogOptions);
    assert.notEqual(changed, a);
    assert.equal(changed.catalogVersion, a.catalogVersion);
    assert.equal(changed.catalogFingerprint, a.catalogFingerprint);
    assert.equal(fullTransfers, 2);
    assert.match(formatFullCatalogHierarchy(changed), /Molerisanje/);
  } finally { invalidateCatalogCache(); }
});

test('invalid conditional reply never authorizes old RAM contents; uses fresh verified fallback', async () => {
  const { loadFullCatalogTree, invalidateCatalogCache } =
    await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  invalidateCatalogCache();
  try {
    const old = await loadFullCatalogTree(async () => conditionalCatalogFixture('a'.repeat(64), fullCatalogFixture(1).data),
      undefined, conditionalCatalogOptions);
    const calls = [];
    const rpc = async name => {
      calls.push(name);
      return name === 'rpc_taxonomy_fetch_snapshot_if_changed_v1'
        ? conditionalCatalogFixture('b'.repeat(64)) : fullCatalogFixture(2);
    };
    const fresh = await loadFullCatalogTree(rpc, undefined, conditionalCatalogOptions);
    assert.notEqual(fresh, old); assert.equal(fresh.catalogVersion, 2);
    assert.deepEqual(calls, ['rpc_taxonomy_fetch_snapshot_if_changed_v1', 'rpc_taxonomy_fetch_snapshot_v1']);
  } finally { invalidateCatalogCache(); }
});

test('conditional refresh is opt-in in both handlers; legacy requests retain existing warm-cache path', () => {
  const fs = require('node:fs'), path = require('node:path');
  for (const handler of ['uskoci-ai-interview','uskoci-worker-interview']) {
    const source = fs.readFileSync(path.join(__dirname,'../supabase/functions',handler,'index.ts'),'utf8');
    assert.match(source, /conditionalSnapshot: Deno\.env\.get\('USKOCI_AI_CATALOG_CONDITIONAL_SNAPSHOT'\) === 'true'/);
  }
});
