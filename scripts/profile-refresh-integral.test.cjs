'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, nodes, unmount } = require('./ux-component-harness.cjs');
const noop = () => {};
const shown = (tree, type) => nodes(tree, node => node.type === type)[0];

function focusHarness(extra) {
  const visits = new Set(), appListeners = new Set();
  const h = createHarness({
    'expo-router': { router: {}, useFocusEffect: callback => React.useEffect(() => {
      const visit = { callback, cleanup: callback() }; visits.add(visit);
      return () => { visit.cleanup?.(); visits.delete(visit); };
    }, [callback]) },
    ...extra,
  });
  h.native.AppState = { currentState: 'active', addEventListener: (_event, listener) => {
    appListeners.add(listener); return { remove: () => appListeners.delete(listener) };
  } };
  return { h, refocus: () => RTR.act(async () => {
    for (const visit of visits) { visit.cleanup?.(); visit.cleanup = visit.callback(); }
  }), appState: next => RTR.act(async () => {
    h.native.AppState.currentState = next;
    for (const listener of appListeners) listener(next);
  }) };
}

function profileHarness({ requesterMissing = false, worker = null } = {}) {
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  const identityReads = [], publicReads = [];
  let identityFailure = false;
  const source = { mojRadnikProfil: async () => worker };
  const { h, refocus, appState } = focusHarness({
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/uloga.ts': { useIzvor: () => source },
    'src/data/ownProfileClientService.ts': { ownProfileClientService: { read: async accountId => {
      identityReads.push(accountId);
      if (identityFailure) throw new Error('OFFLINE');
      if (requesterMissing) return null;
      return { accountId, profileId: `${accountId}-profile`, kind: 'REQUESTER', ime: accountId, grad: null, stanje: 'ACTIVE' };
    } } },
    'src/data/publicProfileClientService.ts': { publicProfileClientService: { javniProfil: (profileId, signal) => {
      const read = deferred(); publicReads.push({ profileId, signal, read }); return read.promise;
    } } },
    'src/data/authClientService.ts': { authClientService: {} },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ close: noop, sheet: null }) },
    'src/hooks/useWorkerExecutionModes.ts': { useWorkerExecutionModes: () => ({ view: null }) },
  });
  for (const [file, name] of [
    ['src/ui/profile/ProfileHubPresentation.tsx', 'ProfileHub'],
    ['src/ui/system/PublicProfileSheet.tsx', 'PublicProfileSheet'],
    ['src/ui/media/ContextPhotos.tsx', 'ProfilePhoto'],
    ['src/ui/profile/ProfileWorkSummary.tsx', 'ProfileWorkSummary'],
    ['src/ui/reviews/AccountReputation.tsx', 'AccountReputation'],
  ]) h.stubs[file] = { [name]: h.host(name), PROFILE_AVATAR: 48 };
  return { h, refocus, appState, session, publicReads, identityReads, failIdentity: value => { identityFailure = value; } };
}

test('profile identity retains the verified snapshot on failed refresh and exposes a working retry', async () => {
  const f = profileHarness(), C = f.h.load('src/app/(app)/profil.tsx').default;
  const tree = await mount(C, {});
  try {
    assert.equal(shown(tree, 'ProfileHub').props.identity.name, 'account-a');
    f.failIdentity(true);
    await f.refocus();
    const identity = shown(tree, 'ProfileHub').props.identity;
    assert.equal(identity.state, 'ready');
    assert.equal(identity.name, 'account-a');
    assert.equal(identity.refreshError, true, 'a failed silent refresh must be visible without clearing the valid identity');
    f.failIdentity(false);
    await RTR.act(async () => identity.onRefresh());
    assert.equal(shown(tree, 'ProfileHub').props.identity.refreshError, false);
    assert.equal(f.identityReads.length, 3);
    f.session.user = { id: 'account-b' }; f.session.accountRevision++;
    await RTR.act(async () => tree.update(React.createElement(C)));
    assert.equal(shown(tree, 'ProfileHub').props.identity.name, 'account-b', 'retention never crosses an account epoch');
  } finally { await unmount(tree); }
});

