'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred } = require('./ux-component-harness.cjs');

const CID = '11111111-2222-4333-8444-555555555555';
const MID = '22222222-3333-4444-8555-666666666666';
const REVISION = 'a'.repeat(64);
const saved = { conversationId: CID, revision: REVISION };
const reply = 'Potvrdili ste mesto zadatka u Novom naselju.';
const fact = (key, value) => ({ id: `33333333-4444-4555-8666-${['need.title', 'need.description', 'need.task_geography'].indexOf(key).toString().padStart(12, '0')}`,
  key, value, status: 'CONFIRMED', privacyClass: 'PUBLIC', displayValue: typeof value === 'string' ? value : '',
  valueType: typeof value === 'string' ? 'TEXT' : 'OBJECT', requiredForDraft: true, source: 'EXPLICIT_USER_ANSWER', evidence: null });
const snapshot = (place, acknowledged = false) => ({ conversationId: CID, schemaVersion: 'NEED_FACT_V2', status: 'OPEN',
  messages: acknowledged ? [{ id: MID, fromAi: true, body: reply, safety: 'ALLOW', proposedFactIds: [] }] : [],
  facts: [fact('need.title', acknowledged ? 'Selidba' : 'Selidba na Detelinari'),
    fact('need.description', acknowledged ? 'Potrebna dva radnika.' : 'Potrebna dva radnika na Detelinari.'),
    fact('need.task_geography', { mode: 'STATIONARY', start: { city: 'Novi Sad', area: place } })], safety: 'ALLOW',
  review: { conversationId: CID, schemaVersion: 'NEED_FACT_V2', boundNeedId: null, canSaveDraft: false, missingRequired: [], facts: [] } });

// Actual route, owned editor and canonical read; native presentation and service boundaries are inert.
function routeHarness({ legacy = false, reviewable = false } = {}) {
  const Focus = React.createContext(true), listeners = new Set(), calls = [];
  let session = { user: { id: 'person' }, accountRevision: 1 }, canonical = snapshot('Detelinara'), pinState = 'SETTLED';
  let focused = true, tree, readWait = null, stream = null, failPinRead = false, pinReads = 0;
  const transport = deferred();
  const voice = { state: { phase: 'IDLE' }, controller: { getSnapshot: () => voice.state, subscribe: () => () => {}, cancel() {} } };
  const confirm = { close() {}, ask() { assert.fail('unexpected confirmation'); }, sheet: null };
  const host = name => props => React.createElement(name, props);
  const app = { currentState: 'active', addEventListener: (_type, listener) => {
    listeners.add(listener); return { remove: () => listeners.delete(listener) };
  } };
  const h = createHarness({
    'expo-router': { useLocalSearchParams: () => ({ conversationId: CID }), useFocusEffect: callback => {
      const visible = React.useContext(Focus); React.useEffect(() => visible ? callback() : undefined, [visible, callback]);
    }, router: { canGoBack: () => true, back() {}, replace() {}, push() {} } },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/index.ts': { aiNeedV2Izvor: { loadConversation: async cid => {
      assert.equal(cid, CID); calls.push('read');
      if (readWait) { const wait = readWait; readWait = null; await wait.promise; }
      return structuredClone(canonical);
    }, sendMessage: async (cid, text, key, options) => {
      calls.push('send'); stream = options; options.onText('Prvi deo odgovora.');
      await transport.promise;
      return { ok: false, kod: 'UNKNOWN', poruka: 'Prekid veze.' };
    } } },
    'src/data/aiTurnIntentJournal.ts': { aiTurnIntentJournal: { load: async () => null, save: async () => calls.push('journal') } },
    'src/data/aiTaskReviewClientService.ts': { aiTaskReviewClientService: {
      readLatest: async () => { calls.push('review-read'); return { ok: true, podatak: { command: {} } }; },
    } },
    'src/data/locationDialogueClientService.ts': { resolveLocationDialogue: async () => assert.fail('unexpected location dialogue') },
    'src/data/confirmedPinEventClient.ts': { readConfirmedPinState: async cid => {
      assert.equal(cid, CID); pinReads++; if (failPinRead) return { ok: false };
      return { ok: true, podatak: pinState === 'PENDING'
        ? { state: 'PENDING', revision: REVISION } : { state: 'SETTLED' } };
    }, confirmSavedPin: async () => { calls.push('old-event'); throw Error('no extra Edge call'); } },
    'src/data/intakeReviewReturn.ts': { retireIntakeReviewReturn() {} },
    'src/data/serverReceipt.ts': { uuid: () => true },
    'src/data/aiCorrectionIntent.ts': { takeAiCorrection: () => null },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => 'request-id' },
    'src/ui/v2/IntakePresentation.tsx': { IntakePresentation: host('IntakePresentation'), IntakeUnavailable: host('IntakeUnavailable') },
    'src/features/ai/intake/aiDownLine.ts': { SEND_UNCONFIRMED_CODE: 'UNKNOWN', conversationErrorLine: () => null },
    'src/features/ai/intake/intakeReviewReadiness.ts': { taskReadyToPrepare: () => reviewable, taskReviewReady: () => false,
      taskReadinessKey: () => '', taskReviewPreparationMessage: () => null },
    'src/features/voice/useHoldToTalk.ts': { useHoldToTalk: () => voice },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => confirm },
    'src/ui/system/outcomeCopy.ts': { UNCERTAIN_ABOUT: { message: { title: 'Unknown' } } },
    'src/ui/media/useTaskPhotoUploads.ts': { useTaskPhotoUploads: () => ({ loaded: true, busy: false, readError: false,
      working: null, unconfirmed: false, continueReason: null, canContinue: () => true }) },
  });
  h.stubs['react-native'] = { ...h.native, AppState: app };
  const Route = h.load('src/app/(app)/nova.tsx').default;
  const element = () => React.createElement(Focus.Provider, { value: focused }, React.createElement(Route));
  const shell = () => tree.root.findByType('IntakePresentation');
  return { calls, shell, transport, stream: () => stream, pinReads: () => pinReads,
    failMarker(value) { failPinRead = value; },
    settleLegacy() { pinState = 'SETTLED'; canonical = snapshot('Novo naselje', true); },
    async mount() { await RTR.act(async () => { tree = RTR.create(element()); }); },
    async confirm(callback = shell().props.onPinConfirmed, review = saved) {
      canonical = snapshot('Novo naselje', !legacy);
      canonical.messages = [];
      pinState = legacy ? 'PENDING' : 'SETTLED';
      await RTR.act(async () => { callback(review); });
    },
    holdRead() { readWait = deferred(); return readWait; },
    async focus(value) { focused = value; await RTR.act(async () => tree.update(element())); },
    async background(value) { app.currentState = value;
      await RTR.act(async () => { for (const listener of listeners) listener(value); }); },
    async account() { session = { ...session, accountRevision: session.accountRevision + 1 };
      await RTR.act(async () => tree.update(element())); },
    async close() { await RTR.act(async () => tree.unmount()); assert.equal(listeners.size, 0); },
  };
}

