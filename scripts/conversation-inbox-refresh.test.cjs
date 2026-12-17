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

test('inbox decodes private lifecycle on its own page and never infers group closure', () => {
  const decode = createHarness({ 'src/data/supabaseClient.ts': { supabaseKlijent: () => ({}) },
    'src/store/sesija.ts': { sesijaSada: () => ({}) } })
    .load('src/data/conversationInboxClientService.ts').decodeConversationInboxPage;
  const at = '2026-12-11T10:00:00Z';
  const message = { id: id(8), createdAt: at, mine: false, kind: 'TEXT', preview: 'Dobar dan' };
  const privateRow = { kind: 'AGREEMENT', id: id(4), routeAgreementId: id(4), task: { id: id(2), title: 'Časovi' },
    counterpart: null, lastMessage: message, unreadMessageCount: null, closed: true };
  const groupRow = { kind: 'GROUP', id: id(3), routeAgreementId: id(4), task: { id: id(2), title: 'Časovi' },
    counterpart: null, lastMessage: message, unreadMessageCount: 0, closed: null };
  const read = decode(page(at, [groupRow, privateRow], false), ACCOUNT);
  assert.equal(read.items[0].closed, null);
  assert.equal(read.items[1].closed, true);
  for (const kind of ['PHOTO', 'VOICE']) {
    const media = { ...groupRow, lastMessage: { ...message, kind, preview: kind === 'PHOTO' ? 'Radovi' : null } };
    assert.equal(decode(page(at, [media], false), ACCOUNT)?.items[0].lastMessage.kind, kind);
  }
  // An unreadable row is left out of the page (17.12.2026), never shown.
  assert.equal(decode(page(at, [{ ...groupRow, lastMessage: { ...message, kind: 'VOICE', preview: 'lažni tekst' } }], false), ACCOUNT)?.items.length, 0);
  assert.equal(decode(page(at, [{ ...privateRow, closed: null }], false), ACCOUNT)?.items.length, 0);
  assert.equal(decode(page(at, [{ ...groupRow, closed: false }], false), ACCOUNT)?.items.length, 0);
});

test('pull refresh keeps the loaded conversation window until its complete read is confirmed', async () => {
  const freshTail = deferred(), calls = [];
  const oldAt = '2026-12-11T10:00:00Z', newAt = '2026-12-11T10:01:00Z';
  const replies = [ok(page(oldAt, [row(4)], true)), ok(page(oldAt, [row(3)], false)), freshTail.promise];
  const model = createHarness().load('src/data/conversationInboxModel.ts')
    .createConversationInboxModel({ pageSize: 1, list: async cursor => {
      calls.push(cursor);
      return await replies.shift();
    } }, () => true);

  await model.start();
  await model.more();
  assert.deepEqual(model.snapshot().page.items.map(item => item.id), [id(4), id(3)]);
  const refresh = model.refresh();
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(calls.length, 3, 'the pull can re-read both loaded rows in one admitted request');
  assert.deepEqual(model.snapshot().page.items.map(item => item.id), [id(4), id(3)],
    'an unconfirmed new window cannot replace the visible list');
  assert.equal(model.snapshot().stale, false, 'an in-flight refresh does not revoke the same visit\'s confirmed rows');
  assert.equal(model.canOpen(model.snapshot().page.items[0]), true, 'the destination still authorizes the opened conversation');
  freshTail.resolve(ok(page(newAt, [row(5), row(3)], false)));
  await refresh;
  assert.deepEqual(model.snapshot().page.items.map(item => item.id), [id(5), id(3)]);
  assert.equal(model.snapshot().page.items.length, 2);
  assert.equal(model.snapshot().stale, false);
  assert.equal(model.canOpen(model.snapshot().page.items[0]), true);
});

test('a failed pull retains private previews but cannot open them until a complete readback', async () => {
  const at = '2026-12-11T10:00:00Z', next = '2026-12-11T10:01:00Z';
  const replies = [ok(page(at, [row(4)], true)), ok(page(at, [row(3)], false)),
    { ok: false, kod: 'CONVERSATION_INBOX_TRANSPORT_UNAVAILABLE' }, ok(page(next, [row(5), row(3)], false))];
  const model = createHarness().load('src/data/conversationInboxModel.ts')
    .createConversationInboxModel({ pageSize: 1, list: async () => replies.shift() }, () => true);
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
    .createConversationInboxModel({ pageSize: 1, list: async () => await replies.shift() }, () => current);
  await model.start();
  const refresh = model.refresh();
  current = false;
  assert.equal(model.snapshot().page, null);
  late.resolve(ok(page(at, [row(5)], false)));
  await refresh;
  assert.equal(model.snapshot().page, null);
  assert.equal(model.canOpen(row(4)), false);
});

test('queued arrivals do not block confirmed rows, but an authorization failure removes them', async () => {
  const at = '2026-12-11T10:00:00Z', firstRefresh = deferred(), trailingRefresh = deferred();
  const replies = [ok(page(at, [row(4)], false)), firstRefresh.promise, trailingRefresh.promise];
  const model = createHarness().load('src/data/conversationInboxModel.ts')
    .createConversationInboxModel({ pageSize: 1, list: async () => await replies.shift() }, () => true);
  await model.start();
  const old = model.snapshot().page.items[0];
  const refreshing = model.revalidate(), queued = model.revalidate();
  assert.equal(model.canOpen(old), true, 'the queued hint is not a business authorization change');
  firstRefresh.resolve(ok(page(at, [row(4)], false))); await refreshing;
  const confirmed = model.snapshot().page.items[0];
  assert.equal(model.canOpen(old), false, 'a replaced row callback cannot navigate');
  assert.equal(model.canOpen(confirmed), true);
  trailingRefresh.resolve({ ok: false, kod: 'ACCOUNT_CLOSING' }); await queued;
  assert.equal(model.snapshot().page, null);
  assert.equal(model.canOpen(confirmed), false);
});

test('a focus return cannot reopen old rows before its authoritative revalidation', async () => {
  const at = '2026-12-11T10:00:00Z', fresh = deferred();
  const replies = [ok(page(at, [row(4)], false)), fresh.promise];
  const model = createHarness().load('src/data/conversationInboxModel.ts')
    .createConversationInboxModel({ pageSize: 1, list: async () => await replies.shift() }, () => true);
  await model.start(); const old = model.snapshot().page.items[0];
  model.stop(); const returning = model.start();
  assert.equal(model.canOpen(old), false);
  fresh.resolve(ok(page(at, [row(4)], false))); await returning;
  assert.equal(model.canOpen(model.snapshot().page.items[0]), true);
});
