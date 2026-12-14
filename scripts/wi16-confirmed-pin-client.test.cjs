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
function routeHarness({ receipt = 'success', commit = true, pauseAfterPinRead = false, reviewable = false } = {}) {
  const Focus = React.createContext(true), listeners = new Set(), calls = [];
  let session = { user: { id: 'person' }, accountRevision: 1 }, canonical = snapshot('Detelinara'), pinState = 'SETTLED';
  let focused = true, tree, eventWait = null, readWait = null, reads = 0;
  const readPublished = pauseAfterPinRead ? deferred() : null;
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
      assert.equal(cid, CID); reads++; calls.push('read');
      if (readWait) { const wait = readWait; readWait = null; await wait.promise; }
      return structuredClone(canonical);
    } } },
    'src/data/aiTurnIntentJournal.ts': { aiTurnIntentJournal: { load: async () => null } },
    'src/data/aiTaskReviewClientService.ts': { aiTaskReviewClientService: {
      readLatest: async () => { calls.push('review-read'); return { ok: true, podatak: { command: {} } }; },
    } },
    'src/data/locationDialogueClientService.ts': { resolveLocationDialogue: async () => assert.fail('unexpected location dialogue') },
    'src/data/confirmedPinEventClient.ts': { readConfirmedPinState: async cid => {
      assert.equal(cid, CID); return { ok: true, podatak: pinState === 'PENDING'
        ? { state: 'PENDING', revision: REVISION } : { state: 'SETTLED' } };
    }, confirmSavedPin: async (cid, revision, options) => {
      calls.push('event'); assert.equal(cid, CID); assert.equal(revision, REVISION);
      if (options?.retry) calls.push('explicit-retry');
      if (eventWait) await eventWait.promise;
      if (commit) { canonical = snapshot('Novo naselje', true); pinState = 'SETTLED'; }
      if (receipt === 'throw') throw new Error('connection lost after commit');
      return receipt === 'success' ? { ok: true, podatak: { assistantMessageId: MID } }
        : { ok: false, kod: 'PIN_EVENT_UNCONFIRMED', poruka: 'Potvrda nije stigla.' };
    } },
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
  if (readPublished) {
    const { useOwnedEditor } = h.load('src/hooks/useOwnedEditor.ts');
    h.stubs['src/hooks/useOwnedEditor.ts'] = { useOwnedEditor: read => {
      const editor = useOwnedEditor(read);
      return { ...editor, refresh: async () => {
        await editor.refresh();
        // Let React commit the actual read before this callback resumes. The receipt's
        // ownership must not depend on which side of this boundary React renders on.
        if (reads === 2) await readPublished.promise;
      } };
    } };
  }
  const Route = h.load('src/app/(app)/nova.tsx').default;
  const element = () => React.createElement(Focus.Provider, { value: focused }, React.createElement(Route));
  const shell = () => tree.root.findByType('IntakePresentation');
  return { calls, shell, readPublished,
    async mount() { await RTR.act(async () => { tree = RTR.create(element()); }); },
    async confirm(callback = shell().props.onPinConfirmed, review = saved) {
      canonical = snapshot('Novo naselje'); pinState = 'PENDING';
      await RTR.act(async () => { callback(review); });
    },
    holdEvent() { eventWait = deferred(); return eventWait; },
    holdRead() { readWait = deferred(); return readWait; },
    async focus(value) { focused = value; await RTR.act(async () => tree.update(element())); },
    async background(value) { app.currentState = value;
      await RTR.act(async () => { for (const listener of listeners) listener(value); }); },
    async account() { session = { ...session, accountRevision: session.accountRevision + 1 };
      await RTR.act(async () => tree.update(element())); },
    async close() { await RTR.act(async () => tree.unmount()); assert.equal(listeners.size, 0); },
  };
}

test('confirmed pin event survives the canonical pin read being committed before its continuation', async () => {
  const h = routeHarness({ pauseAfterPinRead: true });
  try {
    await h.mount(); await h.confirm();
    assert.deepEqual(h.calls, ['read', 'read']);
    assert.equal(h.shell().props.conversation.facts[2].value.start.area, 'Novo naselje');
    await RTR.act(async () => h.readPublished.resolve());
    assert.deepEqual(h.calls, ['read', 'read', 'event', 'read']);
    assert.equal(h.shell().props.conversation.facts[0].value, 'Selidba');
    assert.equal(h.shell().props.conversation.messages.length, 1);
  } finally { await h.close(); }
});

