'use strict';
// Execute the actual Worker handler with the existing HTTP-only test fixtures.
// No provider call, private hosted context, SQL write or model-accuracy claim.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');

const harnessPath = path.join(__dirname, 'conversation-intent-integration.test.cjs');
const harnessSource = fs.readFileSync(harnessPath, 'utf8');
const harnessAst = ts.createSourceFile(harnessPath, harnessSource, ts.ScriptTarget.Latest, true, ts.ScriptKind.JS);
let fixtures = harnessAst.statements.filter(node => ts.isVariableStatement(node) || ts.isFunctionDeclaration(node))
  .map(node => node.getText(harnessAst)).join('\n');
// Only add a raw-body option at the MOCK provider boundary. This permits the
// real stream parser to reject malformed JSON before analyzeOutput is reached.
const providerMockText = 'text: JSON.stringify(output)';
assert.equal(fixtures.split(providerMockText).length, 2, 'one mock provider body boundary');
fixtures = fixtures.replace(providerMockText, "text: typeof options.providerRaw === 'string' ? options.providerRaw : JSON.stringify(output)");
const { handlerHarness, providerWorker } = new Function('require', '__dirname', fixtures +
  '\nreturn {handlerHarness,providerWorker};')(require, __dirname);

const PRIVATE = 'PRIVATNI_TEST_SADRZAJ_NIKAD_U_LOG_387';
const PRIVATE_KEY = 'PRIVATNO_IME_POLJA_916';
const TEXT = 'Dostupan sam svakog dana od 8 do 22. ' + PRIVATE;
const AVAILABILITY = { ruleChanges: [{ ruleId: null, weekdays: [0, 1, 2, 3, 4, 5, 6],
  value: { startTime: '08:00', endTime: '22:00', startsOn: '2026-11-07', endsOn: null, label: PRIVATE, active: true } }] };
const weeklyOutput = extra => providerWorker('WORKER_AVAILABILITY', TEXT, {
  assistantMessage: PRIVATE, patch: {},
  taxonomyDecisions: [], serviceModeChangesJson: '[]', ...extra,
});
const run = (output, options = {}) => handlerHarness('WORKER', TEXT, output,
  { singlePass: true, skills: ['Lektura tekstova'], ...options }).run();
const gates = result => result.logs.filter(row => row[0] === 'WORKER_OUTPUT_GATE');

function privateLogsAbsent(result) {
  const encoded = JSON.stringify(result.logs);
  assert.equal(encoded.includes(PRIVATE), false, 'no user/provider text or field values in logs');
  assert.equal(encoded.includes(PRIVATE_KEY), false, 'no untrusted patch/top-level keys in logs');
  for (const row of gates(result)) {
    assert.equal(row.length, 3);
    assert.ok(['JSON', 'INTENT', 'OUTPUT', 'SERVICES', 'AVAILABILITY', 'AREA'].includes(row[1]));
    assert.ok(['JSON_SYNTAX', 'OUTPUT_SHAPE', 'GATE_FAILED'].includes(row[2]));
  }
}

function rejectedAfterOneDispatch(result, expectedGate) {
  assert.equal(result.status, 200);
  assert.equal(result.events[0].kind, 'accepted');
  assert.equal(result.events.at(-1).kind, 'safe_error');
  assert.equal(result.events.at(-1).code, 'AI_TURN_NOT_CONFIRMED');
  assert.equal(result.events.some(row => row.kind === 'final'), false);
  assert.equal(result.events.some(row => Object.hasOwn(row, 'conversationIntent')), false);
  assert.equal(result.writes.length, 0, 'invalid output never reaches completion');
  assert.equal(result.calls.filter(call => call.name.endsWith(':streamGenerateContent')).length, 1);
  assert.equal(result.calls.filter(call => call.name === 'rpc_dispatch_worker_ai_turn_service').length, 1);
  assert.equal(result.calls.filter(call => call.name === 'rpc_fail_worker_ai_turn_service').length, 1);
  assert.equal(result.calls.filter(call => call.name === 'rpc_ai_test_record_usage_service').length, 1,
    'known paid usage survives local output rejection');
  assert.deepEqual(gates(result), expectedGate ? [expectedGate] : []);
  privateLogsAbsent(result);
}

test('Worker diagnostic: top-level output rejection logs only a closed stage and code', async () => {
  const result = await run(weeklyOutput({ [PRIVATE_KEY]: PRIVATE }));
  rejectedAfterOneDispatch(result, ['WORKER_OUTPUT_GATE', 'OUTPUT', 'OUTPUT_SHAPE']);
  assert.ok(result.logs.some(row => row[0] === 'AI_PHASE_MS' && row[1] === 'PROVIDER' && row[3] === 'SUCCEEDED'));
});

