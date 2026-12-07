'use strict';
// N-15 (WI-20): migration 20261130085924 closed seven direct work-profile writers for `authenticated` (recorded applied
// on DEV, R45 SELECT 04.12.2026). The only writer is the confirmed JA MOGU review (rpc_save_worker_ai_review). The client
// must never call a closed function: an old screen would fail with permission denied after the user's input.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.join(__dirname, '..');
const CLOSED = ['rpc_save_worker_location', 'rpc_save_worker_capacity', 'rpc_complete_worker_profile',
  'rpc_declare_my_provider_capacity_v1', 'rpc_declare_my_service_capacity_v1', 'rpc_save_worker_availability',
  'rpc_set_worker_execution_modes'];
function sources(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) return sources(full);
    return /\.(ts|tsx|js|jsx|mjs|cjs)$/.test(entry.name) ? [full] : [];
  });
}
const files = sources(path.join(root, 'src')).map(file => ({ file: path.relative(root, file), text: fs.readFileSync(file, 'utf8') }));

test('no client source names a closed work-profile writer as a string (no rpc call can be built)', () => {
  assert.ok(files.length > 100, 'scanned the real source tree');
  const hits = [];
  for (const { file, text } of files) for (const name of CLOSED)
    if (new RegExp(`['"\`]${name}['"\`]\\s*[,)]`).test(text) || new RegExp(`rpc:\\s*['"]${name}['"]`).test(text)) hits.push(`${file}: ${name}`);
  assert.deepEqual(hits, []);
});

test('negative control: the detector finds a call written the way the removed code wrote it', () => {
  const sample = "supabaseKlijent().rpc('rpc_save_worker_capacity',{p_team_capacity:2}); receipt({ rpc: 'rpc_save_worker_location', args: {} })";
  const found = CLOSED.filter(name => new RegExp(`['"\`]${name}['"\`]\\s*[,)]`).test(sample) || new RegExp(`rpc:\\s*['"]${name}['"]`).test(sample));
  assert.deepEqual(found, ['rpc_save_worker_location', 'rpc_save_worker_capacity']);
});

test('the reads stay: location, availability and execution modes are still read from the server', () => {
  const all = files.map(f => f.text).join('\n');
  for (const read of ['rpc_get_worker_location', 'rpc_get_worker_availability', 'rpc_get_worker_execution_modes'])
    assert.match(all, new RegExp(`'${read}'`), read);
});

test('the old profile writer refuses capacity and activation before any network call', () => {
  const writer = fs.readFileSync(path.join(root, 'src', 'data', 'workerProfileClientService.ts'), 'utf8');
  const body = writer.slice(writer.indexOf('async azurirajRadnikProfil('));
  const refuseCapacity = body.indexOf("'PROFILE_CAPACITY_REQUIRES_REVIEW'"), refuseActivation = body.indexOf("'PROFILE_ACTIVATION_REQUIRES_REVIEW'");
  const firstNetwork = body.indexOf('supabaseKlijent()');
  assert.ok(refuseCapacity > 0 && refuseActivation > 0 && firstNetwork > refuseCapacity && firstNetwork > refuseActivation);
});

