'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

test('Worker does not pay for a mode reply replaced by a simultaneous catalog refusal', async () => {
  const { buildWorkerFullTreeTaxonomyProposals } = await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const { singlePassCapturePlan, catalogCaptureFailureReply } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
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
  const invalidModeService = 'Lektura', collisionService = 'Dekorativni radovi';
  const built = await buildWorkerFullTreeTaxonomyProposals({
    skills: [invalidModeService, collisionService], suppliedCatalog: catalog,
    serviceModeContext: { savedServices: [], draftServices: [], unresolvedServices: [invalidModeService, collisionService] },
    serviceModeChangesJson: JSON.stringify([
      { service: invalidModeService, modes: ['ON_SITE'] },
      { service: invalidModeService, modes: ['REMOTE'] },
      { service: collisionService, modes: ['ON_SITE'] },
    ]),
    suppliedDecisions: [{ service: collisionService, mode: 'ON_SITE', action: 'CREATE_NEW_BRANCH', categoryId: '', parentId: root,
      path: [{ kind: 'SERVICE', label: 'Krečenje', modes: ['ON_SITE'] }], ambiguityPrompt: '' }],
  });
  assert.equal(built.failures.find(f => f.code === 'WORKER_MODE_REQUEST_INVALID')?.service, invalidModeService);
  let catalogCaptureIssue = null;
  assert.equal(singlePassCapturePlan(built, catalog, code => { catalogCaptureIssue = code; }), null);
  assert.equal(catalogCaptureIssue, 'EXISTING_CATALOG_LABEL_REQUIRES_ID');
  assert.match(catalogCaptureFailureReply('Promena načina rada nije potvrđena.'), /Promena načina rada nije potvrđena\..*nije moguće potvrditi/);

  const source = fs.readFileSync(path.join(__dirname, '../supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  assert.ok(source.indexOf('const taxonomyPlan = singlePassCapturePlan') < source.indexOf('const modeReply='),
    'the catalog refusal must be known before deciding whether to request mode wording');
  const condition = source.match(/const modeReply=([\s\S]*?)\? await measureAiPhase\('WORKER_MODE_REPLY'/);
  assert.ok(condition, 'the actual mode-reply decision is present');
  const requestModeReply = new Function('areaCheckFailed', 'catalogCaptureIssue', 'capacity', 'intentAllowsChanges', 'serviceChangesValid', 'output', `return Boolean(${condition[1]});`);
  const allow = { safety: 'ALLOW' };
  assert.equal(requestModeReply(false, null, null, true, true, allow), true, 'ordinary rejected mode still receives Gemini wording');
  assert.equal(requestModeReply(false, catalogCaptureIssue, null, true, true, allow), false, 'catalog status retains the local mode refusal without another inference');
  assert.equal(requestModeReply(false, null, { valid: false }, true, true, allow), false, 'invalid capacity replaces mode wording in this turn');
  assert.equal(requestModeReply(false, catalogCaptureIssue, null, true, false, allow), true, 'a rejected service edit cannot invoke the later catalog reply');
  assert.equal(requestModeReply(false, catalogCaptureIssue, null, false, true, allow), true, 'read-only intent cannot invoke the later catalog reply');
  assert.equal(requestModeReply(false, catalogCaptureIssue, null, true, true, { safety: 'REVIEW' }), true, 'safety hold cannot invoke the later catalog reply');
});