test('Worker diagnostic: empty areaRequests remains invalid while another edit can complete', async () => {
  const result = await run(providerWorker('WORKER_AREA', TEXT, {
    patch: { displayName: 'Ana', areaRequests: [] }, taxonomyDecisions: [], serviceModeChangesJson: '[]' }),
  { correctionReply: 'Područje nije potvrđeno. Koja mesta ste mislili?' });
  assert.equal(result.events.at(-1).kind, 'final');
  assert.equal(result.writes.length, 1);
  assert.deepEqual(result.writes[0].args.p_output.patch, { displayName: 'Ana' });
  assert.equal(result.writes[0].args.p_output.safety, 'CLARIFY');
  assert.equal(result.calls.some(call => /locationiq/i.test(call.url)), false);
  assert.deepEqual(gates(result), []);
  privateLogsAbsent(result);
});

test('Worker diagnostic: malformed area with private content never reaches logs or geocoding', async () => {
  const result = await run(providerWorker('WORKER_AREA', TEXT, { patch: {
    areaRequests: [{ kind: 'CITY', countryCode: 'RS', query: PRIVATE, radiusKm: null, [PRIVATE_KEY]: PRIVATE }] },
    taxonomyDecisions: [], serviceModeChangesJson: '[]' }),
  { correctionReply: 'Područje nije potvrđeno. Koja mesta ste mislili?' });
  assert.equal(result.events.at(-1).kind, 'final');
  assert.equal(result.writes.length, 1);
  assert.deepEqual(result.writes[0].args.p_output.patch, {});
  assert.equal(result.writes[0].args.p_output.safety, 'CLARIFY');
  assert.equal(result.calls.some(call => /locationiq/i.test(call.url)), false);
  assert.deepEqual(gates(result), []);
  privateLogsAbsent(result);
});

test('Worker diagnostic: retired calendar intent never reaches the writer or private logs', async () => {
  for (const availabilityChange of [
    { kind: 'PATCH', evidence: TEXT },
    { kind: 'PATCH', scope: PRIVATE, evidence: TEXT },
    { kind: 'PATCH', scope: 'WEEKLY', evidence: { [PRIVATE_KEY]: PRIVATE } },
  ]) {
    const result = await run(weeklyOutput({ availabilityChange }));
    rejectedAfterOneDispatch(result, ['WORKER_OUTPUT_GATE', 'OUTPUT', 'OUTPUT_SHAPE']);
  }
});

test('Worker diagnostic: real stream JSON rejection stays in PROVIDER and records known usage', async () => {
  const providerRaw = '{"assistantMessage":' + JSON.stringify(PRIVATE) + ',"patch":';
  const result = await run(weeklyOutput(), { providerRaw });
  rejectedAfterOneDispatch(result, null);
  assert.ok(result.logs.some(row => row[0] === 'AI_PHASE_MS' && row[1] === 'PROVIDER' && row[3] === 'FAILED'));
});

test('Worker diagnostic: clean seven-day reply completes without a calendar write', async () => {
  const result = await run(weeklyOutput());
  assert.equal(result.events.at(-1).kind, 'final');
  assert.equal(result.events.at(-1).turn.state, 'SUCCEEDED');
  assert.equal(result.writes.length, 1);
  assert.deepEqual(result.writes[0].args.p_output.patch, {});
  assert.equal(result.calls.filter(call => call.name.endsWith(':streamGenerateContent')).length, 1);
  assert.equal(result.calls.filter(call => call.name === 'rpc_fail_worker_ai_turn_service').length, 0);
  assert.deepEqual(gates(result), []);
  privateLogsAbsent(result);
});

test('Worker safety holds writes while keeping a truthful Gemini explanation', async () => {
  for (const safety of ['REVIEW', 'BLOCK']) {
    const reply = safety === 'REVIEW'
      ? 'Ovaj zahtev zahteva proveru; nacrt sada nije promenjen.'
      : 'Ne mogu da pomognem sa tim zahtevom. Možete opisati drugu uslugu.';
    const result = await run(providerWorker('WORKER_OFFER', TEXT, {
      safety, assistantMessage: reply, claimsUnperformedAction: false,
      patch: { bio: 'Novi nepotvrđeni opis.' }, taxonomyDecisions: [], serviceModeChangesJson: '[]',
    }));
    assert.equal(result.events.at(-1).kind, 'final');
    assert.equal(result.writes.length, 1);
    assert.equal(result.writes[0].args.p_output.safety, safety);
    assert.deepEqual(result.writes[0].args.p_output.patch, {});
    assert.equal(result.writes[0].args.p_output.assistantMessage, reply);
    assert.equal(result.calls.filter(call => call.name.endsWith(':streamGenerateContent')).length, 1);
  }
});

