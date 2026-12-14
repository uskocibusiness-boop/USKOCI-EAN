// Targeted regression of the existing pure Need geography boundary.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const source = fs.readFileSync(path.join(__dirname, '../supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
const start = source.indexOf('function normalizeLocationPoint(');
const end = source.indexOf('\nfunction valueMatchesContract(', start);
assert.ok(start >= 0 && end > start);
const pure = ts.transpileModule(source.slice(start, end), { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.None } }).outputText;
const normalize = new Function("const GEOGRAPHY_MODES = new Set(['STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED','REMOTE']);\n" + pure + '\nreturn normalizeAiGeographyProposal;')();
const loc = { city: 'Novi Sad', area: 'Centar', label: 'Centar' };
const other = { city: 'Beograd', area: 'Vračar', label: 'Vračar' };
const stationary = { mode: 'STATIONARY', start: loc };
const cases = [
  ['mode/worksite', {mode:'STATIONARY',worksite:loc}, false, stationary],
  ['kind/worksite', {kind:'STATIONARY',worksite:loc}, false, stationary],
  ['lowercase kind', {kind:'stationary',worksite:loc}, false, stationary],
  ['matching explicit modes', {kind:'STATIONARY',mode:'stationary',worksite:loc}, false, stationary],
  ['worksite only', {worksite:loc}, false, stationary],
  ['mixed', {mode:'STATIONARY',worksite:loc,acceptsRemote:true}, true, {...stationary,acceptsRemote:true}],
  ['mixed disabled', {kind:'STATIONARY',worksite:loc,acceptsRemote:true}, false, null],
  ['contradictory modes', {kind:'REMOTE',mode:'STATIONARY',worksite:loc}, false, null],
  ['remote with worksite', {kind:'REMOTE',worksite:loc}, false, null],
  ['route with worksite', {mode:'POINT_TO_POINT',worksite:loc,end:other}, false, null],
  ['area with worksite', {mode:'AREA_BASED',worksite:loc}, false, null],
  ['conflicting start', {mode:'STATIONARY',start:other,worksite:loc}, false, null],
  ['conflicting origin', {kind:'STATIONARY',origin:other,worksite:loc}, false, null],
  ['conflicting end', {kind:'STATIONARY',end:other,worksite:loc}, false, null],
  ['conflicting point', {kind:'STATIONARY',point:other,worksite:loc}, false, null],
  ['conflicting list', {kind:'STATIONARY',workPoints:[other],worksite:loc}, false, null],
  ['unsupported kind', {kind:'WORKSITE',worksite:loc}, false, null],
  ['coordinates', {mode:'STATIONARY',worksite:{...loc,lat:45}}, false, null],
  ['null worksite', {mode:'STATIONARY',worksite:null}, false, null],
  ['null mode', {mode:null,worksite:loc}, false, null],
  ['canonical stationary', stationary, false, stationary],
  ['canonical route', {mode:'POINT_TO_POINT',start:loc,end:other}, false, {mode:'POINT_TO_POINT',start:loc,end:other}],
  ['canonical remote', {mode:'REMOTE'}, false, {mode:'REMOTE'}],
  ['legacy point', {mode:'STATIONARY',point:loc}, false, stationary],
  ['legacy route', {mode:'POINT_TO_POINT',points:[loc,other]}, false, {mode:'POINT_TO_POINT',start:loc,end:other}],
];
for (const [name, input, mixed, expected] of cases) {
  test('Need geography: ' + name, () => assert.deepStrictEqual(normalize(input, mixed), expected));
}
