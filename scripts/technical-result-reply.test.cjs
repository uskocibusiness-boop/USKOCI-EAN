'use strict';
// The D3 interview resolves known technical outcomes without another model call.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ROOT = path.resolve(__dirname, '..');
const { workerAreaFailureReply } = require('../supabase/functions/_shared/workerAreaAdmission.mjs');

test('no second paid technical or catalog prose pass remains in either handler', () => {
  for (const slug of ['ai','worker']) {
    const src = fs.readFileSync(path.join(ROOT,'supabase/functions/uskoci-'+slug+'-interview/index.ts'),'utf8');
    assert.doesNotMatch(src,/technicalResultReply|technicalReplyOperationId|WORKER_AREA_REPLY|WORKER_MODE_REPLY|NEED_INTENT_REPLY|WORKER_INTENT_REPLY/);
    assert.equal(src.match(/streamGeminiTask\(/g)?.length,1);
  }
});

test('real ambiguities stay distinct from missing places and outages', () => {
  const ambiguous = workerAreaFailureReply('WORKER_AREA_AMBIGUOUS','Kamenica');
  assert.match(ambiguous,/više mesta.*Kamenica.*Koju opštinu/);
  assert.doesNotMatch(ambiguous,/nije pronađeno/);
  assert.match(workerAreaFailureReply('WORKER_AREA_UNRESOLVED','Kamenica'),/Kamenica.*nije pronađeno/);
  assert.match(workerAreaFailureReply('WORKER_AREA_BOUNDARY_UNRESOLVED','Kamenica'),/Granice mesta.*Kamenica/);
  assert.match(workerAreaFailureReply('WORKER_AREA_INVALID','Kamenica'),/nije mogao da se proveri/);
  assert.match(workerAreaFailureReply('WORKER_AREA_UNAVAILABLE','Kamenica'),/trenutno nije dostupna/);
  for (const code of ['AMBIGUOUS','UNRESOLVED','BOUNDARY_UNRESOLVED','INVALID','UNAVAILABLE']) {
    assert.match(workerAreaFailureReply('WORKER_AREA_'+code,'Kamenica'), /područje rada nije promenjeno/i);
  }
});

test('typed catalog identity refusal uses no paid prose correction and preserves independent grounded questions', async () => {
  const { catalogCaptureFailureReply } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const status = 'Trenutno nije moguće potvrditi vrstu usluge.';
  assert.equal(catalogCaptureFailureReply(), status);
  assert.equal(catalogCaptureFailureReply('Koji iznos želite u dinarima?'), 'Koji iznos želite u dinarima? '+status);
  assert.equal(catalogCaptureFailureReply('Koju opštinu mislite?'), 'Koju opštinu mislite? '+status);
  const need = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  const worker = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  assert.doesNotMatch(need, /NEED_CATALOG_REPLY/);
  assert.doesNotMatch(worker, /WORKER_CATALOG_REPLY/);
  assert.ok(need.includes('assistantMessage: catalogCaptureFailureReply(independentReply)'));
  assert.ok(worker.includes('assistantMessage:catalogCaptureFailureReply(independentReply)'));
  assert.ok(need.includes('p_proposals: needCopyPersistenceProposals(needTurnPersistenceProposals(aiTurn), copyContract)'));
  assert.ok(worker.includes('p_output:completionOutput'));
});
