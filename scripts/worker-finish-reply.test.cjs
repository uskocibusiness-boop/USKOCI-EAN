'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');

const source = fs.readFileSync(path.join(__dirname, '..', 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
const parsed = ts.createSourceFile('worker.ts', source, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TS);
const functions = parsed.statements.filter(node => ts.isFunctionDeclaration(node)
  && ['finishOnly', 'finishReplyMessage'].includes(node.name?.text));
assert.equal(functions.length, 2, 'exercise the actual Worker finish handlers');

async function runtime() {
  const { clarificationQuestion } = await import('../supabase/functions/_shared/conversationIntent.mjs');
  const compiled = ts.transpileModule(functions.map(node => node.getText(parsed)).join('\n'), {
    compilerOptions: { target: ts.ScriptTarget.ES2022 }, reportDiagnostics: true,
  });
  assert.deepEqual(compiled.diagnostics, []);
  const scope = { clarificationQuestion };
  vm.runInNewContext(compiled.outputText + '\nthis.finishOnly = finishOnly; this.finishReplyMessage = finishReplyMessage;', scope);
  return scope;
}

test('a pure finish utterance keeps the Gemini acknowledgement instead of a generic replacement', async () => {
  const { finishOnly, finishReplyMessage } = await runtime();
  assert.equal(finishOnly('To je to, hvala.'), true);
  const answer = 'U redu, sada možete pregledati svoje usluge i područje rada.';
  assert.equal(finishReplyMessage(answer), answer);
});

test('a genuine follow-up question is kept while a false completed Save claim is blocked', async () => {
  const { finishReplyMessage } = await runtime();
  const natural = 'Još mi nedostaje područje rada. U kom gradu želite da radite?';
  assert.equal(finishReplyMessage(natural), natural);
  assert.equal(finishReplyMessage('Vaš profil je sačuvan. U kom gradu želite da radite?'),
    'U kom gradu želite da radite?');
  assert.equal(finishReplyMessage('Profil nije sačuvan. U kom gradu želite da radite?'),
    'Profil nije sačuvan. U kom gradu želite da radite?');
  const cyrillic = 'Хвала Вам. Да ли желите да проверите опис?';
  assert.equal(finishReplyMessage(cyrillic), cyrillic);
  assert.equal(finishReplyMessage('Profil još nije sačuvan; prvo ga pregledajte.'),
    'Profil još nije sačuvan; prvo ga pregledajte.');
  assert.equal(finishReplyMessage('Vaš profil je sačuvan.'),
    'Pregledajte profil pre nego što potvrdite čuvanje ili aktivaciju.');
  assert.equal(finishReplyMessage('U redu, sada radite samo na lokaciji.'),
    'Pregledajte profil pre nego što potvrdite čuvanje ili aktivaciju.');
});


test('a safe negative statement cannot authorize a later false save or activation claim', async () => {
  const { finishReplyMessage } = await runtime();
  const safe = 'Profil još nije sačuvan niti aktiviran; prvo ga pregledajte.';
  assert.equal(finishReplyMessage(safe), safe);
  for (const message of [
    'Profil nije sačuvan, ali je aktiviran.',
    'Profil nije sačuvan. Vaše usluge su objavljene.',
    'Профил није сачуван, али су услуге објављене.',
    'Profil nije sačuvan, ali sam ga aktivirao.',
    'Profil nisam sačuvala, ali sam ga aktivirala.',
    'Профил није сачуван, али сада радите само на локацији.',
  ]) assert.equal(finishReplyMessage(message), 'Pregledajte profil pre nego što potvrdite čuvanje ili aktivaciju.');
});

test('semantic finish is Worker-only, requires actual user evidence and keeps the client V1 hint', async () => {
  const { withConversationIntentSchema, takeConversationIntent, guardInterviewIntentOutput, intentAllowsDomain, conversationIntentHint, applyWorkerServiceChanges } = await import('../supabase/functions/_shared/conversationIntent.mjs');
  const schema={properties:{}};
  assert.ok(!withConversationIntentSchema(schema).properties.conversationIntent.properties.kind.enum.includes('WORKER_FINISH'));
  assert.ok(withConversationIntentSchema(schema,true).properties.conversationIntent.properties.kind.enum.includes('WORKER_FINISH'));
  for (const current of ['Mislim da smo sve završili.', 'Nemam više ništa da dodam.', 'Можемо да завршимо.', 'Hajde da pogledamo profil.']) {
    const raw={conversationIntent:{kind:'WORKER_FINISH',evidence:current},safety:'ALLOW',assistantMessage:'Pregledajte profil.',patch:{bio:'Izmišljeno'},serviceChanges:[{action:'ADD'}],providerCapacityChangesJson:'[{}]',serviceModeChangesJson:'[{}]',taxonomyDecisions:[]};
    const d=takeConversationIntent(raw,current);
    assert.equal(d.valid,true);
    assert.equal(intentAllowsDomain(d,'WORKER',current),true);
    assert.equal(intentAllowsDomain(d,'NEED',current),false);
    const guarded=guardInterviewIntentOutput(d.output,d,'WORKER',current);
    assert.deepEqual(guarded.patch,{availability:null});
    assert.deepEqual(guarded.serviceChanges,[]);
    assert.equal(guarded.providerCapacityChangesJson,'[]');
    assert.equal(guarded.serviceModeChangesJson,'[{}]');
    assert.equal(guarded.assistantMessage,raw.assistantMessage);
    assert.equal(conversationIntentHint(d,'ALLOW','WORKER').kind,'CONTINUE');
    assert.deepEqual(applyWorkerServiceChanges(d.output,raw.serviceChanges,{skills:[]},current,d).output.patch,{});
    assert.equal(takeConversationIntent({...raw,conversationIntent:{kind:'WORKER_FINISH',evidence:''}},current).valid,false);
    assert.equal(takeConversationIntent(raw,'Druga poruka.').valid,false);
    for (const safety of ['REVIEW','BLOCK']) assert.equal(guardInterviewIntentOutput({...d.output,safety},d,'WORKER',current).safety,safety);
  }
});


test('ready Worker review needs no closing message; real missing facts still prevent review', async () => {
  const { workerConversationInstruction } = await import('../supabase/functions/_shared/workerConversationInstruction.mjs');
  const { workerConversationIntentInstruction } = await import('../supabase/functions/_shared/workerConversationIntentInstruction.mjs');
  assert.match(workerConversationInstruction(), /bez završne fraze ili još jedne poruke/);
  assert.match(workerConversationIntentInstruction(), /Review readiness is independent of WORKER_FINISH/);
  const readiness = fs.readFileSync(path.join(__dirname, '..', 'src/features/ai/intake/intakeReviewReadiness.ts'), 'utf8');
  const readinessAst = ts.createSourceFile('readiness.ts', readiness, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TS);
  const declarations = readinessAst.statements.filter(n => ts.isFunctionDeclaration(n) && ['workerReviewPresentable', 'workerReviewReady'].includes(n.name?.text));
  assert.equal(declarations.length, 2);
  const ordered = readinessAst.statements.find(n => ts.isVariableStatement(n) && n.declarationList.declarations.some(d => d.name.getText(readinessAst) === 'ordered'));
  assert.ok(ordered, 'load the actual profile comparison dependency');
  const policySource = fs.readFileSync(path.join(__dirname, '..', 'src/contracts/workerProviderCapacityReview.ts'), 'utf8');
  const policyAst = ts.createSourceFile('policy.ts', policySource, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TS);
  const policy = policyAst.statements.find(n => ts.isVariableStatement(n) && n.declarationList.declarations.some(d => d.name.getText(policyAst) === 'WORKER_PROVIDER_CAPACITY_POLICY'));
  assert.ok(policy);
  const compiled = ts.transpileModule([policy.getText(policyAst), ordered.getText(readinessAst), ...declarations.map(n => n.getText(readinessAst))].join('\n'), { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS }});
  const scope = { exports: {} };
  vm.runInNewContext(compiled.outputText, scope);
  const ready = scope.exports.workerReviewReady;
  const snapshot = {status:'OPEN',stale:false,safety:'ALLOW',accountId:'a',conversationId:'c',profileId:'p',revision:1,messages:[{role:'USER',body:'Privatno nudim online časove engleskog.'}],review:{accountId:'a',conversationId:'c',profileId:'p',revision:1,canAccept:true,missingRequired:[],classificationState:'READY',providerCapacityPolicy:scope.exports.WORKER_PROVIDER_CAPACITY_POLICY,profile:{skills:['Časovi engleskog'],workAreas:[],location:{city:'',operatingCountryCode:null}},reviewedProviderCapacities:[{capacity:'PRIVATE'}],reviewedServiceModes:[{mode:'REMOTE'}],expiresAt:'2030-01-01T00:00:00Z'}};
  snapshot.candidate = JSON.parse(JSON.stringify(snapshot.review.profile));
  const now=Date.parse('2026-11-30T00:00:00Z');
  assert.equal(ready(snapshot,now),true);
  assert.equal(ready({...snapshot,messages:[]},now),true);
  assert.equal(ready({...snapshot,candidate:{...snapshot.candidate,bio:'Drugi opis'}},now),false);
  assert.equal(ready({...snapshot,review:{...snapshot.review,missingRequired:['Svojstvo pružaoca usluge']}},now),false);
  assert.equal(ready({...snapshot,review:{...snapshot.review,reviewedProviderCapacities:[{capacity:'UNKNOWN'}]}},now),false);
  assert.equal(ready({...snapshot,review:{...snapshot.review,reviewedServiceModes:[{mode:'ON_SITE'}]}},now),false);
  assert.equal(ready({...snapshot,review:{...snapshot.review,revision:0}},now),false);
});
