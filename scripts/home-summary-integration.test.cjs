'use strict';
// Actual production route, composer and page owner. Native hosts
// and RPC transport are substitutes: this is not Android or hosted Auth proof.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, nodes, target, press, unmount } = require('./ux-component-harness.cjs');
const ID = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = ID(1), B = ID(2), AT = '2026-11-08T10:00:00.000001Z', CREATED = '2026-11-08T09:00:00.123456Z';
const known = value => ({ kind: 'known', value });
const dataSeams = { 'src/store/sesija.ts': { sesijaSada: () => ({}) }, 'src/ui/system/Skeleton.tsx': { SkeletonList: 'SkeletonList' }, 'src/ui/agreements/AgreementTaskCard.tsx': { AgreementTaskCard: 'AgreementTaskCard' },
  'src/data/supabaseClient.ts': { supabaseKlijent: () => { throw Error('Unexpected transport'); } } };
const row = n => ({ id: ID(n), needId: ID(n + 10000), version: 2, title: `Saradnja ${n}`, reason: 'TERM', changeId: null, createdAt: CREATED });
function summary(extra = {}) {
  return { schemaVersion: 1, accountId: A, asOf: AT,
    counts: { hasAny: true, active: 46, upcoming: 1, withoutExactTerm: 45, awaitingFinish: 0, remainingThisWeek: 0 },
    next: { id: ID(500), needId: ID(10500), version: 3, title: 'Sledeća potvrđena saradnja', role: 'narucilac',
      counterpartProfileId: ID(50), counterpartName: 'Miloš Šljivić', startAt: '2030-11-09T10:00:00Z', endAt: null },
    ratings: { due: 1, agreementId: ID(700) },
    prompts: { total: 45, changes: 0, terms: 45, items: Array.from({ length: 4 }, (_, i) => row(9000 - i)) }, ...extra };
}
const pure = createHarness(dataSeams), { composeHome } = pure.load('src/data/homeSnapshot.ts');
const compose = (s = summary()) =>
  composeHome({ needs: known([]), applications: known([]), agreements: known(s) }, Date.parse(AT), 'Europe/Belgrade');

test('Home summary retains history-only hasAny and independent ratings', () => {
  const s = summary({ counts: { hasAny: true, active: 0, upcoming: 0, withoutExactTerm: 0, awaitingFinish: 0, remainingThisWeek: 0 },
    next: null, prompts: { total: 0, changes: 0, terms: 0, items: [] } });
  const home = compose(s);
  assert.equal(home.firstRun, false); assert.equal(home.agreements.kind, 'known'); assert.deepEqual(home.agreements.value.rows, []);
  assert.equal(home.ratingsDue, 1); assert.equal(home.ratingDueAgreementId, ID(700)); assert.equal(home.partial, false);
  assert.equal(compose({ ...s, ratings: { due: 0, agreementId: null } }).firstRun, false);
});
test('Home uses exact bounded next/counts and never invents a full commercial Agreement projection', () => {
  const home = compose(summary({ counts: { ...summary().counts, remainingThisWeek: 9, upcoming: 10 } }));
  assert.equal(home.agreements.value.rows.length, 1); assert.equal(home.agreements.value.rows[0].target.agreementId, ID(500));
  assert.equal(home.agreements.value.more, 45); assert.match(home.agreements.value.rows[0].raspored.more, /9 Dogovora/);
  assert.equal(home.agreements.value.rows[0].appointment.counterpartInitials, 'MŠ');
  assert.equal(home.agreements.value.rows[0].appointment.roleLabel, 'Vaš zadatak');
  assert.equal(home.agreementItems, undefined);
});
test('Home summary does not mistake a start-only term for an unagreed term or a full window', () => {
  const home = compose();
  assert.match(home.agreements.value.rows[0].raspored.when, /od 11:00/);
  const quiet = compose(summary({ next: null, counts: { hasAny: true, active: 46, upcoming: 0, withoutExactTerm: 45, awaitingFinish: 1, remainingThisWeek: 0 } }));
  assert.deepEqual(quiet.agreements.value.rows, []); assert.equal(quiet.agreements.value.more, 46);
  assert.match(quiet.agreements.value.quietLine, /45 Dogovora bez tačnog termina/); assert.match(quiet.agreements.value.quietLine, /1 Dogovor čeka završetak/);
});
test('Home cannot keep calling an expired retained appointment next or invent its successor', () => {
  const s = summary({ next: { ...summary().next, startAt: '2026-11-08T09:00:00Z', endAt: '2026-11-08T10:01:00Z' } });
  const home = composeHome({ needs: known([]), applications: known([]), agreements: known(s) }, Date.parse('2026-11-08T10:01:00Z'));
  assert.equal(home.agreements.kind, 'unavailable'); assert.equal(home.partial, true); assert.equal(home.firstRun, false);
  assert.equal(home.ratingsDue, 1);
});

