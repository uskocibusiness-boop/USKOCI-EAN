'use strict';
// Owner, 05.12.2026 ("slika da"): the signed-in person's own face and its description stay in memory across a short trip out of the
// app, so the header does not load them again; still memory only, still bounded by OWN_PHOTO_KEEP_MS, still scoped to one account and
// revision, and a read that began before the app left the foreground cannot remember anything.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHarness } = require('./ux-component-harness.cjs');

function load() {
  const listeners = [];
  const AppState = { currentState: 'active', addEventListener: (_e, fn) => { listeners.push(fn); return { remove() {} }; } };
  const session = { user: { id: 'acc-1' }, accountRevision: 1 };
  const h = createHarness({ 'react-native': { AppState }, 'src/store/sesija.ts': { sesijaSada: () => session } });
  const mod = h.load('src/ui/media/ownPhotoCache.ts');
  const go = state => { AppState.currentState = state; for (const fn of listeners) fn(state); };
  return { ...mod, go, session };
}
const scope = { accountId: 'acc-1', accountRevision: 1 };
const photo = { assetId: 'asset-1' };

test('a short trip out of the app keeps the own photo and its description', () => {
  const { ownPhotoCache: c, go } = load();
  const mark = c.mark();
  c.rememberDescription(scope, 'p1', photo, mark); c.rememberImage(scope, 'p1', 'asset-1', 'data:x', mark);
  go('background'); go('active');
  assert.equal(c.image(scope, 'p1', 'asset-1'), 'data:x');
  assert.equal(c.description(scope, 'p1').photo.assetId, 'asset-1');
});

test('a read that began before the app left the foreground remembers nothing', () => {
  const { ownPhotoCache: c, go } = load();
  const mark = c.mark();
  go('background'); go('active');
  c.rememberImage(scope, 'p1', 'asset-1', 'data:late', mark);
  assert.equal(c.image(scope, 'p1', 'asset-1'), undefined);
  c.rememberImage(scope, 'p1', 'asset-1', 'data:new', c.mark());
  assert.equal(c.image(scope, 'p1', 'asset-1'), 'data:new');
});

test('still bounded: older than OWN_PHOTO_KEEP_MS, another account, or forget() means nothing is drawn', () => {
  const { ownPhotoCache: c, OWN_PHOTO_KEEP_MS } = load();
  const realNow = Date.now; let now = realNow();
  Date.now = () => now;
  try {
    c.rememberImage(scope, 'p1', 'asset-1', 'data:x', c.mark());
    assert.equal(c.image({ accountId: 'acc-2', accountRevision: 1 }, 'p1', 'asset-1'), undefined);
    assert.equal(c.image({ accountId: 'acc-1', accountRevision: 2 }, 'p1', 'asset-1'), undefined);
    now += OWN_PHOTO_KEEP_MS + 1;
    assert.equal(c.image(scope, 'p1', 'asset-1'), undefined);
    now = realNow();
    c.rememberImage(scope, 'p1', 'asset-1', 'data:x', c.mark());
    c.forget();
    assert.equal(c.image(scope, 'p1', 'asset-1'), undefined);
  } finally { Date.now = realNow; }
});
