'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('agreement pager switches filters immediately and debounces only a nonempty query', async () => {
  const timers = new Map(); let timerId = 0;
  const schedule = (fn, delay) => { const id = ++timerId; timers.set(id, { fn, delay }); return id; };
  const cancel = id => timers.delete(id);
  const scopeOf = view => JSON.stringify([view.section, view.role, view.outcome, view.confirmationOnly, view.query]);
  const h = createHarness({
    'src/data/ownAgreementGroupsPage.ts': {
      OWN_AGREEMENT_PAGE_LIMIT: 20, ownAgreementScope: scopeOf,
      ownAgreementViewFromScope: scope => {
        const [section, role, outcome, confirmationOnly, query] = JSON.parse(scope);
        return { section, role, outcome, confirmationOnly, query };
      },
    },
    'src/data/pagedListPager.ts': { createPagedListPager: () => ({}) },
    'src/hooks/usePagedList.ts': { usePagedList: (_create, scope) => ({ state: { scope }, pager: {} }) },
  }, { 'src/hooks/useOwnAgreementGroupsPager.ts': { setTimeout: schedule, clearTimeout: cancel } });
  const usePager = h.load('src/hooks/useOwnAgreementGroupsPager.ts').useOwnAgreementGroupsPager;
  const read = async () => { throw new Error('The scoped pager is stubbed'); };
  const base = { section: 'active', role: 'all', outcome: 'all', confirmationOnly: false, query: '' };
  const Probe = ({ view }) => {
    const value = usePager(read, view);
    return React.createElement('Pager', { scope: value.state.scope, inView: value.inView });
  };
  const tree = await mount(Probe, { view: base });
  const shown = () => tree.root.findByType('Pager').props;
  assert.equal(shown().scope, scopeOf(base));
  assert.equal(shown().inView, true);

  const history = { ...base, section: 'history' };
  await RTR.act(async () => tree.update(React.createElement(Probe, { view: history })));
  assert.equal(shown().scope, scopeOf(history));
  assert.equal(shown().inView, true);
  assert.equal(timers.size, 0, 'filter change has no debounce timer');

  const searching = { ...history, query: 'selidba' };
  await RTR.act(async () => tree.update(React.createElement(Probe, { view: searching })));
  assert.equal(shown().scope, scopeOf(history));
  assert.equal(shown().inView, false);
  assert.equal(timers.size, 1);
  assert.equal([...timers.values()][0].delay, 250);

  const otherRole = { ...searching, role: 'uskocer' };
  await RTR.act(async () => tree.update(React.createElement(Probe, { view: otherRole })));
  assert.equal(shown().scope, scopeOf(otherRole));
  assert.equal(shown().inView, true);
  assert.equal(timers.size, 0, 'old search timer is retired by the new filter');

  const clearing = { ...otherRole, query: '' };
  await RTR.act(async () => tree.update(React.createElement(Probe, { view: clearing })));
  assert.equal(shown().scope, scopeOf(clearing));
  assert.equal(timers.size, 0, 'clearing search is immediate');
  await unmount(tree);
});

