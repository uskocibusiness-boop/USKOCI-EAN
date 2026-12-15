'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount, nodes, target, press } = require('./ux-component-harness.cjs');

async function fixture(screenReader) {
  const previous = process.env.EXPO_PUBLIC_GROUP_MEDIA; process.env.EXPO_PUBLIC_GROUP_MEDIA = '1';
  const selection = deferred(), listeners = new Set();
  const calls = [], input = { account: { accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', accountRevision: 1 },
    groupId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', writable: true, current: () => true, sent() {} };
  const item = { ref: { kind: 'VOICE', clientRequestId: 'request', groupId: input.groupId },
    upload: { state: 'READY', media: { kind: 'VOICE', assetId: 'voice-asset', durationMs: 4000 } } };
  const state = { phase: 'idle', loaded: true, items: [item], error: null, elapsedMs: 0 };
  const playbackState = { assetId: 'voice-asset', status: 'error', positionMs: 0, durationMs: 4000,
    error: { message: 'Snimak trenutno nije dostupan. Pokušajte ponovo.' } };
  class Controller {
    subscribe = () => () => {}; snapshot = () => state; refresh = async () => {};
    upload = async (kind, bytes, type, autoSend) => { calls.push([kind, [...new Uint8Array(bytes)], type, autoSend]); new Uint8Array(bytes).fill(0); };
    dispose = async () => {}; cancelRecording = async () => {};
    send = async value => { calls.push(['send', value]); }; cancel = async value => { calls.push(['cancel', value]); };
  }
  const h = createHarness({
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'src/features/media/nativePhotoPicker.ts': { pickPreparedPhoto: async (source, current) => {
      const photo = await selection.promise;
      return current() ? photo : null;
    }, photoSelectionMessage: () => 'Fotografija nije pripremljena.' },
    'src/data/groupMediaService.ts': { groupMediaService: {} },
    'src/ui/groups/GroupMediaController.ts': { GroupMediaController: Controller, emptyGroupMediaState: state },
    'src/features/voiceMessages/nativeAudioAdapters.ts': { createNativeVoiceRecorder: () => ({}), createNativeVoicePlayer: () => ({}) },
    'src/features/voiceMessages/nativeVoiceFiles.ts': { nativeVoiceFiles: {} },
    'src/features/voiceMessages/audioArbiter.ts': { sharedAudioArbiter: {} },
    'src/features/voiceMessages/voiceMessagePlayback.ts': { createVoiceMessagePlayback: () => ({
      subscribe: () => () => {}, getSnapshot: () => playbackState,
      toggle: async value => { calls.push(['play', value]); }, dispose: async () => {} }) },
  });
  h.native.AccessibilityInfo = { isScreenReaderEnabled: async () => screenReader, addEventListener: () => ({ remove() {} }) };
  h.native.AppState = { currentState: 'active', addEventListener: (_name, fn) => {
    listeners.add(fn); return { remove: () => listeners.delete(fn) };
  } };
  for (const [path, name] of [['src/ui/media/AuthorizedPhoto.tsx', 'AuthorizedPhoto'],
    ['src/ui/media/PhotoViewer.tsx', 'PhotoViewer'], ['src/ui/media/PhotoAttachSheet.tsx', 'PhotoAttachSheet']]) {
    h.stubs[path] = { [name]: h.host(name) };
  }
  h.stubs['src/ui/media/AgreementVoiceControls.tsx'] = { AgreementVoiceMic: h.host('AgreementVoiceMic'), voiceTime: () => '0:04' };
  h.stubs['src/ui/messages/MessageBubbles.tsx'] = { PhotoBubble: h.host('PhotoBubble'), VoiceBubble: h.host('VoiceBubble') };
  const C = h.load('src/ui/groups/GroupMediaUI.tsx').GroupMediaEnabled;
  const props = () => ({ input, children: slots => React.createElement(React.Fragment, null,
    React.createElement('RecoverySlot', null, slots.recovery), React.createElement('ComposerSlot', null, slots.composer)) });
  const tree = await mount(C, props());
  return { tree, calls, input, item, selection,
    async pick(source) {
      await press(target(tree, 'Dodajte fotografiju grupi'));
      await RTR.act(async () => tree.root.findByType('PhotoAttachSheet').props.onPick(source));
    },
    activity: value => RTR.act(async () => {
      h.native.AppState.currentState = value;
      for (const listener of [...listeners]) listener(value);
    }),
    update: async () => RTR.act(async () => tree.update(React.createElement(C, props()))),
    async dispose() { await unmount(tree); if (previous === undefined) delete process.env.EXPO_PUBLIC_GROUP_MEDIA; else process.env.EXPO_PUBLIC_GROUP_MEDIA = previous; } };
}

test('a saved group recording exposes playback failure, retry and its exact send action', async () => {
  const f = await fixture(false);
  try {
    assert.equal(f.tree.root.findByType('RecoverySlot').findAll(n => n.type === 'V2Action' && n.props.accessibilityLabel === 'Pošaljite snimak').length, 1);
    assert.equal(f.tree.root.findByType('ComposerSlot').findAll(n => n.type === 'V2Action').length, 0,
      'prepared attachment actions do not occupy the fixed keyboard composer');
    assert.equal(nodes(f.tree, n => n.type === 'T' && n.props.accessibilityLiveRegion === 'polite' &&
      React.Children.toArray(n.props.children).includes('Snimak trenutno nije dostupan. Pokušajte ponovo.')).length, 1);
    await press(target(f.tree, 'Preslušajte snimak'));
    assert.equal(f.calls[0][0], 'play');
    assert.equal(f.calls[0][1].groupId, f.input.groupId);
    await press(target(f.tree, 'Pošaljite snimak'));
    assert.deepEqual(f.calls[1], ['send', f.item]);
    f.input.writable = false; await f.update();
    assert.equal(nodes(f.tree, n => n.props.accessibilityLabel === 'Pošaljite snimak').length, 0);
    await press(target(f.tree, 'Uklonite'));
    assert.deepEqual(f.calls[2], ['cancel', f.item], 'revoked write access keeps owned pending-media cleanup available');
  } finally { await f.dispose(); }
});

test('screen reader review is truthful and cannot be switched to automatic sending', async () => {
  const f = await fixture(true);
  try {
    const choice = target(f.tree, 'Preslušajte snimak pre slanja');
    assert.equal(choice.props.accessibilityState.checked, true);
    assert.equal(choice.props.accessibilityState.disabled, true);
    assert.equal(choice.props.disabled, true);
    const mic = nodes(f.tree, n => n.type === 'AgreementVoiceMic')[0];
    assert.equal(f.tree.root.findByType('ComposerSlot').findAll(n => n.type === 'AgreementVoiceMic').length, 1);
    assert.equal(mic.props.voice.review, true);
    assert.equal(mic.props.voice.screenReader, true);
    assert.deepEqual(f.calls, []);
  } finally { await f.dispose(); }
});

test('group photo waits for the same conversation after the system picker suspends the app', async () => {
  for (const source of ['CAMERA', 'LIBRARY']) {
    const f = await fixture(false), group = f.input.groupId;
    const bytes = new Uint8Array([1, 2, 3]);
    try {
      await f.pick(source);
      await f.activity('background');
      f.input.groupId = null; f.input.writable = false; await f.update();
      if (source === 'LIBRARY') await f.activity('active');
      await RTR.act(async () => f.selection.resolve({ bytes: bytes.buffer, contentType: 'image/jpeg' }));
      assert.deepEqual(f.calls, [], 'no dispatch before the same group is authorized');
      if (source === 'CAMERA') await f.activity('active');
      f.input.groupId = group; await f.update();
      assert.deepEqual(f.calls, [], 'the conversation has not finished loading');
      f.input.writable = true; await f.update(); await f.update();
      assert.deepEqual(f.calls, [['PHOTO', [1, 2, 3], 'image/jpeg', undefined]], 'prepare once, no automatic send');
      assert.deepEqual([...bytes], [0, 0, 0]);
    } finally { await f.dispose(); }
  }
});

test('a picked group image cannot be transferred to another owner or conversation on resume', async () => {
  for (const change of ['account', 'group', 'blur']) {
    const f = await fixture(false), bytes = new Uint8Array([7]);
    try {
      await f.pick('LIBRARY'); await f.activity('background');
      await RTR.act(async () => f.selection.resolve({ bytes: bytes.buffer, contentType: 'image/jpeg' }));
      if (change === 'account') f.input.account = { ...f.input.account, accountRevision: 2 };
      if (change === 'group') f.input.groupId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
      if (change !== 'blur') { await f.update(); await f.activity('active'); }
      assert.deepEqual(f.calls, []);
    } finally { await f.dispose(); }
    assert.equal(bytes[0], 0, 'the abandoned selection is erased');
  }
});
