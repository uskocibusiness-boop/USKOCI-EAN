'use strict';
// Real React shell + stream/arrival hooks. Native hosts and the frame clock are
// bounded substitutes; this proves renderer behavior, not a device screenshot.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const { execFileSync } = require('node:child_process');
const ts = require('typescript');
const React = require('react');
const { act, create } = require('react-test-renderer');
globalThis.IS_REACT_ACT_ENVIRONMENT = true;
const ROOT = path.resolve(__dirname, '..');
const PREIMAGE = process.env.USKOCI_STREAM_PREIMAGE;
const SHELL = 'src/ui/aiFirst/AiConversationShell.tsx';
const HELPER = 'src/ui/aiFirst/useStreamDisplay.ts';

function harness({ withoutSegmenter = false, reduced = false, strict = false } = {}) {
  let tree, props, sequence = 0;
  const frames = new Map(), announcements = [], subscriptions = new Set();
  const request = fn => { const id = ++sequence; frames.set(id, fn); return id; };
  const cancel = id => frames.delete(id);
  const addListener = (_event, fn) => { subscriptions.add(fn); return { remove: () => subscriptions.delete(fn) }; };
  const nativeAnimation = () => ({ start() {}, stop() {} });
  const enter = { duration() { return this; }, easing() { return this; }, withInitialValues() { return this; } };
  const overrides = {
    react: React, 'react/jsx-runtime': require('react/jsx-runtime'),
    'react-native': {
      View: 'View', ScrollView: 'ScrollView', TextInput: 'TextInput', KeyboardAvoidingView: 'KeyboardAvoidingView',
      Platform: { OS: 'android' }, StyleSheet: { create: value => value }, useWindowDimensions: () => ({ height: 800, width: 360 }),
      Keyboard: { addListener, dismiss() {} }, AppState: { currentState: 'active', addEventListener: addListener },
      AccessibilityInfo: { announceForAccessibility: text => announcements.push(text) },
      Easing: { inOut: value => value, quad: value => value },
      Animated: { View: 'AnimatedView', timing: nativeAnimation, sequence: nativeAnimation, delay: nativeAnimation, loop: nativeAnimation,
        Value: class { setValue() {} stopAnimation() {} interpolate() { return 0; } } },
    },
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'react-native-reanimated': { __esModule: true, default: { View: 'AnimatedView' }, FadeIn: enter, FadeInDown: enter, Easing: { bezier: () => ({}) } },
    'src/ui/interFont.ts': { withInter: value => value },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ ask() {}, sheet: null }) },
    'src/ui/system/motion.ts': { useReducedMotion: () => reduced },
    'src/ui/system/textScale.ts': { useLayoutClass: () => ({ stacked: false }), useTextScale: () => 1.3 },
    'src/ui/system/layout.ts': { layout: {} },
    'src/ui/system/tokens.ts': { sys: { color: { artRole: { ai: {} } }, space: {}, radius: {}, conversation: {},
      type: { body: { lineHeight: 24 } }, touch: { min: 48 }, elevation: {},
      motion: { enter: 150, easeOut: [0, 0, 1, 1], loop: { typing: 400 }, categories: { content: { reveal: { translateY: 4 } } } } } },
    'src/features/voice/useHoldToTalk.ts': { VOICE_PROCESSING_NOTICE: 'Privatnost govora' },
    'src/ui/aiFirst/VoiceComposer.tsx': { HOLD_HINT: '', useVoiceScreenReader: () => false, VoiceComposer: 'VoiceComposer', VoiceNotice: 'VoiceNotice' },
  };
  const widgets = {
    'src/ui/Text.tsx': ['T'], 'src/ui/Press.tsx': ['Press'],
    'src/ui/system/ScreenChrome.tsx': ['ChromeIconButton', 'ScreenChrome'],
    'src/ui/system/FactArt.tsx': ['FactArt'], 'src/ui/system/Glyph.tsx': ['Glyph'],
    'src/ui/system/ListRow.tsx': ['ListRow'], 'src/ui/system/Section.tsx': ['Section'], 'src/ui/system/Surface.tsx': ['Surface'],
    'src/ui/aiFirst/AiAssistantArt.tsx': ['AiAssistantArt', 'AiAssistantWelcome'],
  };
  for (const [name, names] of Object.entries(widgets)) overrides[name] = Object.fromEntries(names.map(key => [key, key]));
  const cache = new Map();
  function load(name) {
    if (Object.hasOwn(overrides, name)) return overrides[name];
    const file = ['', '.ts', '.tsx'].map(ext => path.resolve(ROOT, name + ext)).find(full => fs.existsSync(full) && fs.statSync(full).isFile());
    if (!file) throw Error('UNEXPECTED_IMPORT: ' + name);
    name = path.relative(ROOT, file).replace(/\\/g, '/');
    if (Object.hasOwn(overrides, name)) return overrides[name];
    if (cache.has(name)) return cache.get(name).exports;
    const source = PREIMAGE && name === SHELL ? execFileSync('git', ['show', `${PREIMAGE}:${name}`], { cwd: ROOT, encoding: 'utf8' }) : fs.readFileSync(file, 'utf8');
    const js = ts.transpileModule(source, { fileName: file, compilerOptions: { target: ts.ScriptTarget.ES2022,
      module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, esModuleInterop: true } }).outputText;
    const mod = { exports: {} }; cache.set(name, mod);
    new Function('module', 'exports', 'require', 'Intl', 'requestAnimationFrame', 'cancelAnimationFrame', js)(mod, mod.exports,
      id => load(id.startsWith('.') ? path.relative(ROOT, path.resolve(path.dirname(file), id)).replace(/\\/g, '/') : id),
      withoutSegmenter ? {} : Intl, request, cancel);
    return mod.exports;
  }
  const Shell = load(SHELL).AiConversationShell;
  const element = () => strict ? React.createElement(React.StrictMode, null, React.createElement(Shell, props)) : React.createElement(Shell, props);
  return {
    frames, announcements, load,
    get tree() { return tree; },
    async mount(initial = {}) {
      props = { conversationKey: 'account:a:conversation:1', title: 'Razgovor', card: () => null, messages: [], welcome: 'Dobar dan', welcomeDetail: '',
        value: '', canEdit: true, canSend: false, pending: false, busy: false, onChange() {}, onSend() {}, onBack() {}, ...initial };
      await act(async () => { tree = create(element()); });
    },
    async update(change) { props = { ...props, ...change }; await act(async () => tree.update(element())); },
    async motion(value) { reduced = value; await this.update({}); },
    async frame() { const batch = [...frames.values()]; frames.clear(); await act(async () => batch.forEach(fn => fn(16))); },
    /** Runs paced-reveal frames until the reveal has caught up and stopped asking for frames. */
    async settle() { for (let i = 0; i < 400 && frames.size; i++) await this.frame(); assert.equal(frames.size, 0, 'the reveal loop stops once caught up'); },
    preview() {
      const node = tree.root.findAll(node => node.type === 'View' && node.props.testID === 'ai-stream-preview')[0];
      return node ? node.findAll(node => node.type === 'T' && node.props.selectable)[0].props.children : '';
    },
    async close() { if (tree) await act(async () => tree.unmount()); assert.equal(frames.size, 0, 'no retained animation frame');
      assert.equal(subscriptions.size, 0, 'no retained native listener'); },
  };
}