test('ProductSheet resets only a changed bounded page viewport and keeps the dialog mounted', async () => {
  const h = createHarness(), scrolls = []; let mounts = 0;
  h.native.Modal = p => { React.useEffect(() => { mounts++; }, []); return React.createElement('Modal', p, p.children); };
  h.native.Pressable = 'Pressable'; h.native.KeyboardAvoidingView = 'KeyboardAvoidingView';
  h.native.ScrollView = React.forwardRef((p, ref) => {
    React.useImperativeHandle(ref, () => ({ scrollTo: value => scrolls.push(value) }), []);
    return React.createElement('NativeScrollView', p, p.children);
  });
  h.stubs['react-native-gesture-handler'] = { GestureHandlerRootView: 'GestureHandlerRootView' };
  h.stubs['react-native-safe-area-context'] = { SafeAreaInsetsContext: React.createContext(null) };
  h.stubs['src/hooks/useSystemReducedMotion.ts'] = { useSystemReducedMotion: () => true };
  h.stubs['src/ui/system/tokens.ts'].sheetLift = { detached: {} };
  h.stubs['react-native-reanimated'] = { ...h.stubs['react-native-reanimated'], __esModule: true,
    cancelAnimation: () => {}, useSharedValue: value => { const shared = { value, get: () => shared.value, set: next => { shared.value = typeof next === 'function' ? next(shared.value) : next; } }; return shared; } };
  const C = h.load('src/ui/product/ProductSheet.tsx').ProductSheet, props = { onClose: () => {}, children: () => null };
  const r = await mount(C, props); assert.equal(scrolls.length, 0);
  await RTR.act(async () => r.update(React.createElement(C, { ...props, contentKey: 'first' })));
  assert.deepEqual(scrolls, [{ y: 0, animated: false }]);
  await RTR.act(async () => r.update(React.createElement(C, { ...props, contentKey: 'first', title: 'Updated copy' })));
  assert.equal(scrolls.length, 1);
  await RTR.act(async () => r.update(React.createElement(C, { ...props, contentKey: 'second' })));
  assert.equal(scrolls.length, 2); assert.equal(mounts, 1); await unmount(r);
});
test('Home shows each activity once: no redundant next appointment or duplicated list shortcuts', async () => {
  const h = createHarness(dataSeams);
  const C = h.load('src/ui/home/HomePresentation.tsx').HomePresentation, noop = () => {};
  const r = await mount(C, { home: compose(), active: true, loading: false, refreshing: false, error: false,
    onPublish: noop, onEarn: noop, onProfile: noop, onOpen: noop, onRatings: noop, onMyTasks: noop, onMyApplications: noop, onRefresh: noop });
  assert.equal(nodes(r, n => n.type === 'Section' && n.props.title === 'Sledeće').length, 0);
  assert.equal(nodes(r, n => n.type === 'Section' && n.props.title === 'Čeka Vas').length, 0);
  assert.equal(nodes(r, n => n.type === 'MineRow').length, 0);
  const labels = nodes(r, n => typeof n.props?.title === 'string' || typeof n.props?.label === 'string' || typeof n.props?.accessibilityLabel === 'string')
    .map(n => [n.props.title, n.props.label, n.props.accessibilityLabel].filter(v => typeof v === 'string').join(' ')).join(' | ');
  assert.doesNotMatch(labels, /Čeka Vas|Prikažite pregled obaveza|Saradnja 9000|Ocenite/);
  for (const name of ['TaskCard', 'OwnTaskCard', 'ApplicationCard']) assert.equal(nodes(r, n => n.type === name).length, 0);
  await unmount(r);
});
test('Home puts active agreements before matching opportunities and offers a truthful all-tasks link', async () => {
  const h = createHarness(dataSeams);
  const C = h.load('src/ui/home/HomePresentation.tsx').HomePresentation, noop = () => {};
  const r = await mount(C, { home: { ...compose(), opportunityItems: [{ id: ID(1) }], agreementItems: [{ id: ID(2) }] },
    active: true, loading: false, refreshing: false, error: false, onPublish: noop, onEarn: noop,
    onProfile: noop, onOpen: noop, onRatings: noop, onMyTasks: noop, onMyApplications: noop, onRefresh: noop });
  const sections = nodes(r, n => n.type === 'Section').map(n => n.props.title);
  assert.ok(sections.indexOf('Aktuelni dogovori') < sections.indexOf('Za mene'));
  assert.equal(nodes(r, n => n.type === 'Section' && n.props.title === 'Za mene')[0].props.action.label, 'Svi zadaci');
  await unmount(r);
});

