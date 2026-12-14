'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');

test('ordinary interview captures independent facts and allows natural linked questions', async () => {
  const { interviewVoiceInstruction } = await import('../supabase/functions/_shared/interviewVoiceInstruction.mjs');
  const { needConversationInstruction } = await import('../supabase/functions/_shared/needConversationInstruction.mjs');
  const { workerConversationInstruction } = await import('../supabase/functions/_shared/workerConversationInstruction.mjs');
  const voice = interviewVoiceInstruction();
  assert.match(voice, /sve nezavisne jasne činjenice/u);
  assert.match(voice, /Povezana potrebna pitanja mogu biti zajedno/u);
  assert.match(voice, /Tehničku grešku ne predstavljajte kao nejasnu nameru/u);
  assert.doesNotMatch(voice, /ULOGA NEED|ULOGA WORKER/u);
  for (const prompt of [needConversationInstruction(), workerConversationInstruction()]) {
    assert.doesNotMatch(prompt, /najviše jedno|jedno stvarno potrebno pitanje/iu);
  }
});

test('V2 stable prompt defers to the authoritative current classification binding', async () => {
  const { singlePassTaxonomyInstructionV2 } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const prompt = singlePassTaxonomyInstructionV2(null, 'NEED_SERVICE');
  assert.match(prompt, /current and reusable, omit unchanged decisions \(taxonomyDecisions=\[\]\)/u);
  assert.match(prompt, /otherwise return the required decision/u);
  assert.match(prompt, /unresolved\/stale binding/u);
  assert.match(prompt, /Price, time, place and headcount alone never change competence/u);
  assert.doesNotMatch(prompt, /return the same decision on later turns/u);
});

test('existing Need primary question metadata and Worker biography consent stay explicit', async () => {
  const { workerConversationIntentInstruction } = await import('../supabase/functions/_shared/workerConversationIntentInstruction.mjs');
  assert.match(workerConversationIntentInstruction(), /Natural acceptance of the actual proposal/u);
  assert.match(workerConversationIntentInstruction(), /Never silently rewrite or delete an existing description/u);
  assert.match(workerConversationIntentInstruction(), /Safety REVIEW\/BLOCK takes precedence/u);
  const source = fs.readFileSync(path.join(root, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  assert.match(source, /questionKey is the primary missing fact/u);
  assert.match(source, /valueJson: \{ type: 'STRING'/u);
});

// The role modules already own these rules; avoid a second copy in the assembled prompt.
test('role-specific fixed-order guidance is not repeated in the Edge prompt builder', async () => {
  const need = fs.readFileSync(path.join(root, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  const worker = fs.readFileSync(path.join(root, 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  const { needConversationInstruction } = await import('../supabase/functions/_shared/needConversationInstruction.mjs');
  const { workerConversationInstruction } = await import('../supabase/functions/_shared/workerConversationInstruction.mjs');
  assert.match(needConversationInstruction(), /Bez fiksnog redosleda/);
  assert.match(workerConversationInstruction(), /Bez fiksnog redosleda/);
  assert.doesNotMatch(need, /NO fixed order for scope/);
  assert.doesNotMatch(worker, /NO fixed order for services/);
});