async function scenario(options, run) { const h = harness(options); try { await h.mount(); await run(h); } finally { await h.close(); } }


// WI-01 (F-003/FA-018): check the relay callbacks by object properties of the one WORKER provider call, not by
// textual adjacency. A harmless reorder passes; a missing callback fails (negative control below).
function workerProviderCallBindsRelay(source){
  const calls=[];
  for(let at=source.indexOf('streamGeminiTask({');at>=0;at=source.indexOf('streamGeminiTask({',at+1)){
    let depth=0,end=-1;
    for(let i=at+'streamGeminiTask('.length;i<source.length;i++){
      if(source[i]==='{')depth++; else if(source[i]==='}'&&--depth===0){end=i;break;}
    }
    if(end>0)calls.push(source.slice(at,end+1));
  }
  const worker=calls.filter(call=>call.includes("purpose:'WORKER'"));
  return worker.length===1&&/[{,\s]onText:relay\.onText\s*[,}]/.test(worker[0])&&/[{,\s]onTextComplete:relay\.onTextComplete\s*[,}]/.test(worker[0]);
}

test('finalizing voice has one pending user bubble in the conversation thread', () => scenario({}, async h => {
  const text = 'Potreban mi je čas francuskog';
  await h.update({ voice: {
    state: { phase: 'FINALIZING', finalText: text, interimText: '', session: null, error: null, fallbackText: null },
    controller: { getSnapshot: () => ({ phase: 'FINALIZING' }) }, disabled: true, onKeepText: () => false,
  } });
  assert.equal(h.tree.root.findAll(node => node.type === 'View' && node.props.accessibilityLabel === `Vi, šalje se: ${text}`).length, 1);
}));

