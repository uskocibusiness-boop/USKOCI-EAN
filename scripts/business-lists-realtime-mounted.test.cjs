'use strict';
// Actual route, pager, editor and incoming coordinator; only native UI and transport are fixtures.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');
const tick = () => new Promise(resolve => setImmediate(resolve));
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const ACCOUNT = id(1), OTHER = id(2), TASK = id(3), OFFER = id(4), AGREEMENT = id(5);
const routes = [
  { route: 'potrebe', host: 'MarketplacePresentation', reader: 'mojePotrebeStrana', rows: 'items',
    row: revision => ({ id: TASK, naslov: 'Selidba', brojPrijavaZaIzbor: revision, revizija: revision }) },
  { route: 'moje-prijave', host: 'MyApplicationsPresentation', reader: 'mojePrijaveStrana', rows: 'rows',
    row: revision => ({ prijavaId: OFFER, potrebaId: TASK, potrebaRevizija: revision, prijavaRevizija: revision,
      prijavaVerzija: revision, stanje: 'STALE_REVIEW_REQUIRED', naslov: 'Selidba',
      cena: { iznos: 1000 }, pokrivaMesta: 1, napomena: '', osnovaCene: 'TOTAL' }) },
  { route: 'dogovori', host: 'AgreementCollectionPresentation', reader: 'mojiDogovoriStrana', rows: 'items',
    row: revision => ({ id: AGREEMENT, naslov: 'Selidba', verzija: revision,
      stanje: revision === 1 ? 'CONFIRMED' : 'AWAITING_REQUESTER',
      izvor: { zadatakId: TASK }, ucesnici: [{ viSte: true, uloga: 'narucilac' }] }) },
];

