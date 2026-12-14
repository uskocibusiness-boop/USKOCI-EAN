'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const ACCOUNT = id(1), OTHER = id(2), TASK = id(3), OFFER = id(4);
const need = { id: TASK, revizija: 2 };
const row = { prijavaId: OFFER, potrebaRevizija: 2, stanje: 'SELECTABLE', radnikProfilId: id(5) };

test('notification opens only a coherent owned offer; Back dismisses it and a late viewed receipt cannot reopen across accounts', async () => {
  let account = ACCOUNT, revision = 1, data = { need, candidates: [], receipt: null };
  let pageRows = [{ ...row, potrebaRevizija: 1 }];
  const viewed = [], navigation = [], pendingViewed = deferred();
  const source = { oznaciPrijavuVidjenom: offer => { viewed.push(offer); return pendingViewed.promise; } };
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => ({ user: { id: account }, accountRevision: revision }),
      useSesija: () => ({ user: { id: account }, accountRevision: revision }) },
    'src/store/uloga.ts': { useIzvor: () => source },
    'expo-router': { useLocalSearchParams: () => ({ id: TASK, prijavaId: OFFER }),
      useRouter: () => ({ canGoBack: () => false, back: () => navigation.push('back'), replace: route => navigation.push(route), navigate: route => navigation.push(route) }),
      useFocusEffect: fn => React.useEffect(fn, [fn]) },
    'src/hooks/useOwnedEditor.ts': { useOwnedEditor: () => ({ data, loading: false, busy: false, uncertain: false, error: null,
      refresh: async () => {}, save: async () => {} }) },
    'src/hooks/useFocusedResource.ts': { useFocusedResource: () => ({ data: null, loading: false, error: null }) },
    'src/hooks/useAgreementIncomingRefresh.ts': { useAgreementIncomingRefresh: () => {} },
    'src/ui/safety/useSafetyEntry.ts': { useSafetyEntry: () => ({}) },
    'src/hooks/useCandidatesPager.ts': { useCandidatesPager: () => ({
      state: { items: pageRows, counts: { total: pageRows.length }, hasMore: false, loadingMore: false, moreError: null, pageBoundReached: false },
      pager: { reload: async () => true, snapshot: () => ({ items: pageRows }), loadMore: async () => {} },
    }) },
    'src/data/applicationSelectionClientService.ts': { boundedApplicationSelectionRead: value => value, conclusiveSelectionRefusal: () => false,
      readSelectedAgreement: async () => ({ ok: false }), readSelectionResult: async () => ({ ok: false }) },
    'src/data/selectionCommandJournal.ts': { selectionCommandJournal: {} },
    'src/data/ownProfileClientService.ts': { ownProfileClientService: {} },
    'src/data/workTrustClientService.ts': { workTrustClientService: {} },
    'src/data/serverReceipt.ts': { uuid: value => value === OFFER },
    'src/ui/media/ContextPhotos.tsx': { ProfilePhoto: h => React.createElement('ProfilePhoto', h) },
  });
  h.native.AppState = { currentState: 'active', addEventListener: () => ({ remove() {} }) };
  h.stubs['src/ui/v2/ApplicationSelectionPresentation.tsx'] = Object.fromEntries(
    ['CandidateListPresentation', 'CandidateSelectionPresentation', 'SelectionRecoveryPresentation', 'SelectionUnavailable']
      .map(name => [name, h.host(name)]));
  const Route = h.load('src/app/(app)/potrebe/[id]/kandidati.tsx').default;
  const selected = tree => tree.root.findAllByType(h.host('CandidateSelectionPresentation'));
  const lists = tree => tree.root.findAllByType(h.host('CandidateListPresentation'));
  const tree = await mount(Route);
  assert.equal(selected(tree).length, 0, 'a stale application revision cannot open');
  assert.equal(viewed.length, 0, 'a stale application is not marked viewed');

  pageRows = [row];
  await RTR.act(async () => tree.update(React.createElement(Route)));
  assert.deepEqual(lists(tree)[0].props.candidates, [row], 'the list reads the page even when the editor has no whole-list rows');
  assert.equal(selected(tree).length, 1, 'coherent notification offer opens');
  assert.deepEqual(viewed, [OFFER]);
  await RTR.act(async () => selected(tree)[0].props.back());
  assert.equal(selected(tree).length, 0, 'Back dismisses the derived sheet');
  assert.equal(lists(tree).length, 1, 'Back returns to the candidate list');
  assert.deepEqual(navigation, []);

  account = OTHER; revision++; data = null; pageRows = [];
  await RTR.act(async () => tree.update(React.createElement(Route)));
  await RTR.act(async () => pendingViewed.resolve({ ok: true }));
  assert.equal(selected(tree).length, 0, 'old account receipt cannot show its offer in the new account');
  assert.deepEqual(navigation, []);
  await unmount(tree);
});

