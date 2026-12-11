import test from 'node:test';
import assert from 'node:assert/strict';
import {
  storeClarificationHint,
  getUnconsumedClarificationHint,
  consumeClarificationHint,
} from '../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs';

test('clarification hint stays scoped to its conversation and revision', () => {
  const conversationId = 'clarification-hint-lifecycle-1';
  const hint = {
    service: ' Prevođenje ', mode: 'REMOTE',
    ambiguityPrompt: ' Da li prevodite pisani tekst ili usmeno? ',
    reason: ' Potrebno je razlikovati uslugu. ',
  };
  assert.equal(storeClarificationHint(conversationId, 7, hint), true);
  assert.equal(getUnconsumedClarificationHint(conversationId, 8), null);
  assert.equal(getUnconsumedClarificationHint('other-conversation', 7), null);
  const stored = getUnconsumedClarificationHint(conversationId, 7);
  assert.equal(Number.isInteger(stored?.timestamp), true);
  const { timestamp, ...storedFacts } = stored;
  assert.deepEqual(storedFacts, {
    ...hint, service: 'Prevođenje', ambiguityPrompt: 'Da li prevodite pisani tekst ili usmeno?',
    reason: 'Potrebno je razlikovati uslugu.',
    conversationId, draftRevision: 7, consumed: false,
  });
  assert.equal(consumeClarificationHint(conversationId, 7, 'Prevođenje'), true);
  assert.equal(getUnconsumedClarificationHint(conversationId, 7), null);
  assert.equal(storeClarificationHint(conversationId, -1, hint), false);
});

test('consuming another service does not erase the current clarification', () => {
  const conversationId = 'clarification-hint-lifecycle-2';
  const hint = { service: 'Krečenje', mode: 'ON_SITE',
    ambiguityPrompt: 'Da li radite i pripremu zida?', reason: 'Različit obim usluge.' };
  assert.equal(storeClarificationHint(conversationId, 3, hint), true);
  assert.equal(consumeClarificationHint(conversationId, 3, 'Prevođenje'), true);
  assert.equal(getUnconsumedClarificationHint(conversationId, 3)?.service, 'Krečenje');
  assert.equal(consumeClarificationHint(conversationId, 3, 'Krečenje'), true);
  assert.equal(getUnconsumedClarificationHint(conversationId, 3), null);
});