test('own public profile re-read retains data only within its visit; absence clears it and closing aborts the read', async () => {
  const f = profileHarness(), C = f.h.load('src/app/(app)/profil.tsx').default;
  const tree = await mount(C, {});
  try {
    const hub = () => shown(tree, 'ProfileHub').props;
    await RTR.act(async () => { const open = hub().onViewPublic; open(); open(); });
    assert.equal(f.publicReads.length, 1, 'same-frame double press starts only one public-profile read');
    await RTR.act(async () => f.publicReads[0].read.resolve({ profilId: 'account-a-profile', ime: 'Milan' }));
    await RTR.act(async () => hub().sheet.props.onRetry());
    assert.equal(hub().sheet.props.state.data?.ime, 'Milan');
    assert.equal(hub().sheet.props.state.refreshing, true);
    await RTR.act(async () => f.publicReads[1].read.reject(new Error('OFFLINE')));
    assert.equal(hub().sheet.props.state.data?.ime, 'Milan');
    assert.equal(hub().sheet.props.state.refreshError, true);
    await RTR.act(async () => hub().sheet.props.onRetry());
    await RTR.act(async () => f.publicReads[2].read.resolve(null));
    assert.equal(hub().sheet.props.state.data, null, 'authoritative absence or visibility denial retires the old profile');
    assert.equal(hub().sheet.props.state.notFound, true);
    await RTR.act(async () => hub().sheet.props.onRetry());
    const pending = f.publicReads[3];
    await RTR.act(async () => hub().sheet.props.onClose());
    assert.equal(pending.signal.aborted, true);
    await RTR.act(async () => pending.read.resolve({ profilId: 'account-a-profile', ime: 'Late' }));
    assert.equal(hub().sheet, undefined);
  } finally { await unmount(tree); }
});

test('a fallback worker identity retries the failed requester read instead of trapping its refresh error', async () => {
  const f = profileHarness({ requesterMissing: true,
    worker: { id: 'worker-a', ime: 'Milan', grad: 'Novi Sad', stanje: 'ACTIVE', vestine: [], workAreas: [] } });
  const C = f.h.load('src/app/(app)/profil.tsx').default, tree = await mount(C, {});
  try {
    assert.equal(shown(tree, 'ProfileHub').props.identity.name, 'Milan');
    f.failIdentity(true); await f.refocus();
    const identity = shown(tree, 'ProfileHub').props.identity;
    assert.equal(identity.name, 'Milan'); assert.equal(identity.refreshError, true);
    f.failIdentity(false); await RTR.act(async () => identity.onRefresh());
    assert.equal(f.identityReads.length, 3);
    assert.equal(shown(tree, 'ProfileHub').props.identity.refreshError, false);
  } finally { await unmount(tree); }
});

test('background retires the public profile and its pending read; foreground starts from a fresh explicit visit', async () => {
  const f = profileHarness(), C = f.h.load('src/app/(app)/profil.tsx').default, tree = await mount(C, {});
  const hub = () => shown(tree, 'ProfileHub').props;
  try {
    await RTR.act(async () => hub().onViewPublic());
    await RTR.act(async () => f.publicReads[0].read.resolve({ profilId: 'account-a-profile', ime: 'Milan' }));
    await RTR.act(async () => hub().sheet.props.onRetry());
    const pending = f.publicReads[1];
    await f.appState('background');
    assert.equal(pending.signal.aborted, true); assert.equal(hub().sheet, undefined);
    await RTR.act(async () => pending.read.resolve({ profilId: 'account-a-profile', ime: 'Late' }));
    assert.equal(hub().sheet, undefined);
    await f.appState('active');
    assert.equal(hub().sheet, undefined);
    await RTR.act(async () => hub().onViewPublic());
    assert.equal(hub().sheet.props.state.data, null, 'old sheet content is not restored on foreground');
    assert.equal(hub().sheet.props.state.loading, true);
  } finally { await unmount(tree); }
});

