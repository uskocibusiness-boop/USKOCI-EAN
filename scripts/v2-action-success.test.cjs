'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const React = require('react');
const { act, create } = require('react-test-renderer');
globalThis.IS_REACT_ACT_ENVIRONMENT = true;

const file = path.join(__dirname, '../src/ui/v2/V2Action.tsx');
const source = ts.createSourceFile(file, fs.readFileSync(file, 'utf8'), ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX);
const hook = source.statements.find(node => ts.isFunctionDeclaration(node) && node.name?.text === 'useConfirmed');
assert.ok(hook, 'shared action confirmation hook');
const js = ts.transpileModule(hook.getText(source), { compilerOptions: { target: ts.ScriptTarget.ES2022 } }).outputText;
const timers = new Map();
let nextTimer = 0;
const useConfirmed = new Function('useState', 'useEffect', 'setTimeout', 'clearTimeout', 'ACTION_SUCCESS_MS',
  `${js}\nreturn useConfirmed;`)(React.useState, React.useEffect,
  (callback, delay) => { const id = ++nextTimer; timers.set(id, { callback, delay }); return id; },
  id => timers.delete(id), 1200);

test('confirmation check appears with confirmed state, expires once and reappears for a later confirmation', () => {
  function Probe({ success }) { return useConfirmed(success) ? React.createElement('check') : null; }
  let tree;
  const update = success => act(() => tree.update(React.createElement(Probe, { success })));
  act(() => { tree = create(React.createElement(Probe, { success: false })); });
  assert.equal(tree.toJSON(), null);
  update(true);
  assert.equal(tree.toJSON().type, 'check');
  assert.equal(timers.size, 1);
  const first = [...timers.values()][0];
  assert.equal(first.delay, 1200);
  act(() => first.callback());
  assert.equal(tree.toJSON(), null);
  assert.equal(timers.size, 0);
  update(false);
  update(true);
  assert.equal(tree.toJSON().type, 'check');
  assert.equal(timers.size, 1);
  update(false);
  assert.equal(tree.toJSON(), null);
  assert.equal(timers.size, 0, 'a retired confirmation cannot fire after the action resets');
  act(() => tree.unmount());
});
