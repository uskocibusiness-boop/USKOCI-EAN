'use strict';
// Current Worker provider contract. The old weekly-calendar assertions became
// obsolete when manual availability was retired; keep a negative write guard.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');

const source = fs.readFileSync(path.join(__dirname, '..', 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
const parsed = ts.createSourceFile('index.ts', source, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TS);
const names = ['workerProviderSchema', 'workerRuntimeContext'];
const declarations = parsed.statements.filter(node => ts.isFunctionDeclaration(node) && names.includes(node.name?.text));
assert.equal(declarations.length, names.length, 'test the actual Worker provider functions');
const compiled = ts.transpileModule(declarations.map(node => node.getText(parsed)).join('\n'), {
  compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS }, reportDiagnostics: true,
});
assert.deepEqual(compiled.diagnostics, []);
const sandbox = { exports: {}, withConversationIntentSchema: schema => schema, workerAreaRequestSchema: {}, workerServiceChangesSchema: {} };
vm.runInNewContext(compiled.outputText + '\nthis.runtime = workerRuntimeContext;', sandbox, { timeout: 1000 });
const plain = value => JSON.parse(JSON.stringify(value));

test('Worker schema cannot ask the provider to create weekly, dated or immediate availability', () => {
  const schema = plain(sandbox.exports.workerProviderSchema());
  assert.deepEqual(Object.keys(schema.properties.patch.properties).sort(), ['areaRequests','bio','displayName']);
  assert.equal(Object.hasOwn(schema.properties,'availabilityChange'),false);
  assert.equal(Object.hasOwn(schema.properties.patch,'required'),false,'empty patch is valid for unchanged facts');
  assert.doesNotMatch(JSON.stringify(schema), /availability|ruleChanges|windowsUpsert|windowIdsRemove|availableNow/);
});

test('Worker model context excludes saved manual availability and immediate status', () => {
  const context = { profileStatus: 'ACTIVE', candidate: {
    displayName: 'Milan', bio: 'Lektura', skills: ['Lektura'], location: { city: 'Novi Sad', radiusKm: 20 },
    workAreas: [{ kind: 'CITY', countryCode: 'RS', label: 'Novi Sad', city: 'Novi Sad', radiusKm: null },
      { kind: 'REGION', countryCode: 'RS', label: 'Cela Vojvodina', city: null, radiusKm: null }],
    availability: { availableNow: true, rules: [{ weekdays: [1, 2] }], windows: [{ state: 'AVAILABLE' }] },
  } };
  const value = sandbox.runtime(context, '2026-11-28T12:00:00Z');
  assert.match(value, /Lektura|Novi Sad/);
  assert.match(value, /Cela Vojvodina/);
  assert.doesNotMatch(value, /operatingCountryCode|"location"/);
  assert.doesNotMatch(value, /availability|availableNow|weekdays|windows|AVAILABLE/);
});

test('completed Worker output strips legacy calendar proposals before saving', () => {
  const start = source.indexOf('const {availabilityChange: _retiredAvailabilityChange,serviceChanges,providerCapacityChangesJson:capacityRaw,...parsed} = extracted.output;');
  const strip = source.indexOf("const {availability: _unchanged,tools: _tools,vehicles: _vehicles,...rest}=parsed.patch;", start);
  const assignment = source.indexOf('parsed.patch=rest;', strip);
  const parse = source.indexOf('output=parseWorkerOutput(classified);', assignment);
  assert.ok(start > 0 && start < strip && strip < assignment && assignment < parse,
    'retired provider fields must be removed before business output parsing');
  assert.match(source, /Omit retired availabilityChange, patch\.availability and patch\.location/);
});
