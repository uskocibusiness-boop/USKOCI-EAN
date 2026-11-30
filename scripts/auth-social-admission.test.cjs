'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');
const read = file => fs.readFileSync(path.join(__dirname, '..', file), 'utf8');
const source = read('src/ui/auth/SocialAuthButtons.tsx');
const result = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, target: ts.ScriptTarget.ES2020 }, reportDiagnostics: true });
assert.deepEqual(result.diagnostics, []);
const leaf = name => Object.defineProperty(() => null, 'name', { value: name });
const exportsObject = {};
const mock = new Proxy({}, { get: (_, key) => key === 'sys' ? { color: {} } : leaf(key) });
const jsx = (type, props) => ({ type, props });
vm.runInNewContext(result.outputText, { exports: exportsObject, require: id => id === 'react/jsx-runtime' ? { jsx, jsxs: jsx } : id === 'react-native' ? { View: leaf('View'), StyleSheet: { create: x => x } } : mock });
const { SocialAuthButtons } = exportsObject;
function nodes(value) {
  if (Array.isArray(value)) return value.flatMap(nodes);
  if (!value || typeof value !== 'object' || !value.props) return [];
  return [value, ...nodes(value.props.children)];
}
const buttons = props => nodes(SocialAuthButtons(props)).filter(e => e.props.accessibilityRole === 'button');
test('no executable provider commands means no social sign-in section', () => {
  assert.equal(SocialAuthButtons({}), null);
  assert.equal(SocialAuthButtons({ disabled: true }), null);
});
test('only a connected provider is offered and preserves its actual command', () => {
  for (const [prop, name] of [['onGoogle', 'Google'], ['onApple', 'Apple']]) {
    const action = () => {};
    const list = buttons({ [prop]: action });
    assert.equal(list.length, 1);
    assert.equal(list[0].props.accessibilityLabel, `Prijavite se putem ${name} naloga`);
    assert.equal(list[0].props.onPress, action);
    assert.equal(list[0].props.disabled, false);
  }
});
test('both connected providers respect the existing busy state', () => {
  const list = buttons({ onGoogle() {}, onApple() {}, disabled: true });
  assert.equal(list.length, 2);
  assert.ok(list.every(e => e.props.disabled));
});
test('website describes the existing AI service profile, not retired availability', () => {
  const html = read('docs/index.html');
  assert.doesNotMatch(html, /Unesite kada ste dostupni|<strong>Vaša dostupnost:<\/strong>/);
  assert.match(html, /razgovoru JA MOGU/);
  assert.match(html, /legal\/brisanje-naloga\.html/);
  assert.match(html, /Bez naknade platformi/);
});