test('an open candidate route rereads new applications from private Realtime without push or write side effects', async () => {
  let snapshot = { user: { id: ACCOUNT }, session: { user: { id: ACCOUNT } }, accountRevision: 1, sessionEpoch: 1 };
  const owners = new Set(), appListeners = new Set(), channels = [], writes = [];
  let pageRows = [row], candidateReads = 0, needReads = 0;
  const source = { poreklo: 'supabase',
    potreba: async () => { needReads++; return need; },
    prijaveZaPotrebuStrana: async () => { candidateReads++; return { items: pageRows, hasMore: false,
      cursor: null, counts: { total: pageRows.length }, asOf: '2026-12-14T12:00:00.000Z' }; },
    oznaciPrijavuVidjenom: async value => { writes.push(['viewed', value]); return { ok: true }; },
    izaberiPrijavu: async value => { writes.push(['selected', value]); return { ok: false }; },
  };
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => snapshot,
      useSesija: () => React.useSyncExternalStore(fn => { owners.add(fn); return () => owners.delete(fn); }, () => snapshot, () => snapshot) },
    'src/store/uloga.ts': { useIzvor: () => source },
    'expo-router': { useLocalSearchParams: () => ({ id: TASK }), useRouter: () => ({}),
      useFocusEffect: fn => React.useEffect(fn, [fn]) },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({
      channel(topic, options) {
        const channel = { topic, options, removed: false, events: [],
          on(kind, filter, callback) { this.events.push({ kind, filter, callback }); return this; },
          subscribe(callback) { this.join = callback; return this; } };
        channels.push(channel); return channel;
      }, removeChannel(channel) { channel.removed = true; },
    }) },
    'expo-notifications': { addNotificationReceivedListener: () => ({ remove() {} }),
      addNotificationsDroppedListener: () => ({ remove() {} }) },
    'src/hooks/useFocusedResource.ts': { useFocusedResource: () => ({ data: null, loading: false, error: null }) },
    'src/ui/safety/useSafetyEntry.ts': { useSafetyEntry: () => ({}) },
    'src/data/applicationSelectionClientService.ts': { boundedApplicationSelectionRead: value => value,
      conclusiveSelectionRefusal: () => false, readSelectedAgreement: async () => ({ ok: false }), readSelectionResult: async () => ({ ok: false }) },
    'src/data/selectionCommandJournal.ts': { selectionCommandJournal: { load: async () => ({ state: 'ABSENT' }) } },
    'src/data/ownProfileClientService.ts': { ownProfileClientService: {} },
    'src/data/workTrustClientService.ts': { workTrustClientService: {} },
    'src/ui/media/ContextPhotos.tsx': { ProfilePhoto: props => React.createElement('ProfilePhoto', props) },
  });
  h.native.AppState = { currentState: 'active', addEventListener: (_kind, callback) => {
    appListeners.add(callback); return { remove() { appListeners.delete(callback); } };
  } };
  h.stubs['src/ui/v2/ApplicationSelectionPresentation.tsx'] = Object.fromEntries(
    ['CandidateListPresentation', 'CandidateSelectionPresentation', 'SelectionRecoveryPresentation', 'SelectionUnavailable']
      .map(name => [name, h.host(name)]));
  const Route = h.load('src/app/(app)/potrebe/[id]/kandidati.tsx').default;
  const lists = tree => tree.root.findAllByType(h.host('CandidateListPresentation'));
  const tree = await mount(Route);
  try {
    assert.equal(lists(tree)[0].props.candidates.length, 1);
    const channel = channels.find(value => !value.removed && value.topic === `inbox:${ACCOUNT}`);
    assert.ok(channel, 'the canonical candidate route uses the existing account broadcast');
    assert.equal(channel.options.config.private, true);
    const hint = channel.events.find(value => value.kind === 'broadcast').callback;
    const before = candidateReads, beforeNeeds = needReads;
    pageRows = [row, { ...row, prijavaId: id(7) }];
    await RTR.act(async () => { hint({ payload: {} }); await new Promise(resolve => setImmediate(resolve)); });
    assert.equal(lists(tree)[0].props.candidates.length, 2);
    assert.equal(candidateReads, before + 1, 'one existing candidate page read');
    assert.equal(needReads, beforeNeeds + 1, 'candidate rows are reconciled with the existing task revision read');
    assert.deepEqual(writes, [], 'a background hint never views or selects an application');
    await RTR.act(async () => {
      h.native.AppState.currentState = 'background'; for (const callback of appListeners) callback('background');
    });
    const beforeBackground = candidateReads;
    await RTR.act(async () => hint({ payload: {} }));
    assert.equal(candidateReads, beforeBackground, 'a retired foreground callback cannot read in the background');
    assert.equal(channel.removed, true);
    pageRows = [];
    await RTR.act(async () => {
      snapshot = { user: { id: OTHER }, session: { user: { id: OTHER } }, accountRevision: 2, sessionEpoch: 2 };
      for (const callback of owners) callback();
      h.native.AppState.currentState = 'active'; for (const callback of appListeners) callback('active');
    });
    const afterAccount = candidateReads;
    await RTR.act(async () => hint({ payload: {} }));
    assert.equal(candidateReads, afterAccount, 'the previous account has no access to the replacement account reader');
    assert.deepEqual(writes, []);
  } finally { await unmount(tree); }
});
