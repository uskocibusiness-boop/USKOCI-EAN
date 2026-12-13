'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

const id = '00000000-0000-4000-8000-000000000111';
const account = { user: { id: 'person' }, accountRevision: 1 };
const blank = { conversationId: '', schemaVersion: 'NEED_FACT_V2', status: 'OPEN', messages: [], facts: [], safety: 'ALLOW',
  review: { conversationId: '', schemaVersion: 'NEED_FACT_V2', boundNeedId: null, canSaveDraft: false, missingRequired: [], facts: [] } };
const opened = { ...blank, conversationId: id, review: { ...blank.review, conversationId: id } };

function mountedIntake() {
  let photoLoaded = false, photoReadError = false, loadCalls = 0, openCalls = 0;
  const picks = [];
  const session = () => account;
  const useEditor = () => {
    const [data, setData] = React.useState({ conversation: blank, turn: null, recovery: null });
    const [busy, setBusy] = React.useState(false);
    return { data, loaded: true, loading: false, busy, error: null, uncertain: false,
      save: async command => {
        setBusy(true);
        const result = await command();
        if (result.ok) setData(result.podatak);
        setBusy(false);
      }, refresh: async () => {} };
  };
  const voice = { state: { phase: 'IDLE' }, controller: { getSnapshot: () => voice.state, subscribe: () => () => {}, cancel() {} } };
  const confirm = { close() {}, ask() {}, sheet: null };
  const appListeners = new Set();
  const app = { currentState: 'active', addEventListener: (_event, listener) => {
    appListeners.add(listener); return { remove: () => appListeners.delete(listener) };
  } };
  const host = name => {
    function Host(props) { return React.createElement(name, props, props.children); }
    Host.displayName = name;
    return Host;
  };
  const h = createHarness({
    'expo-router': { useLocalSearchParams: () => ({}), useFocusEffect: callback => React.useEffect(callback, [callback]),
      router: { canGoBack: () => true, back() {}, replace() {}, push() {} } },
    'src/store/sesija.ts': { useSesija: session, sesijaSada: session },
    'src/data/index.ts': { aiNeedV2Izvor: { openConversation: async () => { openCalls++; return { ok: true, podatak: { conversationId: id } }; },
      loadConversation: async () => { loadCalls++; return opened; } } },
    'src/data/aiTurnIntentJournal.ts': { aiTurnIntentJournal: { load: async () => null } },
    'src/data/aiTaskReviewClientService.ts': { aiTaskReviewClientService: {} },
    'src/data/locationDialogueClientService.ts': { resolveLocationDialogue: async () => assert.fail('unexpected location dialogue') },
    'src/data/confirmedPinEventClient.ts': { confirmSavedPin() {},
      readConfirmedPinState: async () => ({ ok: true, podatak: { state: 'SETTLED' } }) },
    'src/data/intakeReviewReturn.ts': { retireIntakeReviewReturn() {} },
    'src/data/serverReceipt.ts': { uuid: () => true },
    'src/data/aiCorrectionIntent.ts': { takeAiCorrection: () => null },
    'src/hooks/useOwnedEditor.ts': { useOwnedEditor: useEditor },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => 'request-id' },
    'src/ui/v2/IntakePresentation.tsx': { IntakePresentation: host('IntakePresentation'), IntakeUnavailable: host('IntakeUnavailable') },
    'src/features/ai/intake/aiDownLine.ts': { SEND_UNCONFIRMED_CODE: 'UNKNOWN', conversationErrorLine: () => null },
    'src/features/ai/intake/intakeReviewReadiness.ts': { taskReadyToPrepare: () => false, taskReviewReady: () => false,
      taskReadinessKey: () => '', taskReviewPreparationMessage: () => null },
    'src/features/voice/useHoldToTalk.ts': { useHoldToTalk: () => voice },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => confirm },
    'src/ui/system/outcomeCopy.ts': { UNCERTAIN_ABOUT: { message: { title: 'Unknown' } } },
    'src/ui/media/useTaskPhotoUploads.ts': { useTaskPhotoUploads: conversationId => ({
      loaded: !!conversationId && photoLoaded, busy: false, readError: !!conversationId && photoReadError,
      working: null, unconfirmed: false, continueReason: null, canContinue: () => true,
      pick: async source => { picks.push(source); },
    }) },
  });
  h.stubs['react-native'] = { ...h.native, AppState: app };
  const Route = h.load('src/app/(app)/nova.tsx').default;
  let tree;
  const shell = () => tree.root.findByType('IntakePresentation');
  return { picks, shell, get openCalls() { return openCalls; }, get loadCalls() { return loadCalls; },
    get appSubscriptions() { return appListeners.size; },
    async appState(state) { app.currentState = state; await RTR.act(async () => { for (const listener of appListeners) listener(state); }); },
    async mount() { await RTR.act(async () => { tree = RTR.create(React.createElement(Route)); }); },
    async loaded() { photoLoaded = true; await RTR.act(async () => tree.update(React.createElement(Route))); },
    async readFailure() { photoReadError = true; await RTR.act(async () => tree.update(React.createElement(Route))); },
    async close() { await RTR.act(async () => tree.unmount()); },
  };
}

test('Need screen uses one foreground owner for location cancellation and action availability', async () => {
  const h = mountedIntake();
  try {
    await h.mount();
    assert.equal(h.appSubscriptions, 1);
    assert.equal(h.shell().props.photosDisabled, false);
    await h.appState('background');
    assert.equal(h.shell().props.photosDisabled, true);
    await h.appState('active');
    assert.equal(h.shell().props.photosDisabled, false);
    assert.equal(h.appSubscriptions, 1);
  } finally { await h.close(); }
  assert.equal(h.appSubscriptions, 0);
});

test('photo source opens the conversation once, waits for photo readback, then picks once', async () => {
  const h = mountedIntake();
  try {
    await h.mount();
    assert.equal(h.shell().props.photosDisabled, false);
    await RTR.act(async () => { h.shell().props.onPhotoSource('CAMERA'); });
    assert.equal(h.openCalls, 1);
    assert.equal(h.loadCalls, 1);
    assert.deepEqual(h.picks, []);
    assert.equal(h.shell().props.photosDisabled, true);
    await h.loaded();
    assert.deepEqual(h.picks, ['CAMERA']);
    await RTR.act(async () => {});
    assert.deepEqual(h.picks, ['CAMERA']);
    assert.equal(h.shell().props.photosDisabled, false);
  } finally { await h.close(); }
});

test('failed photo read retires the chosen source without opening the picker', async () => {
  const h = mountedIntake();
  try {
    await h.mount();
    await RTR.act(async () => { h.shell().props.onPhotoSource('LIBRARY'); });
    await h.readFailure();
    assert.deepEqual(h.picks, []);
    assert.equal(h.shell().props.photosDisabled, false);
  } finally { await h.close(); }
});
