'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');

const file = path.join(__dirname, '../src/ui/v2/discovery/sheetSnaps.ts');
const code = ts.transpileModule(fs.readFileSync(file, 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText;
const mod = { exports: {} };
new Function('module', 'exports', code)(mod, mod.exports);
const { reconcileNativeSheetIndex } = mod.exports;
const { React, RTR } = require('./ux-component-harness.cjs');

test('a delayed native stop cannot replace the requested peek while a task card closes', () => {
  const requestedPeek = { index: 0, sequence: 4, pending: true };
  assert.equal(reconcileNativeSheetIndex(requestedPeek, 1), null,
    'the old half stop cannot claim the pending peek command');
  const settledPeek = reconcileNativeSheetIndex(requestedPeek, 0);
  assert.deepEqual(settledPeek, { index: 0, sequence: 4, pending: false },
    'the matching native stop completes the command without a new render sequence');
  assert.deepEqual(reconcileNativeSheetIndex(settledPeek, 1), { index: 1, sequence: 5, pending: false },
    'the person can still raise the list after the close settles');
});

test('the task preview close control remains wired while the list returns to peek', async () => {
  let closes = 0;
  const peekFile = path.join(__dirname, '../src/ui/v2/discovery/DiscoveryPeek.tsx');
  const peekCode = ts.transpileModule(fs.readFileSync(peekFile, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX, esModuleInterop: true },
  }).outputText;
  const host = name => props => React.createElement(name, props, props.children);
  const stubs = {
    'react-native': { View: 'View', StyleSheet: { create: value => value },
      AccessibilityInfo: { announceForAccessibility: () => {} }, useWindowDimensions: () => ({ height: 800 }) },
    '../../../data/marketplaceView': { pinLabel: () => ({ tone: 'money', spoken: '1.000 RSD' }) },
    '../../../data/needDetailPresentation': { readableTitle: value => value, needScheduleText: () => '' },
    '../../Press': { Press: host('Press') }, '../../Text': { T: host('T') },
    '../../system/PeekSheet': {
      PEEK_MAX_SHARE: 0.5,
      PeekSheet: props => React.createElement('PeekSheet', props, props.overlay(props.onClose), props.children()),
    },
    '../../system/ScreenChrome': { ChromeIconButton: host('ChromeIconButton'), chrome: { control: 48 } },
    '../../system/Glyph': { Glyph: host('Glyph') },
    '../../system/plural': { zadataka: count => `${count} zadataka` },
    '../../system/textScale': { useTextScale: () => 1 },
    '../../system/tokens': { sys: { space: { base: 16, sm: 8, md: 16 }, radius: { card: 12, control: 8 }, color: {}, motion: { scale: { row: 1 } } } },
    '../TaskFace': { taskStatus: () => null }, '../TaskPublisherPortrait': { TaskPublisherPortrait: host('Portrait') },
    '../V2Action': { V2Action: host('V2Action') },
    './TaskRecordBody': {
      OFFERS_WORD: { worker: '' }, TaskRecordBody: 'TaskRecordBody',
      useTaskRecord: item => ({ title: item.naslov, spoken: item.naslov }),
    },
  };
  const peekModule = { exports: {} };
  new Function('require', 'module', 'exports', peekCode)(name => stubs[name] ?? require(name), peekModule, peekModule.exports);
  const { DiscoveryPeek } = peekModule.exports;
  let tree;
  try {
    await RTR.act(async () => {
      tree = RTR.create(React.createElement(DiscoveryPeek, {
        selectionKey: 'task:1', item: { id: '1', naslov: 'Pomoć u selidbi' }, place: [],
        relation: () => undefined, active: true, bottomInset: 0, reduced: true,
        onOpen: () => {}, onShowPlace: () => {}, onClose: () => { closes++; },
      }));
    });
    const close = tree.root.findByProps({ label: 'Zatvorite pregled zadatka' });
    await RTR.act(async () => close.props.onPress());
    assert.equal(closes, 1);
  } finally {
    if (tree) await RTR.act(async () => tree.unmount());
  }
});