async function harness(config) {
  let session = { user: { id: ACCOUNT }, session: { user: { id: ACCOUNT } }, accountRevision: 1, sessionEpoch: 1 };
  let row = config.row(1), gate = null, commandGate = null, question = null, focused = true;
  const owners = new Set(), focusListeners = new Set(), activity = new Set(), channels = [], reads = [], writes = [];
  const source = { poreklo: 'supabase', [config.reader]: async request => {
    reads.push({ accountId: session.user.id, request });
    const result = { items: config.route === 'dogovori' ? [{ key: TASK, items: [row] }] : [row],
      counts: null, hasMore: false, cursor: null, asOf: '2026-12-14T12:00:00.000Z' };
    if (gate) await gate.promise;
    return result;
  }, povuciPrijavu: async () => { writes.push('withdraw'); return commandGate ? commandGate.promise : { ok: false }; } };
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session,
      useSesija: () => React.useSyncExternalStore(fn => { owners.add(fn); return () => owners.delete(fn); }, () => session, () => session) },
    'src/store/uloga.ts': { useIzvor: () => source, izvorSada: () => source },
    'expo-router': { useLocalSearchParams: () => ({}), useRouter: () => ({}), router: {}, useFocusEffect: fn => {
      const active = React.useSyncExternalStore(cb => { focusListeners.add(cb); return () => focusListeners.delete(cb); }, () => focused, () => focused);
      React.useEffect(() => active ? fn() : undefined, [active, fn]);
    } },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({
      channel(topic, options) {
        const channel = { topic, options, removed: false, events: [],
          on(kind, filter, callback) { this.events.push({ kind, filter, callback }); return this; },
          subscribe(callback) { this.join = callback; return this; } };
        channels.push(channel); return channel;
      }, removeChannel(channel) { channel.removed = true; },
    }) },
    'expo-notifications': { addNotificationReceivedListener: () => ({ remove() {} }), addNotificationsDroppedListener: () => ({ remove() {} }) },
    'src/ui/profile/ProfileMenuEntry.tsx': { ProfileMenuEntry: 'ProfileMenuEntry' },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: 'ChromeIconButton' },
    'src/data/applicationSelectionClientService.ts': { applicationSelectionErrors: {}, boundedApplicationSelectionRead: value => value },
    'src/data/myApplicationsClientService.ts': { readApplicationCommandState: async () => ({ ok: true, podatak: {
      applicationId: row.prijavaId, needId: row.potrebaId, status: row.stanje, version: row.prijavaVerzija } }),
      readExistingApplicationInterval: async () => ({ ok: true, podatak: { start: null, end: null,
        pricing: { rezimCene: 'OFFERS', pokrivenost: { ukupno: 2 } } } }), readStaleApplicationCapacity: async () => ({ ok: false }) },
    'src/data/ru4Production.ts': { ru4Production: { resolveChangedApplication: async () => { writes.push('resolve'); return { ok: false }; } } },
    'src/ui/system/Poruka.tsx': { poruka: { show: () => {} } },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => {
      const close = React.useCallback(() => { question = null; }, []), ask = React.useCallback(value => { question = value; }, []);
      return { close, ask, sheet: null };
    } },
  });
  h.stubs[`src/ui/v2/${config.host}.tsx`] = { [config.host]: props => React.createElement(config.host, props) };
  h.native.AppState = { currentState: 'active', addEventListener: (_kind, callback) => {
    activity.add(callback); return { remove: () => activity.delete(callback) };
  } };
  h.native.BackHandler = { addEventListener: () => ({ remove() {} }) };
  h.native.Keyboard = { dismiss() {} };
  const tree = await mount(h.load(`src/app/(app)/${config.route}.tsx`).default);
  const props = () => tree.root.findByType(config.host).props;
  return { tree, props, channels, reads, writes,
    changeRow(revision) { row = config.row(revision); },
    hold() { gate = deferred(); return gate; },
    holdCommand() { commandGate = deferred(); return commandGate; },
    question: () => question,
    release() { gate = null; },
    async focus(value) { await RTR.act(async () => { focused = value; for (const callback of [...focusListeners]) callback(); await tick(); }); },
    async activity(value) { await RTR.act(async () => {
      h.native.AppState.currentState = value; for (const callback of [...activity]) callback(value); await tick();
    }); },
    async account() { await RTR.act(async () => {
      session = { user: { id: OTHER }, session: { user: { id: OTHER } }, accountRevision: 2, sessionEpoch: 2 };
      for (const callback of [...owners]) callback(); await tick();
    }); },
  };
}

