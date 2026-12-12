'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness } = require('./ux-component-harness.cjs');

const row = { id:'e1', eventType:'RESPONSE_RECEIVED', role:'REQUESTER', occurredAt:'2026-12-06T10:00:00Z', readAt:null };
const page = { items:[row], hasMore:false, unreadCount:1, asOf:'2026-12-06T10:01:00Z' };

function model(read) {
  const h = createHarness();
  const create = h.load('src/data/inboxModel.ts').createInboxModel;
  return create({ list:async()=>page, read, readAll:async()=>0, resolve:async()=>({kind:'UNAVAILABLE'}) },null,()=>true);
}
const flush = () => new Promise(resolve => setImmediate(resolve));

test('F-180: pending and failed swipe do not change the row or count', async () => {
  let rejectRead;
  const m = model(() => new Promise((_, reject) => { rejectRead = reject; }));
  m.start(); await flush();
  const done = m.markRead(row);
  assert.equal(m.snapshot().acting,'e1');
  assert.equal(m.snapshot().page.items[0].readAt,null);
  assert.equal(m.snapshot().page.unreadCount,1);
  rejectRead(new Error('network'));
  assert.equal(await done,false);
  assert.equal(m.snapshot().page.items[0].readAt,null);
  assert.equal(m.snapshot().page.unreadCount,1);
  assert.equal(m.snapshot().error,'action');
});

test('F-180: confirmed swipe updates the one owned row and unread count once', async () => {
  let releaseRead, calls = 0;
  const m = model(() => { calls++; return new Promise(resolve => { releaseRead = resolve; }); });
  m.start(); await flush();
  const done = m.markRead(row);
  assert.equal(m.snapshot().page.items[0].readAt,null);
  releaseRead('2026-12-06T10:02:00Z');
  assert.equal(await done,true);
  assert.equal(m.snapshot().page.items[0].readAt,'2026-12-06T10:02:00Z');
  assert.equal(m.snapshot().page.unreadCount,0);
  assert.equal(await m.markRead(row),false,'a stale unread row cannot issue another command');
  assert.equal(calls,1);
});

test('F-180: a blurred or replaced account cannot publish a late read', async () => {
  let releaseRead;
  const m = model(() => new Promise(resolve => { releaseRead = resolve; }));
  m.start(); await flush();
  const done = m.markRead(row);
  m.stop();
  releaseRead('2026-12-06T10:02:00Z');
  assert.equal(await done,false);
  assert.equal(m.snapshot().page,null);
  assert.equal(await m.markRead(row),false);
});
