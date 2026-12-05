'use strict';
// WI-40: useDrawFence replaces the per-render fence `rendered === ++epoch.current`, which React Compiler cannot compile.
// The hook runs here as the app runs it: compiled by React Compiler 1.0 (target 19), rendered by the real React renderer.
// It must refuse a handler of an older incarnation (also A -> B -> A), refuse everything after `retire()` until the next
// commit, never authorize an abandoned render, and keep `retire` stable for effect dependencies.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const React = require('react');
const { act, create } = require('react-test-renderer');
globalThis.IS_REACT_ACT_ENVIRONMENT = true;
const ROOT = path.resolve(__dirname, '..');
const babel = require(path.join(ROOT, 'node_modules/@babel/core'));

function compiled(relative) {
  const file = path.join(ROOT, relative);
  const events = [];
  const { code } = babel.transformSync(fs.readFileSync(file, 'utf8'), { filename: file, babelrc: false, configFile: false,
    plugins: [[require.resolve(path.join(ROOT, 'node_modules/babel-plugin-react-compiler')), { target: '19', panicThreshold: 'all_errors',
      logger: { logEvent(_name, event) { events.push(event.kind); } } }],
    [require.resolve(path.join(ROOT, 'node_modules/@babel/plugin-transform-typescript'))],
    [require.resolve(path.join(ROOT, 'node_modules/@babel/plugin-transform-modules-commonjs'))]] });
  assert.ok(events.includes('CompileSuccess') && !events.some(kind => kind === 'CompileError' || kind === 'PipelineError'), relative);
  const module = { exports: {} };
  const local = name => name === 'react' ? React : require(path.join(ROOT, 'node_modules', name));
  new Function('module', 'exports', 'require', code)(module, module.exports, local);
  return module.exports;
}
const { useDrawFence } = compiled('src/hooks/useDrawFence.ts');

function mount(initial) {
  const drawn = [];
  function Probe({ values, extra }) {
    const fence = useDrawFence(values);
    drawn.push({ fence, extra });
    return null;
  }
  let tree;
  act(() => { tree = create(React.createElement(Probe, initial)); });
  const update = props => act(() => { tree.update(React.createElement(Probe, props)); });
  return { drawn, last: () => drawn[drawn.length - 1].fence, update, unmount: () => act(() => tree.unmount()) };
}

test('WI-40 draw fence: the committed incarnation is current, an older one is refused, also A -> B -> A', () => {
  const a = ['A', 1], b = ['B', 1];
  const view = mount({ values: a });
  const first = view.last();
  assert.equal(first.current(), true);
  view.update({ values: ['A', 1] });            // equal values in a new array: the same incarnation
  assert.equal(first.current(), true);
  view.update({ values: b });
  const second = view.last();
  assert.equal(first.current(), false);
  assert.equal(second.current(), true);
  view.update({ values: a });                   // back to A: a new incarnation, the first A stays refused
  assert.equal(first.current(), false);
  assert.equal(second.current(), false);
  assert.equal(view.last().current(), true);
  view.unmount();
});

test('WI-40 draw fence: retire refuses every handler until the next commit, and retire keeps one identity', () => {
  const view = mount({ values: ['x'] });
  const fence = view.last(), retire = fence.retire;
  fence.retire();
  assert.equal(fence.current(), false);
  view.update({ values: ['y'] });
  assert.equal(fence.current(), false);
  assert.equal(view.last().current(), true);
  assert.equal(view.last().retire, retire);
  view.last().retire();
  assert.equal(view.last().current(), false);
  view.update({ values: ['y'], extra: 1 });      // a later commit of the same values draws them again
  assert.equal(view.last().current(), true);
  view.unmount();
});

test('WI-40 draw fence: a render that never commits authorizes nothing', () => {
  // A transition that suspends is rendered and thrown away: the screen keeps the committed incarnation.
  let latest = null;
  function Probe({ values }) { latest = useDrawFence(values); return null; }
  function Pending() { throw new Promise(() => {}); }
  const shape = (values, pending) => React.createElement(React.Suspense, { fallback: null },
    React.createElement(Probe, { values }), pending ? React.createElement(Pending) : null);
  let tree;
  act(() => { tree = create(shape([1], false), { unstable_isConcurrent: true }); });
  const committed = latest;
  assert.equal(committed.current(), true);
  act(() => { React.startTransition(() => { tree.update(shape([2], true)); }); });
  assert.notEqual(latest, committed, 'the transition rendered a new incarnation');
  assert.equal(latest.current(), false, 'the abandoned render is not current');
  assert.equal(committed.current(), true, 'the committed incarnation stays current');
  act(() => tree.unmount());
});
