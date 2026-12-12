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

test('active location/mode reads stay, standalone retired availability read is gone', () => {
  const all = files.map(f => f.text).join('\n');
  for (const read of ['rpc_get_worker_location', 'rpc_get_worker_execution_modes'])
    assert.match(all, new RegExp(`'${read}'`), read);
  assert.doesNotMatch(all, /['"]rpc_get_worker_availability['"]|workerAvailabilityClientService/);
  assert.equal(fs.existsSync(path.join(root,'src','data','workerAvailabilityClientService.ts')),false);
  assert.equal(fs.existsSync(path.join(root,'src','ui','calendar','weekCopy.ts')),false);
  const wire=fs.readFileSync(path.join(root,'src','data','workerAiClientService.ts'),'utf8');
  const profileContract=wire.slice(wire.indexOf('export type WorkerAiProfile'),wire.indexOf('export type WorkerAiPatch'));
  assert.doesNotMatch(profileContract,/availability|equipmentPolicy|teamCapacity/,
    'the user-facing V2 profile has no retired Worker facts');
  assert.doesNotMatch(wire,/normalizeWorkerAvailability\(v\.availability\)|teamCapacity/,
    'the active decoder does not revive retired availability or permanent team capacity');
  const calendar=fs.readFileSync(path.join(root,'src','ui','calendar','CalendarControls.tsx'),'utf8');
  assert.doesNotMatch(calendar,/Učitavamo sačuvanu dostupnost|function CalendarScreen\(/);
  assert.match(calendar,/export function CivilField\(/,'preserve shared actual-agreement time/date picker');
});

test('the name writer admits only name synchronization before any network call', () => {
  const writer = fs.readFileSync(path.join(root, 'src', 'data', 'workerProfileClientService.ts'), 'utf8');
  const body = writer.slice(writer.indexOf('async azurirajRadnikProfil('));
  const gate = body.indexOf("key !== 'ime' && key !== 'zavrsi'");
  const firstNetwork = body.indexOf('supabaseKlijent()');
  assert.ok(gate > 0 && firstNetwork > gate);
  assert.doesNotMatch(body, /input\.(?:alati|vozila|dostupanOdmah|kapacitetTima|capacityRevision)/);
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
  assert.doesNotMatch(writer, /async addSkill\(|\.update\(\{ skills:/);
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

test('actual manual AI draft patch sends only a verified name; no retired or independent profile facts', async () => {
  const ts=require('typescript');
  const wire=fs.readFileSync(path.join(root,'src','data','workerAiClientService.ts'),'utf8');
  const parsed=ts.createSourceFile('workerAiClientService.ts',wire,ts.ScriptTarget.ES2022,true);
  const service=parsed.statements.flatMap(s=>ts.isVariableStatement(s)?Array.from(s.declarationList.declarations):[])
    .find(d=>d.name.getText(parsed)==='workerAiClientService');
  assert.ok(service&&ts.isObjectLiteralExpression(service.initializer));
  const patch=service.initializer.properties.find(p=>p.name?.getText(parsed)==='patch');
  assert.ok(patch);
  const js=ts.transpileModule('const service={'+patch.getText(parsed)+'};', {compilerOptions:{target:ts.ScriptTarget.ES2022}}).outputText;
  const calls=[];
  const fn=new Function('uuid','revision','record','exact','text','failure','ERRORS','call','decodeWorkerAiSnapshot',js+'\nreturn service.patch;')(
    v=>v==='cid',v=>Number.isSafeInteger(v)&&v>=0,v=>v&&typeof v==='object'&&!Array.isArray(v)?v:null,
    (v,keys)=>Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k)),
    (v,max)=>typeof v==='string'&&v.length<=max,(kod,poruka)=>({ok:false,kod,poruka}),{WORKER_AI_PATCH_INVALID:'invalid'},
    (...args)=>{calls.push(args);return Promise.resolve({ok:true});},()=>null);
  for(const value of [null,[],{}, {displayName:''},{displayName:'   '},{displayName:'M\nN'},{displayName:'x'.repeat(161)},
    {displayName:'M',availability:{}},{displayName:'M',location:{}},{bio:'opis'},{skills:['x']},
    {tools:[]},{vehicles:[]},{licenses:[]},{teamCapacity:1},{workAreas:[]}]) {
    assert.equal((await fn('cid',2,value)).kod,'WORKER_AI_PATCH_INVALID');
  }
  assert.equal((await fn('wrong',2,{displayName:'M'})).ok,false);
  assert.equal((await fn('cid',-1,{displayName:'M'})).ok,false);
  assert.deepEqual(calls,[]);
  assert.equal((await fn('cid',2,{displayName:'M'})).ok,true);
  assert.equal(calls.length,1);
  assert.equal(calls[0][0],'rpc_patch_worker_ai');
  assert.deepEqual(calls[0][1],{p_conversation_id:'cid',p_expected_revision:2,p_patch:{displayName:'M'}});
  assert.equal(calls[0][3],true);
});

test('no direct legacy skill addition remains in client source; signed offer and JA MOGU fallback remain',()=>{
  const hits=files.filter(f=>/\b(?:WorkerSkillAddition|addSkill)\b/.test(f.text)).map(f=>f.file);
  assert.deepEqual(hits,[]);
  const offer=fs.readFileSync(path.join(root,'src/ui/workerProfile/ApplicationServiceOffer.tsx'),'utf8');
  assert.match(offer,/applicationServiceOfferV2Built\(\) \? <ApplicationServiceOffer/);
  assert.match(offer,/<ApplicationServiceSuggestion/);
  const service=fs.readFileSync(path.join(root,'src/data/applicationServiceClientService.ts'),'utf8');
  assert.match(service,/workerAiClientService\.save\(value\.review, input\.applicationId\)/);
});

test('AI-12.15 saved owned profile admits only current facts; retired V1 columns never gate or leak into the screen',()=>{
 const ts=require('typescript');
 const src=fs.readFileSync(path.join(root,'src/data/ownedWorkerProfileProjection.ts'),'utf8');
 const js=ts.transpileModule(src,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
 const module={exports:{}};
 const deps={'../contracts/workerAreas':{decodeWorkerAreas:v=>Array.isArray(v)?v:null},'./serverReceipt':{record:v=>v&&typeof v==='object'&&!Array.isArray(v)?v:null,sameId:(a,b)=>a===b,uuid:v=>typeof v==='string'&&v.length===36}};
 new Function('require','module','exports',js)(id=>{assert.ok(Object.hasOwn(deps,id));return deps[id];},module,module.exports);
 const decode=module.exports.decodeOwnedWorkerProfile,account='00000000-0000-4000-8000-000000000001',id='00000000-0000-4000-8000-000000000002';
 const base={id,account_id:account,kind:'WORKER',profile_status:'ACTIVE',display_name:'Milan',city:'Novi Sad',bio:'Opis',skills:['Lektura'],radius_km:20};
 const expected={profile:{id,ime:'Milan',grad:'Novi Sad',biografija:'Opis',vestine:['Lektura'],stanje:'ACTIVE',radijusKm:20}};
 assert.deepEqual(decode(base,account),expected);
 assert.deepEqual(decode({...base,tools:[],vehicles:[],licenses:[],team_capacity:3,capacity_revision:'old',available_now:true},account),expected);
 assert.deepEqual(decode({...base,tools:7,team_capacity:null,capacity_revision:false,availability:{broken:true}},account),expected);
 assert.deepEqual(decode({...base,work_areas:[]},account),{profile:{...expected.profile,workAreas:[]}});
 assert.deepEqual(decode(null,account),{profile:null});
 for(const patch of [{account_id:id},{kind:'REQUESTER'},{profile_status:'UNKNOWN'},{radius_km:0},{skills:[7]},{bio:7},{work_areas:{}}])assert.equal(decode({...base,...patch},account),null);
 assert.equal(decode([],account),null);
 const live=fs.readFileSync(path.join(root,'src/data/supabaseIzvor.ts'),'utf8');
 assert.match(live,/decodeOwnedWorkerProfile\(raw, account\.accountId\)/);
 const home=fs.readFileSync(path.join(root,'src/data/homeSnapshot.ts'),'utf8');
 assert.doesNotMatch(home,/dostupanOdmah|availableNow/);
 const types=fs.readFileSync(path.join(root,'src/contracts/projections.ts'),'utf8');
 const active=types.slice(types.indexOf('export type RadnikProfilProjekcija'),types.indexOf('/**',types.indexOf('export type RadnikProfilProjekcija')));
 assert.doesNotMatch(active,/alati|vozila|licence|dostupanOdmah|kapacitetTima|capacityRevision/);
});