test('first live chunk appears immediately and safe prefixes remain monotone without reveal frames', () => scenario({}, async h => {
  await h.update({ pending: true, busy: true, sentMessage: 'Treba mi pomoć', streamingText: 'Važi' });
  const first = h.preview(); assert.ok(first.length >= 2, 'the first word replaces the dots at once');
  const live = h.tree.root.findByProps({ testID: 'ai-stream-preview' });
  assert.equal(live.findAll(node => node.type === 'AnimatedView' && node.props.entering).length, 0,
    'received text is readable immediately without an opacity entrance');
  await h.frame(); assert.ok(h.preview().startsWith(first), 'a later frame cannot retract visible text');
  assert.equal(h.frames.size, 0, 'no animation frame is requested once everything received is shown');
  const long = 'Važi, pitam samo neophodno. Gde je zadatak?';
  await h.update({ streamingText: long });
  assert.ok(h.preview().startsWith(first));
  assert.equal(h.frames.size, 0, 'a received prefix needs no client reveal frames');
  const extended = h.preview(); assert.equal(extended, 'Važi, pitam samo neophodno. Gde je zadatak');
  for (const streamingText of ['Va', 'Drugi odgovor koji zamenjuje prethodni.']) {
    await h.update({ streamingText }); await h.settle(); assert.equal(h.preview(), extended, 'same attempt cannot overwrite its preview');
  }
  assert.deepEqual(h.announcements, [], 'provider fragments are never final accessibility announcements');
}));

for (const role of ['MENI TREBA', 'JA MOGU']) test(`${role} relay shows a numeric answer in the mounted conversation before canonical readback`, () => scenario({}, async h => {
  const { createProvisionalTextRelay } = h.load('supabase/functions/_shared/assistantMessageStream.ts');
  const parts = [];
  const relay = createProvisionalTextRelay({ enabled: true, current: () => true,
    recordFirstText() {}, emit: text => parts.push(text) });
  await h.update({ pending: true, busy: true, sentMessage: role === 'MENI TREBA' ? 'U 15 časova' : 'Mogu u 15 časova' });
  for (const chunk of ['Termin je u ', '15 ', 'časova. Da li Vam ', 'odgovara?']) {
    relay.onText(chunk);
    await h.update({ streamingText: parts.join('') });
  }
  relay.onTextComplete();
  await h.update({ streamingText: parts.join('') });
  assert.match(h.preview(), /15 časova/);
  assert.deepEqual(h.announcements, [], 'preview has no confirmation announcement');
  const final = 'Termin u 15 časova je zabeležen u predlogu.';
  await h.update({ messages: [{ id: 'u1', fromAi: false, body: 'U 15 časova' }, { id: 'a1', fromAi: true, body: final }],
    pending: false, busy: false, sentMessage: null });
  assert.equal(h.preview(), '');
  assert.equal(h.tree.root.findAll(node => node.type === 'T' && node.props.selectable && node.props.children === final).length, 1);
  assert.deepEqual(h.announcements, [`USKOČI: ${final}`]);
}));

test('conversation and sent-message changes clear earlier-reading controls in the committed view', () => scenario({}, async h => {
  const thread = () => h.tree.root.findByProps({ testID: 'ai-conversation-thread' });
  const latest = () => h.tree.root.findAll(node => node.props.testID === 'ai-latest-region');
  await h.update({ messages: [{ id: 'a1', fromAi: true, body: 'Pitanje' }] });
  await act(async () => {
    thread().props.onLayout({ nativeEvent: { layout: { height: 300 } } });
    thread().props.onContentSizeChange(0, 1000);
    thread().props.onAccessibilityAction({ nativeEvent: { actionName: 'scrollForward' } });
  });
  assert.equal(latest().length, 1);
  await h.update({ conversationKey: 'account:b:conversation:2' });
  assert.equal(latest().length, 0, 'new conversation does not inherit the previous reading position');
  await act(async () => thread().props.onAccessibilityAction({ nativeEvent: { actionName: 'scrollForward' } }));
  assert.equal(latest().length, 1);
  await h.update({ sentMessage: 'Nova poruka' });
  assert.equal(latest().length, 0, 'a sent message brings the thread back to its latest item');
}));

test('microphone hint and tap preference clear across capture and conversation changes', () => scenario({}, async h => {
  const voice = phase => ({ state: { phase, session: null, finalText: '', interimText: '', error: null, fallbackText: null },
    controller: { getSnapshot: () => ({ phase }) }, disabled: false, onKeepText: () => false });
  const composer = () => h.tree.root.findByType('VoiceComposer');
  const notice = () => h.tree.root.findByType('VoiceNotice');
  await h.update({ voice: voice('IDLE') });
  await act(async () => composer().props.onTooShort());
  assert.ok(notice().props.hintAction);
  await act(async () => notice().props.hintAction.onPress());
  assert.equal(composer().props.tapToTalk, true);
  await h.update({ conversationKey: 'account:b:conversation:2' });
  assert.equal(composer().props.tapToTalk, false);
  assert.equal(notice().props.hint, null);
  await act(async () => composer().props.onTooShort());
  await h.update({ voice: voice('RECORDING') });
  await h.update({ voice: voice('IDLE') });
  assert.equal(notice().props.hint, null, 'capture clears the stale short-speech advice');
}));

