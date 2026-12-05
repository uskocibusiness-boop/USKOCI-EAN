'use strict';
// WI-34 / FA-031: equal quiet-hour bounds are no window on the server, so the settings screen refuses them before saving.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');

const src = fs.readFileSync(path.join(__dirname, '../src/ui/notifications/quietHours.ts'), 'utf8');
const sandbox = { exports: {}, require: () => ({}) };
vm.runInNewContext(ts.transpileModule(src, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText, sandbox);
const { quietHoursDraftProblem: problem } = sandbox.exports;
const base = { quiet_timezone: 'Europe/Belgrade', quiet_hours_enabled: true, quiet_start: '22:00', quiet_end: '07:00' };

test('equal start and end are refused with a clear message, whatever the seconds', () => {
  assert.equal(problem({ ...base, quiet_end: '22:00' }), 'Početak i kraj tihih sati moraju biti različiti.');
  assert.equal(problem({ ...base, quiet_start: '22:00:00', quiet_end: '22:00' }), 'Početak i kraj tihih sati moraju biti različiti.');
});

test('normal, overnight and disabled quiet hours are unchanged', () => {
  assert.equal(problem(base), null);
  assert.equal(problem({ ...base, quiet_start: '13:00', quiet_end: '15:00' }), null);
  assert.equal(problem({ ...base, quiet_hours_enabled: false, quiet_end: '22:00' }), null);
  assert.equal(problem({ ...base, quiet_start: null }), 'Za tihe sate izaberite početak i kraj.');
  assert.equal(problem({ ...base, quiet_timezone: ' ' }), 'Izaberite vremensku zonu za tihe sate.');
});
