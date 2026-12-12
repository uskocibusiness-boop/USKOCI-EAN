'use strict';
// Mounted route ownership checks. Native UI, navigation, and transport are inert fixtures.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { ROOT, React, RTR, createHarness, deferred, mount, nodes, unmount } = require('./ux-component-harness.cjs');
const tick = () => new Promise(resolve => setImmediate(resolve));
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const FIRST = id(1), SECOND = id(2);
const row = account => ({ prijavaId: id(account === FIRST ? 11 : 12), potrebaId: id(20), potrebaRevizija: 1,
  prijavaRevizija: 1, prijavaVerzija: 1, stanje: 'SUBMITTED', naslov: 'Probni zadatak',
  cena: { iznos: 1000 }, pokrivaMesta: 1, napomena: '', osnovaCene: 'TOTAL' });

async function harness() {
  let account = { user: { id: FIRST }, accountRevision: 1 }, focused = true;
  let params = {};
  let hold = null;
  const sessionListeners = new Set(), focusListeners = new Set(), paramListeners = new Set();
  const backListeners = new Set(), activityListeners = new Set(), readers = [], listReads = [], navigation = [];
  const source = { mojePrijave: async () => { throw Error('Whole-list read must not run'); }, mojePrijaveStrana: async request => {
    const owner = account.user.id, gate = hold;
    listReads.push({ owner, request });
    if (gate) await gate.promise;
    return { items: [row(owner), { ...row(owner), prijavaId: id(13) }], counts: { total: 2, attention: 0, active: 2, finished: 0 },
      cursor: null, hasMore: false, asOf: '2026-12-12T00:00:00Z' };
  } };
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => account, useSesija: () => React.useSyncExternalStore(
      fn => { sessionListeners.add(fn); return () => sessionListeners.delete(fn); }, () => account, () => account) },
    'src/store/uloga.ts': { useIzvor: () => source },
    'expo-router': { useRouter: () => ({ navigate: value => navigation.push(value), push: value => navigation.push(value),
      replace: value => navigation.push(value), back: () => navigation.push('back'), canGoBack: () => false }),
      useLocalSearchParams: () => React.useSyncExternalStore(
        fn => { paramListeners.add(fn); return () => paramListeners.delete(fn); }, () => params, () => params), useFocusEffect: fn => {
        const active = React.useSyncExternalStore(cb => { focusListeners.add(cb); return () => focusListeners.delete(cb); },
          () => focused, () => focused);
        React.useEffect(() => active ? fn() : undefined, [active, fn]);
      } },
    'src/data/applicationSelectionClientService.ts': { applicationSelectionErrors: {}, boundedApplicationSelectionRead: promise => promise },
    'src/data/applicationServiceOfferGate.ts': { applicationScopeV2Built: () => false, APPLICATION_SCOPE_V2_UNAVAILABLE_MESSAGE: '' },
    'src/data/myApplicationsClientService.ts': { readApplicationCommandState: async () => null,
      readExistingApplicationInterval: async () => ({ ok: true, podatak: { start: null, end: null,
        pricing: { rezimCene: 'OFFERS', pokrivenost: { ukupno: 2 } } } }), readStaleApplicationCapacity: async () => ({ ok: false }) },
    'src/data/myApplicationsView.ts': { applicationSection: () => 'active' },
    'src/data/ownApplicationsPage.ts': { ownApplicationsScope: () => 'ALL', OWN_APPLICATIONS_PAGE_LIMIT: 30 },
    'src/data/ru4Production.ts': { ru4Production: { resolveChangedApplication: async () => ({ ok: false }) } },
    'src/data/serverReceipt.ts': { positiveInteger: Number.isInteger, sameId: (a, b) => a === b },
    'src/data/needDetailPresentation.ts': { fixedApplicationPrice: () => null, readableTitle: title => title },
    'src/lib/idempotencija.ts': { noviZahtevId: () => 'request' },
    'src/lib/calendarTime.ts': { calendarInstant: () => null },
    'src/ui/v2/MyApplicationsPresentation.tsx': { MyApplicationsPresentation: p => React.createElement('MyApplicationsPresentation', p) },
    'src/ui/system/Poruka.tsx': { poruka: { show: () => {} } },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => {
      const [request, setRequest] = React.useState(null);
      const ask = React.useCallback(value => setRequest(value), []);
      const close = React.useCallback(() => setRequest(null), []);
      return { ask, close, sheet: request ? React.createElement('ConfirmSheet', request) : null };
    } },
    'src/hooks/useOwnedEditor.ts': { useOwnedEditor: read => {
      readers.push(read);
      const [state, setState] = React.useState({ data: null, loading: true, busy: false, error: null, uncertain: false });
      const refresh = React.useCallback(async () => {
        setState(s => ({ ...s, loading: true }));
        const result = await read();
        setState(s => ({ ...s, loading: false, data: result.ok ? result.podatak : null, error: result.ok ? null : result.poruka }));
      }, [read]);
      React.useEffect(() => { void refresh(); }, [refresh]);
      return { ...state, refresh, save: async command => {
        setState(s => ({ ...s, busy: true }));
        const result = await command();
        setState(s => ({ ...s, busy: false, data: result.ok ? result.podatak : s.data }));
      } };
    } },
  });
  h.native.AppState = { currentState: 'active', addEventListener: (_event, fn) => {
    activityListeners.add(fn); return { remove: () => activityListeners.delete(fn) };
  } };
  h.native.BackHandler = { addEventListener: (_event, fn) => {
    backListeners.add(fn); return { remove: () => backListeners.delete(fn) };
  } };
  const tree = await mount(h.load('src/app/(app)/moje-prijave.tsx').default, {});
  const props = () => nodes(tree, node => node.type === 'MyApplicationsPresentation')[0].props;
  const question = () => nodes(tree, node => node.type === 'ConfirmSheet')[0]?.props;
  const flush = () => RTR.act(async () => { await tick(); });
  return { tree, props, question, flush, readers, listReads, navigation, row,
    gate() { hold = deferred(); return hold; }, ungate() { hold = null; },
    async account(id) { await RTR.act(async () => { account = { user: { id }, accountRevision: account.accountRevision + 1 };
      for (const fn of [...sessionListeners]) fn(); await tick(); }); },
    async focus(value) { await RTR.act(async () => { focused = value; for (const fn of [...focusListeners]) fn(); await tick(); }); },
    async activity(state) { await RTR.act(async () => { h.native.AppState.currentState = state;
      for (const fn of [...activityListeners]) fn(state); await tick(); }); },
    async destination(prijavaId) { await RTR.act(async () => { params = { prijavaId };
      for (const fn of [...paramListeners]) fn(); await tick(); }); },
    listenerCounts: () => [backListeners.size, activityListeners.size],
    async stop() { await unmount(tree); assert.deepEqual([backListeners.size, activityListeners.size], [0, 0]); },
  };
}

