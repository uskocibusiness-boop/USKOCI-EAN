'use strict';
// Actual mounted discovery hook and Auth cleanup with controllable local disk/SDK timing.
// This is a persistence/account boundary regression, not native-device or hosted Auth proof.
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, nodes, unmount } = require('./ux-component-harness.cjs');
const ACCOUNT = '00000000-0000-4000-8000-000000000001';
const OTHER = '00000000-0000-4000-8000-000000000002';
const tick = () => new Promise(resolve => setImmediate(resolve));
const search = query => ({ query, place: null });
const erasure = () => ({ confirm: async () => {}, cancel: async () => {} });

function harness(initial = []) {
  const key = `uskoci.zadaci.recent.v1.${ACCOUNT}`, stored = new Map([[key, JSON.stringify(initial)]]), io = [];
  const session = { user: { id: ACCOUNT }, accountRevision: 1 };
  const waits = { read: null, write: null, auth: null, authError: false };
  const storage = {
    getItem: async key => {
      const value = stored.get(key) ?? null;
      if (waits.read) { const wait = waits.read; waits.read = null; await wait.promise; }
      return value;
    },
    setItem: async (key, value) => {
      io.push('write:start');
      if (waits.write) { const wait = waits.write; waits.write = null; await wait.promise; }
      stored.set(key, value); io.push('write:end');
    },
    removeItem: async key => { stored.delete(key); io.push('remove:' + key); },
  };
  const h = createHarness({
    'src/data/appStorage.ts': { __esModule: true, default: storage },
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({ auth: {
      getSession: async () => ({ data: { session: { user: session.user } }, error: null }),
      signOut: async () => {
        if (!waits.authError) { session.user = null; session.accountRevision++; }
        if (waits.auth) await waits.auth.promise;
        return { error: waits.authError ? Error('AUTH_SIGNOUT_FAILED') : null };
      },
    } }) },
    'src/data/pushDeviceClientService.ts': { revokePushBeforeLogout: async () => {} },
    'src/data/agreementOutbox.ts': { prepareAgreementOutboxErasure: erasure },
    'src/data/groupConversationDraft.ts': { prepareGroupDraftErasure: erasure },
    'src/features/voiceMessages/nativeVoiceFiles.ts': { prepareVoiceFileErasure: erasure },
  });
  const { useRecentSearches } = h.load('src/ui/v2/discovery/recentSearches.ts');
  function Probe({ scope }) { return React.createElement('RecentProbe', useRecentSearches(scope, true)); }
  const props = tree => nodes(tree, node => node.type === 'RecentProbe')[0].props;
  return { key, stored, io, session, waits, Probe, props, map: h.load('src/data/confirmedDiscoveryMapPlace.ts'),
    auth: h.load('src/data/authClientService.ts').authClientService,
    saved: () => JSON.parse(stored.get(key) ?? '[]'),
  };
}

test('a search entered during initial disk read retains older searches after remount', async () => {
  const h = harness([search('Prethodna pretraga')]), read = deferred(); h.waits.read = read;
  let tree = await mount(h.Probe, { scope: `${ACCOUNT}:1` });
  try {
    await RTR.act(async () => h.props(tree).remember(search('Nova pretraga')));
    await RTR.act(async () => { read.resolve(); await tick(); });
    assert.deepEqual(h.props(tree).items, [search('Nova pretraga'), search('Prethodna pretraga')]);
    await unmount(tree); tree = await mount(h.Probe, { scope: `${ACCOUNT}:1` });
    assert.deepEqual(h.props(tree).items, [search('Nova pretraga'), search('Prethodna pretraga')]);
  } finally { read.resolve(); await unmount(tree); }
});

test('logout removes an already admitted delayed search write after it settles', async () => {
  const h = harness(), tree = await mount(h.Probe, { scope: `${ACCOUNT}:1` });
  const write = deferred(); h.waits.write = write; let logout;
  try {
    await RTR.act(async () => h.props(tree).remember(search('Privatna pretraga')));
    assert.ok(h.io.includes('write:start'));
    logout = h.auth.signOutLocal({ accountId: ACCOUNT, accountRevision: 1 }); await tick();
    await RTR.act(async () => { write.resolve(); await logout; await tick(); });
    assert.equal(h.stored.has(h.key), false, 'late disk write must not restore signed-out search history');
    assert.ok(h.io.indexOf('write:end') < h.io.indexOf('remove:' + h.key));
  } finally { write.resolve(); if (logout) await logout; await unmount(tree); }
});