test('reviewed speech remains in the composer until sending or closing clears its review notice', () => scenario({}, async h => {
  const session = { mode: 'accessible' };
  const voice = phase => ({ state: { phase, session, finalText: '', interimText: '', error: null, fallbackText: null },
    controller: { getSnapshot: () => ({ phase }) }, disabled: false, onKeepText: () => false });
  const review = () => h.tree.root.findAll(node => node.props.testID === 'ai-transcript-review');
  await h.update({ voice: voice('RECORDING') });
  await h.update({ voice: voice('IDLE'), value: 'Prepoznate reči' });
  assert.equal(review().length, 1);
  assert.equal(h.tree.root.findByType('TextInput').props.value, 'Prepoznate reči');
  await h.update({ pending: true });
  assert.equal(review().length, 0);
  await h.update({ pending: false });
  assert.equal(review().length, 0, 'completed send cannot revive an old transcript notice');
}));

test('a canonical user/history refresh with the same assistant ID does not reset the current preview', () => scenario({}, async h => {
  const assistant = { id: 'a0', fromAi: true, body: 'Kada Vam odgovara?' };
  await h.update({ messages: [assistant] });
  await h.update({ pending: true, sentMessage: 'Sutra', streamingText: 'Sutra je izabrani termin.' }); const visible = h.preview();
  await h.update({ messages: [{ ...assistant }, { id: 'u1', fromAi: false, body: 'Sutra' }], sentMessage: null });
  assert.equal(h.preview(), visible);
  await h.update({ streamingText: 'Sutra je izabrani termin. Gde je zadatak?' }); assert.ok(h.preview().startsWith(visible));
  assert.deepEqual(h.announcements, []);
}));

test('an initial split surrogate, combining mark and emoji sequence never appear half drawn', () => scenario({}, async h => {
  await h.update({ pending: true, sentMessage: 'Ćao', streamingText: '\ud83d' }); assert.equal(h.preview(), '');
  const reply = '🧑🏽‍🚀 c\u030c 👨‍👩‍👧‍👦 🇷🇸 1️⃣ Дoбар дан.';
  const boundaries = new Set([...new Intl.Segmenter('sr', { granularity: 'grapheme' }).segment(reply)].map(part => part.index));
  let previous = '';
  for (let end = 1; end <= reply.length; end++) {
    await h.update({ streamingText: reply.slice(0, end) });
    const shown = h.preview();
    assert.ok(shown.startsWith(previous), 'append only throughout UTF-16 splits');
    assert.ok(boundaries.has(shown.length), 'display ends at a complete grapheme in the eventual text');
    previous = shown;
  }
}));

test('conversation replacement clears preview ownership in its first committed render', () => scenario({}, async h => {
  await h.update({ pending: true, sentMessage: 'Ista poruka', streamingText: 'Stari odgovor korisniku.' });
  const old = h.preview(); assert.ok(old);
  await h.update({ conversationKey: 'account:b:conversation:2', streamingText: 'Novi odgovor.' });
  assert.ok('Novi odgovor'.startsWith(h.preview()) && h.preview(), 'the new reveal starts in the first render');
  assert.ok(!h.preview().includes(old)); await h.settle(); assert.equal(h.preview(), 'Novi odgovor');
}));

test('explicit clear and back-to-back new drafts each reset a stream without remounting', () => scenario({}, async h => {
  await h.update({ pending: true, sentMessage: 'Prva poruka', streamingText: 'Prvi odgovor.' });
  await h.update({ streamingText: '' }); assert.equal(h.preview(), '');
  await h.update({ streamingText: 'Ponovo isti zahtev.' }); assert.equal(h.preview(), 'Ponovo isti zahtev', 'a cleared stream shows the safe received prefix immediately');
  await h.settle(); assert.equal(h.preview(), 'Ponovo isti zahtev');
  await h.update({ sentMessage: 'Druga poruka', streamingText: 'Drugi odgovor.' }); assert.equal(h.preview(), 'Drugi odgovor');
  await h.settle(); assert.equal(h.preview(), 'Drugi odgovor');
}));

