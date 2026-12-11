'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('appending Dogovori without new optional IDs keeps their confirmed facts and starts no duplicate reads', async () => {
  const account = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const task = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  const newTask = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
  const cancelled = { id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', task, stanje: 'CANCELLED' };
  const active = { id: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', task, stanje: 'CONFIRMED' };
  const newCancelled = { id: 'ffffffff-ffff-4fff-8fff-ffffffffffff', task: newTask, stanje: 'CANCELLED' };
  const firstPage = { key: 'first', items: [cancelled] };
  const secondPage = { key: 'second', items: [active] };
  const thirdPage = { key: 'third', items: [newCancelled] };
  let groups = [firstPage];
  const capacityReads = [], cancellationReads = [];
  const session = { user: { id: account }, accountRevision: 1 };
  const source = { mojiDogovoriStrana: async () => ({}) };
  const h = createHarness({
    'expo-router': { router: { setParams() {}, navigate() {} }, useLocalSearchParams: () => ({}),
      useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/uloga.ts': { useIzvor: () => source, izvorSada: () => source },
    'src/data/ownAgreementGroupsPage.ts': { ownAgreementView: value => value, ownAgreementScope: () => 'active' },
    'src/hooks/useOwnAgreementGroupsPager.ts': { useOwnAgreementGroupsPager: load => ({
      state: { items: groups, loading: false, refreshing: false, error: null, refreshError: null,
        hasMore: false, loadingMore: false, moreError: null, counts: null },
      pager: { refresh: () => load({ cursor: null }), loadMore() {} }, inView: true,
    }) },
    'src/ui/agreements/optionalReadScope.ts': {
      visibleAgreementTaskGroups: items => items.map(item => ({ items: [item] })),
      cancelledIdsForVisibleAgreementGroups: visible => visible.flatMap(group => group.items
        .filter(item => item.stanje === 'CANCELLED').map(item => item.id)),
    },
    'src/ui/agreements/ownerTaskCapacity.ts': {
      ownerCapacityNeedIds: items => [...new Set(items.map(item => item.task))], sameOwnerTaskId: (a, b) => a === b,
    },
    'src/data/needSearchRecoveryClientService.ts': { needSearchRecoveryClientService: { read: async id => {
      capacityReads.push(id); return { ok: true, podatak: { id } };
    } } },
    'src/data/agreementCancellationClientService.ts': { agreementCancellationService: { read: async ids => {
      cancellationReads.push([...ids]); return { ok: true, podatak: new Map(ids.map(id => [id, { reason: 'Otkazan' }])) };
    } } },
    'src/ui/v2/AgreementCollectionPresentation.tsx': { AgreementCollectionPresentation: props => React.createElement('AgreementList', props) },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: 'ChromeIconButton' },
    'src/ui/system/ActualUserAvatar.tsx': { ActualUserAvatar: 'ActualUserAvatar' },
  });
  h.native.AppState = { currentState: 'active', addEventListener: () => ({ remove() {} }) };
  h.native.BackHandler = { addEventListener: () => ({ remove() {} }) };
  h.native.Keyboard = { dismiss() {} };
  const Dogovori = h.load('src/app/(app)/dogovori.tsx').default;
  const tree = await mount(Dogovori, {});
  try {
    const shown = () => tree.root.findByType('AgreementList').props;
    assert.deepEqual(capacityReads, [task]);
    assert.deepEqual(cancellationReads, [[cancelled.id]]);
    assert.equal(shown().ownerCapacities?.get(task)?.id, task);
    assert.equal(shown().cancellations?.get(cancelled.id)?.reason, 'Otkazan');

    groups = [firstPage, secondPage];
    await RTR.act(async () => { tree.update(React.createElement(Dogovori)); });
    assert.equal(shown().items.length, 2, 'the next page is visible');
    assert.deepEqual(capacityReads, [task], 'the same task capacity is not re-read after append');
    assert.deepEqual(cancellationReads, [[cancelled.id]], 'the same cancellation is not re-read after append');
    assert.equal(shown().ownerCapacities?.get(task)?.id, task, 'confirmed capacity remains drawn');
    assert.equal(shown().cancellations?.get(cancelled.id)?.reason, 'Otkazan', 'confirmed cancellation remains drawn');

    groups = [firstPage, secondPage, thirdPage];
    await RTR.act(async () => { tree.update(React.createElement(Dogovori)); });
    assert.deepEqual(capacityReads, [task, newTask], 'only the newly appended task needs a capacity read');
    assert.deepEqual(cancellationReads, [[cancelled.id], [newCancelled.id]], 'only the new cancellation is read');
    assert.equal(shown().ownerCapacities?.get(task)?.id, task);
    assert.equal(shown().ownerCapacities?.get(newTask)?.id, newTask);
    assert.equal(shown().cancellations?.get(cancelled.id)?.reason, 'Otkazan');
    assert.equal(shown().cancellations?.get(newCancelled.id)?.reason, 'Otkazan');

    await RTR.act(async () => { shown().onRefresh(); });
    assert.deepEqual(capacityReads, [task, newTask, task, newTask], 'a fresh root read revalidates both task facts');
    assert.deepEqual(cancellationReads, [[cancelled.id], [newCancelled.id], [cancelled.id, newCancelled.id]],
      'a fresh root read also revalidates cancellation facts');
  } finally { await unmount(tree); }
});