test('account-wide count and shared rating remain visible after a failed refresh, then recover independently', async () => {
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  let fail = false, count = 7;
  const { h, refocus } = focusHarness({
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/publicProfileClientService.ts': { publicProfileClientService: { javniProfil: async id => {
      if (fail) throw new Error('OFFLINE');
      return { profilId: id, uloga: 'narucilac', poverenje: { zavrseniBroj: count } };
    } } },
    'src/data/workTrustClientService.ts': { workTrustClientService: { myStats: async () => ({ ok: true, podatak: {
      hasWorkerProfile: true, profileId: 'worker-a', agreementsCompleted: 2, reliabilityState: 'AVAILABLE', reliabilityPercent: 90,
    } }) } },
    'src/data/reviewsClientService.ts': { reviewsClientService: { reputation: async () => fail
      ? { ok: false } : { ok: true, podatak: { reviewCount: 3, averageRating: 4.5 } } } },
    'src/ui/profile/ProfileFigures.tsx': { FigureCell: p => React.createElement('FigureCell', p),
      FigureCellError: p => React.createElement('FigureCellError', p), FigureCellPlaceholder: p => React.createElement('FigureCellPlaceholder', p),
      finishedFigure: value => ({ value: String(value), label: 'završenih' }), ratingFigure: value => ({ value: String(value), label: 'ocena' }),
      reliabilityFigure: value => ({ value: String(value), label: 'dolazi kako je dogovoreno' }) },
  });
  const Summary = h.load('src/ui/profile/ProfileWorkSummary.tsx').ProfileWorkSummary;
  const Reputation = h.load('src/ui/reviews/AccountReputation.tsx').AccountReputation;
  const C = () => React.createElement(React.Fragment, null,
    React.createElement(Summary, { requesterProfileId: 'requester-a', workerProfileId: 'worker-a' }),
    React.createElement(Reputation, { accountId: 'account-a' }));
  const tree = await mount(C, {});
  const cell = id => nodes(tree, node => node.type === 'FigureCell' && node.props.testID === id)[0];
  try {
    assert.equal(cell('profile-work-summary').props.figure.value, '7', 'does not add role-specific worker count');
    fail = true; await refocus();
    assert.equal(cell('profile-work-summary').props.figure.value, '7');
    assert.equal(cell('profile-work-summary').props.refresh?.error, true);
    assert.equal(cell('reputation-figure').props.figure.value, '4.5');
    assert.equal(cell('reputation-figure').props.refresh?.error, true);
    fail = false; count = 8;
    await RTR.act(async () => cell('profile-work-summary').props.refresh.onRetry());
    assert.equal(cell('profile-work-summary').props.figure.value, '8');
    assert.equal(cell('profile-work-summary').props.refresh?.error, false);
    assert.equal(cell('reputation-figure').props.refresh?.error, true, 'count retry does not silently mark ratings as fresh');
  } finally { await unmount(tree); }
});

test('retained figures expose distinct navigation and retry controls without nested presses or false zeroes', async () => {
  const h = createHarness(), C = h.load('src/ui/profile/ProfileFigures.tsx').FigureCell;
  let opens = 0, retries = 0;
  const props = { figure: { value: '7', label: 'završenih', hint: 'Otvara završene Dogovore.' },
    onPress: () => { opens++; }, refresh: { refreshing: false, error: true, retryLabel: 'Osvežite broj Dogovora', onRetry: () => { retries++; } } };
  const tree = await mount(C, props);
  try {
    const actions = nodes(tree, n => n.type === 'Press');
    assert.equal(actions.length, 2);
    assert.deepEqual(actions.map(n => n.props.accessibilityLabel), ['7 završenih', 'Osvežite broj Dogovora']);
    assert.ok(actions.every(n => n.findAll(child => child !== n && child.type === 'Press').length === 0));
    await RTR.act(async () => actions[0].props.onPress());
    await RTR.act(async () => actions[1].props.onPress());
    assert.equal(opens, 1); assert.equal(retries, 1);
    await RTR.act(async () => tree.update(React.createElement(C, { ...props, refresh: { ...props.refresh, refreshing: true } })));
    assert.equal(nodes(tree, n => n.type === 'Press').length, 1, 'retry is not admitted during the current refresh');
    assert.ok(nodes(tree, n => n.type === 'T' && n.children.includes('7')).length);
    assert.ok(nodes(tree, n => n.type === 'T' && n.children.includes('Osvežavamo…')).length);
  } finally { await unmount(tree); }
});