test('a new pending turn with the same user text is distinct from its completed predecessor', () => scenario({}, async h => {
  await h.update({ pending: true, sentMessage: 'Da', streamingText: 'Prvi odgovor.' });
  const messages = [{ id: 'u1', fromAi: false, body: 'Da' }, { id: 'a1', fromAi: true, body: 'Potvrđen prvi odgovor.' }];
  await h.update({ messages, pending: false, sentMessage: null }); assert.equal(h.preview(), '');
  await h.update({ pending: true, sentMessage: 'Da', streamingText: 'Drugi odgovor.' }); assert.equal(h.preview(), 'Drugi odgovor');
  await h.settle(); assert.equal(h.preview(), 'Drugi odgovor');
}));

test('canonical readback replaces even a longer contradictory preview and announces exactly once', () => scenario({ strict: true }, async h => {
  const initial = [{ id: 'a0', fromAi: true, body: 'Ranija poruka.' }];
  await h.update({ messages: initial }); assert.deepEqual(h.announcements, [], 'loaded history is silent');
  await h.update({ pending: true, busy: true, sentMessage: 'To je to', streamingText: 'Sačuvano je sve i zadatak je objavljen.' });
  assert.ok(h.preview());
  const [previewNode] = h.tree.root.findAll(node => node.type === 'View' && node.props.testID === 'ai-stream-preview');
  assert.equal(previewNode.props.accessibilityLiveRegion, 'none');
  assert.match(previewNode.props.accessibilityLabel, /^USKOČI:/);
  assert.equal(previewNode.findAll(node => node.type === 'T' && node.props.children === 'Odgovor u pripremi').length, 0);
  const final = 'Pregled još nije spreman.';
  const messages = [...initial, { id: 'u1', fromAi: false, body: 'To je to' }, { id: 'a1', fromAi: true, body: final }];
  // The read can land before the route has cleared its stream; canonical rows win immediately.
  await h.update({ messages, pending: false, busy: false, sentMessage: null });
  assert.equal(h.preview(), '');
  assert.equal(h.tree.root.findAll(node => node.type === 'T' && node.props.selectable && node.props.children === final).length, 1);
  assert.deepEqual(h.announcements, [`USKOČI: ${final}`]);
  await h.update({ streamingText: 'Sačuvano je sve i zadatak je objavljen. Naknadni delta.' });
  await h.frame(); assert.equal(h.preview(), '');
  await h.update({ streamingText: '', value: 'Nova nacrt poruka' }); assert.deepEqual(h.announcements, [`USKOČI: ${final}`]);
}));

test('loss/abort clears preview without inventing a completed message or announcement', () => scenario({}, async h => {
  await h.update({ pending: true, busy: true, sentMessage: 'Sutra', streamingText: 'Razumem Vaš termin.' }); assert.ok(h.preview());
  await h.update({ busy: false, streamingText: '' }); await h.frame(); assert.equal(h.preview(), '');
  assert.deepEqual(h.announcements, []);
  assert.equal(h.tree.root.findAll(node => node.type === 'T' && node.props.selectable && node.props.children === 'Razumem Vaš termin.').length, 0);
}));

test('live reduced-motion changes keep Unicode-safe text immediate without replay or truncation', () => scenario({}, async h => {
  await h.update({ pending: true, sentMessage: 'Sutra', streamingText: 'Važi 🧑🏽‍🚀, sutra.' });
  await h.settle(); const first = h.preview(); assert.equal(first, 'Važi 🧑🏽‍🚀, sutra'); await h.frame(); assert.equal(h.preview(), first);
  await h.motion(true); assert.equal(h.preview(), first); assert.equal(h.frames.size, 0);
  await h.update({ streamingText: 'Važi 🧑🏽‍🚀, sutra. Posle četiri?' }); const next = h.preview(); assert.ok(next.startsWith(first));
  await h.motion(false); assert.equal(h.preview(), next); assert.equal(h.frames.size, 0);
}));

