'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');

const source = fs.readFileSync(path.join(__dirname, '..', 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
test('Worker finish uses model-owned reply claims without a lexical text gate', () => {
  assert.doesNotMatch(source, /finishOnly\(/);
  assert.doesNotMatch(source, /finishReplyMessage/);
  assert.match(source, /intentDecision\.replyClaimed/);
});

test('Worker finish authorizes no biography by itself, keeps independent facts and the V1 hint', async () => {
  const { withConversationIntentSchema, takeConversationIntent, guardInterviewIntentOutput, intentAllowsDomain, conversationIntentHint, guardWorkerBiographyOutput, applyWorkerServiceChanges } = await import('../supabase/functions/_shared/conversationIntent.mjs');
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
    const bio = guardWorkerBiographyOutput(guarded,d,'Postojeći opis',true,true);
    assert.equal(bio.authorized,false);
    assert.deepEqual(bio.output.patch,{});
    const mixed = guardInterviewIntentOutput({...d.output,patch:{displayName:'Milan'}},d,'WORKER');
    assert.equal(mixed.patch.displayName,'Milan');
    for (const safety of ['BLOCK','REVIEW']) {
      const frozen = guardInterviewIntentOutput({...d.output,safety},d,'WORKER');
      assert.deepEqual(frozen.patch,{});
      assert.deepEqual(frozen.serviceChanges,[]);
      assert.equal(frozen.providerCapacityChangesJson,'[]');
      assert.equal(frozen.serviceModeChangesJson,'[]');
      assert.equal(frozen.safety,safety);
    }
    assert.equal(guarded.assistantMessage,raw.assistantMessage);
    assert.equal(conversationIntentHint(d,'ALLOW','WORKER').kind,'CONTINUE');
    assert.deepEqual(applyWorkerServiceChanges(d.output,raw.serviceChanges,{skills:[]},current,d).output.patch,{});
    assert.equal(takeConversationIntent({...raw,conversationIntent:{kind:'WORKER_FINISH'}},current).valid,true);
    assert.equal(takeConversationIntent(raw,'Druga poruka.').valid,true);
  }
});


test('ready Worker review needs no closing message; real missing facts still prevent review', async () => {
  const { interviewInstruction } = await import('../supabase/functions/_shared/interviewInstructions.mjs');
  const prompt = interviewInstruction('WORKER_CAPABILITY');
  assert.match(prompt,/završni pregled priprema aplikacija automatski/);
  assert.match(prompt,/Dugme Save je njegova izričita radnja/);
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
