'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

test('Worker catalog refusal does not discard a paid area clarification', async () => {
  const { resolveWorkerAreas } = await import('../supabase/functions/_shared/workerAreaResolver.mjs');
  const { buildWorkerFullTreeTaxonomyProposals } = await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const { singlePassCapturePlan, catalogCaptureFailureReply } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const query = 'Nepoznato Mesto';
  let areaFailure;
  try {
    await resolveWorkerAreas([{ kind: 'CITY', countryCode: 'RS', query, radiusKm: null }],
      { token: 'fixture', requestJson: async () => ({ ok: true, data: [] }) });
  } catch (error) { areaFailure = error; }
  assert.equal(areaFailure?.message, 'WORKER_AREA_UNRESOLVED');
  assert.equal(areaFailure.place, query);

  const root = '00000000-0000-4000-8000-000000000001';
  const existing = '00000000-0000-4000-8000-000000000002';
  const catalogFingerprint = 'a'.repeat(64);
  const nodes = [
    { id: root, parentId: null, kind: 'ROOT', label: 'USKOČI', modes: [] },
    { id: existing, parentId: root, kind: 'SERVICE', label: 'Krečenje', modes: ['ON_SITE','REMOTE'] },
  ];
  const catalog = { verifiedComplete: true, catalogVersion: 1, catalogFingerprint,
    categories: nodes.map(n => ({ categoryId: n.id, parentId: n.parentId, kind: n.kind, label: n.label, modes: n.modes })),
    typedEnvelope: { schema: 'CATALOG_TREE_V2', snapshot: { version: 1, rootId: root, nodes }, catalogFingerprint } };
  const service = 'Dekorativni radovi';
  const built = await buildWorkerFullTreeTaxonomyProposals({ skills: [service], suppliedCatalog: catalog,
    serviceModeContext: { savedServices: [], draftServices: [], unresolvedServices: [service] },
    serviceModeChangesJson: JSON.stringify([{ service, modes: ['ON_SITE'] }]),
    suppliedDecisions: [{ service, mode: 'ON_SITE', action: 'CREATE_NEW_BRANCH', categoryId: '', parentId: root,
      path: [{ kind: 'SERVICE', label: 'Krečenje', modes: ['ON_SITE'] }], ambiguityPrompt: '' }] });
  let catalogCaptureIssue = null;
  assert.equal(singlePassCapturePlan(built, catalog, code => { catalogCaptureIssue = code; }), null);
  assert.equal(catalogCaptureIssue, 'EXISTING_CATALOG_LABEL_REQUIRES_ID');
  assert.match(catalogCaptureFailureReply('Koju opštinu mislite?'), /Koju opštinu mislite\?.*nije moguće potvrditi/);

  const source = fs.readFileSync(path.join(__dirname, '../supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  assert.ok(source.indexOf('const taxonomyPlan = singlePassCapturePlan') < source.indexOf("measureAiPhase('WORKER_AREA_REPLY'"),
    'the catalog refusal must be known before deciding whether to request area wording');
  const condition = source.match(/const informed=([\s\S]*?)\? await measureAiPhase\('WORKER_AREA_REPLY'/);
  assert.ok(condition, 'the actual area-reply decision is present');
  const requestAreaReply = new Function('areaFailure', 'catalogCaptureIssue', 'intentAllowsChanges', 'serviceChangesValid', 'output', 'capacity',
    `return Boolean(${condition[1]});`);
  const failure = { code: areaFailure.message }, output = { safety: 'CLARIFY' };
  assert.equal(requestAreaReply(failure, null, true, true, output, null), true,
    'ordinary area failure still receives Gemini wording');
  assert.equal(requestAreaReply(failure, catalogCaptureIssue, true, true, output, null), false,
    'the grounded area question and local catalog status replace a second inference');
  assert.equal(requestAreaReply(failure, catalogCaptureIssue, true, false, output, null), true,
    'a rejected service edit has no catalog reply to replace the area clarification');
  assert.equal(requestAreaReply(failure, catalogCaptureIssue, false, true, output, null), true,
    'a read-only intent has no catalog reply to replace the area clarification');
  assert.equal(requestAreaReply(failure, catalogCaptureIssue, true, true, { safety: 'BLOCK' }, null), true,
    'a safety hold cannot be treated as a catalog takeover');
  assert.equal(requestAreaReply(failure, null, true, true, output, { valid: false }), false,
    'invalid capacity will replace the area wording even without a catalog refusal');
});