test('send shows the dots at once; safe streamed text and the completed reply occupy one row without pacing', () => scenario({}, async h => {
  const prior = [{ id: 'a0', fromAi: true, body: 'Šta Vam treba?' }];
  await h.update({ messages: prior });
  await h.update({ pending: true, busy: true, sentMessage: 'Selidba' });
  const typing = h.tree.root.findAll(node => node.type === 'View' && node.props.testID === 'ai-typing');
  assert.equal(typing.length, 1, 'the typing row appears in the same render as the sent message');
  assert.equal(typing[0].props.accessibilityLabel, 'USKOČI piše odgovor');
  const final = 'Razumem, selidba sutra ujutru. Koliko ima stvari i da li zgrada ima lift?';
  await h.update({ streamingText: 'Razumem, selidba sutra ' });
  assert.equal(h.preview(), 'Razumem, selidba sutra', 'all safe received words replace the dots without waiting');
  assert.equal(h.tree.root.findAll(node => node.type === 'View' && node.props.testID === 'ai-typing').length, 0);
  const before = h.preview(); assert.ok(final.startsWith(before));
  const messages = [...prior, { id: 'u1', fromAi: false, body: 'Selidba' }, { id: 'a1', fromAi: true, body: final }];
  await h.update({ messages, pending: false, busy: false, sentMessage: null, streamingText: '' });
  assert.equal(h.preview(), '', 'the preview row became the completed row');
  const row = () => h.tree.root.findAll(node => node.type === 'View' && node.props.accessibilityLabel === `USKOČI: ${final}`)[0];
  const text = () => row().findAll(node => node.type === 'T' && node.props.selectable)[0].props.children;
  assert.equal(text(), final, 'canonical text replaces the safe preview in the same row immediately');
  assert.deepEqual(h.announcements, [`USKOČI: ${final}`]);
}));

test('reduced motion shows the completed reply whole in the same row', () => scenario({ reduced: true }, async h => {
  await h.update({ pending: true, busy: true, sentMessage: 'Sutra', streamingText: 'Važi, sutra u deset ' });
  assert.equal(h.preview(), 'Važi, sutra u deset', 'everything received (stable) at once');
  const final = 'Važi, sutra u deset sati. Gde je zadatak?';
  await h.update({ messages: [{ id: 'u1', fromAi: false, body: 'Sutra' }, { id: 'a1', fromAi: true, body: final }], pending: false, busy: false, sentMessage: null });
  assert.equal(h.tree.root.findAll(node => node.type === 'T' && node.props.selectable && node.props.children === final).length, 1);
  assert.equal(h.frames.size, 0);
}));

if (!PREIMAGE) {
  for (const withoutSegmenter of [false, true]) {
    test(`stable Unicode boundary for all code-unit cuts (${withoutSegmenter ? 'Hermes fallback' : 'Intl.Segmenter'})`, () => {
      const { stableStreamPrefix } = harness({ withoutSegmenter }).load(HELPER);
      for (const full of ['Čao c\u030c 🧑🏽‍🚀, порука 🇷🇸 1️⃣ 👨‍👩‍👧‍👦 i kraj.', 'A\r\nB 👩🏾‍❤️‍💋‍👩🏻 end.',
        'Test क्ष क्‍ष 각 👩\u200d🚒 kraj.', 'Negde \u0301tekst i kraj.']) {
        const boundaries = new Set([...new Intl.Segmenter('sr', { granularity: 'grapheme' }).segment(full)].map(part => part.index));
        let previous = '';
        for (let end = 0; end <= full.length; end++) {
          const raw = full.slice(0, end), shown = stableStreamPrefix(raw);
          assert.ok(raw.startsWith(shown)); assert.ok(shown.startsWith(previous)); assert.ok(boundaries.has(shown.length), `${JSON.stringify(shown)} ends inside a grapheme`);
          previous = shown;
        }
        assert.ok(previous.length > 0, 'ordinary Serbian text gets a useful preview');
      }
      assert.ok(!stableStreamPrefix('Pre \ud83d kasnije slovo.').includes('\ud83d'), 'invalid interior surrogate is withheld');
      assert.ok(!stableStreamPrefix('Pre \udc00 kasnije slovo.').includes('\udc00'), 'invalid low surrogate is withheld');
    });
  }
  test('Hermes fallback immediately reveals a complete ordinary first word without exposing a growing grapheme', () => {
    const { stableStreamPrefix } = harness({ withoutSegmenter: true }).load(HELPER);
    for (const word of ['Razumem,', 'Разумем', 'Važi.']) {
      assert.equal(stableStreamPrefix(word + ' '), word);
      for (const suffix of ['👩🏽‍🚀', '\u0301tekst', 'sledeća']) {
        assert.ok(stableStreamPrefix(word + ' ' + suffix).startsWith(word));
      }
    }
    assert.equal(stableStreamPrefix('👩🏽‍🚀'), '');
  });
  test('first complete server word replaces typing dots on Hermes without waiting for another delta', () => scenario({ withoutSegmenter: true }, async h => {
    await h.update({ pending: true, busy: true, sentMessage: 'Treba mi pomoć', streamingText: 'Razumem, ' });
    assert.equal(h.preview(), 'Razumem,');
  }));
  test('shell on a runtime without Segmenter shows stable words then the complete canonical tail', () => scenario({ withoutSegmenter: true, reduced: true }, async h => {
    await h.update({ pending: true, sentMessage: 'Ćao', streamingText: '👩🏽‍🚀' }); assert.equal(h.preview(), '');
    await h.update({ streamingText: '👩🏽‍🚀 Čujemo' }); assert.equal(h.preview(), '👩🏽‍🚀 ');
    await h.update({ streamingText: '👩🏽‍🚀 Čujemo se.' }); assert.equal(h.preview(), '👩🏽‍🚀 Čujemo ');
    const final = '👩🏽‍🚀 Čujemo se.';
    await h.update({ messages: [{ id: 'a1', fromAi: true, body: final }], pending: false, sentMessage: null });
    assert.equal(h.preview(), ''); assert.deepEqual(h.announcements, [`USKOČI: ${final}`]);
  }));
}


