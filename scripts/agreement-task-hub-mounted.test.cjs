'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = id(1), B = id(2), TASK = id(3), COMPLETE = id(4), PERIOD = id(5), CANCELLED = id(6);
const party = (accountId, role, self, name) => ({ id: accountId, profilId: null, ime: name,
  inicijali: name.slice(0, 2).toUpperCase(), uloga: role, mesta: 1, viSte: self, telefon: null });
const row = (agreementId, state, name, accountId = A) => ({ id: agreementId, naslov: 'Selidba', stanje: state,
  rezim: 'DALJINSKI', izvor: { zadatakId: TASK, prijavaId: null }, verzija: 1,
  ucesnici: [party(accountId, 'narucilac', true, 'Vlasnik'), party(id(20 + Number(agreementId.slice(-1))), 'uskocer', false, name)],
  putanjaTekst: 'Na daljinu', vremeTekst: 'Po dogovoru', cena: { prikaz: '1.200 RSD' }, osnovaCene: 'TOTAL',
  pokrivenost: { ukupno: 3, popunjeno: 2, preostalo: 1, udeo: 0.67 }, ocenaMoguca: false, izmenaCeka: null,
  prihvacenObim: 'Nošenje', problemOtvoren: false, radnje: { mozePotvrditiZavrsetak: state === 'AWAITING_REQUESTER',
    mozeOznacitiZavrsetak: false }, prihvacenPocetak: null });

