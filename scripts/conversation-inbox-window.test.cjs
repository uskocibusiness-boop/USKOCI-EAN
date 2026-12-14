'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, deferred } = require('./ux-component-harness.cjs');
const ACCOUNT = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const stamp = n => new Date(Date.UTC(2026, 11, 14, 9, 0, n)).toISOString();
const row = n => ({ kind: n % 10 === 0 ? 'GROUP' : 'AGREEMENT', id: id(n),
  routeAgreementId: id(n % 10 === 0 ? 1000 + n : n), task: { id: id(2000 + n), title: `Zadatak ${n}` },
  counterpart: null, lastMessage: { id: id(3000 + n), createdAt: stamp(n), mine: false, kind: 'TEXT', preview: `Poruka ${n}` },
  unreadMessageCount: n % 10 === 0 ? 2 : null, closed: n % 10 === 0 ? null : false });

function fixture() {
  const calls = [], session = { user: { id: ACCOUNT }, accountRevision: 1 };
  const h = createHarness({ 'src/data/supabaseClient.ts': { supabaseKlijent: () => ({}) },
    'src/store/sesija.ts': { sesijaSada: () => session } });
  const api = h.load('src/data/conversationInboxClientService.ts');
  let rows = Array.from({ length: 180 }, (_, index) => row(180 - index));
  let snapshot = '2026-12-14T10:00:00Z', gate = null, override = null;
  const rpc = async (name, args, signal) => {
    calls.push({ name, args, signal });
    if (gate && gate.when(args)) { const wait = gate; gate = null; await wait.promise; }
    if (override) return override;
    const cursor = args.p_cursor, snapshotAt = cursor?.snapshotAt ?? snapshot;
    const candidates = rows.filter(item => !cursor || api.compareConversationInboxCursors({
      snapshotAt, lastAt: item.lastMessage.createdAt, kind: item.kind, id: item.id }, cursor) < 0);
    const items = candidates.slice(0, args.p_limit), tail = items.at(-1);
    return { error: null, data: { schema: 'MY_CONVERSATIONS_PAGE_V1', accountId: ACCOUNT, authoritative: true,
      asOf: snapshot, snapshotAt, items, nextCursor: candidates.length > items.length
        ? { snapshotAt, lastAt: tail.lastMessage.createdAt, kind: tail.kind, id: tail.id } : null } };
  };
  const port = api.createConversationInboxClientService({ accountId: ACCOUNT, accountRevision: 1 }, { rpc });
  const model = h.load('src/data/conversationInboxModel.ts').createConversationInboxModel(port,
    () => session.user?.id === ACCOUNT && session.accountRevision === 1);
  return { calls, session, model, port, get rows() { return rows; },
    change(next) { rows = next; snapshot = '2026-12-14T10:02:00Z'; },
    pause(next, when = () => true) { gate = { ...next, when }; }, response(next) { override = next; } };
}

test('90 visible rows refresh in 50+40 using the same authorized reader and fresh complete order', async () => {
  const f = fixture();
  await f.model.start(); await f.model.more(); await f.model.more();
  assert.deepEqual(f.calls.map(c => c.args.p_limit), [30, 30, 30]);
  const before = f.model.snapshot().page.items;
  const moved = { ...row(2), lastMessage: { ...row(2).lastMessage, createdAt: '2026-12-14T10:01:01Z' } };
  const incoming = { ...row(190), lastMessage: { ...row(190).lastMessage, createdAt: '2026-12-14T10:01:00Z' } };
  const current = [moved, incoming, ...f.rows.filter(item => ![id(2), id(170), id(125)].includes(item.id))
    .map(item => item.id === id(169) ? { ...item, closed: true } : item)];
  f.change(current);
  const pause = deferred(); f.pause(pause, args => args.p_cursor !== null);
  const refresh = f.model.refresh();
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(f.calls.length, 5, 'the first 50 are ready while the remaining 40 are still pending');
  assert.equal(f.model.snapshot().page.items, before, 'confirmed rows and scroll keys stay until the entire new window is ready');
  pause.resolve(); await refresh;
  assert.deepEqual(f.calls.slice(3).map(c => c.args.p_limit), [50, 40]);
  assert.ok(f.calls.every(c => c.name === 'rpc_list_my_conversations_v1' && c.args.p_expected_user_id === ACCOUNT));
  assert.equal(f.calls[3].args.p_cursor, null);
  assert.equal(f.calls[4].args.p_cursor.snapshotAt, '2026-12-14T10:02:00Z');
  assert.deepEqual(f.model.snapshot().page.items, current.slice(0, 90));
  assert.equal(f.model.snapshot().page.items.some(item => item.id === id(170)), false, 'removed group membership is not retained');
  assert.equal(f.model.snapshot().page.items.find(item => item.id === id(169)).closed, true);
  assert.equal(f.model.canOpen(before[0]), false, 'old row callback is retired');
  await f.model.more();
  assert.equal(f.calls.at(-1).args.p_limit, 30, 'normal pagination keeps its existing size');
  assert.deepEqual(f.model.snapshot().page.items, current.slice(0, 120));
  f.model.forget();
});

test('150 loaded rows need three admitted reads, while auth failure clears the entire window', async () => {
  const f = fixture(); await f.model.start();
  for (let i = 0; i < 4; i++) await f.model.more();
  await f.model.revalidate();
  assert.deepEqual(f.calls.slice(5).map(c => c.args.p_limit), [50, 50, 50]);
  assert.equal(new Set(f.model.snapshot().page.items.map(item => item.kind + ':' + item.id)).size, 150);
  f.response({ error: { message: 'ACCOUNT_CLOSING' } });
  await f.model.refresh();
  assert.equal(f.model.snapshot().page, null);
  assert.equal(f.model.snapshot().errorCode, 'ACCOUNT_CLOSING');
  const count = f.calls.length;
  assert.equal((await f.port.list(null, undefined, 51)).ok, false);
  assert.equal(f.calls.length, count, 'the client cannot exceed the existing SQL bound');
});

test('retiring a batched refresh aborts transport and settles even if the transport ignores abort', async () => {
  const f = fixture(); await f.model.start();
  const pause = deferred(); f.pause(pause);
  const refresh = f.model.refresh(), request = f.calls.at(-1);
  f.session.accountRevision++; f.model.forget();
  await refresh;
  assert.equal(request.signal.aborted, true);
  assert.equal(f.model.snapshot().page, null);
  const count = f.calls.length;
  pause.resolve(); await new Promise(resolve => setImmediate(resolve));
  assert.equal(f.model.snapshot().page, null);
  assert.equal(f.calls.length, count, 'a late old-account result cannot continue the chain');
});
