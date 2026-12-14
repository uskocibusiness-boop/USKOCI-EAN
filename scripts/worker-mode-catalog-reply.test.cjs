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
  assert.doesNotMatch(source,/WORKER_MODE_REPLY/);
  assert.match(source,/Promena načina rada ili predaje nije potvrđena/);
  assert.match(source,/assistantMessage:catalogCaptureFailureReply\(independentReply\)/);
});