async function routeHarness({ initialFailure = false, pendingSummary = null, allFailure = false,
  optionalCards = false, pendingOptionalRefresh = null } = {}) {
  const calls = [], states = new Set(), navigation = [], session = { user: { id: A }, accountRevision: 1 };
  let failSummary = initialFailure, failOptional = false, opportunityReads = 0;
  const source = {
    mojePotrebe: async () => { if (allFailure) throw Error('NETWORK_ERROR'); return []; },
    mojePotrebeZaPocetnu: async () => { if (allFailure) throw Error('NETWORK_ERROR'); return []; },
    mojePrijaveStrana: async (request, options) => { calls.push(['applications', request, options]);
      if (allFailure) throw Error('NETWORK_ERROR');
      return { counts: { total: 0, active: 0, attention: 0, finished: 0 }, items: [] }; },
    dogovoriZaPocetnu: async options => { calls.push(['summary', options]); if (pendingSummary) await pendingSummary.promise;
      if (failSummary || allFailure) throw Error('MISSING_RPC');
      const accountId = session.user.id;
      return summary({ accountId, next: { ...summary().next, id: accountId === B ? ID(501) : ID(500) } }); },
    mojiDogovori: async () => assert.fail('Home must not read ALL Agreement history'),
    prilikeZaPocetnu: async () => { if (opportunityReads++ > 0 && pendingOptionalRefresh) await pendingOptionalRefresh.promise;
      if (failOptional) throw Error('NETWORK_ERROR'); return optionalCards ? [{ id: ID(801) }] : []; },
    mojiDogovoriStrana: async () => { if (failOptional) throw Error('NETWORK_ERROR');
      return { items: optionalCards ? [{ items: [{ id: ID(802) }] }] : [] }; },
    mojRadnikProfil: async () => null,
  };
  const h = createHarness({
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/uloga.ts': { useIzvor: () => source, izvorSada: () => source },
    'src/data/aiCorrectionIntent.ts': { rememberAiCorrection: () => null },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => ID(999) },
    'expo-router': { router: { navigate: x => navigation.push(x), push: x => navigation.push(x) }, useFocusEffect: fn => React.useEffect(fn, [fn]) },
  });
  h.native.AppState = { currentState: 'active', addEventListener: (_, fn) => { states.add(fn); return { remove: () => states.delete(fn) }; } };
  for (const [file, name] of [['src/ui/home/HomePresentation.tsx', 'HomePresentation'], ['src/ui/home/IntakeResume.tsx', 'IntakeResume'],
    ['src/ui/media/ContextPhotos.tsx', 'ProfilePhoto'], ['src/ui/system/ActualUserAvatar.tsx', 'ActualUserAvatar']]) h.stubs[file] = { [name]: h.host(name) };
  const C = h.load('src/app/(app)/index.tsx').default, r = await mount(C, {});
  const props = () => nodes(r, n => n.type === 'HomePresentation')[0].props;
  return { r, C, h, calls, props, states, source, session, navigation, fail: () => { failSummary = true; },
    failOptional: () => { failOptional = true; }, stop: () => unmount(r) };
}
test('Home shows a finished section while the Dogovori summary is still waiting', async () => {
  const pendingSummary = deferred(), h = await routeHarness({ pendingSummary });
  // Owner, 05.12.2026 ("kartice skaču"): the first paint waits for every read, but never longer than FIRST_PAINT_WAIT_MS.
  assert.equal(h.props().home, null, 'within the wait the sections do not land one by one');
  assert.equal(h.props().loading, true);
  await RTR.act(async () => { await new Promise(resolve => setTimeout(resolve, 1250)); });
  assert.equal(h.props().home?.mine.tasks.kind, 'known', 'own tasks must not wait for the slower Dogovori read');
  assert.equal(h.props().home?.mine.applications.kind, 'known');
  assert.equal(h.props().home?.firstRun, false, 'unknown Dogovori must not look like a new account');
  assert.equal(h.props().loading, true, 'the slower summary is still pending');
  await RTR.act(async () => pendingSummary.resolve());
  assert.equal(h.props().home.agreements.kind, 'known');
  await h.stop();
});
test('Home with all core reads failed and an empty optional carousel reports a failed read', async () => {
  const h = await routeHarness({ allFailure: true });
  assert.equal(h.props().home, null);
  assert.equal(h.props().error, true);
  await h.stop();
});
test('Home presentation does not call an unfinished section a failure', async () => {
  const h = createHarness(dataSeams), C = h.load('src/ui/home/HomePresentation.tsx').HomePresentation;
  const noop = () => {}, home = composeHome({ needs: known([]), applications: known([]), agreements: { kind: 'unavailable' } });
  const r = await mount(C, { home, active: true, loading: true, refreshing: false, error: false,
    onPublish: noop, onEarn: noop, onProfile: noop, onOpen: noop, onRatings: noop,
    onMyTasks: noop, onMyApplications: noop, onRefresh: noop });
  assert.equal(nodes(r, n => n.props?.testID === 'home-recovery').length, 0);
  assert.equal(nodes(r, n => n.type === 'Unavailable').length, 0);
  await unmount(r);
});
test('Mounted Home retains its verified summary on partial refresh failure without ALL fallback', async () => {
  const h = await routeHarness();
  assert.deepEqual(h.calls.map(c => c[0]).filter(name => name === 'applications' || name === 'summary'), ['applications', 'summary']);
  const applicationRead = h.calls.find(c => c[0] === 'applications');
  assert.ok(applicationRead[2]?.signal instanceof AbortSignal, 'application page must receive its section cancellation signal');
  assert.equal(applicationRead[2].signal.aborted, true, 'completed application read retires its transport signal');
  assert.equal(h.calls.some(c => c[0] === 'attention' || c[0] === 'prompts'), false, 'Home no longer reads "Čeka Vas"');
  assert.equal(h.calls[0][1].limit, 6); assert.equal(h.props().home.agreements.value.rows.length, 1);
  assert.equal(h.props().home.ratingsDue, 1);
  h.fail(); await RTR.act(async () => h.props().onRefresh());
  assert.equal(h.props().home.agreements.kind, 'known'); assert.equal(h.props().stale, true);
  assert.equal(h.props().home.agreements.value.rows[0].target.agreementId, ID(500));
  assert.deepEqual(h.calls.map(c => c[0]).filter(name => name === 'applications' || name === 'summary'), ['applications', 'summary', 'applications', 'summary']); await h.stop();
});
test('Mounted Home labels retained optional cards when only their refresh fails', async () => {
  const pendingOptionalRefresh = deferred(), h = await routeHarness({ optionalCards: true, pendingOptionalRefresh });
  assert.deepEqual(h.props().home.opportunityItems.map(item => item.id), [ID(801)]);
  assert.deepEqual(h.props().home.agreementItems.map(item => item.id), [ID(802)]);
  assert.equal(h.props().stale, false);
  h.failOptional(); await RTR.act(async () => h.props().onRefresh());
  assert.equal(h.props().refreshing, true, 'overview refresh still waits for its optional card read');
  await RTR.act(async () => pendingOptionalRefresh.resolve());
  assert.equal(h.props().refreshing, false);
  assert.deepEqual(h.props().home.opportunityItems.map(item => item.id), [ID(801)]);
  assert.deepEqual(h.props().home.agreementItems.map(item => item.id), [ID(802)]);
  assert.equal(h.props().stale, true, 'retained carousel cards must be identified as the last read');
  await h.stop();
});
test('Mounted Home initial missing summary stays unavailable, never an empty account or an ALL fallback', async () => {
  const h = await routeHarness({ initialFailure: true });
  assert.equal(h.props().home.agreements.kind, 'unavailable'); assert.equal(h.props().home.partial, true);
  assert.equal(h.props().home.firstRun, false); assert.deepEqual(h.calls.map(c => c[0]).filter(name => name === 'applications' || name === 'summary'), ['applications', 'summary']); await h.stop();
});
test('Mounted Home focus, account revision and source ownership retire stale navigation callbacks', async () => {
  const h = await routeHarness(), old = h.props();
  await RTR.act(async () => { h.h.native.AppState.currentState = 'background'; for (const fn of [...h.states]) fn('background'); });
  assert.equal(h.props().home, null);
  await RTR.act(async () => old.onOpen({ kind: 'AGREEMENT', agreementId: ID(500) })); assert.equal(h.navigation.length, 0);
  await RTR.act(async () => { h.h.native.AppState.currentState = 'active'; for (const fn of [...h.states]) fn('active'); });
  const active = h.props();
  await RTR.act(async () => { h.session.user = { id: B }; h.session.accountRevision++; h.r.update(React.createElement(h.C)); });
  await RTR.act(async () => active.onOpen({ kind: 'AGREEMENT', agreementId: ID(500) })); assert.equal(h.navigation.length, 0);
  assert.equal(h.props().home.agreements.value.rows[0].target.agreementId, ID(501), 'the new account owns a distinct agreement read');
  await RTR.act(async () => h.props().onOpen({ kind: 'AGREEMENT', agreementId: ID(501) }));
  assert.deepEqual(h.navigation, [{ pathname: '/dogovor/[id]', params: { id: ID(501) } }], 'the current account may open its own agreement');
  await RTR.act(async () => { h.session.user = { id: A }; h.session.accountRevision++; h.r.update(React.createElement(h.C)); });
  assert.equal(h.props().home.agreements.value.rows[0].target.agreementId, ID(500)); await h.stop();
});

