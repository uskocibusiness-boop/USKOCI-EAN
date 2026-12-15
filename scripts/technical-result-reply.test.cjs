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

test('MENI TREBA: every server check that replaces the reply names its result; the reply is replaced only while unchanged', () => {
  const src = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  for (const code of ['TASK_RELATION_DIFFERENT', 'TASK_RELATION_UNCLEAR', 'PRICE_CURRENCY_UNSUPPORTED', 'PRICE_NOT_STATED', 'PRICE_BASIS_UNSUPPORTED', 'REPEATED_SCHEDULE_UNSUPPORTED', 'PLACE_NOT_ACCEPTED'])
    assert.match(src, new RegExp(`'${code}'`), code);
  assert.match(src, /technicalResult: \{ code: 'SCHEDULE_CONFLICT'/);
  assert.match(src, /guardReply = aiTurn\.technicalResult \? aiTurn\.assistantMessage : null;/);
  assert.doesNotMatch(src,/NEED_CHECK_REPLY/);
  const intentCondition = src.match(/if \((aiTurn\.intentDecision\?\.replyClaimed[\s\S]*?)\) \{/);
  assert.ok(intentCondition, 'the exceptional unsafe-prose branch remains');
  const shouldCorrectLocally = new Function('aiTurn', 'catalogCaptureIssue', 'guardReply', `return Boolean(${intentCondition[1]});`);
  const turn = { technicalResult: { code: 'PRICE_NOT_STATED' }, assistantMessage: 'Proverite cenu.', safety: 'CLARIFY', intentAllowsChanges: true };
  const intentTurn = { ...turn, intentDecision: { replyClaimed: true, output: { assistantMessage: turn.assistantMessage } } };
  assert.equal(shouldCorrectLocally(intentTurn, null, null), true);
  assert.equal(shouldCorrectLocally(intentTurn, null, turn.assistantMessage), false,
    'the grounded technical response needs no paraphrase');
  assert.equal(shouldCorrectLocally(intentTurn, 'EXISTING_CATALOG_LABEL_REQUIRES_ID', null), false);
  assert.match(src, /Dopuna je zabeležena u nacrtu/);
  assert.match(src, /Razgovor ostaje otvoren/);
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

test('JA MOGU: correct a false Save claim only if no independent truthful status has replaced it', () => {
  const src = fs.readFileSync(path.join(ROOT,'supabase/functions/uskoci-worker-interview/index.ts'),'utf8');
  const start = src.indexOf('if (intentDecision.replyClaimed');
  const end = src.indexOf('const completionArgs=',start);
  assert.ok(start>=0 && end>start);
  const correct = new Function('intentDecision','intentAllowsChanges','completionOutput','output','catalogCaptureIssue',
    'areaCheckFailed','invalidModeRequest','capacity','catalogCaptureFailureReply',src.slice(start,end)+';return completionOutput;');
  const { catalogCaptureFailureReply } = require('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const decision = {replyClaimed:true, output:{assistantMessage:'Profil je sačuvan.'}};
  const turn = {assistantMessage:decision.output.assistantMessage,patch:{skills:['Časovi jezika']},safety:'ALLOW'};
  const refusal = 'EXISTING_CATALOG_LABEL_REQUIRES_ID';
  const run = (message,issue,area=false) => correct(decision,true,{...turn,assistantMessage:message},turn,issue,area,false,null,catalogCaptureFailureReply);
  const corrected = run(turn.assistantMessage,null);
  assert.equal(corrected.assistantMessage,'Podaci su u nacrtu. Možete nastaviti razgovor.');
  assert.deepEqual(corrected.patch,turn.patch);
  assert.equal(run(turn.assistantMessage,refusal).assistantMessage,catalogCaptureFailureReply());
  const failedArea = workerAreaFailureReply('WORKER_AREA_AMBIGUOUS','Kamenica');
  assert.equal(run(failedArea,null,true).assistantMessage,failedArea);
  assert.equal(run(failedArea,refusal,true).assistantMessage,catalogCaptureFailureReply(failedArea));
});