test('Profil › Lokacija opens the JA MOGU conversation and has no direct writer', () => {
  const screen = fs.readFileSync(path.join(root, 'src', 'app', '(app)', 'profil', 'lokacija.tsx'), 'utf8');
  assert.match(screen, /<WorkerAiTopicEntry part="area" \/>/);
  assert.doesNotMatch(screen, /\.save\(|useOwnedEditor|locationClientService/);
});

test('retired general writer is limited to existing profile name synchronization', () => {
  const writer = fs.readFileSync(path.join(root, 'src', 'data', 'workerProfileClientService.ts'), 'utf8');
  const body = writer.slice(writer.indexOf('async azurirajRadnikProfil('));
  assert.match(body, /\.update\(\{ display_name: name \}\)/);
  assert.doesNotMatch(body, /\.insert\(|RESOURCE_FIELDS|TEXT_FIELDS/);
  assert.match(body, /if \(!profileId\) return failure\('PROFILE_NOT_FOUND'/);
  const sync = fs.readFileSync(path.join(root, 'src', 'ui', 'profile', 'writeWorkName.ts'), 'utf8');
  assert.match(sync, /azurirajRadnikProfil\(\{ zavrsi: false, ime: wanted \}\)/);
  assert.match(writer, /async addSkill\(/);
});

function loadNameWriter({profileExists = true} = {}) {
  const ts = require('typescript');
  const source = fs.readFileSync(path.join(root, 'src', 'data', 'workerProfileClientService.ts'), 'utf8');
  const js = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText;
  const accountId = '00000000-0000-4000-8000-000000000001';
  const profileId = '00000000-0000-4000-8000-000000000002';
  const row = {id:profileId,account_id:accountId,kind:'WORKER'};
  const calls = [];
  const builder = {select:()=>builder,eq:(...args)=>{calls.push(['eq',...args]);return builder;},
    maybeSingle:async()=>profileExists?row:null,single:async()=>row,
    update:patch=>{calls.push(['update',patch]);return builder;},
    insert:()=>{throw Error('unexpected create');}};
  const deps = {
    '../store/sesija':{sesijaSada:()=>({user:{id:accountId},accountRevision:1})},
    '../lib/capabilityTerms':{capabilityTerms:()=>{throw Error('not a name operation');}},
    './serverReceipt':{failure:(kod,poruka)=>({ok:false,kod,poruka}),record:v=>v&&typeof v==='object'?v:null,
      sameId:(a,b)=>a===b,uuid:v=>typeof v==='string'&&v.length===36,
      readOwnedResult:async({request,decode,invalid})=>{const value=decode(await request());return value===null?{ok:false,kod:invalid}:{ok:true,podatak:value};}},
    './supabaseClient':{supabaseKlijent:()=>{calls.push(['network']);return {auth:{getUser:async()=>({user:{id:accountId}})},from:()=>builder};}}
  };
  const module = {exports:{}};
  new Function('require','module','exports',js)(id=>{assert.ok(Object.hasOwn(deps,id),id);return deps[id];},module,module.exports);
  return {service:module.exports.workerProfileClientService,calls,accountId,profileId};
}

test('legacy profile facts and mixed name/legacy requests fail before network', async () => {
  const {service,calls} = loadNameWriter();
  for (const patch of [{vestine:['krečenje']},{biografija:'opis'},{licence:['x']},{alati:['x']},{vozila:['x']},
    {grad:'Novi Sad'},{radijusKm:20},{dostupanOdmah:false},{kapacitetTima:2},{capacityRevision:'x'},{zavrsi:true},{zavrsi:'false'},{}, {ime:' '}]) {
    assert.equal((await service.azurirajRadnikProfil(patch)).ok,false);
    if (!Object.hasOwn(patch,'ime') && Object.keys(patch).length) assert.equal((await service.azurirajRadnikProfil({...patch,ime:'Ime'})).ok,false);
  }
  assert.deepEqual(calls,[]);
});

test('actual name-only writer updates only owned existing profile and never creates a missing one', async () => {
  const {service,calls,accountId,profileId} = loadNameWriter();
  assert.deepEqual(await service.azurirajRadnikProfil({ime:'Novo ime',zavrsi:false}),{ok:true,podatak:null});
  assert.deepEqual(calls.filter(x=>x[0]==='update'),[['update',{display_name:'Novo ime'}]]);
  assert.ok(calls.some(x=>x[0]==='eq'&&x[1]==='id'&&x[2]===profileId));
  assert.ok(calls.some(x=>x[0]==='eq'&&x[1]==='account_id'&&x[2]===accountId));
  const missing = loadNameWriter({profileExists:false});
  assert.equal((await missing.service.azurirajRadnikProfil({ime:'Novo ime',zavrsi:false})).kod,'PROFILE_NOT_FOUND');
  assert.equal(missing.calls.some(x=>x[0]==='update'),false);
});
