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
    // FA-076: a capture that ends in review is not being sent; the line says it is being prepared for review.
    await RTR.act(async () => tree.update(React.createElement(VoiceNotice, {
      ...voice, state: { ...state, phase: 'FINALIZING', session: { mode: 'accessible' } },
    })));
    const json = JSON.stringify(tree.toJSON());
    assert.ok(json.includes('Pripremamo tekst za pregled…'), 'review mode says what is happening');
    assert.ok(!json.includes('Šaljemo poruku…'), 'and never claims a send before the explicit one');
  } finally {
    await unmount(tree);
  }
});

test('WI-40 microphone label follows a tap-started capture at once (display state, not a ref read during render)', async () => {
  const h = createHarness();
  h.native.AccessibilityInfo = { isScreenReaderEnabled: async () => false, addEventListener: () => ({ remove() {} }) };
  h.stubs['react-native-reanimated'] = { __esModule: true, default: { Text: 'AnimatedText', View: 'AnimatedView' }, FadeIn: { duration: () => ({}) } };
  h.stubs['phosphor-react-native'] = { HourglassMedium: 'HourglassMedium', Microphone: 'Microphone', StopCircle: 'StopCircle' };
  h.stubs['src/features/voice/holdToTalk.ts'] = { VOICE_ERROR_COPY: {}, voiceErrorCopy: () => 'Greška u govoru' };
  h.stubs['src/lib/idempotencija.ts'] = { noviUuidZahtevId: () => 'request-id' };
  h.stubs['src/ui/system/PermissionRecovery.tsx'] = { PermissionRecovery: 'PermissionRecovery' };
  h.stubs['src/ui/system/haptics.ts'] = { tick() {} };
  h.stubs['src/ui/system/motion.ts'] = { useReducedMotion: () => true };
  h.stubs['src/ui/system/tokens.ts'] = { sys: { color: { green: '#123', ink: '#123', muted: '#456', danger: '#f00', wash: '#fff', lineStrong: '#ddd', onGreen: '#fff',
    artRole: { ai: { soft: '#eee', front: '#123' } } }, conversation: { userSoft: '#eee', userSoftEdge: '#ddd' }, type: { body: { lineHeight: 24 } },
    radius: { pill: 100 }, motion: { arrive: { duration: 100 } } } };
  const anim = () => ({ start() {}, stop() {} });
  h.native.Animated = { View: 'AnimatedView', Value: class { setValue() {} interpolate() { return 0; } }, loop: anim, sequence: anim, timing: anim };
  h.native.Easing = { inOut: v => v, ease: 0 };
  h.native.ActivityIndicator = 'ActivityIndicator';
  h.native.Pressable = 'Pressable';
  const { VoiceComposer } = h.load('src/ui/aiFirst/VoiceComposer.tsx');
  const calls = [];
  const controller = { begin: id => { calls.push(['begin', id]); return true; }, release: id => { calls.push(['release', id]); }, cancel() {} };
  const idle = { phase: 'IDLE', finalText: '', interimText: '', audioLevel: null, error: null, fallbackText: null, session: null };
  const props = state => ({ state, controller, disabled: false, onKeepText: () => false });
  const tree = await mount(VoiceComposer, props(idle));
  const mic = () => nodes(tree, n => n.props.testID === 'voice-mic')[0];
  try {
    await RTR.act(async () => mic().props.onResponderGrant({ nativeEvent: { pageX: 0, pageY: 0 } }));
    assert.deepEqual(calls[0], ['begin', 'request-id']);
    const listening = { ...idle, phase: 'LISTENING', session: { mode: 'hold' } };
    await RTR.act(async () => tree.update(React.createElement(VoiceComposer, props(listening))));
    assert.equal(mic().props.accessibilityLabel, 'Slušamo — pustite da pošaljete', 'a press that is still down is a hold');
    await RTR.act(async () => mic().props.onResponderRelease());
    assert.equal(mic().props.accessibilityLabel, 'Zaustavite i pošaljite', 'a short tap latches: the label says the next tap sends, without waiting for another render');
    assert.equal(calls.length, 1, 'the tap itself sends nothing');
    await RTR.act(async () => mic().props.onResponderGrant({ nativeEvent: { pageX: 0, pageY: 0 } }));
    await RTR.act(async () => mic().props.onResponderRelease());
    assert.deepEqual(calls[1], ['release', 'request-id'], 'the second tap stops and sends');
    await RTR.act(async () => tree.update(React.createElement(VoiceComposer, props(idle))));
    assert.equal(mic().props.accessibilityLabel, 'Dodirnite ili držite da govorite');
  } finally { await unmount(tree); }
});

test('FA-076: the conversation shows no pending sent bubble for speech that ends in review', () => {
  const src = require('node:fs').readFileSync(require('node:path').join(__dirname, '..', 'src/ui/aiFirst/AiConversationShell.tsx'), 'utf8');
  assert.match(src, /const finalizingSpeech = p\.voice\?\.state\.phase === 'FINALIZING' && p\.voice\.state\.session\?\.mode !== 'accessible'/);
});
