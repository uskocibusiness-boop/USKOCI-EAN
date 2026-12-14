'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('Dogovori page, append and refresh use only the owned group read; task details still open', async () => {
  const account = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const task = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  const newTask = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
  const cancelled = { id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', task, stanje: 'CANCELLED', naslov: 'Selidba',
    izvor: { zadatakId: task }, ucesnici: [{ viSte: true, uloga: 'narucilac' }] };
  const active = { id: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', task, stanje: 'CONFIRMED' };
  const newCancelled = { id: 'ffffffff-ffff-4fff-8fff-ffffffffffff', task: newTask, stanje: 'CANCELLED' };
  const firstPage = { key: 'first', items: [cancelled] };
  const secondPage = { key: 'second', items: [active] };
  const thirdPage = { key: 'third', items: [newCancelled] };
  let groups = [firstPage];
  const capacityReads = [], cancellationReads = [], navigations = [];
  const session = { user: { id: account }, accountRevision: 1 };
  const source = { mojiDogovoriStrana: async () => ({}) };
  const h = createHarness({
    'expo-router': { router: { setParams() {}, navigate: destination => navigations.push(destination) }, useLocalSearchParams: () => ({}),
      useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/uloga.ts': { useIzvor: () => source, izvorSada: () => source },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({}) },
    'src/data/ownAgreementGroupsPage.ts': { ownAgreementView: value => value, ownAgreementScope: () => 'active' },
    'src/hooks/useOwnAgreementGroupsPager.ts': { useOwnAgreementGroupsPager: load => ({
      state: { items: groups, loading: false, refreshing: false, error: null, refreshError: null,
        hasMore: false, loadingMore: false, moreError: null, counts: null },
      pager: { refresh: () => load({ cursor: null }), loadMore() {} }, inView: true,
    }) },
    'src/data/needSearchRecoveryClientService.ts': { needSearchRecoveryClientService: { read: async id => {
      capacityReads.push(id); return { ok: true, podatak: { id } };
    } } },
    'src/data/agreementCancellationClientService.ts': { agreementCancellationService: { read: async ids => {
      cancellationReads.push([...ids]); return { ok: true, podatak: new Map(ids.map(id => [id, { reason: 'Otkazan' }])) };
    } } },
    'src/ui/v2/AgreementCollectionPresentation.tsx': { AgreementCollectionPresentation: props => React.createElement('AgreementList', props) },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: 'ChromeIconButton' },
    'src/ui/profile/ProfileMenuEntry.tsx': { ProfileMenuEntry: 'ProfileMenuEntry' },
  });
  h.native.AppState = { currentState: 'active', addEventListener: () => ({ remove() {} }) };
  h.native.BackHandler = { addEventListener: () => ({ remove() {} }) };
  h.native.Keyboard = { dismiss() {} };
  const Dogovori = h.load('src/app/(app)/dogovori.tsx').default;
  const tree = await mount(Dogovori, {});
  try {
    const shown = () => tree.root.findByType('AgreementList').props;
    assert.deepEqual(capacityReads, []);
    assert.deepEqual(cancellationReads, []);
    assert.equal(Object.hasOwn(shown(), 'ownerCapacities'), false);
    assert.equal(Object.hasOwn(shown(), 'cancellations'), false);

    groups = [firstPage, secondPage];
    await RTR.act(async () => { tree.update(React.createElement(Dogovori)); });
    assert.equal(shown().items.length, 2, 'the next page is visible');
    assert.deepEqual(capacityReads, []);
    assert.deepEqual(cancellationReads, []);

    groups = [firstPage, secondPage, thirdPage];
    await RTR.act(async () => { tree.update(React.createElement(Dogovori)); });
    assert.deepEqual(capacityReads, []);
    assert.deepEqual(cancellationReads, []);

    await RTR.act(async () => { shown().onRefresh(); });
    assert.deepEqual(capacityReads, [], 'refresh does not start an unused task-capacity read');
    assert.deepEqual(cancellationReads, [], 'refresh does not start an unused cancellation read');
    await RTR.act(async () => shown().onOpenTask({ items: [cancelled] }));
    assert.deepEqual(navigations, [{ pathname: '/dogovor/zadatak', params: {
      needId: task, role: 'narucilac', title: 'Selidba', id: cancelled.id,
    } }]);
  } finally { await unmount(tree); }
});
