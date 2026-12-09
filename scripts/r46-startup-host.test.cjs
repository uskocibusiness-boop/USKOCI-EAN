'use strict';
// R46: the one cold-start intro host, mounted as the app mounts it (React Compiler 1.0, target 19, real React renderer).
// Native boundaries (AppState, Linking, Notifications, Asset, native splash, UI-thread clock) are replaced at the module edge
// only; the host's own lifecycle, policy and timing run unchanged. Proves: one playback per JS cold start, children always
// mounted and untouchable only while covered, bounded probe, link/notification/background/account interrupt, skip, and
// listener/timer cleanup. It does not prove native splash pixels, a phone, or the visual frame (see r46-intro-timeline).
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const React = require('react');
const { act, create } = require('react-test-renderer');
globalThis.IS_REACT_ACT_ENVIRONMENT = true;
const ROOT = path.resolve(__dirname, '..');
const babel = require(path.join(ROOT, 'node_modules/@babel/core'));
const ts = require('typescript');
const plug = name => require.resolve(path.join(ROOT, 'node_modules', name));

const HOST = 'src/ui/entry/R46StartupHost.tsx';
const hostCode = (() => {
  const file = path.join(ROOT, HOST);
  const events = [];
  const { code } = babel.transformSync(fs.readFileSync(file, 'utf8'), { filename: file, babelrc: false, configFile: false,
    plugins: [[plug('babel-plugin-react-compiler'), { target: '19', panicThreshold: 'all_errors',
      logger: { logEvent(_name, event) { events.push(event.kind); } } }],
    [plug('@babel/plugin-transform-typescript'), { isTSX: true, allExtensions: true }],
    [plug('@babel/plugin-transform-react-jsx'), { runtime: 'automatic' }],
    [plug('@babel/plugin-transform-modules-commonjs')]] });
  assert.ok(events.includes('CompileSuccess') && !events.some(kind => kind === 'CompileError' || kind === 'PipelineError'), HOST);
  return code;
})();
const pure = relative => {
  const out = { exports: {} };
  new Function('module', 'exports', ts.transpileModule(fs.readFileSync(path.join(ROOT, relative), 'utf8'),
    { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText)(out, out.exports);
  return out.exports;
};
const timeline = pure('src/ui/entry/r46IntroTimeline.ts');
const policy = pure('src/ui/entry/r46StartupPolicy.ts');

// Each world is a fresh JS runtime: module state (one intro per cold start) starts unconsumed.
function world({ initialUrl = null, response = null, appState = 'active', os = 'android', hangLaunchRead = false, child } = {}) {
  const log = [], listeners = { app: new Set(), url: new Set(), notification: new Set() };
  let frames = [], timers = [], clock = 0, nextTimer = 1, animation = null;
  const on = (set, name) => fn => { set.add(fn); log.push(`+${name}`); return { remove() { set.delete(fn); log.push(`-${name}`); } }; };
  const native = {
    'react-native': {
      AppState: { currentState: appState, addEventListener: (_type, fn) => on(listeners.app, 'app')(fn) },
      Platform: { OS: os },
      StyleSheet: { create: styles => styles },
      View: props => React.createElement('View', props),
      Text: props => React.createElement('Text', props),
      Pressable: props => React.createElement('Pressable', props),
    },
    'expo-linking': {
      getInitialURL: () => hangLaunchRead ? new Promise(() => {}) : Promise.resolve(initialUrl),
      addEventListener: (_type, fn) => on(listeners.url, 'url')(fn),
    },
    'expo-notifications': {
      getLastNotificationResponseAsync: () => Promise.resolve(response),
      addNotificationResponseReceivedListener: fn => on(listeners.notification, 'notification')(fn),
    },
    // UI-thread clock: a timing started on the shared value is recorded; the test completes or cancels it.
    'react-native-reanimated': { __esModule: true,
      default: { View: props => React.createElement('View', props) },
      Easing: { linear: x => x },
      useSharedValue: initial => React.useState(() => { let value = initial;
        return { get: () => value, set: next => { if (next && next.timing) animation = next; else value = next; } }; })[0],
      withTiming: (to, config, callback) => ({ timing: true, to, config, callback }),
      cancelAnimation: () => { if (animation) { const cancelled = animation; animation = null; cancelled.callback(false); } },
      useAnimatedStyle: worklet => worklet(),
    },
    'react-native-worklets': { scheduleOnRN: (fn, ...args) => fn(...args) },
    'expo-asset': { Asset: { loadAsync: async assets => { log.push(`assets:${assets.length}`); } } },
    '../../bootstrap/entrySplashBootstrap': { releaseEntrySplash: async () => { log.push('splash'); } },
    './R46IntroArtwork': { R46_INTRO_ASSETS: [1, 2, 3], R46IntroArtwork: props => React.createElement('Artwork', props) },
    './r46IntroTimeline': timeline,
    './r46StartupPolicy': policy,
  };
  const globals = {
    setTimeout: (fn, ms) => { const id = nextTimer++; timers.push({ id, at: clock + ms, fn }); return id; },
    clearTimeout: id => { timers = timers.filter(t => t.id !== id); },
    requestAnimationFrame: fn => { frames.push(fn); return frames.length; },
    cancelAnimationFrame: () => { frames = []; },
  };
  const module = { exports: {} };
  const local = name => name === 'react' ? React : name === 'react/jsx-runtime' ? require('react/jsx-runtime')
    : name === 'react/compiler-runtime' ? require(plug('react/compiler-runtime')) : native[name];
  new Function('module', 'exports', 'require', ...Object.keys(globals), hostCode)(module, module.exports, local, ...Object.values(globals));
  const { R46StartupHost, useR46WelcomeLogo } = module.exports;

  let tree;
  const element = props => React.createElement(R46StartupHost, { skip: false, loaded: false, account: 'signed-out:0', ...props },
    child ? React.createElement(child, { hooks: module.exports }) : React.createElement('Child', { testID: 'app' }));
  const mount = async props => { await act(async () => { tree = create(element(props)); }); };
  const layout = async (width = 390, height = 844) => {
    const root = tree.root.findAll(n => n.type === 'View' && n.props.onLayout)[0];
    await act(async () => { root.props.onLayout({ nativeEvent: { layout: { width, height } } }); });
    await act(async () => {});
  };
  const advance = async ms => {
    const target = clock + ms;
    for (;;) {
      const due = timers.filter(t => t.at <= target).sort((a, b) => a.at - b.at)[0];
      if (!due) break;
      clock = due.at; timers = timers.filter(t => t !== due);
      await act(async () => { due.fn(); });
    }
    clock = target;
  };
  const complete = async () => { const done = animation; animation = null; await act(async () => { done.callback(true); }); };
  const frame = async stamp => { const run = frames; frames = []; await act(async () => { run.forEach(fn => fn(stamp)); }); };
  const cover = () => tree.root.findAll(n => n.type === 'View' && n.props.testID === 'r46-startup-intro');
  const content = () => tree.root.findAll(n => n.type === 'View' && n.props.pointerEvents !== undefined)[0];
  return { log, listeners, mount, layout, advance, frame, complete, clock: () => animation, cover, content, useR46WelcomeLogo,
    update: async props => { await act(async () => { tree.update(element(props)); }); },
    unmount: async () => { await act(async () => { tree.unmount(); }); },
    fire: async (kind, value) => { await act(async () => { [...listeners[kind]].forEach(fn => fn(value)); }); },
    pending: () => timers.length, children: () => tree.root.findAll(n => n.type === 'Child').length };
}

async function playing(w, props) {
  await w.mount(props);
  await w.layout();
  await w.frame(0); // native splash removal opportunity
  await w.frame(1000); // clock starts
}

test('R46 host: ordinary cold start plays once over mounted, untouchable app content, then releases it', async () => {
  const w = world();
  await w.mount();
  assert.equal(w.children(), 1, 'app content is mounted under the cover, not delayed by it');
  assert.equal(w.cover().length, 1);
  assert.equal(w.content().props.pointerEvents, 'none');
  assert.equal(w.content().props.importantForAccessibility, 'no-hide-descendants');
  await w.layout();
  assert.deepEqual(w.log.filter(x => x === 'splash' || x.startsWith('assets')), ['assets:3', 'splash'], 'local assets load before the native splash is released');
  assert.equal(w.cover()[0].findAll(n => n.type === 'Artwork').length, 1, 'art is mounted (transparent at t=0) before the clock, so it is decoded');
  assert.equal(w.clock(), null, 'the clock waits for two frames after the native splash release');
  await w.frame(0); await w.frame(1000);
  const timing = w.clock();
  assert.equal(timing.to, timeline.R46_DURATION);
  assert.equal(timing.config.duration, timeline.R46_DURATION, 'the original sequence is not shortened');
  assert.equal(timing.config.easing(0.5), 0.5, 'linear clock; easing belongs to the original timeline');
  assert.equal(w.cover().length, 1);
  await w.complete();
  assert.equal(w.cover().length, 0);
  assert.equal(w.content().props.pointerEvents, 'auto');
  assert.equal(w.pending(), 0, 'probe and playback timers are cancelled');
  assert.equal([...Object.values(w.listeners)].reduce((n, s) => n + s.size, 0), 0, 'no listener survives the intro');
  // A remount in the same JS runtime (tab switch, root re-render, sign-out) never replays.
  await w.unmount();
  await w.mount();
  assert.equal(w.cover().length, 0);
});

test('R46 host: skip (reduced motion, recovery, protected route) and web never cover or touch the native splash', async () => {
  for (const options of [{ props: { skip: true } }, { world: { os: 'web' } }]) {
    const w = world(options.world);
    await w.mount(options.props);
    await w.layout();
    assert.equal(w.cover().length, 0);
    assert.equal(w.content().props.pointerEvents, 'auto');
    assert.ok(!w.log.includes('splash') && !w.log.some(x => x.startsWith('assets')));
  }
  // Becoming skip-worthy during playback (e.g. recovery intent or closing state) retires the cover at once.
  const w = world();
  await playing(w);
  await w.update({ skip: true });
  assert.equal(w.cover().length, 0);
});

test('R46 host: a launch link or notification response, or a background launch, bypasses the intro', async () => {
  for (const options of [{ initialUrl: 'uskociapp://dogovor/1' }, { response: { notification: {} } }, { appState: 'background' }]) {
    const w = world(options);
    await w.mount();
    await w.layout();
    assert.equal(w.cover().length, 0, JSON.stringify(options));
    assert.ok(!w.log.some(x => x.startsWith('assets')), 'no cosmetic asset load before navigation');
  }
});

test('R46 host: a late link, notification tap, background or account change interrupts playback', async () => {
  for (const interrupt of [
    w => w.fire('url', { url: 'uskociapp://oporavak' }),
    w => w.fire('notification', {}),
    w => w.fire('app', 'background'),
    async w => { await w.update({ loaded: true, account: 'signed-out:0' }); await w.update({ loaded: true, account: 'A:1' }); },
  ]) {
    const w = world();
    await playing(w);
    assert.equal(w.cover().length, 1);
    await interrupt(w);
    assert.equal(w.cover().length, 0);
    assert.equal(w.pending(), 0);
    assert.equal(w.clock(), null, 'the UI-thread clock is cancelled with the cover');
  }
  // Restoring Auth for the first time is not an interruption.
  const w = world();
  await playing(w);
  await w.update({ loaded: true, account: 'A:1' });
  assert.equal(w.cover().length, 1);
});

test('R46 host: the probe and the playback are both bounded, and skip is one tap', async () => {
  const stalled = world({ hangLaunchRead: true });
  await stalled.mount();
  await stalled.layout();
  await stalled.advance(1199);
  assert.equal(stalled.cover().length, 1);
  await stalled.advance(1);
  assert.equal(stalled.cover().length, 0, 'a stalled native read cannot hold the app behind a white cover');

  const frozen = world();
  await playing(frozen);
  await frozen.advance(timeline.R46_DURATION + 900);
  assert.equal(frozen.cover().length, 0, 'a frame clock that stops cannot hold the cover');

  const tapped = world();
  await playing(tapped);
  const skip = tapped.cover()[0].findAll(n => n.type === 'Pressable' && typeof n.props.onPress === 'function')[0];
  assert.equal(skip.props.accessibilityLabel, 'Preskočite uvod');
  await act(async () => { skip.props.onPress(); });
  assert.equal(tapped.cover().length, 0);
});

test('R46 host: the end rect follows the measured welcome logo while covered, then measurement is ignored', async () => {
  let publish;
  function Welcome({ hooks }) { publish = hooks.useR46WelcomeLogo(); return null; }
  const w = world({ child: Welcome });
  await playing(w);
  const end = () => w.cover()[0].findAll(n => n.type === 'Artwork')[0].props.end;
  assert.deepEqual(end(), policy.r46Destination(390, 844, { x: 0, y: 0 }, null), 'finite fallback before the welcome is measured');
  await act(async () => { publish({ left: 85, top: 140, width: 220 }); });
  assert.deepEqual(end(), { left: 85, top: 140, width: 220 });
  await w.complete();
  assert.equal(w.cover().length, 0);
  await act(async () => { publish({ left: 1, top: 1, width: 10 }); }); // after retirement: no state write, no cover
  assert.equal(w.cover().length, 0);
});
