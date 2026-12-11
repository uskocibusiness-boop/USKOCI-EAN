'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const React = require('react');
const { act, create } = require('react-test-renderer');

globalThis.IS_REACT_ACT_ENVIRONMENT = true;
const root = path.resolve(__dirname, '..');

test('Nearby position belongs to one focused map visit and cannot return after retirement', () => {
  const captures = [];
  const listeners = new Set();
  const appState = {
    currentState: 'active',
    addEventListener(_event, listener) {
      listeners.add(listener);
      return { remove: () => listeners.delete(listener) };
    },
  };
  const overrides = {
    'react-native': { AppState: appState, Platform: { OS: 'android' }, Linking: {} },
    'src/ui/v2/discovery/nearbyCapture.ts': {
      createNearbyCapture(options) {
        const capture = {
          options,
          cancelled: false,
          start() { options.onStatus('locating'); return true; },
          cancel() { capture.cancelled = true; },
        };
        captures.push(capture);
        return capture;
      },
    },
    'src/ui/v2/discovery/nearbyLocation.ts': { loadNearbyLocation: async () => { throw Error('unexpected location call'); } },
    'src/ui/permissions/locationPermission.ts': { askForLocation: async () => 'later' },
  };
  const cache = new Map();
  function load(name) {
    const file = ['', '.ts', '.tsx'].map(ext => path.resolve(root, name + ext))
      .find(candidate => fs.existsSync(candidate) && fs.statSync(candidate).isFile());
    assert.ok(file, `source exists: ${name}`);
    const key = path.relative(root, file).replaceAll(path.sep, '/');
    if (overrides[key]) return overrides[key];
    if (cache.has(key)) return cache.get(key).exports;
    const source = fs.readFileSync(file, 'utf8');
    const code = ts.transpileModule(source, { fileName: file, compilerOptions: {
      target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS, esModuleInterop: true,
    } }).outputText;
    const mod = { exports: {} }; cache.set(key, mod);
    new Function('require', 'module', 'exports', code)(request => request.startsWith('.')
      ? load(path.relative(root, path.resolve(path.dirname(file), request)).replaceAll(path.sep, '/'))
      : overrides[request] ?? require(request), mod, mod.exports);
    return mod.exports;
  }
  const { useNearbyMap } = load('src/ui/v2/discovery/useNearbyMap.ts');
  let nearby;
  function Probe({ scopeKey, focused }) {
    nearby = useNearbyMap(scopeKey, focused);
    return null;
  }
  let view;
  act(() => { view = create(React.createElement(Probe, { scopeKey: 'one', focused: true })); });
  assert.equal(nearby.status, 'idle');
  assert.equal(nearby.mapRequested, false);
  act(() => { assert.equal(nearby.start(), true); });
  assert.equal(nearby.status, 'locating');
  act(() => { captures[0].options.onPoint({ latitude: 45.25, longitude: 19.84 }); });
  assert.equal(nearby.mapRequested, true);
  assert.deepEqual(nearby.me, [19.84, 45.25]);

  act(() => { view.update(React.createElement(Probe, { scopeKey: 'one', focused: false })); });
  assert.equal(captures[0].cancelled, true);
  assert.equal(nearby.status, 'idle');
  assert.equal(nearby.mapRequested, false);
  assert.equal(nearby.me, null);
  act(() => { captures[0].options.onPoint({ latitude: 44, longitude: 20 }); });
  act(() => { view.update(React.createElement(Probe, { scopeKey: 'one', focused: true })); });
  assert.equal(nearby.mapRequested, false);
  assert.equal(nearby.status, 'idle');
  assert.equal(captures.length, 3);

  act(() => { assert.equal(nearby.start(), true); });
  assert.equal(nearby.status, 'locating');
  act(() => {
    appState.currentState = 'background';
    for (const listener of [...listeners]) listener('background');
  });
  assert.equal(nearby.mapRequested, false);
  assert.equal(nearby.status, 'idle');
  assert.equal(captures[2].cancelled, true);
  act(() => { view.unmount(); });
});
