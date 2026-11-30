'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

test('voice transcript moves from listening notice to one pending conversation bubble while finalizing', async () => {
  const h = createHarness();
  h.native.AccessibilityInfo = {
    isScreenReaderEnabled: async () => false,
    addEventListener: () => ({ remove() {} }),
  };
  h.stubs['react-native-reanimated'] = {
    __esModule: true,
    default: { Text: 'AnimatedText', View: 'AnimatedView' },
    FadeIn: { duration: () => ({}) },
  };
  h.stubs['phosphor-react-native'] = {
    HourglassMedium: 'HourglassMedium', Microphone: 'Microphone', StopCircle: 'StopCircle',
  };
  h.stubs['src/features/voice/holdToTalk.ts'] = {
    VOICE_ERROR_COPY: {}, voiceErrorCopy: () => 'Greška u govoru',
  };
  h.stubs['src/lib/idempotencija.ts'] = { noviUuidZahtevId: () => 'request-id' };
  h.stubs['src/ui/system/PermissionRecovery.tsx'] = { PermissionRecovery: 'PermissionRecovery' };
  h.stubs['src/ui/system/haptics.ts'] = { tick() {} };
  h.stubs['src/ui/system/motion.ts'] = { useReducedMotion: () => true };
  h.stubs['src/ui/system/tokens.ts'] = {
    sys: { color: { green: '#123', ink: '#123', muted: '#456', danger: '#f00', wash: '#fff', lineStrong: '#ddd',
      artRole: { ai: { soft: '#eee', front: '#123' } } },
      conversation: { userSoft: '#eee', userSoftEdge: '#ddd' }, type: { body: { lineHeight: 24 } },
      radius: { pill: 100 }, motion: {} },
  };
  const { VoiceNotice } = h.load('src/ui/aiFirst/VoiceComposer.tsx');
  const state = { phase: 'LISTENING', finalText: 'Potreban mi je čas', interimText: 'francuskog', audioLevel: null, error: null, fallbackText: null };
  const voice = { state, controller: { cancel() {} }, disabled: false, onKeepText: () => false };
  const tree = await mount(VoiceNotice, voice);
  try {
    assert.equal(nodes(tree, n => n.props.testID === 'voice-live-transcript').length, 1,
      'while listening, the transcript is visible above the microphone');
    await RTR.act(async () => tree.update(React.createElement(VoiceNotice, {
      ...voice, state: { ...state, phase: 'FINALIZING' },
    })));
    assert.equal(nodes(tree, n => n.props.testID === 'voice-live-transcript').length, 0,
      'while finalizing, the conversation thread is the sole transcript owner');
    assert.ok(JSON.stringify(tree.toJSON()).includes('Šaljemo poruku…'),
      'the microphone still reports progress');
  } finally {
    await unmount(tree);
  }
});