for (const config of routes) test(`${config.route}: open list uses canonical Realtime read without push and retires old owners`, async () => {
  const h = await harness(config);
  try {
    const previous = h.props()[config.rows][0];
    assert.deepEqual(previous, config.row(1));
    assert.equal(h.reads.length, 1, 'one opening canonical page read');
    const channel = h.channels.find(value => !value.removed && value.topic === `inbox:${ACCOUNT}`);
    assert.ok(channel, 'the open list subscribes to the existing private account signal');
    assert.equal(channel.options.config.private, true);
    const activityHint = channel.events.find(value => value.kind === 'broadcast').callback;
    const invalidation = h.channels.find(value => !value.removed && value.topic.startsWith('inbox-agreement-invalidation-'));
    assert.ok(invalidation, 'the same owner also subscribes to existing RLS agreement invalidations');
    const agreementHint = invalidation.events.find(value => value.kind === 'postgres_changes' && value.filter.event === 'UPDATE').callback;
    const hint = config.route === 'dogovori' ? () => agreementHint({ schema: 'public', table: 'agreement_invalidations_v1',
      eventType: 'UPDATE', commit_timestamp: '2026-12-14T12:00:01.000Z',
      new: { agreement_id: AGREEMENT, revision: 2 }, old: { agreement_id: AGREEMENT, revision: 1 } }) : activityHint;
    if (config.route === 'moje-prijave') {
      await RTR.act(async () => h.props().onReview(previous));
      await RTR.act(async () => { h.props().onEdit(previous); await tick(); });
      await RTR.act(async () => h.props().onChange({ ...h.props().draft, note: 'Nesačuvana napomena' }));
      assert.equal(h.props().draft.note, 'Nesačuvana napomena');
    }
    h.changeRow(2);
    const held = h.hold(), before = h.reads.length;
    await RTR.act(async () => { hint({ payload: {} }); await tick(); });
    assert.equal(h.reads.length, before + 1, 'one existing canonical reader handles the empty hint');
    assert.deepEqual(h.props()[config.rows], [previous], 'loaded rows remain visible during refresh');
    assert.equal(h.props().loading, false);
    assert.equal(h.props().refreshing, true);
    h.release();
    await RTR.act(async () => { held.resolve(); await tick(); });
    assert.deepEqual(h.props()[config.rows], [config.row(2)], 'new business facts come only from the canonical read');
    if (config.route === 'moje-prijave') {
      assert.equal(h.props().draft.note, 'Nesačuvana napomena', 'incoming state does not overwrite the unsaved offer');
      assert.equal(h.props().draftStale, true, 'an edit from the prior revision requires review');
    }
    assert.deepEqual(h.writes, [], 'an incoming hint never performs a business command');
    await h.focus(false);
    const afterBlur = h.reads.length;
    await RTR.act(async () => hint({ payload: {} }));
    assert.equal(h.reads.length, afterBlur, 'blur retires retained callbacks');
    assert.equal(channel.removed, true);
    await h.activity('background');
    await h.account();
    await h.focus(true);
    await RTR.act(async () => hint({ payload: {} }));
    const beforeResume = h.reads.length;
    await h.activity('active');
    const resumed = h.reads.length;
    assert.ok(resumed > beforeResume, 'the current account reads when the app returns');
    await RTR.act(async () => hint({ payload: {} }));
    assert.equal(h.reads.length, resumed, 'old account and foreground callback cannot reach the new reader');
    assert.equal(h.reads.at(-1).accountId, OTHER);
    assert.deepEqual(h.writes, []);
  } finally { await unmount(h.tree); }
});

test('moje-prijave: an incoming hint cannot interrupt a command; its existing readback reconciles the result', async () => {
  const config = { ...routes[1], row: revision => ({ ...routes[1].row(1),
    stanje: revision === 1 ? 'SUBMITTED' : 'WITHDRAWN', mozePovuci: revision === 1 }) };
  const h = await harness(config);
  try {
    const row = h.props().rows[0], command = h.holdCommand();
    const channel = h.channels.find(value => !value.removed && value.topic === `inbox:${ACCOUNT}`);
    const hint = channel.events.find(value => value.kind === 'broadcast').callback;
    await RTR.act(async () => h.props().onWithdraw(row));
    assert.equal(h.question().title, 'Povući prijavu?');
    await RTR.act(async () => { h.question().onConfirm(); await tick(); });
    assert.equal(h.props().busy, true);
    assert.equal(channel.removed, true, 'command owner pauses incoming subscriptions');
    const before = h.reads.length;
    h.changeRow(2);
    await RTR.act(async () => { hint({ payload: {} }); await tick(); });
    assert.equal(h.reads.length, before, 'a hint cannot start a competing read during a command');
    assert.deepEqual(h.props().rows, [row], 'the sent command does not optimistically replace business state');
    await RTR.act(async () => { command.resolve({ ok: true, podatak: { stanje: 'WITHDRAWN', verzija: 1 } }); await tick(); });
    assert.equal(h.reads.length, before + 1, 'the command performs its existing canonical readback');
    assert.equal(h.props().rows[0].stanje, 'WITHDRAWN');
    assert.equal(h.props().busy, false);
    assert.equal(h.props().pending, false, 'readback settles the known command');
    assert.ok(h.channels.some(value => !value.removed && value.topic === `inbox:${ACCOUNT}`), 'incoming synchronization resumes');
    assert.deepEqual(h.writes, ['withdraw']);
  } finally { await unmount(h.tree); }
});