test('Own task page service contract forwards Home cancellation through the receipt and RPC transport', () => {
  const fs = require('node:fs');
  const service = fs.readFileSync('src/data/needClientService.ts', 'utf8');
  const ports = fs.readFileSync('src/data/ports.ts', 'utf8');
  assert.match(ports, /mojePotrebeStrana\(request: OwnTasksPageRequest, options\?: \{ signal\?: AbortSignal \}\)/);
  assert.doesNotMatch(ports + service, /includeUrgency|readNeedUrgencies/);
  assert.match(service, /const signal = options\?\.signal;[\s\S]*?if \(signal\?\.aborted\) throw new Error\('OWN_TASKS_PAGE_RETIRED'\);[\s\S]*?readOwnedResult\(\{[\s\S]*?signal,[\s\S]*?request: readSignal =>[\s\S]*?rpc\.abortSignal\(readSignal\)/);
  assert.match(service, /if \(signal\?\.aborted\) throw new Error\('OWN_TASKS_PAGE_RETIRED'\);\n    if \(!result\.ok\) throw new Error\(result\.kod\);/);
});


test('Own task page cancellation settles an abort-ignoring receipt and is classified as retirement', async () => {
  const fs = require('node:fs');
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => ({ user: { id: A }, accountRevision: 1 }) },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({}) },
  });
  const { readOwnedResult } = h.load('src/data/serverReceipt.ts');
  const controller = new AbortController();
  let transportSignal, resolveTransport;
  const receiptPromise = readOwnedResult({
    signal: controller.signal,
    request: signal => {
      transportSignal = signal;
      return new Promise(resolve => { resolveTransport = resolve; });
    },
    decode: value => value === 'valid' ? value : null,
    errors: {}, fallback: 'OWN_TASKS_PAGE_UNAVAILABLE', invalid: 'OWN_TASKS_PAGE_INVALID',
  });
  controller.abort();
  const receipt = await receiptPromise;
  assert.equal(transportSignal.aborted, true, 'the owned RPC transport must receive cancellation');
  assert.equal(receipt.ok, false);
  assert.equal(receipt.kod, 'OWN_TASKS_PAGE_UNAVAILABLE', 'the receipt helper fails closed when transport ignores abort');
  resolveTransport({ data: 'valid', error: null });
  await Promise.resolve();
  assert.equal(receipt.ok, false, 'a late successful response cannot replace the cancelled receipt');

  const service = fs.readFileSync('src/data/needClientService.ts', 'utf8');
  const start = service.indexOf('const result = await readOwnedResult({', service.indexOf('async mojePotrebeStrana'));
  const retired = service.indexOf("if (signal?.aborted) throw new Error('OWN_TASKS_PAGE_RETIRED');", start);
  const unavailable = service.indexOf('if (!result.ok) throw new Error(result.kod);', start);
  assert.ok(start >= 0 && retired > start && unavailable > retired,
    'service must classify an aborted page as retired before exposing the receipt fallback');
});