test('provider preview text is opt-in, gated, never persisted and replaced by the completed turn', () => {
  const needEdge = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  const workerEdge = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  const clientStream = fs.readFileSync(path.join(ROOT, 'src/data/aiNeedTurnStream.ts'), 'utf8');
  assert.ok(needEdge.includes("import { createAiFirstTextRecorder, measureAiPhase, recordGeminiUsage }"));
  assert.ok(needEdge.includes("const recordFirstText = createAiFirstTextRecorder('NEED', requestStartedAt);"));
  // Older clients (no opt-in header) keep the exact accepted→final event shape.
  assert.ok(needEdge.includes('req.headers.get(AI_PROVISIONAL_STREAM_HEADER) === AI_PROVISIONAL_STREAM_VERSION'));
  const relaySource = fs.readFileSync(path.join(ROOT, 'supabase/functions/_shared/assistantMessageStream.ts'), 'utf8');
  assert.match(relaySource, /const gate = input\.enabled \? createProvisionalTextGate\(\) : null;/);
  assert.match(needEdge, /const relay = createProvisionalTextRelay\(\{\s*enabled: wantsProvisional,/);
  assert.match(needEdge, /execute\(relay\.onText, abort\.signal, relay\.onTextComplete\)/);
  assert.match(needEdge, /emit\(\{ kind: 'text_delta', text, provisional: true \}\)/);
  assert.equal((needEdge.match(/kind: 'text_delta'/g) ?? []).length, 1, 'NEED emits text only through the provisional gate');
  // Persistence uses the guarded assistantMessage, never provisional text.
  assert.ok(needEdge.includes('p_assistant_message: aiTurn.assistantMessage'));
  assert.doesNotMatch(workerEdge, /previewStream/);
  assert.ok(workerEdge.includes('x-uskoci-worker-preview-stream'), 'legacy preflight remains accepted while the old preview flag is ignored');
  assert.ok(workerEdge.includes("const recordFirstText=createAiFirstTextRecorder('WORKER',startedAt);"));
  assert.match(workerEdge, /const relay=createProvisionalTextRelay\(\{\s*enabled:wantsProvisional,/);
  assert.ok(workerProviderCallBindsRelay(workerEdge),'the WORKER provider call binds both relay callbacks');
  assert.equal(workerProviderCallBindsRelay(workerEdge.replace('onTextComplete:relay.onTextComplete,','')),false,'negative control: a missing completion callback fails');
  assert.ok(workerEdge.includes("send('text_delta',{text,provisional:true})"));
  const completed = workerEdge.indexOf("const turn=await measureAiPhase('WORKER_COMPLETE'");
  const verifiedText = workerEdge.indexOf("if(!wantsProvisional)send('text_delta',{text:completionOutput.assistantMessage})");
  assert.ok(completed >= 0 && verifiedText > completed, 'legacy Worker text must follow the successful completion receipt');
  assert.doesNotMatch(clientStream, /x-uskoci-worker-preview-stream/);
  assert.ok(clientStream.includes('[AI_PROVISIONAL_STREAM_HEADER]: AI_PROVISIONAL_STREAM_VERSION'));
});

if (!PREIMAGE) test('a quiet stream shows its last plain word instead of waiting for the saved reply (owner, 23.11.2026)', () => {
  for (const withoutSegmenter of [false, true]) {
    const { quietStreamText, stableStreamPrefix } = harness({ withoutSegmenter }).load(HELPER);
    assert.equal(quietStreamText('Imate li okvirni budžet?'), 'Imate li okvirni budžet?');
    assert.equal(quietStreamText('Koliko kvadrata ima stan'), 'Koliko kvadrata ima stan');
    assert.equal(quietStreamText('Може ли у суботу'), 'Може ли у суботу');
    // A later ordinary character must never make an earlier malformed UTF-16 unit visible.
    for (const malformed of ['Pa \ud83d da', 'Pa \udc00 da', 'Pa \ud83d\ud83d da']) {
      assert.equal(quietStreamText(malformed), stableStreamPrefix(malformed));
    }
    for (const growing of ['Hvala 👍', 'Super 👩\u200d', 'Pa \ud83d']) assert.equal(quietStreamText(growing), stableStreamPrefix(growing), growing);
  }
});

test('thread notes preserve anchor order during stream updates and move after history removal', () => scenario({}, async h => {
  const messages = [{ id: 'a0', fromAi: true, body: 'Gde Vam odgovara?' }, { id: 'u0', fromAi: false, body: 'Novi Sad' }];
  const note = (key, afterMessageId) => ({ key, afterMessageId, node: React.createElement('T', null, key) });
  const threadNotes = [note('first', 'a0'), note('trailing', null), note('second', 'a0'), note('last', 'u0'), note('orphan', 'missing')];
  const labels = () => h.tree.root.findAll(n => n.type === 'View' && n.props.testID === 'ai-thread-note')
    .map(n => n.findAll(x => x.type === 'T')[0].props.children);
  await h.update({ messages, threadNotes });
  assert.deepEqual(labels(), ['first', 'second', 'last', 'trailing', 'orphan']);
  await h.update({ pending: true, sentMessage: 'Sutra', streamingText: 'U redu, sutra.' });
  assert.deepEqual(labels(), ['first', 'second', 'last', 'trailing', 'orphan']);
  await h.update({ conversationKey: 'account:a:conversation:2', messages: [messages[1]], streamingText: '', pending: false, sentMessage: null });
  assert.deepEqual(labels(), ['last', 'first', 'trailing', 'second', 'orphan']);
}));

test('WI-40 arrival ledger: history is still, a new row enters once, survives unrelated renders and retires on the next change', async () => {
  const h = harness({ strict: true });
  const { useConversationArrival } = h.load('src/ui/aiFirst/useConversationArrival.ts');
  let input, seen;
  function Probe() { const a = useConversationArrival(input); seen = id => a.shouldEnter(id); return null; }
  const row = (id, fromAi, body) => ({ id, fromAi, body });
  const history = [row('h1', false, 'Zdravo'), row('h2', true, 'Dobar dan')];
  input = { conversationKey: 'k1', messages: history };
  let tree; await act(async () => { tree = create(React.createElement(React.StrictMode, null, React.createElement(Probe))); });
  const rerender = async () => act(async () => tree.update(React.createElement(React.StrictMode, null, React.createElement(Probe))));
  assert.equal(seen('h2'), false, 'restored history never enters');
  input = { conversationKey: 'k1', messages: [...history, row('a3', true, 'Novi odgovor')] };
  await rerender();
  assert.equal(seen('a3'), true, 'a reply arriving while watching enters');
  assert.deepEqual(h.announcements, ['USKOČI: Novi odgovor'], 'announced once, StrictMode replay is silent');
  await rerender();
  assert.equal(seen('a3'), true, 'an unrelated render keeps the same entrance (no prop flip, no extra row render)');
  input = { conversationKey: 'k1', messages: input.messages, sentMessage: 'Sledeće pitanje' };
  await rerender();
  assert.equal(seen('a3'), false, 'the next real change retires it: a later remount of that row does not replay');
  input = { conversationKey: 'k2', messages: [row('a3', true, 'Novi odgovor')] };
  await rerender();
  assert.equal(seen('a3'), false, 'a replaced conversation is history even with the same ID');
  assert.equal(h.announcements.length, 1);
  await act(async () => tree.unmount());
});

test('WI-40 input control is captured while the microphone is busy and follows the text again when it is idle', () => scenario({}, async h => {
  const voice = phase => ({ controller: { start() {}, stop() {}, cancel() {} }, state: { phase, session: 1 }, disabled: false, onKeepText: () => true });
  const field = () => h.tree.root.findAll(node => node.type === 'TextInput' && node.props.accessibilityLabel === 'Poruka za asistenta').length;
  const composer = () => h.tree.root.findAll(node => node.type === 'VoiceComposer').length;
  await h.update({ voice: voice('IDLE'), value: '' });
  assert.equal(composer(), 1); assert.equal(field(), 0, 'empty draft opens with the microphone');
  await h.update({ voice: voice('RECORDING'), value: 'Diktirani tekst' });
  assert.equal(composer(), 1, 'text arriving during capture does not swap the control under the finger');
  assert.equal(field(), 0);
  await h.update({ voice: voice('IDLE') });
  assert.equal(field(), 1, 'idle with text: the field takes over');
}));
