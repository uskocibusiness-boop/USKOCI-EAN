'use strict';
// WI-40: useCommittedGetter replaces `latest.current = value` written while drawing, which React Compiler cannot compile.
// The hook runs here as the app runs it: compiled by React Compiler 1.0 (target 19), rendered by the real React renderer.
// The getter keeps one identity, answers the latest committed value, and never a value of a render that did not commit.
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
const { useCommittedGetter } = compiled('src/hooks/useCommittedGetter.ts');

test('WI-40 committed getter: one identity for the component life, the latest committed value', () => {
  const getters = [];
  function Probe({ value }) { getters.push(useCommittedGetter(value)); return null; }
  let tree;
  act(() => { tree = create(React.createElement(Probe, { value: 'a' })); });
  assert.equal(getters[0](), 'a');
  act(() => { tree.update(React.createElement(Probe, { value: 'b' })); });
  assert.equal(getters[1], getters[0], 'the getter keeps its identity');
  assert.equal(getters[0](), 'b', 'an earlier getter answers the latest commit');
  const handler = () => 'h';
  act(() => { tree.update(React.createElement(Probe, { value: handler })); });
  assert.equal(getters[0](), handler, 'a function value is returned, not called');
  act(() => tree.unmount());
});

test('WI-40 committed getter: a render that never commits publishes nothing', () => {
  let getter = null;
  function Probe({ value }) { getter = useCommittedGetter(value); return null; }
  function Pending() { throw new Promise(() => {}); }
  const shape = (value, pending) => React.createElement(React.Suspense, { fallback: null },
    React.createElement(Probe, { value }), pending ? React.createElement(Pending) : null);
  let tree;
  act(() => { tree = create(shape(1, false), { unstable_isConcurrent: true }); });
  assert.equal(getter(), 1);
  act(() => { React.startTransition(() => { tree.update(shape(2, true)); }); });
  assert.equal(getter(), 1, 'the abandoned render left the committed value');
  act(() => { tree.update(shape(3, false)); });
  assert.equal(getter(), 3);
  act(() => tree.unmount());
});
