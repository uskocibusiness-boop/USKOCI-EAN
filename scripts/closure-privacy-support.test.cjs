const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');
const source = fs.readFileSync(path.join(__dirname, '../src/ui/closure/ClosurePresentation.tsx'), 'utf8');
const js = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, target: ts.ScriptTarget.ES2020 } }).outputText;
const leaf = name => Object.defineProperty(() => null, 'name', { value: name });
const mock = new Proxy({}, { get: (_, k) => k === 'erasureAdapter' ? 'OWNER_AF_D22_EVENT_ERASURE_V1' : k === 'sys' ? { space: { sm: 8, xs: 4 }, radius: { pill: 9, primary: 9 }, color: {} } : /Labels$/.test(k) ? {} : leaf(k) });
const exportsObject = {};
vm.runInNewContext(js, { exports: exportsObject, require: id => id === 'react/jsx-runtime' ? require(id) : id === 'react-native' ? { View: leaf('View'), StyleSheet: { create: x => x } } : mock });
const { ClosureView } = exportsObject;
const support = () => {};
const commands = { onSupport: support, onClose() {}, onRefresh() {}, onAskStart() {}, onPrepare() {} };
function nodes(value) {
  if (Array.isArray(value)) return value.flatMap(nodes);
  if (!value || typeof value !== 'object' || !value.props) return [];
  return [value, ...nodes(value.props.children), ...nodes(value.props.footer)];
}
function view(code, busy = false, exceptions = []) {
  return nodes(ClosureView({ model: { busy, working: null, message: '', review: { ready: false, code, blockers: [], exceptions, adapterVersion: 'OWNER_AF_D22_EVENT_ERASURE_V1' }, intent: null, state: null, absent: false }, commands }));
}
const links = tree => tree.filter(e => e.props.label === 'Otvorite privatnu podršku');
test('unavailable policy offers the existing private support action while closure stays disabled', () => {
  const tree = view('CLOSURE_POLICY_NOT_READY');
  assert.equal(links(tree).length, 1);
  assert.equal(links(tree)[0].props.onPress, support);
  assert.equal(links(tree)[0].props.disabled, false);
  const danger = tree.find(e => e.props.label === 'Pokrenite zatvaranje naloga');
  assert.equal(danger.props.unavailable, 'Zatvaranje trenutno nije dostupno.');
});
test('busy state disables support; preparation does not show a redundant link', () => {
  assert.equal(links(view('CLOSURE_POLICY_NOT_READY', true))[0].props.disabled, true);
  assert.equal(links(view('CLOSURE_PREPARATION_REQUIRED')).length, 0);
});
test('existing exception support is not duplicated', () => {
  assert.equal(links(view('CLOSURE_POLICY_NOT_READY', false, ['SCOPED_EVIDENCE_REVIEW_REQUIRED'])).length, 1);
});