test('Worker safety falls back when Gemini claims an unperformed action or omits its truth marker', async () => {
  for (const truthMarker of [true, undefined]) {
    const result = await run(providerWorker('WORKER_OFFER', TEXT, {
      safety: 'BLOCK', assistantMessage: 'Sačuvao sam profil.',
      ...(truthMarker === undefined ? {} : { claimsUnperformedAction: truthMarker }),
      patch: { bio: 'Novi nepotvrđeni opis.' }, taxonomyDecisions: [], serviceModeChangesJson: '[]',
    }));
    assert.equal(result.events.at(-1).kind, 'final');
    assert.equal(result.writes.length, 1);
    assert.equal(result.writes[0].args.p_output.safety, 'BLOCK');
    assert.deepEqual(result.writes[0].args.p_output.patch, {});
    assert.match(result.writes[0].args.p_output.assistantMessage, /nacrt nije promenjen/);
    assert.doesNotMatch(result.writes[0].args.p_output.assistantMessage, /Sačuvao sam/);
    assert.equal(result.calls.filter(call => call.name.endsWith(':streamGenerateContent')).length, 1);
  }
});

test('Worker provider request excludes the retired calendar from its schema and prompt', async () => {
  const result=await run(weeklyOutput());
  const request=result.calls.find(call=>call.name.endsWith(':streamGenerateContent')).args;
  const schema=request.generationConfig.responseSchema;
  assert.equal(Object.hasOwn(schema.properties,'availabilityChange'),false);
  assert.equal(Object.hasOwn(schema.properties.patch.properties,'availability'),false);
  assert.equal(Object.hasOwn(schema.properties.patch.properties,'location'),false);
  assert.ok(!schema.required.includes('availabilityChange'));
  assert.ok(!schema.properties.patch.required?.includes('availability'));
  const instruction=request.systemInstruction.parts.map(part=>part.text).join('\n');
  assert.match(instruction,/TERMINI: Nedeljna\/ručna dostupnost nije deo profila ni preporuka\. Ne pitajte\/upisujte raspored/);
  assert.equal(instruction.match(/TERMINI: Nedeljna\/ručna dostupnost/g)?.length,1);
  assert.match(instruction,/Omit retired availabilityChange, patch\.availability and patch\.location/);
  assert.equal(result.calls.filter(call=>call.name.endsWith(':streamGenerateContent')).length,1);
  privateLogsAbsent(result);
});

test('Worker rejects obsolete calendar operations even beside a biography edit', async () => {
  const oldWindow='00000000-0000-4000-8000-000000000012';
  const text='Opis: Radim lekturu. Dostupan sam svakog dana od 8 do 22. Uklonite prethodno pogrešan termin samo za danas.';
  for(const calendar of [
    {windowsUpsert:[],windowIdsRemove:[oldWindow]},
    {ruleChanges:[],windowsUpsert:[],windowIdsRemove:[oldWindow]},
  ]) {
    const result=await handlerHarness('WORKER',text,providerWorker('WORKER_BIO',text,{
      patch:{bio:'Radim lekturu.',availability:calendar},
      availabilityChange:{kind:'PATCH',scope:'MIXED',evidence:text},
      taxonomyDecisions:[],serviceModeChangesJson:'[]',
    }),{singlePass:true,skills:['Lektura tekstova']}).run();
    assert.equal(result.events.at(-1).kind,'safe_error');
    assert.equal(result.writes.length,0);
    assert.equal(result.calls.filter(call=>call.name.endsWith(':streamGenerateContent')).length,1,'no repair model call');
    privateLogsAbsent(result);
  }
});

test('Worker full daily correction with retired calendar output is rejected', async () => {
  const text='Доступан сам сваког дана од 8 до 22. Уклоните претходни погрешан термин само за данас.';
  const calendar={ruleChanges:AVAILABILITY.ruleChanges,windowsUpsert:[],
    windowIdsRemove:['00000000-0000-4000-8000-000000000012']};
  const result=await handlerHarness('WORKER',text,providerWorker('WORKER_AVAILABILITY',text,{
    patch:{availability:calendar},availabilityChange:{kind:'PATCH',scope:'MIXED',evidence:text},
    taxonomyDecisions:[],serviceModeChangesJson:'[]',
  }),{singlePass:true,skills:['Lektura tekstova']}).run();
  rejectedAfterOneDispatch(result, ['WORKER_OUTPUT_GATE', 'OUTPUT', 'OUTPUT_SHAPE']);
});

