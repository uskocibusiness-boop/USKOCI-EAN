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