test('task hub keeps card actions, cancellation and period ownership across an account refresh', async () => {
  let account = A, revision = 1, snapshot = { user: { id: A }, accountRevision: 1 };
  const listeners = new Set(), appListeners = new Set(), navigation = [], periodReads = [], channels = [], received = new Set();
  let agreementReads = 0, candidateReads = 0, holdNextAgreementRead = false;
  let finishPendingRead;
  const pendingRead = new Promise(resolve => { finishPendingRead = resolve; });
  let finishProfileRead;
  const pendingProfileRead = new Promise(resolve => { finishProfileRead = resolve; });
  let individualProfileRead = async () => pendingProfileRead;
  let candidates = [], batchProfiles = new Map(), declineResponse = async () => ({ ok: false });
  let items = [row(COMPLETE, 'AWAITING_REQUESTER', 'Radnik A'),
    { ...row(PERIOD, 'CONFIRMED', 'Radnik B'), rezim: 'NA_LOKACIJI', putanjaTekst: 'Jugovićevo' },
    row(CANCELLED, 'CANCELLED', 'Radnik C')];
  items[0].ucesnici[1].profilId = id(77);
  items[1].ucesnici[1].profilId = id(78);
  batchProfiles = new Map([[id(77), { poverenje: { ocenaDostupna: false, ocenaProsek: null,
    recenzijeDostupne: true, brojRecenzija: 0 } }],
  [id(78), { poverenje: { ocenaDostupna: true, ocenaProsek: 4.8,
    recenzijeDostupne: true, brojRecenzija: 12 } }]]);
  const source = { poreklo: 'supabase', mojiDogovoriStrana: async () => ({ items, nextCursor: null }),
    potreba: async () => ({ id: TASK, opis: 'Nošenje' }), prilika: async () => ({ opis: 'Nošenje' }),
    prijaveZaPotrebuStrana: async (_id, request) => { candidateReads++; return { items: candidates.slice(request.cursor ? 50 : 0, request.cursor ? 100 : 50),
      hasMore: candidates.length > (request.cursor ? 100 : 50), cursor: null, counts: { total: candidates.length }, asOf: new Date().toISOString() }; } };
  const router = { navigate: route => navigation.push(route), replace: route => navigation.push(route),
    back: () => navigation.push('back'), canGoBack: () => false };
  const h = createHarness({
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'expo-router': { useRouter: () => router, useFocusEffect: fn => React.useEffect(fn, [fn]) },
    'src/store/sesija.ts': { sesijaSada: () => ({ ...snapshot, sessionEpoch: snapshot.sessionEpoch ?? 1, session: { user: snapshot.user } }),
      useSesija: () => ({ ...React.useSyncExternalStore(fn => { listeners.add(fn); return () => listeners.delete(fn); }, () => snapshot, () => snapshot), sessionEpoch: snapshot.sessionEpoch ?? 1 }) },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({
      channel(topic, options) {
        const channel = { topic, options, removed: false, changes: [],
          on(kind, filter, callback) { if (kind !== 'system') this.changes.push({ kind, filter, callback }); return this; },
          subscribe(callback) { this.join = callback; return this; } };
        channels.push(channel); return channel;
      }, removeChannel(channel) { channel.removed = true; },
    }) },
    'expo-notifications': { addNotificationReceivedListener: callback => {
      received.add(callback); return { remove() { received.delete(callback); } };
    }, addNotificationsDroppedListener: () => ({ remove() {} }) },
    'src/store/uloga.ts': { izvorSada: () => source, useIzvor: () => source },
    'src/data/ownAgreementGroupsPage.ts': { readOwnAgreementTask: async () => {
      agreementReads++;
      return holdNextAgreementRead ? pendingRead : items;
    } },
    'src/data/applicationDeclineClientService.ts': { declineApplication: (...args) => declineResponse(...args) },
    'src/data/agreementPeriodClientService.ts': { readMyAgreementPeriods: async (_from, _to, _signal, owner) => {
      periodReads.push(owner.accountId); return owner.accountId === B
        ? { ok: false, poruka: 'Vreme nije učitano.' } : { ok: true, podatak: [] }; } },
    'src/data/agreementCancellationClientService.ts': { agreementCancellationService: { read: async () => ({ ok: true,
      podatak: { [CANCELLED]: { reason: 'Dogovor otkazan' } } }) }, cancellationOf: (value, agreementId) => value[agreementId] },
    'src/data/publicProfileClientService.ts': { publicProfileClientService: { javniProfili: async () => batchProfiles, javniProfil: (...args) => individualProfileRead(...args) } },
    'src/hooks/useCandidatesPager.ts': { useCandidatesPager: (readPage, _complete, _until, enabled) => {
      const [state, setState] = React.useState({ items: [], loading: true, error: false, hasMore: false, loadingMore: false, moreError: false });
      const priorEnabled = React.useRef(enabled);
      const pager = React.useMemo(() => ({ reload: async () => { setState(current => ({ ...current, loading: true }));
        try { const page = await readPage({ limit: 50, cursor: null }); setState({ ...page, loading: false, error: false, loadingMore: false, moreError: false }); return true; }
        catch { setState(current => ({ ...current, loading: false, error: true })); return false; } },
      refresh: async () => priorEnabled.current ? pager.reload() : false, loadMore: async () => {} }), [readPage]);
      React.useEffect(() => { if (enabled && !priorEnabled.current) void pager.reload(); priorEnabled.current = enabled; }, [enabled, pager]);
      return { state, pager };
    } },
    'src/ui/agreements/agreementListModel.ts': { agreementAttention: () => null, agreementChip: item => item.stanje,
      awaitsMyConfirmation: () => false, awaitsMyRating: () => false, cancellationDetailsOf: value => value,
      cancellationLine: details => details.reason },
    'src/ui/v2/AgreementPresentation.tsx': { isNoTermText: () => true },
    'src/ui/v2/TaskFace.tsx': { ratingWords: (rating, count) => count === 0
      ? { text: 'Još nema ocena' } : rating ? { text: rating } : null },
    'src/ui/agreements/AgreementStatusChip.tsx': { AgreementStatusChip: () => null },
    'src/ui/agreements/ApplicationSwipeCard.tsx': { ApplicationSwipeCard: p => React.createElement('ApplicationSwipeCard', p) },
    'src/ui/agreements/TaskTabs.tsx': { TaskTopBar: p => React.createElement('TaskTopBar', p) },
    'src/ui/product/ProductDetails.tsx': { ProductHeader: p => React.createElement('ProductHeader', p) },
    'src/ui/agreements/MyPeriodSheet.tsx': { MyPeriodSheet: p => React.createElement('MyPeriodSheet', p), periodLine: () => 'Moj termin' },
    'src/ui/v2/detail/TaskDecision.tsx': { TaskDecisionTitle: p => React.createElement('TaskDecisionTitle', p) },
    'src/ui/system/FactRow.tsx': { FACT_ROW_ART: 26, FactRow: p => React.createElement('FactRow', p) },
    'src/ui/system/StateView.tsx': { StateView: p => React.createElement('StateView', p) },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: p => React.createElement('ChromeIconButton', p) },
    'src/ui/system/ActionSheet.tsx': { ActionSheet: p => React.createElement('ActionSheet', p) },
    'src/ui/system/PublicProfileSheet.tsx': { PublicProfileSheet: p => React.createElement('PublicProfileSheet', p) },
    'src/ui/media/ContextPhotos.tsx': { ProfilePhoto: p => React.createElement('ProfilePhoto', p) },
    'src/ui/location/LocationMapPreview.tsx': { LocationMapPreview: () => null },
    'src/ui/AgreementPrivateLocation.tsx': { AgreementPrivateLocation: () => null },
    'src/ui/groups/GroupConversationScreen.tsx': { GroupConversationScreen: () => null },
  });
  h.native.AppState = { currentState: 'active', addEventListener: (_event, listener) => {
    appListeners.add(listener); return { remove: () => appListeners.delete(listener) };
  } };
  const appState = async state => RTR.act(async () => {
    h.native.AppState.currentState = state;
    for (const listener of appListeners) listener(state);
  });
  const Hub = h.load('src/ui/agreements/AgreementTaskHub.tsx').AgreementTaskHub;
  const find = (tree, type) => tree.root.findAllByType(type);
  const tree = await mount(Hub, { needId: TASK, role: 'narucilac', title: 'Selidba', initialPane: 'agreed' });
  assert.equal(find(tree, 'TaskTopBar')[0].props.owner, true);
  assert.equal(find(tree, 'TaskTopBar')[0].props.agreed, 2, 'live owner view shows the two current agreements');
  assert.ok(tree.root.findAll(n => n.props.children === 'Još nema ocena').length > 0,
    'a confirmed zero-review public profile keeps the same no-rating state on the Dogovor card');
  assert.ok(tree.root.findAll(n => n.props.children === '4,8').length > 0,
    'a rated public profile still shows its rating on the Dogovor card');
  assert.ok(tree.root.findAll(n => n.props.children === 'Jugovićevo').length > 0,
    'each person keeps the place accepted for that Dogovor');
  assert.deepEqual(periodReads, [A]);
  assert.equal(find(tree, 'MyPeriodSheet').length, 0);
  const cancellation = tree.root.findAll(n => typeof n.type === 'string' && n.props.testID === 'task-person-cancellation');
  assert.equal(cancellation.length, 1);
  assert.ok(cancellation[0].props.children.includes('Dogovor otkazan'));
  // A counterpart changes this task while its hub stays focused. The wire is
  // only a hint: the existing task read must replace the old action/status.
  const oldIncomingComplete = tree.root.findAll(n => n.props.label === 'Potvrdite završetak')[0].props.onPress;
  items = items.map(item => item.id === COMPLETE ? { ...item, stanje: 'CANCELLED', radnje: { ...item.radnje, mozePotvrditiZavrsetak: false } } : item);
  const invalidation = { schema: 'public', table: 'agreement_invalidations_v1', eventType: 'UPDATE',
    commit_timestamp: new Date().toISOString(), new: { agreement_id: COMPLETE, revision: 2 }, old: { agreement_id: COMPLETE, revision: 1 } };
  const beforeHint = agreementReads;
  await RTR.act(async () => {
    for (const channel of channels.filter(item => !item.removed)) for (const change of channel.changes)
      if (change.filter.event === 'UPDATE') change.callback(invalidation);
    await new Promise(resolve => setImmediate(resolve));
  });
  assert.equal(tree.root.findAll(n => n.props.label === 'Potvrdite završetak').length, 0,
    'a remote cancellation must retire the obsolete completion action without leaving the task');
  assert.equal(agreementReads, beforeHint + 1, 'one hint reuses the canonical task reader once');
  assert.equal(channels.filter(item => !item.removed && !item.topic.startsWith('inbox:')).length, 1,
    'one agreement account channel, not one channel per task participant');
  assert.equal(channels.filter(item => !item.removed && item.topic === `inbox:${A}`).length, 1,
    'the existing private activity channel also covers new applications');
  await RTR.act(async () => oldIncomingComplete());
  assert.deepEqual(navigation, [], 'a retained completion callback cannot act on the superseded task snapshot');
  const addPeriod = tree.root.findAll(n => n.props.accessibilityLabel === 'Dodajte u raspored')[0];
  assert.ok(addPeriod);
  const oldPeriodPress = addPeriod.props.onPress;
  await RTR.act(async () => oldPeriodPress());
  assert.equal(find(tree, 'MyPeriodSheet')[0].props.account.accountId, A);
  await RTR.act(async () => find(tree, 'MyPeriodSheet')[0].props.onClose());

  const retiredChannel = channels.find(item => !item.removed);
  await RTR.act(async () => { account = B; revision++; snapshot = { user: { id: account }, accountRevision: revision };
    items = [row(COMPLETE, 'AWAITING_REQUESTER', 'Radnik A', B), row(PERIOD, 'CONFIRMED', 'Radnik B', B),
      row(CANCELLED, 'CANCELLED', 'Radnik C', B)];
    items[0].ucesnici[1].profilId = id(99);
    for (const listener of listeners) listener(); });
  assert.deepEqual(periodReads, [A, A, B]);
  assert.equal(retiredChannel.removed, true);
  const readsAfterAccountChange = agreementReads;
  await RTR.act(async () => {
    for (const change of retiredChannel.changes) if (change.filter.event === 'UPDATE') change.callback(invalidation);
    await new Promise(resolve => setImmediate(resolve));
  });
  assert.equal(agreementReads, readsAfterAccountChange, 'a retained incoming callback cannot read for a replacement account');
  await RTR.act(async () => oldPeriodPress());
  assert.equal(find(tree, 'MyPeriodSheet').length, 0, 'old account period callback is retired');
  const profilePress = tree.root.findAll(n => n.props.accessibilityLabel === 'Profil: Radnik A')[0];
  await RTR.act(async () => profilePress.props.onPress());
  assert.equal(find(tree, 'PublicProfileSheet')[0].props.state.loading, true);
  const retryPeriod = tree.root.findAll(n => n.props.accessibilityLabel === 'Ponovo učitajte Vaše vreme')[0];
  assert.ok(retryPeriod);
  const readsBeforePeriodRetry = agreementReads;
  await RTR.act(async () => retryPeriod.props.onPress());
  assert.equal(agreementReads, readsBeforePeriodRetry, 'retrying my period does not reload the whole task and applications');
  assert.deepEqual(periodReads, [A, A, B, B]);
  assert.equal(find(tree, 'PublicProfileSheet')[0].props.state.loading, true,
    'the unrelated profile sheet stays open during the period retry');
  await RTR.act(async () => finishProfileRead({ profilId: id(99) }));
  assert.equal(find(tree, 'PublicProfileSheet')[0].props.state.data.profilId, id(99));
  await RTR.act(async () => find(tree, 'PublicProfileSheet')[0].props.onClose());
  await RTR.act(async () => find(tree, 'TaskTopBar')[0].props.onSelect('messages'));
  const oldPrivateMessage = tree.root.findAll(n => n.props.accessibilityLabel === 'Privatna poruka: Radnik B')[0].props.onPress;
  await RTR.act(async () => find(tree, 'TaskTopBar')[0].props.onSelect('agreed'));
  const oldComplete = tree.root.findAll(n => n.props.label === 'Potvrdite završetak')[0].props.onPress;
  const oldMenuPress = tree.root.findAll(n => n.props.accessibilityLabel === 'Više radnji: Radnik B')[0].props.onPress;
  await RTR.act(async () => oldMenuPress());
  const oldCancel = find(tree, 'ActionSheet')[0].props.actions.find(action => action.key === 'cancel').onPress;
  const candidateReadsBeforeRefresh = candidateReads;
  holdNextAgreementRead = true;
  await appState('background'); await appState('active');
  assert.equal(candidateReads, candidateReadsBeforeRefresh,
    'closed Prijave pane does not read candidates during an agreement refresh');
  assert.equal(find(tree, 'ActionSheet').length, 0, 'a new task read retires the previous person menu');
  await RTR.act(async () => oldMenuPress());
  assert.equal(find(tree, 'ActionSheet').length, 0, 'a retained card cannot reopen the old menu');
  await RTR.act(async () => oldCancel());
  assert.deepEqual(navigation, [], 'a retained menu action cannot open the previous agreement during the new read');
  await RTR.act(async () => oldComplete());
  assert.deepEqual(navigation, [], 'a retained completion action cannot open the previous agreement during the new read');
  await RTR.act(async () => oldPrivateMessage());
  assert.deepEqual(navigation, [], 'a retained private-message row cannot open the previous agreement during the new read');
  assert.ok(find(tree, 'StateView').some(view => view.props.title === 'Učitavamo Dogovor…'),
    'a new read hides the former authoritative status until the new answer arrives');
  assert.equal(tree.root.findAll(n => n.props.label === 'Potvrdite završetak').length, 0,
    'a previous completion action is not drawn during the next task read');
  holdNextAgreementRead = false;
  await RTR.act(async () => finishPendingRead(items));
  const complete = tree.root.findAll(n => n.props.label === 'Potvrdite završetak')[0];
  assert.ok(complete);
  await RTR.act(async () => complete.props.onPress());
  assert.deepEqual(navigation, [{ pathname: '/dogovor/[id]', params: { id: COMPLETE, action: 'complete' } }]);
  await RTR.act(async () => find(tree, 'TaskTopBar')[0].props.onBack());
  assert.equal(navigation.length, 1, 'a second navigation is fenced');
  await RTR.act(async () => find(tree, 'TaskTopBar')[0].props.onSelect('messages'));
  items = items.map(item => ({ ...item, stanje: 'CANCELLED' }));
  await appState('background'); await appState('active');
  assert.equal(find(tree, 'TaskTopBar')[0].props.messages, false);
  assert.ok(find(tree, 'StateView').some(view => view.props.title === 'Još nema dogovorenih osoba'),
    'after all agreements close, the removed Messages tab cannot leave an empty screen');
  await unmount(tree);

  // A task may ask for three workers while only one has actually been selected.
  // In that state the owner's Messages action opens the one private conversation,
  // not an empty group choice based on requested capacity.
  account = A; revision = 1; snapshot = { user: { id: A }, accountRevision: 1 };
  items = [row(COMPLETE, 'CONFIRMED', 'Radnik A')];
  navigation.length = 0;
  const one = await mount(Hub, { needId: TASK, role: 'narucilac', title: 'Selidba', initialPane: 'agreed' });
  try {
    await RTR.act(async () => find(one, 'TaskTopBar')[0].props.onSelect('messages'));
    assert.deepEqual(navigation, [{ pathname: '/dogovor/[id]', params: { id: COMPLETE, tab: 'poruke' } }]);
    assert.equal(one.root.findAll(n => n.props.accessibilityLabel === 'Grupni razgovor, svi učesnici zadatka').length, 0);
  } finally { await unmount(one); }
  items = [row(COMPLETE, 'CONFIRMED', 'Radnik A'), row(PERIOD, 'CONFIRMED', 'Radnik B')];
  navigation.length = 0;
  const several = await mount(Hub, { needId: TASK, role: 'narucilac', title: 'Selidba', initialPane: 'agreed' });
  try {
    await RTR.act(async () => find(several, 'TaskTopBar')[0].props.onSelect('messages'));
    assert.equal(navigation.length, 0);
    assert.ok(several.root.findAll(n => n.props.accessibilityLabel === 'Grupni razgovor, svi učesnici zadatka').length > 0);
    await RTR.act(async () => find(several, 'TaskTopBar')[0].props.onSelect('agreed'));
    await RTR.act(async () => several.root.findAll(n => n.props.accessibilityLabel === 'Više radnji: Radnik B')[0].props.onPress());
    await RTR.act(async () => find(several, 'ActionSheet')[0].props.actions.find(action => action.key === 'cancel').onPress());
    assert.deepEqual(navigation, [{ pathname: '/dogovor/[id]/izmene', params: { id: PERIOD, start: 'cancel' } }],
      'a menu from the current task read still opens its agreement action');
  } finally { await unmount(several); }
  // Requested capacity is not today's group membership for the worker either.
  // The private conversation offers the authorized group channel after its context read.
  items = [{ ...row(COMPLETE, 'CONFIRMED', 'Vlasnik'), ucesnici: [
    party(A, 'narucilac', false, 'Vlasnik'), party(B, 'uskocer', true, 'Ja'),
  ] }];
  snapshot = { user: { id: B }, accountRevision: 1 };
  navigation.length = 0;
  const worker = await mount(Hub, { needId: TASK, role: 'uskocer', title: 'Selidba', initialPane: 'overview' });
  try {
    await RTR.act(async () => find(worker, 'TaskTopBar')[0].props.onSelect('messages'));
    assert.deepEqual(navigation, [{ pathname: '/dogovor/[id]', params: { id: COMPLETE, tab: 'poruke' } }]);
    assert.equal(worker.root.findAll(n => n.props.accessibilityLabel === 'Grupni razgovor, svi učesnici zadatka').length, 0);
  } finally { await unmount(worker); }

  // A pending decline on the previous account must not disable this account's applications.
  const candidate = n => ({ prijavaId: id(n), potrebaRevizija: 1, verzija: 1, stanje: 'SELECTABLE' });
  candidates = [candidate(70)];
  snapshot = { user: { id: A }, accountRevision: 2 };
  let finishOld, finishNew;
  const oldDecline = new Promise(resolve => { finishOld = resolve; });
  const newDecline = new Promise(resolve => { finishNew = resolve; });
  declineResponse = (_command, account) => account.accountId === A ? oldDecline : newDecline;
  const ownerApps = await mount(Hub, { needId: TASK, role: 'narucilac', title: 'Selidba', initialPane: 'applications' });
  try {
    candidates = [candidate(70), candidate(72)];
    const beforeIncomingCandidates = candidateReads;
    const sameAgreements = items;
    assert.equal(received.size, 1, 'one owned foreground notification listener');
    const activity = channels.find(item => !item.removed && item.topic === `inbox:${A}`);
    assert.ok(activity, 'applications subscribe to the existing account activity channel');
    assert.equal(activity.options.config.private, true, 'the activity channel keeps server RLS authorization');
    const broadcast = activity.changes.find(change => change.kind === 'broadcast' && change.filter.event === 'changed');
    assert.ok(broadcast);
    await RTR.act(async () => {
      broadcast.callback({ payload: {} });
      await new Promise(resolve => setImmediate(resolve));
    });
    assert.equal(items, sameAgreements, 'a new application needs no agreement mutation');
    assert.equal(find(ownerApps, 'ApplicationSwipeCard').length, 2,
      'an already open applications pane refreshes without a delivered push');
    assert.equal(candidateReads, beforeIncomingCandidates + 1,
      'the activity hint only reuses the existing candidates pager');
    // A later push and the durable activity signal share the same coalescer.
    candidates = [candidate(70), candidate(72), candidate(73)];
    const beforePushCandidates = candidateReads;
    const applicationNotification = { request: { identifier: 'application-without-agreement-change', trigger: { type: 'push' },
      content: { title: 'Nova prijava', body: 'Stigla je nova prijava na Vaš zadatak.',
        data: { kind: 'INBOX', eventType: 'RESPONSE_RECEIVED', eventId: id(93) } } } };
    await RTR.act(async () => {
      for (const callback of received) callback(applicationNotification);
      await new Promise(resolve => setTimeout(resolve, 2050));
    });
    assert.equal(items, sameAgreements, 'a new application refreshes without an agreement mutation or realtime hint');
    assert.equal(find(ownerApps, 'ApplicationSwipeCard').length, 3);
    assert.equal(candidateReads, beforePushCandidates + 1, 'the active applications pane refreshes through its existing pager');
    await RTR.act(async () => find(ownerApps, 'ApplicationSwipeCard')[0].props.onDecline());
    assert.equal(find(ownerApps, 'ApplicationSwipeCard')[0].props.busy, true);
    candidates = [candidate(71)];
    await RTR.act(async () => { snapshot = { user: { id: B }, accountRevision: 3 }; for (const listener of listeners) listener(); });
    const afterAccountCandidates = candidateReads;
    await RTR.act(async () => broadcast.callback({ payload: {} }));
    assert.equal(activity.removed, true, 'an activity channel is retired with the old account');
    assert.equal(candidateReads, afterAccountCandidates, 'a retained old-account hint cannot refresh the replacement account');
    const next = find(ownerApps, 'ApplicationSwipeCard')[0];
    assert.equal(next.props.candidate.prijavaId, id(71));
    assert.equal(next.props.busy, false, 'old-account command cannot hold the new account busy');
    await RTR.act(async () => next.props.onDecline());
    assert.equal(find(ownerApps, 'ApplicationSwipeCard')[0].props.busy, true);
    await RTR.act(async () => finishOld({ ok: true, podatak: { status: 'NOT_SELECTED' } }));
    assert.equal(find(ownerApps, 'ApplicationSwipeCard')[0].props.busy, true, 'old reply cannot release the new command');
    await RTR.act(async () => finishNew({ ok: true, podatak: { status: 'NOT_SELECTED' } }));
    assert.equal(find(ownerApps, 'ApplicationSwipeCard').length, 0);
  } finally { await unmount(ownerApps); }

  // The batch service returns a Map, not an array. The already authorized
  // profile should open immediately without another individual network read.
  const known = { profilId: id(99), ime: 'Radnik A', poverenje: {
    ocenaDostupna: true, ocenaProsek: 4.75, brojRecenzija: 4, zavrseniBroj: 7,
  } };
  batchProfiles = new Map([[id(99), known]]);
  items = [row(COMPLETE, 'CONFIRMED', 'Radnik A')];
  items[0].ucesnici[1].profilId = id(99);
  snapshot = { user: { id: A }, accountRevision: 4 };
  const cached = await mount(Hub, { needId: TASK, role: 'narucilac', title: 'Selidba', initialPane: 'agreed' });
  try {
    assert.ok(cached.root.findAll(n => n.props.children === '4,75').length > 0,
      'Dogovor card uses the same public rating text as the profile sheet');
    await RTR.act(async () => cached.root.findAll(n => n.props.accessibilityLabel === 'Profil: Radnik A')[0].props.onPress());
    assert.deepEqual(find(cached, 'PublicProfileSheet')[0].props.state, { loading: false, data: known });
  } finally { await unmount(cached); }

  // A failed profile read leaves no projection in the sheet. Its retry must
  // still know which person's profile was requested.
  items = [row(COMPLETE, 'CONFIRMED', 'Radnik A')];
  items[0].ucesnici[1].profilId = id(98);
  snapshot = { user: { id: A }, accountRevision: 5 };
  const retriedProfile = { profilId: id(98), ime: 'Radnik A' };
  let profileReads = 0;
  individualProfileRead = async profileId => {
    assert.equal(profileId, id(98));
    profileReads++;
    if (profileReads === 1) throw new Error('offline');
    return retriedProfile;
  };
  const retry = await mount(Hub, { needId: TASK, role: 'narucilac', title: 'Selidba', initialPane: 'agreed' });
  try {
    await RTR.act(async () => retry.root.findAll(n => n.props.accessibilityLabel === 'Profil: Radnik A')[0].props.onPress());
    const sheet = find(retry, 'PublicProfileSheet')[0];
    assert.deepEqual(sheet.props.state, { loading: false, data: null });
    await RTR.act(async () => sheet.props.onRetry());
    assert.equal(profileReads, 2, 'retry reads the requested profile again after failure');
    assert.deepEqual(find(retry, 'PublicProfileSheet')[0].props.state, { loading: false, data: retriedProfile });
  } finally { await unmount(retry); }

  // WI-38/39: the route stays focused while the app backgrounds. Private rows,
  // applications and an open profile must vanish until a fresh foreground read.
  snapshot = { user: { id: A }, accountRevision: 6 };
  candidates = [candidate(80)];
  items = [row(COMPLETE, 'CONFIRMED', 'Radnik A')];
  items[0].ucesnici[1].profilId = id(99);
  const foreground = await mount(Hub, { needId: TASK, role: 'narucilac', title: 'Selidba', initialPane: 'applications' });
  try {
    assert.equal(find(foreground, 'ApplicationSwipeCard')[0].props.candidate.prijavaId, id(80));
    await RTR.act(async () => find(foreground, 'TaskTopBar')[0].props.onSelect('agreed'));
    await RTR.act(async () => foreground.root.findAll(n => n.props.accessibilityLabel === 'Profil: Radnik A')[0].props.onPress());
    assert.equal(find(foreground, 'PublicProfileSheet').length, 1);
    const readsBeforeBackground = agreementReads;
    await appState('background');
    assert.equal(find(foreground, 'TaskTopBar').length, 0, 'focused route hides its private content in the background');
    assert.equal(find(foreground, 'ApplicationSwipeCard').length, 0);
    assert.equal(find(foreground, 'PublicProfileSheet').length, 0);
    assert.equal(agreementReads, readsBeforeBackground, 'background causes no read');
    candidates = [candidate(81)];
    items = [row(PERIOD, 'CONFIRMED', 'Radnik B')];
    await appState('active');
    assert.equal(agreementReads, readsBeforeBackground + 1, 'foreground remount makes one authoritative task read');
    assert.equal(foreground.root.findAll(n => n.props.accessibilityLabel === 'Profil: Radnik A').length, 0);
    assert.ok(foreground.root.findAll(n => n.props.accessibilityLabel === 'Profil: Radnik B').length > 0);
    assert.equal(find(foreground, 'PublicProfileSheet')[0].props.state, null, 'the previous profile sheet stays closed');
    await RTR.act(async () => find(foreground, 'TaskTopBar')[0].props.onSelect('applications'));
    assert.equal(find(foreground, 'ApplicationSwipeCard')[0].props.candidate.prijavaId, id(81));
    await appState('active');
    assert.equal(agreementReads, readsBeforeBackground + 1, 'duplicate active does not make another task read');
  } finally { await unmount(foreground); }
  await appState('background');
  const readsBeforeColdBackground = agreementReads;
  const backgroundMount = await mount(Hub, { needId: TASK, role: 'narucilac', title: 'Selidba', initialPane: 'agreed' });
  try {
    assert.equal(find(backgroundMount, 'TaskTopBar').length, 0, 'a route mounted in the background draws no private content');
    assert.equal(agreementReads, readsBeforeColdBackground, 'background mount starts no private read');
    await appState('active');
    assert.equal(agreementReads, readsBeforeColdBackground + 1, 'first foreground activation reads once');
  } finally { await unmount(backgroundMount); }
});
