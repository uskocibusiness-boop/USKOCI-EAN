'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const React = require('react');
const { act, create } = require('react-test-renderer');
globalThis.IS_REACT_ACT_ENVIRONMENT = true;
const ROOT = path.resolve(__dirname, '..');
const babel = require(path.join(ROOT, 'node_modules/@babel/core'));
const file = path.join(ROOT, 'src/ui/v2/discovery/useConfirmedEmpty.ts');
const events = [];
const { code } = babel.transformSync(fs.readFileSync(file, 'utf8'), { filename: file, babelrc: false, configFile: false,
  plugins: [[require.resolve(path.join(ROOT, 'node_modules/babel-plugin-react-compiler')),
    { target: '19', panicThreshold: 'all_errors', logger: { logEvent(_name, event) { events.push(event.kind); } } }],
  [require.resolve(path.join(ROOT, 'node_modules/@babel/plugin-transform-typescript'))],
  [require.resolve(path.join(ROOT, 'node_modules/@babel/plugin-transform-modules-commonjs'))]] });
assert.ok(events.includes('CompileSuccess') && !events.includes('CompileError'), 'the mounted hook compiles');
const moduleForHook = { exports: {} };
new Function('module', 'exports', 'require', code)(moduleForHook, moduleForHook.exports, name => name === 'react' ? React : require(name));
const { useConfirmedEmpty } = moduleForHook.exports;

function harness(initial) {
  let value;
  function Probe(props) { value = useConfirmedEmpty(props.keyName, props.candidate, props.canConfirm, props.refreshing); return null; }
  let tree;
  act(() => { tree = create(React.createElement(Probe, initial)); });
  return { get value() { return value; }, update(props) { act(() => tree.update(React.createElement(Probe, props))); },
    close() { act(() => tree.unmount()); } };
}
const input = (keyName, candidate, canConfirm = true, refreshing = false) => ({ keyName, candidate, canConfirm, refreshing });

test('WI-40 mounted empty picture: first read loads, settled empty remains through refresh, new search does not borrow it', () => {
  const h = harness(input('a', null, false));
  assert.equal(h.value, null);
  h.update(input('a', null, false, true));
  assert.equal(h.value, null, 'a first read has no confirmed empty picture');
  h.update(input('a', { kind: 'none' }));
  h.update(input('a', null, false, true));
  assert.deepEqual(h.value, { kind: 'none' }, 'refresh retains the committed empty picture');
  h.update(input('b', null, false, true));
  assert.equal(h.value, null, 'another search cannot display the old result');
  h.update(input('b', { kind: 'place', point: true }));
  h.update(input('b', null, false, true));
  assert.deepEqual(h.value, { kind: 'place', point: true }, 'the new settled result can be retained');
  h.update(input('b', null));
  h.update(input('b', null, false, true));
  assert.equal(h.value, null, 'settled rows retire the earlier empty picture');
  h.close();
});

test('WI-40 mounted empty picture: an uncommitted replacement cannot overwrite the retained result', () => {
  let value;
  function Probe(props) { value = useConfirmedEmpty(props.keyName, props.candidate, props.canConfirm, props.refreshing); return null; }
  function Pending() { throw new Promise(() => {}); }
  const shape = (props, pending) => React.createElement(React.Suspense, { fallback: null },
    React.createElement(Probe, props), pending ? React.createElement(Pending) : null);
  let tree;
  act(() => { tree = create(shape(input('a', { kind: 'filtered' }), false), { unstable_isConcurrent: true }); });
  act(() => { React.startTransition(() => tree.update(shape(input('a', { kind: 'place', point: false }), true))); });
  act(() => tree.update(shape(input('a', null, false, true), false)));
  assert.deepEqual(value, { kind: 'filtered' });
  act(() => tree.unmount());
});