test('late logout preserves new same-account searches and refuses old A-to-B-to-A callbacks', async () => {
  const h = harness([search('Stara sesija')]), tree = await mount(h.Probe, { scope: `${ACCOUNT}:1` });
  const oldRemember = h.props(tree).remember, auth = deferred(); h.waits.auth = auth; let logout;
  try {
    logout = h.auth.signOutLocal({ accountId: ACCOUNT, accountRevision: 1 }); await tick();
    h.session.user = { id: OTHER }; h.session.accountRevision++;
    await RTR.act(async () => tree.update(React.createElement(h.Probe, { scope: `${OTHER}:3` })));
    h.session.user = { id: ACCOUNT }; h.session.accountRevision++;
    await RTR.act(async () => tree.update(React.createElement(h.Probe, { scope: `${ACCOUNT}:4` })));
    await RTR.act(async () => {
      oldRemember(search('Zakasneli stari unos'));
      h.props(tree).remember(search('Nova sesija'));
      auth.resolve(); await logout; await tick();
    });
    assert.deepEqual(h.saved(), [search('Nova sesija')]);
    assert.deepEqual(h.props(tree).items, [search('Nova sesija')]);
  } finally { auth.resolve(); if (logout) await logout; await unmount(tree); }
});

test('refused Auth logout releases queued searches without erasing existing history', async () => {
  const h = harness([search('Sačuvana pretraga')]), tree = await mount(h.Probe, { scope: `${ACCOUNT}:1` });
  const auth = deferred(); h.waits.auth = auth; h.waits.authError = true; let logout;
  try {
    logout = h.auth.signOutLocal({ accountId: ACCOUNT, accountRevision: 1 });
    const refusal = assert.rejects(logout, /AUTH_SIGNOUT_FAILED/); await tick();
    await RTR.act(async () => {
      h.props(tree).remember(search('Noviji unos')); auth.resolve(); await refusal; await tick();
    });
    assert.deepEqual(h.saved(), [search('Noviji unos'), search('Sačuvana pretraga')]);
    assert.equal(h.io.some(event => event.startsWith('remove:')), false);
  } finally { auth.resolve(); if (logout) await logout.catch(() => {}); await unmount(tree); }
});

const place = label => ({ label, position: { latitude: 45.25, longitude: 19.84 }, area: [19.7, 45, 20, 45.4] });

test('returning to the same account during logout cannot reveal the old place or erase the new one', async () => {
  const h = harness(), auth = deferred();
  await h.map.writeSettledMapPlace(ACCOUNT, place('Stariji izbor'));
  await h.map.writeSettledMapPlace(OTHER, place('Drugi nalog'));
  h.waits.auth = auth;
  const logout = h.auth.signOutLocal({ accountId: ACCOUNT, accountRevision: 1 });
  try {
    await tick();
    assert.equal(h.session.user, null);
    h.session.user = { id: ACCOUNT }; h.session.accountRevision++;
    const firstRead = h.map.readSettledMapPlace(ACCOUNT);
    const save = h.map.writeSettledMapPlace(ACCOUNT, place('Novi izbor'));
    assert.deepEqual(await h.map.readSettledMapPlace(OTHER), place('Drugi nalog'));
    auth.resolve(); await logout; await save;
    assert.equal(await firstRead, null);
    assert.deepEqual(await h.map.readSettledMapPlace(ACCOUNT), place('Novi izbor'));
  } finally { auth.resolve(); await logout; }
});

test('logout removes an earlier delayed map write, but a refused logout preserves the place', async () => {
  for (const refused of [true, false]) {
    const h = harness(), write = deferred(); h.waits.write = write;
    const saving = h.map.writeSettledMapPlace(ACCOUNT, place('Potvrđeno'));
    await tick(); h.waits.authError = refused;
    const logout = h.auth.signOutLocal({ accountId: ACCOUNT, accountRevision: 1 });
    const settled = refused ? assert.rejects(logout, /AUTH_SIGNOUT_FAILED/) : logout;
    await tick(); write.resolve(); await saving; await settled;
    assert.deepEqual(await h.map.readSettledMapPlace(ACCOUNT), refused ? place('Potvrđeno') : null);
  }
});