test('the saved pin updates the canonical card in one refresh without an extra reply or Edge event', async () => {
  const h = routeHarness();
  try {
    await h.mount(); await h.confirm();
    assert.deepEqual(h.calls, ['read', 'read']);
    const { conversation, onRetryPin, statusCopy } = h.shell().props;
    assert.equal(conversation.facts[2].value.start.area, 'Novo naselje');
    assert.equal(conversation.facts[0].value, 'Selidba');
    assert.equal(conversation.facts[1].value, 'Potrebna dva radnika.');
    assert.deepEqual(conversation.messages, []);
    assert.equal(statusCopy, null);
    assert.equal(onRetryPin, undefined);
  } finally { await h.close(); }
});

test('a delayed read holds review and duplicate pin taps cannot start another read', async () => {
  const h = routeHarness({ reviewable: true });
  try {
    await h.mount(); assert.equal(h.shell().props.canReview, true);
    const gate = h.holdRead(), savedCallback = h.shell().props.onPinConfirmed;
    await h.confirm(savedCallback); await h.confirm(savedCallback);
    assert.equal(h.shell().props.canReview, false);
    assert.equal(h.shell().props.readbackDisabled, true);
    assert.equal(h.pinReads(), 2, 'pin state is already being fetched while the conversation is pending');
    assert.deepEqual(h.calls, ['read', 'review-read', 'read']);
    await RTR.act(async () => gate.resolve());
    assert.equal(h.shell().props.canReview, true);
    assert.deepEqual(h.calls, ['read', 'review-read', 'read', 'review-read']);
  } finally { await h.close(); }
});

test('an unverified pin keeps review closed until the next authenticated read', async () => {
  const h = routeHarness({ reviewable: true });
  try {
    await h.mount(); h.failMarker(true); await h.confirm();
    assert.equal(h.shell().props.canReview, false);
    assert.equal(h.shell().props.showReadback, true);
    assert.equal(h.shell().props.conversation.facts[2].value.start.area, 'Novo naselje');
    h.failMarker(false);
    await RTR.act(async () => h.shell().props.onRefresh());
    assert.equal(h.shell().props.canReview, true);
    assert.deepEqual(h.calls, ['read', 'review-read', 'read', 'read', 'review-read']);
  } finally { await h.close(); }
});

test('legacy copy keeps review closed and conversation open until a real turn upgrades its facts', async () => {
  const h = routeHarness({ legacy: true, reviewable: true });
  try {
    await h.mount(); await h.confirm();
    assert.equal(h.shell().props.canReview, false);
    assert.equal(h.shell().props.canEdit, true);
    assert.match(h.shell().props.statusCopy, /Nastavite razgovor/);
    assert.equal(h.shell().props.onRetryPin, undefined);
    assert.equal(h.shell().props.conversation.messages.length, 0);
    await RTR.act(async () => h.shell().props.onRefresh());
    assert.equal(h.shell().props.canReview, false);
    h.settleLegacy(); await RTR.act(async () => h.shell().props.onRefresh());
    assert.deepEqual(h.calls, ['read', 'review-read', 'read', 'read', 'read', 'review-read']);
    assert.deepEqual(h.shell().props.conversation.messages.map(m => m.body), [reply]);
    assert.equal(h.shell().props.canReview, true);
  } finally { await h.close(); }
});

