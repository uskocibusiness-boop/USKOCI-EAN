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

test('support thread indices retain order, all rows, missing groups and independent snapshots', () => {
  const { indexSupportThread } = load('src/ui/support/supportThreadIndex.ts', () => { throw Error('Unexpected runtime dependency'); });
  const evidence = Array.from({ length: 12 }, (_, i) => ({ id: 'e'+i, eventId: 'event'+i%3 }));
  const appeals = Array.from({ length: 9 }, (_, i) => ({ id: 'a'+i, decisionId: 'd'+i%2, status: i%2 ? 'RECEIVED' : 'DECIDED' }));
  const decisions = [{ id: 'd0' }, { id: 'd1' }];
  const a = indexSupportThread({ evidence, appeals, decisions });
  for (const id of ['event0', 'event1', 'event2', 'missing']) assert.deepEqual(Array.from(a.evidenceByEvent.get(id) ?? []), evidence.filter(x => x.eventId === id));
  for (const id of ['d0', 'd1', 'missing']) assert.deepEqual(Array.from(a.appealsByDecision.get(id) ?? []), appeals.filter(x => x.decisionId === id));
  assert.equal(a.decisions.get('d0'), decisions[0]);
  const b = indexSupportThread({ evidence: [], appeals: [], decisions: [] });
  assert.equal(b.evidenceByEvent.size, 0); assert.equal(b.appealsByDecision.size, 0);
  assert.equal(a.evidenceByEvent.size, 3);
});

test('support lifecycle does not reload on duplicate active events, and retires private state on a real background transition', async () => {
  const { React, RTR, createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  const listeners = new Set(), calls = [];
  const AppState = { currentState: 'active', addEventListener: (_, fn) => { listeners.add(fn); return { remove() { listeners.delete(fn); } }; } };
  const initial = { phase: 'LOADING', detail: null };
  class Controller {
    constructor() { this.state = initial; this.listeners = new Set(); }
    subscribe(fn) { this.listeners.add(fn); return () => this.listeners.delete(fn); }
    snapshot() { return this.state; }
    load() { calls.push('load'); this.state = { phase: 'READY', detail: { id: 'private' } }; this.listeners.forEach(fn => fn()); }
    dispose() { this.state = initial; }
  }
  const h = createHarness({
    'react-native': { AppState },
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/ui/support/SupportController.ts': { initialSupportState: initial, SupportController: Controller },
  });
  const { useSupportController } = h.load('src/ui/support/useSupportController.ts');
  function Probe() { return React.createElement('Probe', { model: useSupportController({ type: 'DETAIL', caseId: 'case' }) }); }
  const r = await mount(Probe, {});
  const model = () => nodes(r, n => n.type === 'Probe')[0].props.model;
  const change = async next => { await RTR.act(async () => { AppState.currentState = next; [...listeners].forEach(fn => fn(next)); }); };
  assert.equal(calls.length, 1); assert.equal(model().state.detail.id, 'private');
  await change('active'); await change('active'); assert.equal(calls.length, 1);
  await change('inactive'); assert.equal(model().state.detail, null);
  await change('background'); assert.equal(calls.length, 1);
  await change('active'); assert.equal(calls.length, 2); assert.equal(model().state.detail.id, 'private');
  await change('active'); assert.equal(calls.length, 2);
  await unmount(r);
});
