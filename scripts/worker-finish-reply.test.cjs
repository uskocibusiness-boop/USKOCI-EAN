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
  assert.equal(finishReplyMessage('Još mi nedostaje područje rada. U kom gradu želite da radite?'),
    'U kom gradu želite da radite?');
  assert.equal(finishReplyMessage('Profil još nije sačuvan; prvo ga pregledajte.'),
    'Profil još nije sačuvan; prvo ga pregledajte.');
  assert.equal(finishReplyMessage('Vaš profil je sačuvan.'),
    'Pregledajte profil pre nego što potvrdite čuvanje ili aktivaciju.');
  assert.equal(finishReplyMessage('U redu, sada radite samo na lokaciji.'),
    'Pregledajte profil pre nego što potvrdite čuvanje ili aktivaciju.');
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
    assert.equal(conversationIntentHint(d,'ALLOW').kind,'CONTINUE');
    assert.deepEqual(applyWorkerServiceChanges(d.output,raw.serviceChanges,{skills:[]},current,d).output.patch,{});
    assert.equal(takeConversationIntent({...raw,conversationIntent:{kind:'WORKER_FINISH',evidence:''}},current).valid,false);
    assert.equal(takeConversationIntent(raw,'Druga poruka.').valid,false);
    for (const safety of ['REVIEW','BLOCK']) assert.equal(guardInterviewIntentOutput({...d.output,safety},d,'WORKER',current).safety,safety);
  }
});
