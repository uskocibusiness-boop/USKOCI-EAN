'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, deferred } = require('./ux-component-harness.cjs');

const ACCOUNT = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const id = digit => `${String(digit).repeat(8)}-aaaa-4aaa-8aaa-aaaaaaaaaaaa`;
const row = digit => ({ kind: 'AGREEMENT', id: id(digit) });
const page = (snapshotAt, items, more) => ({
  schema: 'MY_CONVERSATIONS_PAGE_V1', accountId: ACCOUNT, authoritative: true,
  asOf: snapshotAt, snapshotAt, items,
  nextCursor: more ? { snapshotAt, lastAt: snapshotAt, kind: 'AGREEMENT', id: items.at(-1).id } : null,
});
const ok = podatak => ({ ok: true, podatak });

test('pull refresh keeps the loaded conversation chain until all pages are confirmed', async () => {
  const freshTail = deferred(), calls = [];
  const oldAt = '2026-12-11T10:00:00Z', newAt = '2026-12-11T10:01:00Z';
  const replies = [ok(page(oldAt, [row(4)], true)), ok(page(oldAt, [row(3)], false)),
    ok(page(newAt, [row(5)], true)), freshTail.promise];
  const model = createHarness().load('src/data/conversationInboxModel.ts')
    .createConversationInboxModel({ list: async cursor => {
      calls.push(cursor);
      return await replies.shift();
    } }, () => true);

  await model.start();
  await model.more();
  assert.deepEqual(model.snapshot().page.items.map(item => item.id), [id(4), id(3)]);
  const refresh = model.refresh();
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(calls.length, 4, 'the pull re-reads both loaded pages');
  assert.deepEqual(model.snapshot().page.items.map(item => item.id), [id(4), id(3)],
    'a partly confirmed new chain cannot replace the visible list');
  assert.equal(model.snapshot().stale, true);
  assert.equal(model.canOpen(model.snapshot().page.items[0]), false);
  freshTail.resolve(ok(page(newAt, [row(3)], false)));
  await refresh;
  assert.deepEqual(model.snapshot().page.items.map(item => item.id), [id(5), id(3)]);
  assert.equal(model.snapshot().loadedPages, 2);
  assert.equal(model.snapshot().stale, false);
  assert.equal(model.canOpen(model.snapshot().page.items[0]), true);
});

test('a failed pull retains private previews but cannot open them until a complete readback', async () => {
  const at = '2026-12-11T10:00:00Z', next = '2026-12-11T10:01:00Z';
  const replies = [ok(page(at, [row(4)], true)), ok(page(at, [row(3)], false)),
    ok(page(next, [row(5)], true)), { ok: false, kod: 'CONVERSATION_INBOX_TRANSPORT_UNAVAILABLE' },
    ok(page(next, [row(5)], true)), ok(page(next, [row(3)], false))];
  const model = createHarness().load('src/data/conversationInboxModel.ts')
    .createConversationInboxModel({ list: async () => replies.shift() }, () => true);
  await model.start();
  await model.more();
  const retained = model.snapshot().page.items;
  await model.refresh();
  assert.equal(model.snapshot().page.items, retained);
  assert.equal(model.snapshot().error, 'refresh');
  assert.equal(model.snapshot().stale, true);
  assert.equal(model.canOpen(retained[0]), false);
  await model.refresh();
  assert.deepEqual(model.snapshot().page.items.map(item => item.id), [id(5), id(3)]);
  assert.equal(model.canOpen(model.snapshot().page.items[0]), true);
});

test('account retirement rejects a late pull result and clears the old previews', async () => {
  const at = '2026-12-11T10:00:00Z', late = deferred();
  let current = true;
  const replies = [ok(page(at, [row(4)], false)), late.promise];
  const model = createHarness().load('src/data/conversationInboxModel.ts')
    .createConversationInboxModel({ list: async () => await replies.shift() }, () => current);
  await model.start();
  const refresh = model.refresh();
  current = false;
  assert.equal(model.snapshot().page, null);
  late.resolve(ok(page(at, [row(5)], false)));
  await refresh;
  assert.equal(model.snapshot().page, null);
  assert.equal(model.canOpen(row(4)), false);
});
