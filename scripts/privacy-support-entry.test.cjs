'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');
const source = name => fs.readFileSync(path.join(__dirname, '..', name), 'utf8');
const leaf = name => Object.defineProperty(() => null, 'name', { value: name });
function load(name, resolve) {
  const compiled = ts.transpileModule(source(name), { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, target: ts.ScriptTarget.ES2020 }, reportDiagnostics: true });
  assert.deepEqual(compiled.diagnostics, []);
  const exportsObject = {};
  vm.runInNewContext(compiled.outputText, { exports: exportsObject, require: resolve });
  return exportsObject;
}
const mock = new Proxy({}, { get: (_, key) => key === 'sys' ? { space: {}, radius: {}, color: {} } : leaf(key) });
const { ExportScreenView } = load('src/ui/privacy/ExportPresentation.tsx', id => id === 'react/jsx-runtime' ? require(id) : id === 'react-native' ? { View: leaf('View'), StyleSheet: { create: x => x } } : mock);
const { supportInitialTopic, supportNewDraftScope, rememberSupportNewDraft, readSupportNewDraft, clearSupportNewDraft } = load('src/ui/support/supportNewDraft.ts', () => { throw Error('Unexpected runtime dependency'); });
const support = () => {};
const status = { hasRequest: true, request: { status: 'REQUESTED', requestedAt: '2026-11-01T00:00:00Z' }, downloadAvailable: false, serverFulfillmentRequired: true, externalDsrChannelReady: false };
function nodes(value) {
  if (Array.isArray(value)) return value.flatMap(nodes);
  if (!value || typeof value !== 'object' || !value.props) return [];
  return [value, ...nodes(value.props.children), ...nodes(value.props.footer)];
}
function view(overrides = {}) {
  return nodes(ExportScreenView({ onBack() {}, loading: false, failure: null, status: null, preparation: null, now: 0, busy: false, notice: null, primary: null, onCancel() {}, onRevoke() {}, onRefresh() {}, refreshDisabled: false, policyUnavailable: false, onSupport: support, supportDisabled: false, ...overrides }));
}
const links = tree => tree.filter(e => e.props.label === 'Otvorite privatnu podršku');
test('export policy rejection offers private support even while the write needs reconciliation', () => {
  const tree = view({ policyUnavailable: true, busy: true, failure: { title: 'Unavailable', body: 'Not ready' } });
  assert.equal(links(tree).length, 1);
  assert.equal(links(tree)[0].props.disabled, false);
  assert.equal(links(tree)[0].props.onPress, support);
});
test('only an explicit policy refusal shows the privacy shortcut; active operations disable it', () => {
  assert.equal(links(view()).length, 0);
  assert.equal(links(view({ loading: true, policyUnavailable: true })).length, 0);
  assert.equal(links(view({ status, preparation: { kind: 'NOT_READY', code: 'BUSY' } })).length, 0);
  assert.equal(links(view({ status, preparation: { kind: 'NOT_READY', code: 'POLICY_NOT_READY' }, supportDisabled: true }))[0].props.disabled, true);
  assert.equal(links(view({ status, preparation: { kind: 'NOT_READY', code: 'POLICY_NOT_READY' }, policyUnavailable: true })).length, 1);
});
test('existing support route only preselects privacy without a foreign or invalid context', () => {
  const agreement = { kind: 'AGREEMENT', id: 'a', revision: 1 };
  assert.equal(supportInitialTopic(null, 'PRIVACY_RIGHTS'), 'PRIVACY_RIGHTS');
  assert.equal(supportInitialTopic(agreement, 'NO_SHOW'), 'NO_SHOW');
  for (const reference of ['INVALID', agreement, { kind: 'TASK', id: 't', revision: 1 }]) assert.equal(supportInitialTopic(reference, 'PRIVACY_RIGHTS'), undefined);
  for (const value of [['PRIVACY_RIGHTS'], 'OTHER', null, 'NO_SHOW']) assert.equal(supportInitialTopic(null, value), undefined);
});
test('privacy support drafts are fenced by topic and account incarnation', () => {
  const first = supportNewDraftScope('a', 1, null, undefined, 'PRIVACY_RIGHTS');
  const generic = supportNewDraftScope('a', 1, null);
  const next = supportNewDraftScope('a', 2, null, undefined, 'PRIVACY_RIGHTS');
  const draft = { topic: 'PRIVACY_RIGHTS', title: 'fixture', body: 'fixture', desired: '' };
  assert.notEqual(first, generic); assert.notEqual(first, next);
  rememberSupportNewDraft(first, draft);
  assert.equal(readSupportNewDraft(first).topic, 'PRIVACY_RIGHTS');
  assert.equal(readSupportNewDraft(next), null);
  assert.equal(readSupportNewDraft(first), null);
  clearSupportNewDraft();
});
test('both flows navigate to existing privacy support without automatically submitting or clearing the export key', () => {
  const route = source('src/app/(app)/profil/izvoz.tsx');
  const closure = source('src/ui/closure/ClosureDialog.tsx');
  const handler = route.slice(route.indexOf('  const support ='), route.indexOf('  // Both questions'));
  assert.match(handler, /!current\(\) \|\| editor\.busy \|\| editor\.loading \|\| download\.current \|\| dialog\.current/);
  assert.match(handler, /navigating\.current = true/);
  assert.doesNotMatch(handler, /pendingKey\.current\s*=|\.save\(|\.requestExport\(/);
  for (const text of [handler, closure]) assert.match(text, /pathname: '\/podrska\/novi', params: \{ topic: 'PRIVACY_RIGHTS' \}/);
});