test('public profile presents an accessible skeleton then retained public facts with a retry, without reintroducing loading', async () => {
  const h = createHarness({ 'src/ui/reviews/ReviewCommentsSection.tsx': { ReviewCommentsSection: () => null } });
  h.stubs['src/ui/product/ProductSheet.tsx'] = { ProductSheet: props => React.createElement('ProductSheet', props, props.children()) };
  h.stubs['src/ui/system/Avatar.tsx'] = { Avatar: h.host('Avatar'), FaceEdge: h.host('FaceEdge') };
  h.stubs['src/ui/system/ScreenChrome.tsx'] = { ChromeIconButton: h.host('ChromeIconButton') };
  h.stubs['src/ui/system/FactRow.tsx'] = { FactRow: h.host('FactRow') };
  h.stubs['src/ui/system/StateView.tsx'] = { StateView: h.host('StateView') };
  const C = h.load('src/ui/system/PublicProfileSheet.tsx').PublicProfileSheet;
  let retries = 0;
  const props = { state: { loading: true, data: null }, onClose: noop, onRetry: () => { retries++; } };
  const tree = await mount(C, props);
  try {
    const skeleton = nodes(tree, n => n.props.testID === 'public-profile-loading')[0];
    assert.equal(skeleton.props.accessibilityState.busy, true);
    assert.equal(skeleton.props.accessibilityLabel, 'Učitavamo javni profil…');
    assert.equal(nodes(tree, n => n.props.testID === 'public-profile-figures').length, 0, 'loading never fabricates account trust');
    const data = { profilId: 'profile-a', ime: 'Milan', biografija: 'Opis koji je osoba sačuvala.',
      poverenje: { recenzijeDostupne: true, brojRecenzija: 3, ocenaDostupna: true, ocenaProsek: 4.5, zavrseniBroj: 7 } };
    await RTR.act(async () => tree.update(React.createElement(C, { ...props, state: { loading: false, data, refreshError: true } })));
    assert.equal(shown(tree, 'ProductSheet').props.title, 'Milan');
    assert.equal(nodes(tree, n => n.props.testID === 'public-profile-loading').length, 0);
    assert.ok(nodes(tree, n => n.type === 'T' && n.children.includes(data.biografija)).length);
    assert.ok(nodes(tree, n => n.type === 'T' && n.children.includes('7')).length);
    const retry = nodes(tree, n => n.type === 'Press' && n.props.accessibilityLabel === 'Osvežite javni profil')[0];
    await RTR.act(async () => retry.props.onPress()); assert.equal(retries, 1);
    await RTR.act(async () => tree.update(React.createElement(C, { ...props, state: { loading: false, data, refreshing: true } })));
    assert.equal(nodes(tree, n => n.type === 'Press' && n.props.accessibilityLabel === 'Osvežite javni profil').length, 0);
    assert.ok(nodes(tree, n => n.type === 'T' && n.children.includes(data.biografija)).length);
  } finally { await unmount(tree); }
});

test('profile presentation keeps identity and work detail while rendering their independent refresh actions', async () => {
  const h = createHarness({ 'src/ui/system/Arrive.tsx': { useBreath: () => 1 } });
  h.stubs['src/ui/system/Avatar.tsx'] = { Avatar: h.host('Avatar'), FaceEdge: h.host('FaceEdge') };
  h.stubs['src/ui/system/ScreenChrome.tsx'] = { ChromeIconButton: h.host('ChromeIconButton') };
  h.stubs['src/ui/settings/SettingsPresentation.tsx'].SettingsAction = h.host('SettingsAction');
  const C = h.load('src/ui/profile/ProfileHubPresentation.tsx').ProfileHub;
  let identityRetries = 0, capabilityRetries = 0;
  const tree = await mount(C, { identity: { state: 'ready', name: 'Milan', place: 'Novi Sad',
    photo: React.createElement('Portrait'), photoReady: true, openPhoto: noop, reputation: null,
    refreshError: true, onRefresh: () => { identityRetries++; } },
    capabilityDetail: 'Sačuvane usluge i područje rada', capabilityError: true, capabilityRefreshError: true,
    onRetryCapability: () => { capabilityRetries++; }, busy: false, logoutError: false, onLogout: noop,
    open: noop, onBack: noop, onViewPublic: noop });
  try {
    assert.ok(nodes(tree, n => n.type === 'T' && n.children.includes('Milan')).length);
    assert.ok(nodes(tree, n => n.type === 'T' && n.children.includes('Sačuvane usluge i područje rada')).length);
    await RTR.act(async () => nodes(tree, n => n.type === 'SettingsAction' && n.props.label === 'Osvežite profil')[0].props.onPress());
    await RTR.act(async () => nodes(tree, n => n.type === 'Press' && n.props.accessibilityLabel === 'Osvežite radni profil')[0].props.onPress());
    assert.equal(identityRetries, 1); assert.equal(capabilityRetries, 1);
    assert.ok(nodes(tree, n => n.type === 'Press' && n.props.accessibilityLabel === 'Pogledajte javni profil').length);
  } finally { await unmount(tree); }
});