test('account switch retires an old read and captured card action', async () => {
  const h = await harness();
  try {
    await h.flush();
    assert.equal(h.props().rows[0].prijavaId, row(FIRST).prijavaId);
    assert.equal(h.listReads.length, 1, 'publishing the session does not restart the editor read');
    assert.deepEqual(h.listenerCounts(), [1, 2]);
    const oldAction = h.props().onReview, oldReader = h.readers.at(-1);
    const gate = h.gate();
    let pending;
    await RTR.act(async () => { pending = oldReader(); await tick(); });
    h.ungate();
    await h.account(SECOND);
    await RTR.act(async () => { oldAction(row(FIRST)); });
    assert.equal(h.props().expanded, null);
    await RTR.act(async () => { gate.resolve(); await tick(); });
    assert.equal((await pending).kod, 'STALE_READ');
    assert.equal(h.props().rows[0].prijavaId, row(SECOND).prijavaId);
    assert.deepEqual(h.listenerCounts(), [1, 2]);
    assert.deepEqual(h.navigation, []);
  } finally { await h.stop(); }
});

test('blur retires a pending read and the old callback cannot reopen its card', async () => {
  const h = await harness();
  try {
    await h.flush();
    await RTR.act(async () => { h.props().onReview(row(FIRST)); });
    assert.equal(h.props().expanded, row(FIRST).prijavaId);
    const oldAction = h.props().onReview, oldReader = h.readers.at(-1), gate = h.gate();
    let pending;
    await RTR.act(async () => { pending = oldReader(); await tick(); });
    await h.focus(false);
    await RTR.act(async () => { oldAction(row(FIRST)); gate.resolve(); await tick(); });
    assert.equal((await pending).kod, 'STALE_READ');
    assert.equal(h.props().expanded, null);
    assert.deepEqual(h.props().rows, []);
    assert.deepEqual(h.navigation, []);
  } finally { await h.stop(); }
});

test('a named destination waits for explicit discard of an unsaved offer', async () => {
  const h = await harness();
  try {
    await h.flush();
    await RTR.act(async () => { h.props().onReview(row(FIRST)); });
    await RTR.act(async () => { h.props().onEdit(row(FIRST)); await tick(); });
    assert.equal(h.props().draft.note, '');
    await RTR.act(async () => { h.props().onChange({ ...h.props().draft, note: 'Nesačuvana napomena' }); });
    await h.destination(id(13));
    await h.flush();
    assert.equal(h.props().expanded, row(FIRST).prijavaId);
    assert.equal(h.props().draft.note, 'Nesačuvana napomena');
    assert.equal(h.question().title, 'Otvoriti drugu prijavu?');
    await RTR.act(async () => { h.question().onConfirm(); await tick(); });
    assert.equal(h.props().expanded, id(13));
    assert.equal(h.props().draft, null);
    assert.equal(h.listReads.length, 1, 'destination and discard do not loop through server reads');
    assert.deepEqual(h.listenerCounts(), [1, 2]);
  } finally { await h.stop(); }
});

test('background retires old actions and resume performs one owned read', async () => {
  const h = await harness();
  try {
    await h.flush();
    const oldAction = h.props().onReview;
    await h.activity('background');
    await RTR.act(async () => { oldAction(row(FIRST)); });
    assert.deepEqual(h.props().rows, []);
    assert.equal(h.props().expanded, null);
    await h.activity('active');
    await h.flush();
    assert.equal(h.listReads.length, 2);
    assert.equal(h.props().rows[0].prijavaId, row(FIRST).prijavaId);
    assert.deepEqual(h.listenerCounts(), [1, 2]);
  } finally { await h.stop(); }
});