test('background drops an ordinary preview and late deltas without losing the request or resending it', async () => {
  const h = routeHarness();
  try {
    await h.mount();
    await RTR.act(async () => h.shell().props.onChange('Potrebna su dva radnika.'));
    await RTR.act(async () => { void h.shell().props.onSend(); });
    assert.equal(h.shell().props.streamingText, 'Prvi deo odgovora.');
    await h.background('background'); await h.background('active');
    assert.equal(h.stream().signal.aborted, true);
    await RTR.act(async () => { h.stream().onText('Zakasneli tekst.'); h.transport.resolve(); });
    assert.equal(h.shell().props.streamingText, '');
    assert.equal(h.shell().props.pending, true);
    assert.equal(h.shell().props.sentMessage, 'Potrebna su dva radnika.');
    assert.deepEqual(h.calls, ['read', 'journal', 'send']);
  } finally { await h.close(); }
});

for (const boundary of ['focus', 'background', 'account']) {
  const leave = async h => {
    if (boundary === 'focus') { await h.focus(false); await h.focus(true); }
    else if (boundary === 'background') { await h.background('background'); await h.background('active'); }
    else await h.account();
  };
  test(`pin read cannot dispatch its event after ${boundary} ownership changes`, async () => {
    const h = routeHarness();
    try {
      await h.mount(); const read = h.holdRead(); await h.confirm();
      await leave(h); const before = [...h.calls];
      await RTR.act(async () => read.resolve());
      assert.deepEqual(h.calls, before); assert.equal(h.calls.includes('old-event'), false);
    } finally { await h.close(); }
  });
  test(`a retained pin callback cannot refresh a new ${boundary} visit`, async () => {
    const h = routeHarness();
    try {
      await h.mount(); const savedCallback = h.shell().props.onPinConfirmed;
      await leave(h); const before = [...h.calls];
      await h.confirm(savedCallback); assert.deepEqual(h.calls, before);
    } finally { await h.close(); }
  });
}

test('a pin receipt for another conversation cannot start a refresh or event', async () => {
  const h = routeHarness();
  try {
    await h.mount();
    await h.confirm(undefined, { ...saved, conversationId: '22222222-3333-4444-8555-666666666666' });
    assert.deepEqual(h.calls, ['read']);
  } finally { await h.close(); }
});

test('the three owned intake reads overlap but a foreign or inconsistent conversation cannot render', async () => {
  const accountId = '77777777-2222-4333-8444-555555555555';
  const session = { user: { id: accountId }, accountRevision: 1 };
  const started = [], gate = deferred();
  const header = { id: CID, account_id: accountId, purpose: 'NEED_INTAKE', status: 'OPEN', fact_schema_version: 'NEED_FACT_V2', bound_need_id: null };
  const review = { conversationId: CID, schemaVersion: 'NEED_FACT_V2', status: 'OPEN', boundNeedId: null,
    safety: 'REVIEW', facts: [], missingRequired: [], canSaveDraft: false };
  const data = { ai_conversations: header, ai_messages: [], rpc_ai_need_review_v2: review };
  const query = source => ({
    select() { return this; }, eq() { return this; }, order() { return this; }, maybeSingle() { return this; },
    abortSignal(signal) { assert.ok(signal instanceof AbortSignal); return this; },
    then(resolve, reject) {
      started.push(source);
      gate.promise.then(() => resolve({ error: null, data: data[source], count: 0 }), reject);
    },
  });
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({ from: query, rpc: query }) },
    'src/data/publicSupabaseConfig.ts': {}, 'expo/fetch': {},
  });
  review.missingRequired = Object.entries(h.load('src/contracts/needFactsV2.ts').NEED_FACT_V2_DEFINITIONS)
    .filter(([, definition]) => definition.requiredForDraft).map(([key]) => key);
  const service = h.load('src/data/aiNeedV2Production.ts').aiNeedV2Production;
  const pending = service.loadConversation(CID);
  await new Promise(resolve => setImmediate(resolve));
  const concurrent = started.slice();
  gate.resolve();
  assert.equal((await pending).conversationId, CID);
  assert.deepEqual(concurrent.sort(), Object.keys(data).sort());
  header.account_id = MID;
  await assert.rejects(service.loadConversation(CID), /ispravnom obliku/);
  header.account_id = accountId; review.status = 'ABANDONED';
  await assert.rejects(service.loadConversation(CID), /ispravnom obliku/);
  review.status = 'OPEN';
  const stale = service.loadConversation(CID); session.accountRevision++;
  await assert.rejects(stale, /Nalog je promenjen/);
});