test('pending pin exposes an explicit retry and blocks repeated taps while it runs', async () => {
  const h = routeHarness({ receipt: 'lost', commit: false });
  try {
    await h.mount(); await h.confirm();
    assert.equal(h.shell().props.canReview, false);
    assert.equal(typeof h.shell().props.onRetryPin, 'function');
    const gate = h.holdEvent(), retry = h.shell().props.onRetryPin;
    await RTR.act(async () => { retry(); retry(); });
    assert.equal(h.calls.filter(value => value === 'explicit-retry').length, 1);
    assert.equal(h.shell().props.pinRetryDisabled, true);
    await RTR.act(async () => gate.resolve());
    assert.equal(h.shell().props.pinRetryDisabled, false);
    await RTR.act(async () => h.shell().props.onRefresh());
    assert.equal(h.calls.filter(value => value === 'explicit-retry').length, 1, 'ordinary readback is not a new retry');
  } finally { await h.close(); }
});

for (const receipt of ['success', 'lost', 'throw']) test(`confirmed pin ${receipt} receipt reads canonical title and reply without repeating the event`, async () => {
  const h = routeHarness({ receipt });
  try {
    await h.mount(); await h.confirm();
    assert.deepEqual(h.calls, ['read', 'read', 'event', 'read']);
    assert.equal(h.shell().props.conversation.facts[0].value, 'Selidba');
    assert.equal(h.shell().props.conversation.facts[1].value, 'Potrebna dva radnika.');
    assert.deepEqual(h.shell().props.conversation.messages.map(message => message.body), [reply]);
  } finally { await h.close(); }
});

test('a delayed successful acknowledgement refreshes after the pin read has rendered', async () => {
  const h = routeHarness();
  try {
    await h.mount(); const event = h.holdEvent(); await h.confirm();
    assert.deepEqual(h.calls, ['read', 'read', 'event']);
    assert.equal(h.shell().props.conversation.facts[2].value.start.area, 'Novo naselje');
    assert.equal(h.shell().props.conversation.messages.length, 0);
    await RTR.act(async () => event.resolve());
    assert.deepEqual(h.calls, ['read', 'read', 'event', 'read']);
    assert.equal(h.shell().props.conversation.facts[0].value, 'Selidba');
    assert.deepEqual(h.shell().props.conversation.messages.map(message => message.body), [reply]);
  } finally { await h.close(); }
});

test('refused pin event keeps the confirmed place and does not invent an acknowledgement or rewrite', async () => {
  const h = routeHarness({ receipt: 'lost', commit: false });
  try {
    await h.mount(); await h.confirm();
    assert.deepEqual(h.calls, ['read', 'read', 'event', 'read']);
    assert.equal(h.shell().props.conversation.facts[2].value.start.area, 'Novo naselje');
    assert.equal(h.shell().props.conversation.facts[0].value, 'Selidba na Detelinari');
    assert.equal(h.shell().props.conversation.messages.length, 0);
  } finally { await h.close(); }
});

test('a confirmed pin blocks review while its semantic event is pending, then restores review after settlement', async () => {
  const h = routeHarness({ reviewable: true });
  try {
    await h.mount(); assert.equal(h.shell().props.canReview, true);
    const event = h.holdEvent(); await h.confirm();
    assert.equal(h.shell().props.canReview, false);
    assert.equal(h.shell().props.showReadback, true);
    await RTR.act(async () => event.resolve());
    assert.equal(h.shell().props.canReview, true);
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
      assert.deepEqual(h.calls, before); assert.equal(h.calls.includes('event'), false);
    } finally { await h.close(); }
  });
  test(`late pin event completion cannot refresh a later ${boundary} visit`, async () => {
    const h = routeHarness();
    try {
      await h.mount(); const event = h.holdEvent(); await h.confirm();
      assert.equal(h.calls.filter(value => value === 'event').length, 1);
      await leave(h); const before = [...h.calls];
      await RTR.act(async () => event.resolve()); assert.deepEqual(h.calls, before);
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
