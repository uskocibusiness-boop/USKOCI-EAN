'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness } = require('./ux-component-harness.cjs');

const accountId = '00000000-0000-4000-8000-000000000001';
const reviewId = '00000000-0000-4000-8000-000000000002';
const needId = '00000000-0000-4000-8000-000000000003';
let session = { user: { id: accountId }, accountRevision: 4 };
const h = createHarness({
  'src/store/sesija.ts': { sesijaSada: () => session },
  'src/data/supabaseClient.ts': { supabaseKlijent: () => { throw Error('Unexpected network access'); } },
});
const { confirmedPublicationRoute } = h.load('src/data/confirmedPublicationRoute.ts');
const owner = { accountId, accountRevision: 4 };
const input = { review: { accountId, reviewId }, command: {
  authoritative: true, state: 'PUBLISHED', reviewId, needId, needRevision: 2,
}, publishedReadback: true };

test('confirmed publication goes directly to the owner task without keeping a global handoff', () => {
  assert.deepEqual(confirmedPublicationRoute(input, owner), {
    pathname: '/potrebe/[id]/pregled', params: { id: needId },
  });
  session = { user: { id: '00000000-0000-4000-8000-000000000004' }, accountRevision: 5 };
  assert.equal(confirmedPublicationRoute(input, owner), null);
});

test('unconfirmed or foreign publication cannot create a navigation destination', () => {
  session = { user: { id: accountId }, accountRevision: 4 };
  assert.equal(confirmedPublicationRoute({ ...input, publishedReadback: false }, owner), null);
  assert.equal(confirmedPublicationRoute({ ...input, command: { ...input.command, state: 'DRAFT' } }, owner), null);
  assert.equal(confirmedPublicationRoute({ ...input, command: { ...input.command, reviewId: needId } }, owner), null);
});
