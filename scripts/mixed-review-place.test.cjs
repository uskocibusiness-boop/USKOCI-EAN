'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness } = require('./ux-component-harness.cjs');

test('mixed task review shows its physical area and remote option once in the shared card', () => {
  const h = createHarness();
  const reviewAsTask = h.load('src/ui/objava/reviewAsTask.ts').reviewAsTask;
  const need = reviewAsTask({ reviewId: '11111111-1111-4111-8111-111111111111', draftId: null, location: null,
    publicProjection: [{ key: 'need.task_geography', privacyClass: 'PUBLIC', status: 'CONFIRMED',
      value: { mode: 'STATIONARY', start: { city: 'Novi Sad' }, acceptsRemote: true } }] });
  assert.equal(need.podrucjeTekst, 'Novi Sad', 'the shared task card adds the remote option');
});

test('sharing a mixed task includes its remote option alongside the public place', () => {
  const h = createHarness();
  h.stubs['src/ui/system/tokens.ts'].sys.type.cardTitle = { fontWeight: '600' };
  const taskShareMessage = h.load('src/ui/v2/detail/taskShare.ts').taskShareMessage;
  const need = { naslov: 'Časovi francuskog', podrucjeTekst: 'Novi Sad',
    detalji: { rezimLokacije: 'STATIONARY', geografija: { mode: 'STATIONARY', start: { city: 'Novi Sad' }, acceptsRemote: true } } };
  assert.equal(taskShareMessage(need), 'Časovi francuskog\nNovi Sad · ili na daljinu');
});