test('Worker diagnostic: a pure question cannot launder retired output fields', async () => {
  const question = 'Kako da promenim raspored? ' + PRIVATE;
  const output = providerWorker('QUESTION', question, { assistantMessage: PRIVATE,
    patch: { availability: { [PRIVATE_KEY]: PRIVATE }, areaRequests: [] },
    availabilityChange: { kind: 'PATCH', scope: PRIVATE, evidence: TEXT },
    taxonomyDecisions: [], serviceModeChangesJson: '[]' });
  const result = await handlerHarness('WORKER', question, output, { singlePass: true }).run();
  rejectedAfterOneDispatch(result, ['WORKER_OUTPUT_GATE', 'OUTPUT', 'OUTPUT_SHAPE']);
});

test('Worker diagnostic: local JSON catch is closed even when diagnostics themselves fail', () => {
  // Defensive local boundary only: the actual transport test above establishes
  // that malformed hosted JSON normally never reaches analyzeOutput.
  const file = path.join(__dirname, '../supabase/functions/uskoci-worker-interview/index.ts');
  const source = fs.readFileSync(file, 'utf8');
  const ast = ts.createSourceFile(file, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TS);
  const expressions = [];
  const visit = node => {
    if (ts.isVariableDeclaration(node) && node.name.getText(ast) === 'analyzeOutput') expressions.push(node.initializer.getText(ast));
    ts.forEachChild(node, visit);
  };
  visit(ast); assert.equal(expressions.length, 1);
  const code = ts.transpileModule('module.exports = (' + expressions[0] + ');', {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText;
  for (const diagnosticFailure of [false, true]) {
    const logs = [], mod = { exports: {} };
    const console = { warn: (...args) => { logs.push(args); if (diagnosticFailure) throw Error(PRIVATE); } };
    new Function('module', 'console', code)(mod, console);
    assert.throws(() => mod.exports('{"' + PRIVATE_KEY + '":'), { message: 'WORKER_AI_INVALID' });
    assert.deepEqual(logs, [['WORKER_OUTPUT_GATE', 'JSON', 'JSON_SYNTAX']]);
    privateLogsAbsent({ logs });
  }
});

test('retired profile keys are rejected at the real Worker boundary', async () => {
  const text='Imam sopstveni alat.';
  const reply='Opis možete da pregledate i dopunite.';
  // Compare otherwise identical turns. Independent readiness/mode validation
  // may legitimately ask a question; retired fields must not change that reply.
  const fixture=legacy=>handlerHarness('WORKER',text,providerWorker('WORKER_BIO',text,{
    assistantMessage:reply,patch:{...legacy,bio:text},taxonomyDecisions:[],serviceModeChangesJson:'[]'
  }),{singlePass:true,skills:['Lektura tekstova']}).run();
  const clean=await fixture({});
  assert.equal(clean.events.at(-1).kind,'final');
  assert.equal(clean.writes.length,1);
  assert.deepEqual(clean.writes[0].args.p_output.patch,{bio:text});
  for (const legacy of [{tools:['alat']},{vehicles:['kombi']},{tools:[],vehicles:[]}]) {
    const result=await fixture(legacy);
    assert.equal(result.events.at(-1).kind,'safe_error');
    assert.equal(result.writes.length,0);
    privateLogsAbsent(result);
  }
});

test('new Worker response omits retired fields and still persists one independent edit',async()=>{
  const output=providerWorker('WORKER_BIO', 'Radim lekturu.', {assistantMessage:'U redu.',patch:{bio:'Radim lekturu.'},taxonomyDecisions:[],serviceModeChangesJson:'[]'});
  const result=await handlerHarness('WORKER','Radim lekturu.',output,{singlePass:true,skills:['Lektura tekstova']}).run();
  assert.equal(result.events.at(-1).kind,'final');
  assert.equal(result.writes.length,1);
  assert.equal(result.writes[0].args.p_output.patch.bio,'Radim lekturu.');
  assert.equal(Object.hasOwn(result.writes[0].args.p_output.patch,'availability'),false);
  assert.equal(result.calls.filter(call=>call.name.endsWith(':streamGenerateContent')).length,1);
});

// AI-11.6a: run the actual area resolution branch with a deterministic resolver.
test('Worker territory resolution never authors or appends a biography',async()=>{
  const source=fs.readFileSync(path.join(__dirname,'../supabase/functions/uskoci-worker-interview/index.ts'),'utf8');
  const ast=ts.createSourceFile('index.ts',source,ts.ScriptTarget.ES2022,true,ts.ScriptKind.TS);
  const nodes=[]; const visit=node=>{
    if(ts.isIfStatement(node)&&node.expression.getText(ast)==="Object.hasOwn(output.patch,'areaRequests')")nodes.push(node);
    ts.forEachChild(node,visit);
  };visit(ast);assert.equal(nodes.length,1);
  const code=ts.transpileModule('async function run(output,resolveWorkerAreas,Deno,boundedJson,completionSignal,ownedAreas,workerAreaFailureReply,biographyAuthorized=false){let areaCheckFailed=false,areaFailure=null;'+nodes[0].getText(ast)+';return output;}',{compilerOptions:{target:ts.ScriptTarget.ES2022}}).outputText;
  const {WORKER_AREA_LOOKUP_DEADLINE_MS}=await import('../supabase/functions/_shared/workerAreaResolver.mjs');
  const boundaryChecks=[];let boundaryFailure=false;
  const ensureWorkerCityBoundaries=async(checked,options)=>{
    boundaryChecks.push(checked);
    assert.equal(typeof options.readReferences,'function');
    assert.equal(typeof options.storeReference,'function');
    assert.ok(Number.isFinite(options.deadlineAt));
    if(boundaryFailure)throw Error('WORKER_AREA_BOUNDARY_UNRESOLVED');
  };
  // This focused biography fixture owns both geographic dependencies explicitly.
  // Their actual provider/cache admission is covered by worker-locality-boundary.
  const run=new Function('ensureWorkerCityBoundaries','WORKER_AREA_LOOKUP_DEADLINE_MS','rpc',code+';return run;')(
    ensureWorkerCityBoundaries,WORKER_AREA_LOOKUP_DEADLINE_MS,async()=>{throw Error('Unexpected geographic RPC in biography fixture');});
  const areas=[{kind:'CITY',city:'Novi Sad'},{kind:'CITY',city:'Beograd'}];
  for(const patch of [{areaRequests:areas,displayName:'Ana'},{areaRequests:areas,bio:'Radim lekturu.'},{areaRequests:areas,bio:'Radim lekturu u Novom Sadu.'},{areaRequests:areas,bio:'',skills:['Lektura']}]) {
    const out=await run({safety:'ALLOW',patch,assistantMessage:'U redu.'},async()=>areas,{env:{get:()=>undefined}},null,null,[],()=>{throw Error('unexpected failure')});
    const {areaRequests,...independent}=patch;
    assert.deepEqual(out.patch,{...independent,workAreas:areas});assert.equal(out.assistantMessage,'U redu.');
  }
  assert.deepEqual(boundaryChecks,[areas,areas,areas,areas]);
  const fail=await run({safety:'ALLOW',patch:{areaRequests:areas,bio:'Novo područje.',displayName:'Ana',skills:['Lektura']},assistantMessage:'U redu.'},async()=>{throw Error('WORKER_AREA_UNAVAILABLE')},{env:{get:()=>undefined}},null,null,[],()=> 'Proverite područje.');
  assert.deepEqual(fail.patch,{displayName:'Ana',skills:['Lektura']});assert.equal(fail.safety,'CLARIFY');assert.equal(fail.assistantMessage,'Proverite područje.');
  const independentBio=await run({safety:'ALLOW',patch:{areaRequests:areas,bio:'Radim lekturu.',displayName:'Ana'},assistantMessage:'U redu.'},async()=>{throw Error('WORKER_AREA_UNAVAILABLE')},{env:{get:()=>undefined}},null,null,[],()=> 'Proverite područje.',true);
  assert.deepEqual(independentBio.patch,{bio:'Radim lekturu.',displayName:'Ana'});
  assert.equal(independentBio.safety,'CLARIFY');assert.equal(independentBio.assistantMessage,'Proverite područje.');
  boundaryFailure=true;
  for(const authorized of [false,true]){
    const unresolved=await run({safety:'ALLOW',patch:{areaRequests:areas,bio:'Radim lekturu.',displayName:'Ana'},assistantMessage:'U redu.'},
      async()=>areas,{env:{get:()=>undefined}},null,null,[],()=> 'Potvrdite područje.',authorized);
    assert.deepEqual(unresolved.patch,authorized?{bio:'Radim lekturu.',displayName:'Ana'}:{displayName:'Ana'});
    assert.equal(unresolved.safety,'CLARIFY');assert.equal(unresolved.assistantMessage,'Potvrdite područje.');
  }
});