test('arriving action form opens once from the owned READY notification', async () => {
  let session = { user: { id: 'account-a' }, accountRevision: 1 };
  let onAppState;
  const instances = [];
  const initial = { phase: 'LOADING', snapshot: null, journal: null, error: null, message: null, canRetry: false, needsReentry: false };
  class Controller {
    constructor(args) { this.args = args; this.state = initial; this.disposed = false; instances.push(this); }
    snapshot() { return this.state; }
    subscribe(fn) { this.listener = fn; return () => { this.listener = null; }; }
    load() { return Promise.resolve(); }
    dispose() { this.disposed = true; }
    emit(state) { this.state = state; this.listener?.(); }
  }
  const drafts = new Map();
  const h = createHarness({
    '@react-native-async-storage/async-storage': { default: {} },
    'expo-router': { router: { canGoBack: () => false, replace: () => {} }, useFocusEffect: fn => React.useEffect(fn, [fn]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => 'request-id' },
    'src/lib/calendarTime.ts': { calendarInstant: () => 0 },
    'src/lib/dogovorenoVreme.ts': { DOGOVORENA_ZONA: 'Europe/Belgrade' },
    'src/ui/calendar/calendarPresentation.ts': { zonedParts: () => ({ date: '', time: '' }), civilInstant: () => ({ value: null }) },
    'src/ui/agreements/AgreementActionsPresentation.tsx': { AgreementActionsPresentation: p => React.createElement('Actions', p) },
    'src/ui/agreements/AgreementActionsController.ts': { AgreementActionsController: Controller },
    'src/ui/agreements/MutualCancelSection.tsx': { MutualCancelSection: () => null },
    'src/ui/agreements/agreementActionsModel.ts': { journalFor: () => ({}), normalizeAgreementCommand: x => x, validProposal: () => true },
    'src/ui/agreements/agreementUnsentDraft.ts': {
      agreementUnsentDraftScope: (account, revision, agreement) => `${account}:${revision}:${agreement}`,
      readAgreementUnsentDraft: scope => drafts.get(scope) ?? null,
      clearAgreementUnsentDraft: scope => drafts.delete(scope),
      rememberAgreementUnsentDraft: (scope, version, form) => drafts.set(scope, { agreementVersion: version, form }),
    },
  });
  h.native.AppState = { currentState: 'active', addEventListener: (_event, listener) => { onAppState = listener; return { remove() {} }; } };
  h.native.BackHandler = { addEventListener: () => ({ remove() {} }) };
  const Screen = h.load('src/ui/agreements/AgreementActionsScreen.tsx').AgreementActionsScreen;
  const Shell = ({ owner, start = 'PROPOSE' }) => React.createElement(Screen, { key: owner, agreementId: 'agreement-1', start });
  const ready = version => ({ ...initial, phase: 'READY', snapshot: {
    agreementVersion: version, terms: { priceRsd: 1200, scopeNote: 'Selidba', startsAt: null, endsAt: null },
    actions: { canProposeChange: true, canCancel: true }, agreementStatus: 'DRAFT',
  } });
  const tree = await mount(Shell, { owner: 'account-a:1' });
  const shown = () => tree.root.findByType('Actions').props;
  assert.equal(shown().form, null);
  await RTR.act(async () => instances[0].emit(ready(1)));
  assert.equal(shown().form.kind, 'PROPOSE');
  const firstToken = shown().form.token;
  await RTR.act(async () => onAppState('active'));
  assert.equal(instances.length, 1, 'duplicate active signal must not reload the agreement controller');
  assert.equal(shown().form.token, firstToken, 'duplicate active signal keeps the draft open');
  await RTR.act(async () => instances[0].emit(ready(2)));
  assert.equal(shown().form.token, firstToken, 'a refresh does not recreate the editor');
  await RTR.act(async () => shown().onCloseForm());
  assert.equal(shown().form, null);
  await RTR.act(async () => instances[0].emit(ready(3)));
  assert.equal(shown().form, null, 'the arrival intent is consumed once');

  await RTR.act(async () => {
    session = { user: { id: 'account-b' }, accountRevision: 2 };
    tree.update(React.createElement(Shell, { owner: 'account-b:2' }));
  });
  assert.equal(instances[0].disposed, true);
  await RTR.act(async () => instances[0].emit(ready(4)));
  assert.equal(shown().form, null, 'retired account cannot restore its form');
  await RTR.act(async () => instances[1].emit(ready(1)));
  assert.equal(shown().form.kind, 'PROPOSE');
  await RTR.act(async () => { h.native.AppState.currentState = 'background'; onAppState('background'); });
  assert.equal(instances[1].disposed, true);
  await RTR.act(async () => { h.native.AppState.currentState = 'active'; onAppState('active'); });
  assert.equal(instances.length, 3, 'a real foreground return opens one fresh owned controller');
  await RTR.act(async () => instances[2].emit(ready(2)));
  assert.equal(shown().form.kind, 'PROPOSE');
  await RTR.act(async () => {
    shown().onEdit({ price: '2700', priceChanged: true });
    shown().onEdit({ reason: 'Dodatna prostorija' });
  });
  assert.equal(shown().form.price, '2700');
  assert.equal(shown().form.reason, 'Dodatna prostorija');
  await RTR.act(async () => tree.update(React.createElement(Shell, { owner: 'account-b:2', start: 'CANCEL' })));
  await RTR.act(async () => instances[3].emit(ready(2)));
  assert.equal(shown().form, null, 'explicit cancellation shows both choices despite an unsent change');
  assert.equal(shown().review, null);
  assert.equal(drafts.get('account-b:2:agreement-1').form.price, '2700');
  await unmount(tree);
});
