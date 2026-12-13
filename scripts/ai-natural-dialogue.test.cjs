'use strict';
// Controlled model outputs through the actual Edge guards, without provider I/O.
// These prove admission and response behavior, not live-model comprehension.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');
const root = path.resolve(__dirname, '..');
const source = fs.readFileSync(path.join(root, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
const parsed = ts.createSourceFile('index.ts', source, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TS);
const names = ['serbiaTimeParts', 'serbiaMidnight', 'serverTimeContext', 'validTimestamp', 'guardTimestampProposals', 'normalizeLocationPoint', 'unfoldPointAliases', 'normalizeAiGeographyProposal',
  'NEED_MISSING_WORDS', 'needMissingFacts', 'mapStepPending', 'needNextStepMessage', 'SLOT_NAME', 'slotName', 'needStepState', 'claimPlaceState', 'needProcessState', 'guardConversationTurn',
  'RELATIVE_KINDS', 'shortDate', 'dayAfter', 'relativeScheduleWindow', 'relativeScheduleConflict', 'rejectRelativeSchedule', 'settleSchedule', 'settleAdmittedSchedule', 'effectiveNeedFacts', 'needTurnPersistenceProposals',
  'PRICE_MODES', 'PRICE_BASES', 'SCHEDULE_KINDS', 'interviewFactKeySet', 'DIALOGUE_VALUES', 'SCHEDULE_LIMITS',
  'parseSafety', 'rejectManualOnlyFacts', 'valueMatchesType', 'valueMatchesContract', 'parseV2Output'];
const code = names.map(name => {
  const node = parsed.statements.find(n => ts.isFunctionDeclaration(n) && n.name?.text === name
    || ts.isVariableStatement(n) && n.declarationList.declarations.some(d => d.name.getText(parsed) === name));
  assert.ok(node, `Actual Edge guard ${name} exists`);
  return node.getText(parsed);
}).join('\n');
const js = ts.transpileModule(code, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS } }).outputText;
function contract(relative) {
  const source=fs.readFileSync(path.join(root,relative),'utf8');
  const compiled=ts.transpileModule(source,{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
  const exports={}; new Function('exports',compiled)(exports); return exports;
}
const sandbox = {
  Date, Intl,
  GEOGRAPHY_MODES: new Set(['STATIONARY', 'POINT_TO_POINT', 'MULTI_STOP', 'AREA_BASED', 'REMOTE']),
  sameFactValue: (a, b) => JSON.stringify(a) === JSON.stringify(b),
  decodeServiceHandoff: require('../supabase/functions/_shared/serviceHandoff.mjs').decodeServiceHandoff,
  clarificationQuestion: require('../supabase/functions/_shared/conversationIntent.mjs').clarificationQuestion,
  calendarInstant: contract('src/lib/calendarTime.ts').calendarInstant,
  NEED_FACT_V2_DEFINITIONS: contract('src/contracts/needFactsV2.ts').NEED_FACT_V2_DEFINITIONS,
  INTERVIEW_NEED_FACT_V2_KEYS: contract('src/contracts/needFactsV2.ts').AI_PROPOSABLE_NEED_FACT_V2_KEYS,
  isNeedFactV2Key: contract('src/contracts/needFactsV2.ts').isNeedFactV2Key,
  mapCanOpen: contract('src/contracts/placeReadiness.ts').mapCanOpen,
  placeStateForAi: contract('src/contracts/placeReadiness.ts').placeStateForAi,
  confirmedSlots: contract('src/contracts/placeReadiness.ts').confirmedSlots,
  placeSlots: contract('src/contracts/placeReadiness.ts').placeSlots,
  cleanGeography: v => v,
  exact: (v, keys) => !!v && typeof v === 'object' && !Array.isArray(v) && Object.keys(v).length === keys.length && keys.every(k => Object.hasOwn(v, k)),
};
vm.runInNewContext(js + '\nthis.run = guardConversationTurn; this.time = serverTimeContext; this.normalizeGeo = normalizeAiGeographyProposal; this.state = needProcessState; this.claimPlace = claimPlaceState; this.settle = (turn, facts, now, ps, stated = turn.proposals) => settleSchedule(turn, stated, facts, now, ps); this.persist = needTurnPersistenceProposals; this.parse = parseV2Output; this.admit = settleAdmittedSchedule; this.effective = effectiveNeedFacts;', sandbox);
const time = sandbox.time(new Date('2026-11-09T11:00:00Z'));
const fact = (key, value, evidence = '') => ({ key, value, evidence, confidence: 1, displayValue: String(value) });
const active = entries => entries.map(([key, value]) => ({fact_key: key, fact_value: value, status: 'CONFIRMED'}));
const turn = (assistantMessage, proposals = [], questionKey = '', next = 'ASK') => ({
  safety: 'ALLOW', assistantMessage, proposals,
  dialogue: { next, questionKey, taskRelation: 'CONTINUE', priceUnit: 'UNSPECIFIED', schedulePattern: 'UNSPECIFIED' },
});
// Dopuna 7: the application-deadline parameter is gone from the guard; the old slot stays here so callers keep their shape.
const run = (value, input, facts = [], history = [], currentTime = time, _retiredDeadlineSlot = false, placeState = null, finishRequested = false, replySafe = false) =>
  sandbox.run(value, input, history, facts, currentTime, undefined, placeState, finishRequested, replySafe);

test('Need finish follows the model intent, not a literal phrase, and keeps Gemini reply',()=>{
  const facts=active([['need.title','Čas francuskog'],['need.category','Časovi francuskog'],['need.description','Potrebni su časovi francuskog.'],
    ['need.people_needed',1],['need.price_mode','OFFERS'],['need.schedule_kind','FLEXIBLE'],['need.task_country_code','RS'],
    ['need.task_geography',{mode:'STATIONARY',start:{city:'Novi Sad'}}]]);
  const phrase='Možemo da pogledamo zadatak kad stignete.';
  const next=turn('Naravno, pogledajte zadatak i potvrdite uslove.',[],'','ASK');
  const semantic=run(next,phrase,facts,[],time,false,null,true);
  assert.equal(semantic.dialogue.next,'REVIEW');
  assert.equal(semantic.assistantMessage,next.assistantMessage);
  assert.deepEqual(semantic.proposals,[]);
  const ordinary=run(next,phrase,facts);
  assert.equal(ordinary.dialogue.next,'ASK');
  const inventedPrice=run(turn(next.assistantMessage,[fact('need.price_rsd',999,phrase)],'','ASK'),phrase,facts,[],time,false,null,true);
  assert.equal(inventedPrice.proposals.some(proposal=>proposal.key==='need.price_rsd'),false);
  const mapTurn={...next,locationAction:'CONTINUE'};
  const onMap=sandbox.run(mapTurn,phrase,[],facts,time,{phase:'PROPOSAL'}, {confirmedSlots:[]},true);
  assert.equal(onMap.locationAction,'CONTINUE');
  assert.match(onMap.assistantMessage,/mapi/i,'finishing cannot bypass the unconfirmed point');
  const missingPrice=facts.filter(item=>item.fact_key!=='need.price_mode');
  const asksPrice=run(turn('Da li želite da navedete cenu ili da tražite ponude?',[],'need.price_mode','ASK'),phrase,missingPrice,[],time,false,null,true);
  assert.equal(asksPrice.dialogue.next,'ASK');
  assert.equal(asksPrice.dialogue.questionKey,'need.price_mode');
  assert.equal(asksPrice.assistantMessage,'Da li želite da navedete cenu ili da tražite ponude?');
  const unclear=turn('Da li je ovo jedna usluga ili dve?',[],'need.description','CLARIFY');
  unclear.safety='CLARIFY';
  const clarification=run(unclear,phrase,facts,[],time,false,null,true);
  assert.equal(clarification.dialogue.next,'CLARIFY');
  assert.equal(clarification.assistantMessage,unclear.assistantMessage);
});

test('Need finish accepts Gemini paraphrases for missing presentation from the known description',()=>{
  const facts=active([['need.description','Potrebna pomoć oko nošenja kutija iz podruma.'],
    ['need.people_needed',1],['need.price_mode','OFFERS'],['need.schedule_kind','FLEXIBLE'],
    ['need.task_country_code','RS'],['need.task_geography',{mode:'REMOTE'}],['need.handoff',{required:false}]]);
  const reply='Opis zadatka je spreman za Vaš pregled.';
  const proposals=[fact('need.title','Prenošenje kutija iz podruma','prenošenje kutija'),
    fact('need.category','Nošenje stvari','prenošenje kutija'),
    fact('need.description','Drugi posao','drugi posao')];
  const out=run(turn(reply,proposals,'','REVIEW'),'To je sve.',facts,[],time,false,null,true,true);
  assert.deepEqual(Array.from(out.proposals,p=>p.key),['need.title','need.category']);
  assert.equal(out.assistantMessage,reply);
  assert.equal(out.dialogue.next,'REVIEW');
});

test('WI-30: a rejected place keeps Gemini’s safe question without claiming it was saved', async () => {
  const node = parsed.statements.find(n => ts.isFunctionDeclaration(n) && n.name?.text === 'rejectedGeographyReply');
  assert.ok(node, 'exercise the real Need Edge reply guard');
  const { clarificationQuestion } = await import('../supabase/functions/_shared/conversationIntent.mjs');
  const scope = { clarificationQuestion };
  vm.runInNewContext(ts.transpileModule(node.getText(parsed), {
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
  }).outputText + '\nthis.reply = rejectedGeographyReply;', scope);
  const dialogue = { next: 'ASK', questionKey: 'need.task_geography' };
  const clear = scope.reply({ assistantMessage: 'Lokacija je sačuvana. Koju ulicu ili orijentir da potražimo?', dialogue });
  assert.equal(clear.assistantMessage, 'Koju ulicu ili orijentir da potražimo?');
  assert.equal(clear.questionKey, 'need.task_geography');
  const unsafe = scope.reply({ assistantMessage: 'Mesto je potvrđeno, možete objaviti zadatak.', dialogue });
  // The unsafe claim is dropped and the place is asked as one real question (WI-30 probe 06.12).
  assert.equal(unsafe.assistantMessage, 'Nisam uspeo da zabeležim to mesto. Možete ga označiti na mapi ili ga opisati malo drugačije.');
  assert.doesNotMatch(unsafe.assistantMessage, /potvrđen|sačuvan|objav/);
  assert.equal(unsafe.next, 'ASK');
  assert.equal(unsafe.questionKey, 'need.task_geography');
});

test('WI-30: an abbreviation inside the model question does not cut it in half (DEV probe 06.12)', async () => {
  const { clarificationQuestion } = await import('../supabase/functions/_shared/conversationIntent.mjs');
  assert.equal(clarificationQuestion('Zabeležio sam termin. Možete li potvrditi gde je gradilište u Ovči (npr. ulica ili bliža odrednica), i da li imate budžet?'),
    'Možete li potvrditi gde je gradilište u Ovči (npr. ulica ili bliža odrednica), i da li imate budžet?');
  assert.equal(clarificationQuestion('Lokacija je sačuvana. Koju ulicu, tj. orijentir, da potražimo?'), 'Koju ulicu, tj. orijentir, da potražimo?');
  assert.equal(clarificationQuestion('Lokacija je sačuvana.'), null);
});

test('task intake prompt rewrites the whole task only for an explicit scope replacement', async () => {
  const node = parsed.statements.find(n => ts.isFunctionDeclaration(n) && n.name?.text === 'v2Instruction');
  assert.ok(node, 'actual Need v2Instruction exists');
  const factContract = contract('src/contracts/needFactsV2.ts');
  const { needConversationIntentInstruction } = await import('../supabase/functions/_shared/needConversationIntentInstruction.mjs');
  const scope = {
    INTERVIEW_NEED_FACT_V2_KEYS: factContract.AI_PROPOSABLE_NEED_FACT_V2_KEYS,
    NEED_FACT_V2_DEFINITIONS: factContract.NEED_FACT_V2_DEFINITIONS,
    commonInstruction: () => [], needConversationIntentInstruction,
    needRuntimeContext: () => '', needFinishContext: () => '',
  };
  const compiled = ts.transpileModule(node.getText(parsed), {
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
  }).outputText;
  vm.runInNewContext(compiled + '\nthis.prompt = v2Instruction([], {}, false, false);', scope);
  const { serviceExecutionInstruction } = await import('../supabase/functions/_shared/serviceExecutionInstruction.mjs');
  const assembledNeedPrompt = `${scope.prompt}\n${serviceExecutionInstruction('NEED_SERVICE', false)}`;
  assert.match(assembledNeedPrompt, /Pickup\/shipping is handoff, not a work pin/);
  assert.doesNotMatch(assembledNeedPrompt, /Provider pickup\/shipping belongs to need\.handoff, not a work pin/,
    'the handoff/work-pin rule comes once from serviceExecutionInstruction');
  assert.match(scope.prompt, /claimsUnperformedAction=true.*prepared the review when the server state says it is not ready/);
  assert.match(scope.prompt, /rewrite the complete title and description from the correction/);
  assert.match(scope.prompt, /A date, price or location correction alone does not replace the task/);
  assert.match(scope.prompt, /clarify only distinctions that affect the work/);
  assert.match(scope.prompt, /NO fixed order for scope, place, time, people or budget/);
  assert.match(scope.prompt, /situation behind the request/);
  assert.match(scope.prompt, /Leave optional unanswered details for agreement/);
  assert.match(scope.prompt, /without requiring an exact quote/);
  assert.match(scope.prompt, /A scheduled event\/required working interval is fixed; a result\/delivery deadline is FLEXIBLE/);
  assert.match(scope.prompt, /REMOTE je isključivo način rada na daljinu u geografiji/);
  assert.match(scope.prompt, /samo kada korisnik izričito naglasi da nema nikakvog termina ili roka/);
  assert.match(scope.prompt, /online sastanak ili čas u zakazano vreme je FIXED_WINDOW/);
  assert.match(scope.prompt, /remote posao sa rokom je FLEXIBLE/);
  assert.match(scope.prompt, /FLEXIBLE=flexible choice with zero, one or two bounds/);
  assert.match(scope.prompt, /FLEXIBLE_RANGE=only a genuinely bounded choice/);
  assert.doesNotMatch(scope.prompt, /Prioritize missing scope, execution\/place, time, budget\/offers/);
});

test('Need finish context asks Gemini to derive missing presentation by meaning',()=>{
  const node=parsed.statements.find(n=>ts.isFunctionDeclaration(n)&&n.name?.text==='needFinishContext');
  assert.ok(node);
  const scope={};
  vm.runInNewContext(ts.transpileModule(node.getText(parsed),{
    compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
  }).outputText+'\nthis.context=needFinishContext;',scope);
  const prompt=scope.context(active([['need.description','Potrebna pomoć oko nošenja kutija iz podruma.']]));
  assert.match(prompt,/preformulišite naziv i kategoriju prema značenju opisa/u);
  assert.doesNotMatch(prompt,/doslovan isečak/u);
});

test('B: facts from the current message prevent a repeated people question', () => {
  const input = 'Treba mi pomoć za prenošenje ormara sutra u Novom Sadu, jedan čovek, nudim 2.000 dinara.';
  const proposals = [fact('need.title','Prenošenje ormara',input),fact('need.category','Nošenje nameštaja',input),
    fact('need.description','Prenošenje ormara',input), fact('need.people_needed',1,'jedan čovek'),
    fact('need.price_mode','MY_PRICE','nudim 2.000 dinara'), fact('need.price_rsd',2000,'2.000 dinara'),
    fact('need.schedule_kind','TOMORROW_FLEXIBLE','sutra'), fact('need.task_country_code','RS',input),
    fact('need.task_geography',{mode:'STATIONARY',start:{city:'Novi Sad'}},'u Novom Sadu')];
  const out = run(turn('Koliko ljudi Vam treba?',proposals,'need.people_needed'),input);
  assert.doesNotMatch(out.assistantMessage,/Koliko ljudi/);
  // Owner, 06.12.2026: everything else is known, so the map opens on Novi Sad and the person marks the place there.
  assert.match(out.assistantMessage,/mapi/i);
  assert.equal(out.proposals.find(p=>p.key==='need.people_needed').value,1);
  assert.notEqual(out.dialogue.questionKey,'need.people_needed');
});

test('A: a known generic description does not suppress one genuinely missing scope question', () => {
  const out = run(turn('Kolika je približna površina sobe koju treba okrečiti?',[],'need.description'),
    'Jedna soba.',active([['need.description','Krečenje sobe'],['need.people_needed',1]]));
  assert.equal(out.assistantMessage,'Kolika je približna površina sobe koju treba okrečiti?');
});

test('a semantic clarification about a relative day keeps Gemini wording without a server date interpretation', () => {
  const reply='Razumem da sutra ne odgovara. Da li Vam prekosutra odgovara tokom celog dana?';
  const proposal=turn(reply,[fact('need.schedule_kind','FLEXIBLE','Ne sutra, ipak prekosutra')],'','CLARIFY');
  const out=run(proposal,'Ne sutra, ipak prekosutra.');
  assert.equal(out.assistantMessage,reply);
  assert.equal(out.proposals.find(p=>p.key==='need.schedule_kind')?.value,'FLEXIBLE');
});

test('Worker-specific guidance lives in the Worker prompt, not shared voice', async () => {
  const { interviewVoiceInstruction } = await import('../supabase/functions/_shared/interviewVoiceInstruction.mjs');
  const { workerConversationInstruction } = await import('../supabase/functions/_shared/workerConversationInstruction.mjs');
  const voice = interviewVoiceInstruction();
  const worker = workerConversationInstruction();
  assert.doesNotMatch(voice,/DOMAĆIN|MAJSTOR|POMAGAČ|radni profil|zadatak koji korisnik želi/u);
  assert.match(worker,/ne tražite kućnu adresu, kućni grad ili GPS/iu);
  assert.match(worker,/ne nudite nepovezane usluge/iu);
  assert.match(worker,/šta ume/u);
});

for (const [label,input,at,date] of [
  ['Latin','Prijave do desetog sledeceg meseca u 17 sati.','2026-12-10T17:00:00+01:00','2026-11-09T11:00:00Z'],
  ['year boundary','Prijave do 10. sledećeg meseca u 17 sati.','2027-01-10T17:00:00+01:00','2026-12-29T11:00:00Z'],
  ['full phrase with hour','Prijave do desetog sledećeg meseca u 17h.','2026-12-10T17:00:00+01:00','2026-11-09T11:00:00Z'],
  ['Cyrillic','Пријаве до десетог следећег месеца у 17 сати.','2026-12-10T17:00:00+01:00','2026-11-09T11:00:00Z'],
]) test(`relative month deadline accepts correct ${label} calendar date`,()=>{
  const evidence=input.replace(/^(?:Prijave|Пријаве) /u,'').replace(/\.$/u,'');
  const out=run(turn('U redu.',[fact('need.response_deadline',{kind:'AT',at},evidence)],'','ACK'),input,[],[],sandbox.time(new Date(date)));
  assert.equal(out.safety,'ALLOW'); assert.equal(out.proposals[0].value.at,at);
});

test('a negated next-month quote cannot override Gemini’s typed replacement deadline',()=>{
  const input='Ne do desetog sledećeg meseca, nego do dvanaestog ovog meseca.';
  const end=fact('need.ends_at','2026-11-13T00:00:00+01:00','do desetog sledećeg meseca');
  const out=run(turn('Važi, rok je do 12. novembra.',[
    fact('need.schedule_kind','FLEXIBLE','do dvanaestog ovog meseca'),end],'','ACK'),input);
  assert.equal(out.safety,'ALLOW');
  assert.equal(out.proposals.find(p=>p.key==='need.ends_at')?.value,end.value);
  assert.equal(out.assistantMessage,'Važi, rok je do 12. novembra.');
});

test('removing lexical month parsing still rejects an invalid civil timestamp and keeps independent facts',()=>{
  const out=run(turn('U redu.',[
    fact('need.schedule_kind','FLEXIBLE','do kraja februara'),
    fact('need.ends_at','2026-02-30T00:00:00+01:00','do kraja februara'),
    fact('need.people_needed',2,'dve osobe')],'','ACK'),
  'Treba završiti do kraja februara. Trebaju mi dve osobe.');
  assert.equal(out.safety,'CLARIFY');
  assert.equal(out.technicalResult?.code,'SCHEDULE_CONFLICT');
  assert.equal(out.proposals.some(p=>['need.schedule_kind','need.ends_at'].includes(p.key)),false);
  assert.equal(out.proposals.find(p=>p.key==='need.people_needed')?.value,2);
});

test('J plus facts: asking for information preserves the answer and correction context',()=>{
  const reply='Ne, objavu potvrđujete Vi posle pregleda. Zadržan je iznos od 2.000 dinara. Koliko ljudi Vam treba?';
  const out=run(turn(reply,[fact('need.people_needed',2,'dva čoveka')],'need.people_needed'),
    'Trebaju mi dva čoveka. Da li se ovo odmah objavljuje?',active([['need.price_rsd',2000]]));
  assert.equal(out.assistantMessage,reply);
  assert.equal(out.proposals.find(p=>p.key==='need.people_needed').value,2);
});

test('K: the known city and neighborhood are not requested again',()=>{
  const facts=active([['need.description','Čišćenje stana'],['need.people_needed',1],
    ['need.task_geography',{mode:'STATIONARY',start:{city:'Novi Sad',area:'Detelinara'}}]]);
  const out=run(turn('U kom gradu je stan?',[],'need.task_geography'),'Na Detelinari.',facts);
  assert.doesNotMatch(out.assistantMessage,/kom gradu/);
  assert.equal(out.dialogue.questionKey,'need.price_mode');
  assert.equal(out.proposals.length,0);
});

test('G: active Worker prompt requires ON_SITE/BOTH work coverage and keeps REMOTE-only cityless',async()=>{
  const workerSource=fs.readFileSync(path.join(root,'supabase/functions/uskoci-worker-interview/index.ts'),'utf8');
  const workerAst=ts.createSourceFile('worker.ts',workerSource,ts.ScriptTarget.ES2022,true,ts.ScriptKind.TS);
  const node=workerAst.statements.find(n=>ts.isFunctionDeclaration(n)&&n.name?.text==='instruction');
  assert.ok(node);
  const voice=await import('../supabase/functions/_shared/interviewVoiceInstruction.mjs');
  const worker=await import('../supabase/functions/_shared/workerConversationInstruction.mjs');
  const workerIntent=await import('../supabase/functions/_shared/workerConversationIntentInstruction.mjs');
  const intent=await import('../supabase/functions/_shared/conversationIntent.mjs');
  const scope={...voice,...worker,...workerIntent,...intent,WORKER_AVAILABLE_NOW_ENABLED:false};
  vm.runInNewContext(ts.transpileModule(node.getText(workerAst),{compilerOptions:{target:ts.ScriptTarget.ES2022}}).outputText+'\nthis.prompt=instruction();',scope);
  assert.match(scope.prompt,/For ON_SITE, ask for the city and area where the person WANTS TO WORK when that work territory is missing/);
  assert.match(scope.prompt,/BOTH service or a mixed REMOTE\/ON_SITE profile still needs territory for its ON_SITE work/);
  assert.match(scope.prompt,/REMOTE-only digital work does not require a city or physical address/);
  assert.match(scope.prompt,/Keep known areas and ask only the missing extent/);
  assert.match(scope.prompt,/preserve unmentioned services and keep distinct services separate/);
  assert.match(scope.prompt,/Existing description: never silently rewrite or delete it; if confirmed service scope changes and text becomes stale, offer a targeted revision for consent/);
  assert.match(scope.prompt,/serviceChanges is the ONLY service edit plan; NEVER output patch.skills/);
  assert.match(scope.prompt,/process an explicit new offer through serviceChanges and taxonomy in the same turn, never infer an offer from the bio alone/);
  assert.match(scope.prompt,/NO fixed order for services, execution mode, territory or bio/);
  assert.match(scope.prompt,/TERMINI: Nedeljna\/ručna dostupnost nije deo profila ni preporuka\. Ne pitajte\/upisujte raspored/);
  assert.doesNotMatch(scope.prompt,/Weekly working days\/hours and manual availability are retired/,
    'the retired schedule rule is supplied once by workerConversationInstruction');
  assert.match(scope.prompt,/friendly, capable business conversation—not onboarding paperwork/);
  assert.doesNotMatch(scope.prompt,/Priorities: offered services, genuinely unclear execution/);
});

test('known two-city work coverage is preserved without another lookup or home address',async()=>{
  const {resolveWorkerAreas}=await import('../supabase/functions/_shared/workerAreaResolver.mjs');
  const ownedAreas=[{kind:'CITY',countryCode:'RS',city:'Novi Sad',label:'Novi Sad',sourceRef:'osm:relation:123',latitude:45.26,longitude:19.83,radiusKm:null},
    {kind:'CITY',countryCode:'RS',city:'Beograd',label:'Beograd',sourceRef:'osm:relation:456',latitude:44.81,longitude:20.46,radiusKm:null}];
  const before=JSON.stringify(ownedAreas);
  const result=await resolveWorkerAreas(ownedAreas.map(area=>({kind:'CITY',countryCode:'RS',query:area.city,radiusKm:null})),{
    ownedAreas,requestJson:()=>{throw Error('Unchanged areas must not require network');},signal:new AbortController().signal});
  assert.deepEqual(result,ownedAreas); assert.equal(JSON.stringify(ownedAreas),before);
});

test('new work cities use provider identities; owned cities above need no new lookup',async()=>{
  const {resolveWorkerAreas}=await import('../supabase/functions/_shared/workerAreaResolver.mjs');
  const {decodeWorkerAreas}=await import('../src/contracts/workerAreas.ts');
  const input=[
    {kind:'CITY',countryCode:'RS',query:'Beograd',radiusKm:null},
    {kind:'RADIUS',countryCode:'RS',query:'Novi Sad',radiusKm:25},
    {kind:'CITY',countryCode:'RS',query:'Ниш',radiusKm:null},
    {kind:'CITY',countryCode:'RS',query:'kragujevac',radiusKm:null},
    {kind:'CITY',countryCode:'RS',query:'Subotica',radiusKm:null},
  ];
  const providerPlaces={Beograd:['Beograd','501'], 'Novi Sad':['Novi Sad','502'], 'Ниш':['Niš','503'], kragujevac:['Kragujevac','504'], Subotica:['Subotica','505']};
  const requested=[];
  const resolved=await resolveWorkerAreas(input,{
    token:'local-test-token',
    requestJson:url=>{
      const query=new URL(url).searchParams.get('q'); requested.push(query);
      const [city,osmId]=providerPlaces[query]??[];
      assert.ok(city,`unexpected lookup ${query}`);
      return {ok:true,status:200,data:[{class:'place',type:'city',osm_type:'relation',osm_id:osmId,
        lat:'45.1',lon:'20.1',address:{city,country_code:'rs'}}]};
    },
    signal:new AbortController().signal,
  });
  assert.equal(resolved.length,5);
  assert.deepEqual(requested,input.map(area=>area.query));
  assert.equal(resolved[0].city,'Beograd');
  assert.equal(resolved[0].sourceRef,'osm:relation:501');
  assert.equal(resolved[1].city,'Novi Sad');
  assert.equal(resolved[1].radiusKm,25);
  assert.equal(resolved[1].label,'Novi Sad · do 25 km');
  assert.equal(resolved[2].city,'Niš');
  assert.equal(resolved[3].city,'Kragujevac');
  assert.equal(resolved[4].city,'Subotica');
  const decoded=decodeWorkerAreas(resolved);
  assert.ok(decoded);
  assert.equal(decoded.length,5);
});

test('worker area resolver rejects a list over the limit before geocoding or saving a partial list',async()=>{
  const {resolveWorkerAreas}=await import('../supabase/functions/_shared/workerAreaResolver.mjs');
  const {WORKER_AREA_LIMIT}=await import('../supabase/functions/_shared/workerRegions.mjs');
  const input=Array.from({length:WORKER_AREA_LIMIT+1},(_,i)=>({kind:'CITY',countryCode:'RS',query:'Mesto '+'abcdefghij'[i%10]+'x'.repeat(i%7),radiusKm:null}));
  let lookups=0;
  await assert.rejects(resolveWorkerAreas(input,{
    requestJson:()=>{lookups++;throw Error('A list over the limit must fail before geocoding');},
    signal:new AbortController().signal,
  }),/WORKER_AREA_INVALID/);
  assert.equal(lookups,0);
});

test('a date correction can retain the authoritative previously agreed hour',()=>{
  const evidence='do desetog sledećeg meseca';
  const facts=active([['need.response_deadline',{kind:'AT',at:'2026-11-20T17:00:00+01:00'}]]);
  const at='2026-12-10T17:00:00+01:00';
  const out=run(turn('Sat ostaje isti.',[fact('need.response_deadline',{kind:'AT',at},evidence)],'','ACK'),
    `Pomerite rok za prijave ${evidence}, sat ostaje isti.`,facts);
  assert.equal(out.safety,'ALLOW'); assert.equal(out.proposals[0].value.at,at);
});

test('whole-day task deadline accepts the exclusive midnight after its last included date',()=>{
  const input='Zadatak treba završiti do desetog sledećeg meseca.';
  const out=run(turn('U redu.',[fact('need.ends_at','2026-12-11T00:00:00+01:00','do desetog sledećeg meseca')],'','ACK'),input);
  assert.equal(out.safety,'ALLOW'); assert.equal(out.proposals[0].value,'2026-12-11T00:00:00+01:00');
});

const flexibleTurn = (proposals=[]) => {
  const value=turn('Rok je do 10. decembra 2026.',proposals,'','ACK');
  value.dialogue.schedulePattern='FLEXIBLE_RANGE';
  return value;
};

test('owner 06.12 (AI-7 DEV probe): a deadline alone under a range label is a complete flexible schedule, no start question',()=>{
  // Earlier this phone regression asked "Od kog datuma…" for a deadline; the owner decided a deadline alone is FLEXIBLE "do roka".
  const input='Treba mi prevod teksta od 1000 reci sa srpskog na engleski, sve onlajn. Rok je do desetog sledeceg meseca. Nudim ukupno 3000 dinara za jednu osobu.';
  const end=fact('need.ends_at','2026-12-11T00:00:00+01:00','do desetog sledeceg meseca');
  const out=run(flexibleTurn([end,fact('need.schedule_kind','FLEXIBLE','do desetog sledeceg meseca'),
    fact('need.price_mode','MY_PRICE','Nudim ukupno 3000 dinara'),fact('need.price_rsd',3000,'3000 dinara'),
    fact('need.price_basis','TOTAL','ukupno'),fact('need.people_needed',1,'jednu osobu')]),input);
  assert.equal(out.safety,'ALLOW');
  assert.equal(out.proposals.find(p=>p.key==='need.ends_at')?.value,end.value);
  assert.equal(out.proposals.find(p=>p.key==='need.schedule_kind')?.value,'FLEXIBLE');
  assert.equal(out.proposals.some(p=>p.key==='need.starts_at'),false,'no start is invented');
  assert.equal(out.proposals.find(p=>p.key==='need.price_rsd')?.value,3000);
  assert.doesNotMatch(out.assistantMessage,/Od kog datuma|Do kada Vam je ovo potrebno/);
  // The same deadline without a kind in the reply ("do petka" in the probe) is recorded as FLEXIBLE "Do roka", not asked.
  const bare=run(flexibleTurn([end]),'Do desetog sledeceg meseca.');
  assert.equal(bare.safety,'ALLOW');
  assert.equal(JSON.stringify(bare.proposals.map(p=>[p.key,p.value])),JSON.stringify([['need.ends_at',end.value],['need.schedule_kind','FLEXIBLE']]));
  assert.equal(bare.proposals[1].displayValue,'Do roka');
});

test('an earliest boundary alone is a complete flexible schedule (no end question)',()=>{
  const start=fact('need.starts_at','2026-12-01T00:00:00+01:00','od prvog decembra');
  const out=run(flexibleTurn([start,fact('need.schedule_kind','FLEXIBLE','od prvog decembra')]),'Može od prvog decembra.');
  assert.equal(out.proposals.find(p=>p.key==='need.starts_at')?.value,start.value);
  assert.equal(out.proposals.find(p=>p.key==='need.schedule_kind')?.value,'FLEXIBLE');
  assert.doesNotMatch(out.assistantMessage,/Do kog datuma|Od kog/i);
});

test('a model range label cannot turn a deadline-only fixed guess into a start question',()=>{
  const end=fact('need.ends_at','2026-12-11T00:00:00+01:00','do desetog decembra');
  const out=run(flexibleTurn([fact('need.schedule_kind','FIXED_WINDOW','do desetog decembra'),end,
    fact('need.people_needed',2,'dvoje ljudi')]), 'Završite do desetog decembra, trebaju mi dve osobe.');
  assert.equal(out.safety,'ALLOW');
  assert.equal(out.proposals.find(p=>p.key==='need.schedule_kind')?.value,'FLEXIBLE');
  assert.equal(out.proposals.find(p=>p.key==='need.ends_at')?.value,end.value);
  assert.equal(out.proposals.find(p=>p.key==='need.people_needed')?.value,2);
  assert.equal(out.proposals.some(p=>p.key==='need.starts_at'),false);
  assert.notEqual(out.dialogue.questionKey,'need.starts_at');
});

test('owner 06.12 (AI-7 DEV probe): a fixed window with a valid start and end is complete whatever the range label',()=>{
  const out=run(flexibleTurn([fact('need.schedule_kind','FIXED_WINDOW','u subotu od 10 do 14h'),
    fact('need.starts_at','2026-11-14T10:00:00+01:00','od 10'),fact('need.ends_at','2026-11-14T14:00:00+01:00','do 14h')]),'u subotu od 10 do 14h');
  assert.equal(out.safety,'ALLOW');
  assert.deepEqual(out.proposals.map(p=>p.key).sort(),['need.ends_at','need.schedule_kind','need.starts_at']);
  assert.doesNotMatch(out.assistantMessage,/Do kada Vam je ovo potrebno/);
  // Reversed bounds are still asked and never written.
  const reversed=run(flexibleTurn([fact('need.schedule_kind','FLEXIBLE','period'),
    fact('need.starts_at','2026-11-14T14:00:00+01:00','od 14'),fact('need.ends_at','2026-11-14T10:00:00+01:00','do 10')]),'od 14 do 10');
  assert.equal(reversed.safety,'CLARIFY');
  assert.equal(reversed.technicalResult?.code,'SCHEDULE_CONFLICT');
  assert.equal(reversed.proposals.some(p=>['need.starts_at','need.ends_at'].includes(p.key)),false);
});

test('an explicitly open flexible schedule accepts only the bound the person stated, or neither',()=>{
  for (const [input, bounds] of [
    ['Termin ćemo dogovoriti.', []],
    ['Može od 1. decembra, kraj nije bitan.', [fact('need.starts_at','2026-12-01T00:00:00+01:00','od 1. decembra')]],
    ['Do 10. decembra, početak po dogovoru.', [fact('need.ends_at','2026-12-11T00:00:00+01:00','Do 10. decembra')]],
  ]) {
    const facts=remotePhotoFacts().filter(f=>f.fact_key!=='need.schedule_kind');
    const out=run(turn('U redu.',[fact('need.schedule_kind','FLEXIBLE',input),...bounds],'','REVIEW'),input,facts);
    assert.equal(out.safety,'ALLOW');
    assert.equal(out.dialogue.next,'REVIEW');
    assert.equal(out.proposals.find(p=>p.key==='need.schedule_kind')?.value,'FLEXIBLE');
    assert.deepEqual(out.proposals.filter(p=>['need.starts_at','need.ends_at'].includes(p.key)).map(p=>p.key),bounds.map(p=>p.key));
  }
});

test('contradictory schedule boundaries cannot reach the writer even outside FLEXIBLE_RANGE',()=>{
  const facts=active([['need.starts_at','2026-12-12T00:00:00+01:00']]);
  const out=run(turn('U redu.',[fact('need.ends_at','2026-12-11T00:00:00+01:00','do desetog decembra'),
    fact('need.people_needed',2,'dve osobe')],'','ACK'),'Do desetog decembra, dve osobe.',facts);
  assert.equal(out.safety,'CLARIFY');
  assert.equal(out.technicalResult?.code,'SCHEDULE_CONFLICT');
  assert.equal(out.proposals.some(p=>p.key==='need.ends_at'),false);
  assert.equal(out.proposals.find(p=>p.key==='need.people_needed')?.value,2);
});

test('two exact bounds within one millisecond are ordered at database precision',()=>{
  const start='2026-12-01T09:00:00.000001+01:00',end='2026-12-01T09:00:00.000002+01:00';
  const out=run(flexibleTurn([fact('need.schedule_kind','FLEXIBLE','period'),fact('need.starts_at',start,start),fact('need.ends_at',end,end)]),`Period ${start} do ${end}.`);
  assert.equal(out.safety,'ALLOW');
  assert.equal(out.proposals.find(p=>p.key==='need.ends_at')?.value,end);
});

test('a contradictory task interval does not pass and independent facts survive (application deadline retired, Dopuna 7)',()=>{
  const out=run(turn('U redu.',[fact('need.ends_at','2026-12-11T00:00:00+01:00','do desetog decembra'),fact('need.people_needed',2,'dve osobe')],'','ACK'),
    'Zadatak do desetog decembra, dve osobe.',active([['need.starts_at','2026-12-12T00:00:00+01:00']]));
  assert.equal(out.safety,'CLARIFY');
  assert.equal(out.proposals.some(p=>p.key==='need.ends_at'),false);
  assert.equal(out.proposals.find(p=>p.key==='need.people_needed')?.value,2);
});

test('a saved latest boundary is preserved and not requested again during another answer',()=>{
  const facts=active([['need.ends_at','2026-12-11T00:00:00+01:00']]),before=JSON.stringify(facts);
  const out=run(flexibleTurn([fact('need.people_needed',2,'dve osobe')]),'Trebaju mi dve osobe.',facts);
  assert.equal(JSON.stringify(facts),before);
  assert.equal(out.proposals.find(p=>p.key==='need.people_needed')?.value,2);
  assert.equal(out.proposals.some(p=>['need.ends_at','need.schedule_kind'].includes(p.key)),false,'nothing is written from another answer');
  // Owner 06.12: the saved deadline alone is a complete schedule, so no start is asked.
  assert.notEqual(out.dialogue.questionKey,'need.starts_at');
  assert.doesNotMatch(out.assistantMessage,/do kog datuma|Od kog do kog|Od kog datuma/i);
});

test('a new earliest boundary completes the range with the already saved latest boundary',()=>{
  const facts=active([['need.ends_at','2026-12-11T00:00:00+01:00']]);
  const out=run(flexibleTurn([fact('need.starts_at','2026-12-01T00:00:00+01:00','od prvog decembra'),
    fact('need.schedule_kind','FLEXIBLE','od prvog decembra')]),'Može od prvog decembra.',facts);
  assert.equal(out.safety,'ALLOW');
  assert.equal(out.proposals.find(p=>p.key==='need.starts_at')?.value,'2026-12-01T00:00:00+01:00');
  assert.equal(out.proposals.find(p=>p.key==='need.schedule_kind')?.value,'FLEXIBLE');
});

test('an inverted range does not preserve contradictory proposed boundaries',()=>{
  const out=run(flexibleTurn([fact('need.starts_at','2026-12-12T00:00:00+01:00','od dvanaestog decembra'),
    fact('need.ends_at','2026-12-11T00:00:00+01:00','do desetog decembra')]),
    'Od dvanaestog decembra do desetog decembra.');
  assert.equal(out.safety,'CLARIFY');
  assert.equal(out.proposals.some(p=>['need.starts_at','need.ends_at','need.schedule_kind'].includes(p.key)),false);
});

test('an explicit midnight deadline stays on its stated date instead of adding another day',()=>{
  const evidence='do desetog sledećeg meseca u 00:00';
  const out=run(turn('U redu.',[fact('need.ends_at','2026-12-10T00:00:00+01:00',evidence)],'','ACK'),'Zadatak treba završiti '+evidence+'.');
  assert.equal(out.safety,'ALLOW'); assert.equal(out.proposals[0].value,'2026-12-10T00:00:00+01:00');
});

test('several date corrections do not let a bounded recognizer choose an earlier one',()=>{
  const input='Ne sutra, ipak prekosutra. Zapravo, ipak u petak.';
  const out=run(turn('Termin je petak.',[fact('need.starts_at','2026-11-13T09:00:00+01:00','ipak u petak')],'','ACK'),input);
  assert.equal(out.safety,'ALLOW'); assert.equal(out.proposals[0].value,'2026-11-13T09:00:00+01:00');
});

test('H/R: correct new date survives while older unrelated authoritative facts stay untouched',()=>{
  const facts=active([['need.price_rsd',2000],['need.people_needed',1],['need.description','Prenošenje ormara']]);
  const before=JSON.stringify(facts);
  const out=run(turn('Termin je pomeren.',[fact('need.starts_at','2026-11-11T09:00:00+01:00','prekosutra'),
    fact('need.schedule_kind','FIXED_WINDOW','prekosutra')],'','ACK'),'Ne sutra, ipak prekosutra.',facts,
    Array.from({length:40},(_,i)=>({role:i%2?'ASSISTANT':'USER',body:'Raniji razgovor'})));
  assert.equal(out.safety,'ALLOW'); assert.equal(out.proposals[0].value,'2026-11-11T09:00:00+01:00');
  assert.equal(JSON.stringify(facts),before);
});

test('a negated relative word in proposal evidence cannot override the typed correction',()=>{
  const input='Ne sutra, ipak prekosutra.';
  const start=fact('need.starts_at','2026-11-11T09:00:00+01:00','sutra');
  const result=run(turn('Važi, prekosutra u 9.',[
    fact('need.schedule_kind','FIXED_WINDOW','prekosutra'),start], '', 'ACK'),input);
  assert.equal(result.safety,'ALLOW');
  assert.equal(result.proposals.find(p=>p.key==='need.starts_at')?.value,start.value);
  assert.equal(result.assistantMessage,'Važi, prekosutra u 9.');
});

test('nonsense clarification retains no model-invented business facts or taxonomy IDs',async()=>{
  const {takeConversationIntent,guardInterviewIntentOutput}=await import('../supabase/functions/_shared/conversationIntent.mjs');
  const input='asdjkl žnj';
  const decision=takeConversationIntent({conversationIntent:{kind:'UNCLEAR',evidence:input},claimsUnperformedAction:false},input);
  const out=guardInterviewIntentOutput({safety:'ALLOW',assistantMessage:'Šta biste želeli da uradite?',facts:[fact('need.category','Krečenje')],
    taxonomyDecisions:[{categoryId:'internal-id'}],dialogue:turn('').dialogue},decision,'NEED');
  assert.equal(out.facts.length,0); assert.equal(out.taxonomyDecisions.length,0); assert.equal(out.safety,'CLARIFY');
  assert.equal(out.assistantMessage,'Šta biste želeli da uradite?');
});

test('E/F/I: explicit Worker ADD, REMOVE and limits preserve unrelated offered services',async()=>{
  const h=await import('../supabase/functions/_shared/conversationIntent.mjs');
  const current='Više ne radim krečenje. Radim elektriku, kosim travu i mogu da unosim nameštaj, ali nemam kombi.';
  const decision=h.takeConversationIntent({conversationIntent:{kind:'WORKER_EDIT_SERVICE',evidence:current}},current);
  const changes=[{action:'REMOVE',service:'Krečenje',replacement:'',evidence:'Više ne radim krečenje'},
    ...['Elektrika','Košenje trave','Unošenje nameštaja'].map(service=>({action:'ADD',service,replacement:'',evidence:current}))];
  const out=h.applyWorkerServiceChanges({safety:'ALLOW',assistantMessage:'U redu.',patch:{bio:'Pomažem pri nošenju, nemam kombi.'}},
    changes,{skills:['Krečenje','Prevođenje']},current,decision);
  assert.equal(out.valid,true); assert.deepEqual(out.output.patch.skills,['Prevođenje','Elektrika','Košenje trave','Unošenje nameštaja']);
  assert.doesNotMatch(out.output.patch.skills.join(','),/Prevoz|kombi/);
});

test('O: opposite-domain proposal clears all writes and remains in the selected conversation',async()=>{
  const h=await import('../supabase/functions/_shared/conversationIntent.mjs');
  const input='Ne tražim majstora, ja nudim tu uslugu.';
  const decision=h.takeConversationIntent({conversationIntent:{kind:'WORKER_OFFER',evidence:input}},input);
  const out=h.guardInterviewIntentOutput({safety:'ALLOW',assistantMessage:'Objavljeno.',facts:[fact('need.category','Krečenje')],
    dialogue:turn('').dialogue},decision,'NEED');
  assert.equal(out.facts.length,0); assert.equal(out.assistantMessage,'Koji zadatak Vam je potreban?');
  assert.equal(h.conversationIntentHint(decision,out.safety,'NEED'),null);
  assert.doesNotMatch(out.assistantMessage,/Uskoči i zaradi|drugi razgovor/i);
  assert.doesNotMatch(out.assistantMessage,/objavljeno|prebačen|sačuvano/i);
});

test('J: question about publication receives an answer and cannot mutate facts',async()=>{
  const h=await import('../supabase/functions/_shared/conversationIntent.mjs');
  const input="Je l' ovo odmah objavljuje zadatak?";
  const decision=h.takeConversationIntent({conversationIntent:{kind:'QUESTION',evidence:input}},input);
  const reply='Ne, objavu potvrđujete Vi posle pregleda zadatka.';
  const out=h.guardInterviewIntentOutput({safety:'ALLOW',assistantMessage:reply,facts:[fact('need.people_needed',8)],
    dialogue:turn('').dialogue},decision,'NEED');
  assert.equal(out.assistantMessage,reply); assert.equal(out.facts.length,0);
});

test('N: per-person hourly amount remains a unit amount for two people',()=>{
  const input='Potrebna su dva čoveka, 1.200 dinara svakom po satu.';
  const value=turn('U redu.',[fact('need.people_needed',2,'dva čoveka'),fact('need.price_rsd',1200,'1.200 dinara'),
    fact('need.price_mode','MY_PRICE',input),fact('need.price_basis','HOURLY','svakom po satu')],'','ACK');
  value.dialogue.priceUnit='PER_HOUR';
  const out=run(value,input);
  assert.equal(out.safety,'ALLOW'); assert.equal(out.proposals.find(p=>p.key==='need.price_rsd').value,1200);
  assert.equal(out.proposals.find(p=>p.key==='need.price_basis').value,'HOURLY');
});

test('C/S: a complete REMOTE draft never asks for an inapplicable private address',()=>{
  const facts=active([['need.title','Prevod teksta'],['need.category','Prevođenje'],['need.description','Prevod teksta na engleski'],['need.people_needed',1],['need.price_mode','OFFERS'],
    ['need.schedule_kind','REMOTE_ANYTIME'],['need.task_country_code','RS'],['need.task_geography',{mode:'REMOTE'}],
    ['need.handoff',{required:false}],['need.response_deadline',{kind:'NONE'}]]);
  const out=run(turn('Koja je Vaša kućna adresa?',[],'need.exact_address'),'Sve je onlajn.',facts);
  assert.equal(out.dialogue.next,'REVIEW'); assert.doesNotMatch(out.assistantMessage,/adresa|grad|\?/i);
  assert.equal(out.proposals.length,0);
});

test('a user question preserves Gemini’s answer while complete REMOTE readiness stays authoritative',()=>{
  const answer='Ne, zadatak objavljujete Vi tek posle pregleda.';
  const out=run(turn(answer,[],'need.people_needed','ASK'),'Da li se zadatak odmah objavljuje?',remotePhotoFacts());
  assert.equal(out.assistantMessage,answer);
  assert.equal(out.dialogue.next,'REVIEW');
  assert.equal(out.dialogue.questionKey,'');
});

const remotePhotoFacts = () => active([
  ['need.title','Obrada fotografije'],['need.category','Obrada fotografija'],
  ['need.description','Potrebna je obrada jedne fotografije'],['need.people_needed',1],
  ['need.price_mode','OFFERS'],['need.schedule_kind','REMOTE_ANYTIME'],
  ['need.task_country_code','RS'],['need.task_geography',{mode:'REMOTE'}],['need.handoff',{required:false}],
  ['need.response_deadline',{kind:'NONE'}],
]);

test('complete REMOTE fields do not erase one still-needed scope clarification',()=>{
  const facts=remotePhotoFacts(),before=JSON.stringify(facts);
  const reply='Da li želite samo uklanjanje pozadine ili i retuširanje fotografije?';
  const out=run({...turn(reply,[],'need.description'),safety:'CLARIFY'},'Fotografiju ću poslati onlajn.',facts);
  assert.equal(out.assistantMessage,reply);
  assert.equal(out.safety,'CLARIFY'); assert.equal(out.dialogue.next,'ASK');
  assert.equal(out.dialogue.questionKey,'need.description');
  assert.equal(JSON.stringify(facts),before); assert.equal(out.proposals.length,0);
});

test('scope clarification retains an independent current correction and never invents work details',()=>{
  const reply='Да ли желите само уклањање позадине или и ретуширање фотографије?';
  const out=run({...turn(reply,[fact('need.people_needed',2,'две особе')],'need.description'),safety:'CLARIFY'},
    'Ипак су потребне две особе.',remotePhotoFacts());
  assert.equal(out.assistantMessage,reply); assert.equal(out.dialogue.next,'ASK');
  assert.equal(out.proposals.length,1); assert.equal(out.proposals[0].value,2);
  assert.equal(out.proposals.some(p=>['need.category','need.description'].includes(p.key)),false);
});

test('known REMOTE count and address questions still stop even when marked CLARIFY',()=>{
  for(const [key,question] of [['need.people_needed','Koliko ljudi Vam treba?'],['need.exact_address','Koja je Vaša kućna adresa?']]){
    const out=run({...turn(question,[],key),safety:'CLARIFY'},'Sve je onlajn.',remotePhotoFacts());
    assert.equal(out.dialogue.next,'REVIEW'); assert.notEqual(out.assistantMessage,question);
    assert.equal(out.proposals.length,0);
  }
});

test('a complete REMOTE draft keeps Gemini’s safe wording while the review card becomes ready',()=>{
  const reply='Zabeležio sam opis. Ako želite, možete dodati još detalja.';
  const out=run(turn(reply,[],'need.description'),'Ostalo zadržite.',remotePhotoFacts());
  assert.equal(out.dialogue.next,'REVIEW');
  assert.equal(out.assistantMessage,reply);
  assert.equal(out.dialogue.questionKey,'');
});

test('transport geography preserves each independent place without inferring or copying a city',()=>{
  const normalize = sandbox.normalizeGeo;
  const route = normalize({ mode:'POINT_TO_POINT',
    start:{ city:'Beograd', area:'Dorćol', label:'Dorćol' },
    destination:{ area:'Zvezdara', label:'Zvezdara' } });
  assert.equal(route.mode,'POINT_TO_POINT');
  assert.equal(route.start.city,'Beograd');
  assert.equal(route.end.city,'');
  assert.equal(route.end.area,'Zvezdara');
  for (const label of ['Palilula','Aerodrom','Dorćol','Liman','Grbavica','Аеродром','nepoznato naselje']) {
    const geo = normalize({ mode:'STATIONARY', start:label });
    assert.equal(geo.start.city,'',label);
    assert.equal(geo.start.label,label);
  }
  const comma = normalize({ mode:'STATIONARY', point:'Palilula, Niš, Srbija' });
  assert.equal(comma.start.city,'');
  assert.equal(comma.start.label,'Palilula, Niš, Srbija');
  const reverse = normalize({mode:'POINT_TO_POINT',start:'Palilula',end:{city:'Niš'}});
  assert.equal(reverse.start.city,'');
  assert.equal(reverse.end.city,'Niš');
  const stops = normalize({mode:'MULTI_STOP',start:{city:'Novi Sad'},waypoints:[{area:'Aerodrom'}],end:{city:'Niš',area:'Palilula'}});
  assert.equal(stops.start.city,'Novi Sad');
  assert.equal(stops.waypoints[0].city,'');
  assert.equal(stops.waypoints[0].label,'Aerodrom');
  assert.equal(stops.end.city,'Niš');
  const legacy = normalize({mode:'PREVOZ',start:'Dorćol',to:'Zvezdara'});
  assert.equal(legacy.mode,'POINT_TO_POINT');
  assert.equal(legacy.start.city,'');
  assert.equal(legacy.end.city,'');
});

test('incomplete routes, invalid stops and unsupported modes are never silently narrowed',()=>{
  const point={city:'Novi Sad',label:'Liman'};
  for(const raw of [
    {mode:'POINT_TO_POINT',start:point},
    {mode:'MULTI_STOP',start:point,waypoints:[{city:'Novi Sad',label:'Centar'},null]},
    {mode:'MULTI_STOP',start:point,waypoints:[]},
    {mode:'STATIONARY',start:point,end:{city:'Beograd'}},
    {mode:'REMOTE',start:point},
    {mode:'BOTH',start:point},
    {mode:'STATIONARY',start:point,acceptsRemote:true},
    {mode:'STATIONARY',start:{city:'Novi Sad',label:42}},
    {mode:'STATIONARY',start:{city:'Novi Sad',label:'Liman',latitude:45}},
    {mode:'MULTI_STOP',start:point,waypoints:[{city:'Novi Sad',label:'x'.repeat(241)}]},
  ]) assert.equal(sandbox.normalizeGeo(raw),null,JSON.stringify(raw));
});

test('an area-based task keeps its independently stated service area',()=>{
  const start={city:'Novi Sad',label:'Liman'},serviceArea={city:'Novi Sad',label:'Centar'};
  const withBoth=sandbox.normalizeGeo({mode:'AREA_BASED',start,serviceArea});
  assert.equal(withBoth.start.label,'Liman');
  assert.equal(withBoth.serviceArea.label,'Centar');
  const areaOnly=sandbox.normalizeGeo({mode:'AREA_BASED',serviceArea});
  assert.equal(areaOnly.serviceArea.label,'Centar');
  assert.equal(areaOnly.start,undefined);
});

test('draft ready for REVIEW defaults need.task_country_code to RS and preserves natural assistant message',()=>{
  const readyFacts = active([
    ['need.title', 'Prevoz troseda sa Dorćola na Zvezdaru'],
    ['need.category', 'Kombi prevoz'],
    ['need.description', 'Kombi prevoz troseda sa Dorćola na Zvezdaru sutra u 10h'],
    ['need.people_needed', 1],
    ['need.price_mode', 'MY_PRICE'],
    ['need.price_rsd', 4000],
    ['need.price_basis', 'TOTAL'],
    ['need.schedule_kind', 'FIXED_WINDOW'],
    ['need.starts_at', '2026-11-10T10:00:00+01:00'],
    ['need.task_geography', {
      mode: 'POINT_TO_POINT',
      start: { city: 'Beograd', area: 'Dorćol', label: 'Dorćol' },
      end: { city: 'Beograd', area: 'Zvezdara', label: 'Zvezdara' }
    }],
    ['need.response_deadline', { kind: 'NONE' }],
  ]);
  const naturalReply = 'Odlično, zabeležio sam kombi prevoz sa Dorćola na Zvezdaru za 4.000 RSD. Pred vama je pregled zadatka.';
  const out = run(turn(naturalReply, [], '', 'REVIEW'), 'Potvrđujem unos.', readyFacts);
  assert.equal(out.dialogue.next, 'REVIEW');
  // Ensures country code was defaulted
  const countryProposal = out.proposals.find(p => p.key === 'need.task_country_code');
  assert.ok(countryProposal, 'Must propose task_country_code RS for review');
  assert.equal(countryProposal.value, 'RS');
  // The database rejects any proposal without a display value (V2_FACT_DISPLAY_INVALID).
  assert.equal(countryProposal.displayValue, 'Srbija');
  for (const p of out.proposals) assert.ok(typeof p.displayValue === 'string' && p.displayValue.trim(), p.key);
  // Ensures natural AI reply was preserved instead of replaced with robotic canned message
  assert.equal(out.assistantMessage, naturalReply);
});

test('a REVIEW hint cannot claim readiness or ask the user to name Gemini-generated fields',()=>{
  const cityOnlyFacts = active([
    ['need.description', 'Čišćenje stana u Novom Sadu'],
    ['need.people_needed', 1],
    ['need.price_mode', 'OFFERS'],
    ['need.schedule_kind', 'WEEK_FLEXIBLE'],
    ['need.task_geography', { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Centar', label: 'Centar' } }],
  ]);
  const out = run(turn('Zabeležio sam, pregledajte detalje.', [], '', 'REVIEW'), 'U celom gradu, gde god odgovara.', cityOnlyFacts);
  assert.equal(out.dialogue.next, 'ACK');
  assert.equal(out.dialogue.questionKey, '');
  assert.doesNotMatch(out.assistantMessage, /pregledajte detalje/);
  assert.match(out.assistantMessage, /Nisam mogao da pripremim pregled zadatka/);
  assert.equal(out.proposals.some(p=>['need.title','need.category'].includes(p.key)),false);
  const natural = 'Opis mesta je jasan. Recite mi još šta tačno treba očistiti, pa ćemo dovršiti nacrt.';
  const safe = run(turn(natural, [], '', 'REVIEW'), 'Kako ide dalje?', cityOnlyFacts, [], time, false, null, false, true);
  assert.equal(safe.assistantMessage, natural, 'a safe explanation is not replaced by a generic preparation failure');
  assert.equal(safe.dialogue.next, 'ACK', 'missing generated fields still prevent REVIEW');
  const missingPrice = cityOnlyFacts.filter(item => item.fact_key !== 'need.price_mode');
  const askedPrice = run(turn(natural, [], '', 'REVIEW'), 'Kako ide dalje?', missingPrice, [], time, false, null, false, true);
  assert.equal(askedPrice.dialogue.next, 'ASK');
  assert.equal(askedPrice.dialogue.questionKey, 'need.price_mode');
  assert.match(askedPrice.assistantMessage, /ponude|cenu/i, 'a required user choice still gets a concrete question');
  assert.equal(askedPrice.technicalResult?.code, 'REVIEW_INCOMPLETE', 'a rejected readiness claim reaches Gemini for natural wording');
  assert.equal(askedPrice.safety, 'CLARIFY');
});

test('ordinary Gemini answers and questions remain intact without lexical review or question-mark repairs',()=>{
  const ready=remotePhotoFacts();
  const answer='Mesto je već potvrđeno; pregled ćete moći da otvorite kada nastavite.';
  const keptAnswer=run(turn(answer,[], '', 'ANSWER'),'Kako ide dalje?',ready);
  assert.equal(keptAnswer.assistantMessage,answer);
  const question='Navedite još jednu važnu pojedinost o poslu.';
  const keptQuestion=run({...turn(question,[], 'need.description', 'ASK'),safety:'CLARIFY'},'Potrebna mi je pomoć.',ready);
  assert.equal(keptQuestion.assistantMessage,question);
  assert.equal(keptQuestion.dialogue.next,'ASK');
});

// Owner, 26.11.2026: the application deadline is never asked; a complete draft goes to review, and a stated deadline is still taken.
test('a complete draft without an application deadline goes to review without asking for one',()=>{
  const base=remotePhotoFacts().filter(row=>row.fact_key!=='need.response_deadline');
  const out=run(turn('Sve je zabeleženo.',[],'','REVIEW'),'To je sve.',base);
  assert.notEqual(out.dialogue.questionKey,'need.response_deadline');
  assert.doesNotMatch(out.assistantMessage,/do kada primate prijave/u);
  const ownQuestion=run(turn('Važi. Da li je fotografija u boji?',[],'','ACK'),'Jedna fotografija.',base);
  assert.equal(ownQuestion.assistantMessage,'Važi. Da li je fotografija u boji?','a reply that asks something of its own keeps it');
});

test('a repeated schedule or daily rate is answered only when this turn carries it, never in a loop',()=>{
  const said=turn('U redu.',[fact('need.schedule_kind','FIXED_WINDOW','Svaki dan ujutru'),fact('need.starts_at','2026-11-10T08:00:00+01:00','Svaki dan ujutru')],'','ACK'); said.dialogue.schedulePattern='REPEATED';
  const first=run(said,'Svaki dan ujutru po pola sata, Novi Sad, Liman');
  assert.match(first.assistantMessage,/upisujemo prvi termin/u);
  const carried=turn('Razumem, mirna je. Koji budžet nudite?',[],'need.price_mode','ASK'); carried.dialogue.schedulePattern='REPEATED';
  const later=run(carried,'Mali pas, mirna je');
  assert.doesNotMatch(later.assistantMessage,/upisujemo prvi termin/u);
  const day=turn('Zabeležio sam okupljanje kod Sajma.',[],'','ACK'); day.dialogue.priceUnit='PER_DAY';
  assert.doesNotMatch(run(day,'Okupljamo se kod Sajma').assistantMessage,/Dnevnic/u);
  const daySaid=turn('U redu.',[fact('need.price_rsd',5000,'5000')],'','ACK'); daySaid.dialogue.priceUnit='PER_DAY';
  assert.match(run(daySaid,'Dnevnica je 5000').assistantMessage,/Cenu po danu ne upisujemo posebno/u);
});

test('"po 4000 svakom" and "2000 po času" are a stated price, not an unexplained number',()=>{
  const asked=[{role:'USER',body:'Trebaju mi 2 konobara'},{role:'ASSISTANT',body:'Imate li okvirni budžet ili želite ponude?'}];
  const each=turn('Zabeležio sam 4.000 RSD po osobi.',[fact('need.price_mode','MY_PRICE','Po 4000 svakom'),fact('need.price_rsd',4000,'4000'),
    fact('need.price_basis','PER_PERSON','svakom')],'','ACK');
  const out=run(each,'Po 4000 svakom',active([['need.people_needed',2]]),asked);
  assert.doesNotMatch(out.assistantMessage,/na šta se odnosi/u);
  assert.equal(out.proposals.find(p=>p.key==='need.price_rsd')?.value,4000);
});

test('a refused daily rate keeps the clean job description',()=>{
  const value=turn('Dnevnica.',[fact('need.description','Berba malina, potrebno 5 radnika','berba malina'),fact('need.price_rsd',4000,'4000 dnevnica')],'','ACK');
  value.dialogue.priceUnit='PER_DAY';
  const out=run(value,'Trebaju mi radnici za berbu malina, 5 ljudi, plaćam 4000 dnevnica');
  assert.match(out.assistantMessage,/Cenu po danu ne upisujemo posebno/u);
  assert.equal(out.proposals.find(p=>p.key==='need.description')?.value,'Berba malina, potrebno 5 radnika');
  assert.equal(out.proposals.some(p=>p.key==='need.price_rsd'),false);
});

test('a daily rate without a stated duration cannot become an invented total',()=>{
  const ask=turn('To je 5 dana po 1.000 dinara, ukupno 5.000 dinara. Važi li tako?',[fact('need.price_rsd',1000,'1000 dinara dnevno')],'','ASK');
  ask.dialogue.priceUnit='PER_DAY';
  const first=run(ask,'1000 dinara dnevno');
  assert.doesNotMatch(first.assistantMessage,/5\.000 dinara/u,'the user never stated five days');
  assert.equal(first.proposals.some(p=>p.key==='need.price_rsd'),false,'nothing is written before the confirmation');
  const history=[{role:'USER',body:'1000 dinara dnevno'},{role:'ASSISTANT',body:first.assistantMessage}];
  const unconfirmed=run(turn('Upisao sam 5.000 dinara ukupno.',[fact('need.price_mode','MY_PRICE','važi'),fact('need.price_rsd',5000,'važi'),fact('need.price_basis','TOTAL','važi')],'','ACK'),'Važi',[],history);
  assert.equal(unconfirmed.proposals.some(p=>p.key==='need.price_rsd'),false,'a bare acknowledgement cannot confirm an amount that was never asked');
  const confirmed=run(turn('Upisao sam 5.000 dinara ukupno.',[fact('need.price_mode','MY_PRICE','5000'),fact('need.price_rsd',5000,'5000'),fact('need.price_basis','TOTAL','ukupno')],'','ACK'),'Ukupno nudim 5000 dinara',[],history);
  assert.equal(confirmed.proposals.find(p=>p.key==='need.price_rsd')?.value,5000,'an explicit total remains valid');
  const invented=run(turn('Upisao sam 7.000 dinara.',[fact('need.price_mode','MY_PRICE','važi'),fact('need.price_rsd',7000,'važi'),fact('need.price_basis','TOTAL','važi')],'','ACK'),'Važi',[],history);
  assert.equal(invented.proposals.some(p=>p.key==='need.price_rsd'),false,'an amount nobody said or asked about is dropped');
});

// Live round of 50 conversations (owner-approved, 23.11.2026): replies that Gemini understood must not become canned questions.
test('after our price question, "Subota, 5000" is the price; a date, time or headcount number never is',()=>{
  const asked=[{role:'USER',body:'Pranje prozora, Šabac'},{role:'ASSISTANT',body:'Za kada planirate radove? Imate li okvirni budžet ili želite ponude?'}];
  const price=()=>turn('Zabeležio sam subotu i 5.000 dinara.',[fact('need.price_mode','MY_PRICE','5000'),fact('need.price_rsd',5000,'5000'),fact('need.price_basis','TOTAL','5000')],'','ACK');
  for (const answer of ['Subota, 5000','5000 za ceo period','Sutra, 5000. Šaljem sliku']) {
    const out=run(price(),answer,[],asked);
    assert.doesNotMatch(out.assistantMessage,/na šta se odnosi|Da li je taj iznos/u,answer);
    assert.equal(out.proposals.find(p=>p.key==='need.price_rsd')?.value,5000,answer);
  }
  const volunteered=run(price(),'Subota, 5000');
  assert.equal(volunteered.proposals.find(p=>p.key==='need.price_rsd')?.value,5000,'Gemini decides the meaning; the amount stands in the message');
  const nowhere=run(price(),'Subota ujutru');
  assert.equal(nowhere.proposals.some(p=>p.key==='need.price_rsd'),false,'an amount the person never said is not written');
  const people=run(turn('U redu.',[fact('need.people_needed',5,'5 radnika')],'','ACK'),'Subota, 5 radnika',[],asked);
  assert.equal(people.proposals.some(p=>p.key==='need.price_rsd'),false,'the model supplies a headcount, not a price');
  assert.equal(people.proposals.find(p=>p.key==='need.people_needed')?.value,5);
});

test('a computed amount without a stated quantity is not shown as the user’s price',()=>{
  const asked=[{role:'ASSISTANT',body:'Imate li okvirni budžet?'}];
  const out=run(turn('To je 30 m² po 600 dinara, ukupno 18.000 dinara. Da li je tako u redu?',[fact('need.price_rsd',18000,'600 dinara po kvadratu')],'','ASK'),'Za dve nedelje, 600 dinara po kvadratu',[],asked);
  assert.doesNotMatch(out.assistantMessage,/18\.000 dinara/u,'the user never stated 30 m² or approved the computed total');
  assert.equal(out.technicalResult?.code,'PRICE_NOT_STATED');
  assert.equal(out.proposals.some(p=>p.key==='need.price_rsd'),false,'nothing is written before the yes');
});

test('several days in a row with a daily rate are one task, not a repeating one; a per-hour hint without an amount asks nothing',()=>{
  const multi=turn('Ukupno 3 dana po 4.000 dinara, to je 12.000 dinara. Važi li?',[],'','ASK');
  multi.dialogue.schedulePattern='REPEATED'; multi.dialogue.priceUnit='PER_DAY';
  const out=run(multi,'Počinjemo 1. decembra, 3 dana po 8 sati, plaćam 4000 dnevno');
  assert.doesNotMatch(out.assistantMessage,/upisujemo prvi termin/u);
  const lesson=turn('Zabeležio sam prvi čas u utorak u 18h. Imate li okvirni budžet?',[],'','ASK'); lesson.dialogue.priceUnit='PER_HOUR';
  const plain=run(lesson,'Utorkom i četvrtkom, prvi čas ovaj utorak');
  assert.doesNotMatch(plain.assistantMessage,/po osobi po satu|Koliko plaćate po satu/u);
});

test('"Od danas do nedelje" as this week (WEEK_FLEXIBLE) is a bounded range, not a canned date question',()=>{
  const week=flexibleTurn([fact('need.schedule_kind','WEEK_FLEXIBLE','od danas do nedelje'),
    fact('need.starts_at','2026-11-09T00:00:00+01:00','od danas do nedelje'),fact('need.ends_at','2026-11-16T00:00:00+01:00','od danas do nedelje')]);
  week.assistantMessage='U redu, bilo koji dan ove nedelje.';
  const out=run(week,'Bilo koji dan od danas do nedelje');
  assert.doesNotMatch(out.assistantMessage,/Do kada Vam je ovo potrebno/u);
  assert.equal(out.proposals.find(p=>p.key==='need.schedule_kind')?.value,'FLEXIBLE'); // calendar-pinned before readiness
});

test('c02 (DEV v247): "sutra do 8" — the model\'s own hour question stays; a reply that asks nothing gets the schedule question',()=>{
  const ask=turn('Mislite li sutra do 8 ujutru ili do 20h uveče?',[],'','CLARIFY');
  ask.dialogue.schedulePattern='FLEXIBLE_RANGE';
  const kept=run(ask,'Treba mi neko da odveze stari frižider na otpad, Zemun, ulica Cara Dušana, sutra do 8, 3000 ukupno');
  assert.equal(kept.assistantMessage,'Mislite li sutra do 8 ujutru ili do 20h uveče?');
  assert.equal(kept.proposals.some(p=>['need.schedule_kind','need.starts_at','need.ends_at'].includes(p.key)),false);
  // No question and no bound: nothing may be claimed about the schedule, so the server asks.
  const silent=turn('U redu, zabeležio sam termin.',[],'','ACK');
  silent.dialogue.schedulePattern='FLEXIBLE_RANGE';
  assert.match(run(silent,'sutra do 8').assistantMessage,/Do kada Vam je ovo potrebno/u);
  // Reversed bounds are never left to a model question: both are withheld and the schedule is asked.
  const reversed=flexibleTurn([fact('need.starts_at','2026-11-12T00:00:00+01:00','od četvrtka'),fact('need.ends_at','2026-11-10T00:00:00+01:00','do utorka')]);
  reversed.assistantMessage='Da li Vam odgovara i vikend?';reversed.dialogue.next='ASK';
  const out=run(reversed,'od četvrtka do utorka');
  assert.equal(out.proposals.some(p=>['need.starts_at','need.ends_at'].includes(p.key)),false);
  assert.doesNotMatch(out.assistantMessage,/vikend/u);
});

// Owner's conversation, 06.12.2026: pljeskavica iz Niša u Novi Sad, "sutra do 8", then "do 8 uveče".
const pljeskavica = active([
  ['need.title', 'Kupovina i dostava pljeskavice iz Niša u Novi Sad'], ['need.description', 'Kupovina pljeskavice u Nišu i dostava u Novi Sad.'],
  ['need.category', 'Potrčko i brza gradska dostava'], ['need.people_needed', 1], ['need.task_country_code', 'RS'],
  ['need.price_mode', 'MY_PRICE'], ['need.price_rsd', 5000], ['need.price_basis', 'TOTAL'],
  ['need.task_geography', { mode: 'POINT_TO_POINT', start: { city: 'Niš', label: 'Niš' }, end: { city: 'Novi Sad', label: 'Novi Sad' } }],
]);

test('owner 06.12: the server no longer guesses about hours; a deadline alone is FLEXIBLE and never asks for a start', () => {
  // An hour the model asks about stays its own question; one it settles stays settled. No regex reads the person's words.
  const asked = run(turn('Mislite li do 8 ujutru ili do 8 uveče?', [], 'need.ends_at', 'ASK'), 'Сутра до 8', pljeskavica);
  assert.equal(asked.assistantMessage, 'Mislite li do 8 ujutru ili do 8 uveče?');
  const settled = run(turn('Važi, sutra do 08:00.', [fact('need.schedule_kind', 'FLEXIBLE', 'Sutra do 08:00'),
    fact('need.ends_at', '2026-11-10T08:00:00+01:00', 'Sutra do 08:00')], '', 'ACK'), 'Sutra do 08:00.', pljeskavica);
  assert.equal(settled.proposals.find(p => p.key === 'need.ends_at').value, '2026-11-10T08:00:00+01:00');
  // A window decided in this message with only its end is the deadline it was said as; its quote stays the evidence.
  for (const kind of ['FIXED_WINDOW', 'FLEXIBLE']) {
    const answered = run(turn('Zabeležio sam rok sutra do 20 časova.', [fact('need.schedule_kind', kind, 'do 8 uveče'),
      fact('need.ends_at', '2026-11-10T20:00:00+01:00', 'do 8 uveče')], '', 'ACK'), 'Do 8 uveče mi treba.', pljeskavica);
    assert.doesNotMatch(answered.assistantMessage, /počinje|početk/u, kind);
    const schedule = answered.proposals.find(p => p.key === 'need.schedule_kind');
    assert.equal(schedule.value, 'FLEXIBLE', kind);assert.equal(schedule.evidence, 'do 8 uveče');
    assert.equal(answered.proposals.some(p => p.key === 'need.starts_at'), false, 'no start is invented');
  }
  // An older FIXED_WINDOW is not re-read when this message talks about something else (the price).
  const older = [...pljeskavica.filter(f => f.fact_key !== 'need.price_rsd'), ...active([['need.schedule_kind', 'FIXED_WINDOW'], ['need.ends_at', '2026-11-10T20:00:00+01:00']])];
  const price = run(turn('Koliko nudite?', [fact('need.price_rsd', 4000, '4.000')], 'need.starts_at', 'ASK'), 'Nudim 4.000.', older);
  assert.equal(price.proposals.some(p => p.key === 'need.schedule_kind'), false);
});

test('owner 06.12: the model is told where the task stands, in words, and the next step is true', () => {
  const facts = [...pljeskavica, ...active([['need.schedule_kind', 'FLEXIBLE'], ['need.ends_at', '2026-11-10T20:00:00+01:00']])];
  const before = sandbox.state(pljeskavica, time);
  assert.match(before, /Za nacrt još nedostaje: kada to treba da bude urađeno/);
  assert.match(before, /polazište: Niš \(poznat samo grad\); odredište: Novi Sad \(poznat samo grad\)/);
  assert.match(before, /nikada ne tvrdite da je nešto od toga urađeno/);
  assert.doesNotMatch(before, /lat|lng|exact_address|[0-9a-f]{8}-[0-9a-f]{4}/);
  const complete = sandbox.state(facts, time);
  assert.match(complete, /Svi obavezni podaci za nacrt su poznati/);
  assert.match(complete, /mapa se može ponuditi/, 'the rest is known: the map opens on the city, nothing waits for a street');
  // The model's own reply is kept when it is true; no fixed route question is put in its place.
  const reply = 'Odlično, imam sve. Sada na mapi označite mesto preuzimanja u Nišu i dostave u Novom Sadu.';
  assert.equal(run(turn(reply, [], '', 'REVIEW'), 'Da.', facts).assistantMessage, reply);
  // "Ready" while something required is missing is not said; the missing piece is asked.
  const early = run(turn('Pregled zadatka je spreman.', [], '', 'REVIEW'), 'Da.', pljeskavica);
  assert.match(early.assistantMessage, /kada to treba da bude urađeno/);
  // A relative day said yesterday is checked with the person, not silently moved.
  const yesterday = [...pljeskavica, { fact_key: 'need.schedule_kind', fact_value: 'TOMORROW_FLEXIBLE', status: 'CONFIRMED', created_at: '2026-11-08T20:00:00Z' }];
  assert.match(sandbox.state(yesterday, time), /Termin „sutra“ je rečen 08\.11\.2026, a danas je 09\.11\.2026/);
  assert.doesNotMatch(sandbox.state([...pljeskavica, { ...yesterday.at(-1), created_at: '2026-11-09T08:00:00Z' }], time), /je rečen/);
});

test('AI-6 (DEV probe 06.12): a place sent as point/points is the same place; an unclear list stays refused', () => {
  const plain = v => JSON.parse(JSON.stringify(v));
  const vracar = { city: 'Beograd', area: 'Vračar', label: 'Njegoševa, Vračar' };
  assert.deepEqual(plain(sandbox.normalizeGeo({ mode: 'STATIONARY', point: vracar })), { mode: 'STATIONARY', start: vracar });
  assert.deepEqual(plain(sandbox.normalizeGeo({ mode: 'STATIONARY', points: [{ city: 'Niš', area: 'Medijana' }] })),
    { mode: 'STATIONARY', start: { city: 'Niš', area: 'Medijana', label: 'Medijana' } });
  assert.deepEqual(plain(sandbox.normalizeGeo({ mode: 'POINT_TO_POINT', points: [{ city: 'Niš' }, { city: 'Novi Sad' }] })),
    { mode: 'POINT_TO_POINT', start: { city: 'Niš', area: '', label: 'Niš' }, end: { city: 'Novi Sad', area: '', label: 'Novi Sad' } });
  const stops = sandbox.normalizeGeo({ mode: 'MULTI_STOP', points: [{ city: 'Beograd', label: 'Zemun' }, { city: 'Beograd', label: 'Dorćol' }, { city: 'Beograd', label: 'Vračar' }] });
  assert.deepEqual([stops.start.label, stops.waypoints.map(w => w.label), stops.end.label], ['Zemun', ['Dorćol'], 'Vračar']);
  for (const raw of [
    { mode: 'STATIONARY', points: [{ city: 'Beograd' }, { city: 'Niš' }] }, // which one is the place?
    { mode: 'POINT_TO_POINT', points: [{ city: 'Niš' }] }, // a route needs both ends
    { mode: 'STATIONARY', point: vracar, start: vracar }, // two answers for one point
    { mode: 'STATIONARY', point: vracar, points: [vracar] },
    { mode: 'STATIONARY', points: [] }, { mode: 'STATIONARY', point: [vracar] },
  ]) assert.equal(sandbox.normalizeGeo(raw), null, JSON.stringify(raw));
});

test('AI-6/AI-7: the model is told not to call the draft ready, and not to repeat nor invent an ambiguous hour', () => {
  // The Edge does not know which points the person confirmed (need.resolved_location never reaches it), so a reply is not replaced
  // on that ground; the rule is the model's, worded so it is true before and after the map.
  const state = sandbox.state(pljeskavica, time);
  assert.match(state, /Ne recite da je nacrt ili pregled spreman ili pripremljen/);
  assert.match(state, /sledeći korak mapa ako mesto na njoj još nije potvrđeno/);
  // Owner, 06.12.2026: a clear meaning is recorded and shown; a really open one is asked once and never invented.
  assert.match(state, /ako ga priroda zadatka ili razgovor jasno određuje, zabeležite to značenje i navedite ga/);
  assert.match(state, /ne ponavljajte pitanje i ne izmišljajte sat: zabeležite samo dan, bez sata/);
  assert.doesNotMatch(state, /verovatnije/);
});

test('AI-7: "sutra" keeps the meant day; a schedule changed to flexible or "po dogovoru" keeps no stale bound', () => {
  const plain = v => JSON.parse(JSON.stringify(v));
  const now = sandbox.time(new Date('2026-12-06T10:00:00Z')); // Sunday 6.12.2026, 11:00 in Belgrade
  const ps = { confirmedSlots: [], reviewPrepared: false };
  const byKey = r => Object.fromEntries(r.proposals.map(p => [p.key, p]));
  const tomorrow = byKey(sandbox.settle(turn('U redu.', [fact('need.schedule_kind', 'TOMORROW_FLEXIBLE', 'sutra')]), [], now, ps));
  assert.equal(tomorrow['need.schedule_kind'].value, 'FLEXIBLE');
  assert.equal(tomorrow['need.schedule_kind'].displayValue, 'Sutra (7.12.)');
  assert.equal(tomorrow['need.starts_at'].value, '2026-12-07T00:00:00+01:00');
  assert.equal(tomorrow['need.ends_at'].value, '2026-12-08T00:00:00+01:00');
  assert.equal(tomorrow['need.ends_at'].displayValue, 'Do kraja 7.12.');
  // A bound the person gave inside that day stays ("sutra posle 15h").
  const after3 = byKey(sandbox.settle(turn('U redu.', [fact('need.schedule_kind', 'TOMORROW_FLEXIBLE', 'sutra posle 15h'),
    fact('need.starts_at', '2026-12-07T15:00:00+01:00', 'posle 15h')]), [], now, ps));
  assert.equal(after3['need.starts_at'].value, '2026-12-07T15:00:00+01:00');
  assert.equal(after3['need.starts_at'].displayValue, 'Od 7.12. u 15:00');
  const today = byKey(sandbox.settle(turn('U redu.', [fact('need.schedule_kind', 'TODAY_FLEXIBLE', 'danas')]), [], now, ps));
  assert.equal(today['need.starts_at'], undefined, 'today has no start in the past');
  assert.equal(today['need.ends_at'].value, '2026-12-07T00:00:00+01:00');
  const week = byKey(sandbox.settle(turn('U redu.', [fact('need.schedule_kind', 'WEEK_FLEXIBLE', 'ove nedelje')]), [], now, ps));
  assert.equal(week['need.ends_at'].value, now.nextCalendarWeek.startsAt);
  // Changed to "po dogovoru": the old fixed bounds are cleared through the server action, together with the new kind.
  const fixed = active([['need.schedule_kind', 'FIXED_WINDOW'], ['need.starts_at', '2026-12-07T08:00:00+01:00'], ['need.ends_at', '2026-12-07T12:00:00+01:00']]);
  const agreed = sandbox.settle(turn('U redu, po dogovoru.', [fact('need.schedule_kind', 'FLEXIBLE', 'po dogovoru')]), fixed, now, ps);
  assert.equal(agreed.scheduleBoundsCleared, true);
  assert.deepEqual(plain(sandbox.persist(agreed)).map(p => p.action ?? p.key), ['CLEAR_SCHEDULE_BOUNDS', 'need.schedule_kind']);
  // Same kind, a refused turn, or an Edge without the AI-7 server state: nothing is cleared.
  assert.equal(sandbox.settle(turn('U redu.', [fact('need.schedule_kind', 'FIXED_WINDOW', 'u 9')]), fixed, now, ps).scheduleBoundsCleared, undefined);
  assert.equal(sandbox.settle({ ...turn('Ne.', [fact('need.schedule_kind', 'FLEXIBLE', 'x')]), safety: 'REVIEW' }, fixed, now, ps).scheduleBoundsCleared, undefined);
  assert.equal(sandbox.settle(turn('U redu.', [fact('need.schedule_kind', 'FLEXIBLE', 'po dogovoru')]), fixed, now, null).scheduleBoundsCleared, undefined);
  assert.deepEqual(plain(sandbox.persist({ ...agreed, safety: 'REVIEW' })).map(p => p.action ?? p.key), ['need.schedule_kind']);
  // "Sutra" after a fixed term: the new day replaces both bounds; nothing stale remains to clear.
  const moved = sandbox.settle(turn('U redu.', [fact('need.schedule_kind', 'TOMORROW_FLEXIBLE', 'sutra')]), fixed, now, ps);
  assert.equal(moved.scheduleBoundsCleared, undefined);
  const movedToday = sandbox.settle(turn('U redu.', [fact('need.schedule_kind', 'TODAY_FLEXIBLE', 'danas')]), fixed, now, ps);
  assert.equal(movedToday.scheduleBoundsCleared, true, 'the old 8:00 start would otherwise stay');
});

test('AI-7 (owner review 208e478d): a withdrawn limit is cleared even when the kind stays FLEXIBLE; an omitted one is kept', () => {
  const plain = v => JSON.parse(JSON.stringify(v));
  const now = sandbox.time(new Date('2026-12-06T10:00:00Z'));
  const ps = { confirmedSlots: [], reviewPrepared: false };
  const keys = r => plain(sandbox.persist(r)).map(p => p.action ?? `${p.key}=${p.value}`);
  const withLimits = (proposals, scheduleLimits) => ({ ...turn('U redu.', proposals), dialogue: { ...turn('').dialogue, scheduleLimits } });
  const start = '2026-12-08T00:00:00+01:00', end = '2026-12-11T00:00:00+01:00';
  const deadline = active([['need.schedule_kind', 'FLEXIBLE'], ['need.ends_at', end]]);
  // "Rok mi više nije bitan, dogovoriću se sa izvršiocem": the kind stays FLEXIBLE, so the guards dropped the equal kind
  // proposal; the model's own reading (REPLACE) restores it for the clear and removes the old deadline.
  const said = [fact('need.schedule_kind', 'FLEXIBLE', 'dogovoriću se sa izvršiocem')];
  const withdrawn = sandbox.settle(withLimits([], 'REPLACE'), deadline, now, ps, said);
  assert.equal(withdrawn.scheduleBoundsCleared, true);
  assert.deepEqual(keys(withdrawn), ['CLEAR_SCHEDULE_BOUNDS', 'need.schedule_kind=FLEXIBLE']);
  // The same message read as KEEP, or a message about something else, never touches the deadline.
  assert.equal(sandbox.settle(withLimits([], 'KEEP'), deadline, now, ps, said).scheduleBoundsCleared, undefined);
  assert.deepEqual(keys(sandbox.settle(withLimits([fact('need.price_rsd', 3000, '3000')], 'KEEP'), deadline, now, ps)), ['need.price_rsd=3000']);
  // An earlier prepared output without the field means KEEP.
  assert.equal(sandbox.settle(turn('U redu.', []), deadline, now, ps, said).scheduleBoundsCleared, undefined);
  // REPLACE without the kind stated by the model: nothing to clear with (the server requires the kind in the same turn).
  assert.equal(sandbox.settle(withLimits([], 'REPLACE'), deadline, now, ps, []).scheduleBoundsCleared, undefined);
  // Two bounds -> no bound ("ipak kad se dogovorimo").
  const range = active([['need.schedule_kind', 'FLEXIBLE'], ['need.starts_at', start], ['need.ends_at', end]]);
  assert.deepEqual(keys(sandbox.settle(withLimits([], 'REPLACE'), range, now, ps, said)), ['CLEAR_SCHEDULE_BOUNDS', 'need.schedule_kind=FLEXIBLE']);
  // Two bounds -> only the start ("bitno je samo da ne počne pre utorka"): the model restates the start (dropped by the guards as
  // equal); it is sent again so the clear removes only the deadline.
  const onlyStart = sandbox.settle(withLimits([], 'REPLACE'), range, now, ps, [...said, fact('need.starts_at', start, 'ne pre utorka')]);
  assert.deepEqual(keys(onlyStart), ['CLEAR_SCHEDULE_BOUNDS', 'need.schedule_kind=FLEXIBLE', `need.starts_at=${start}`]);
  // Two bounds -> a new deadline only.
  const newEnd = '2026-12-12T00:00:00+01:00';
  assert.deepEqual(keys(sandbox.settle(withLimits([fact('need.ends_at', newEnd, 'do petka')], 'REPLACE'), range, now, ps,
    [...said, fact('need.ends_at', newEnd, 'do petka')])), ['CLEAR_SCHEDULE_BOUNDS', `need.ends_at=${newEnd}`, 'need.schedule_kind=FLEXIBLE']);
  // A new deadline read as KEEP (an ordinary update): the known start stays.
  assert.equal(sandbox.settle(withLimits([fact('need.ends_at', newEnd, 'do petka')], 'KEEP'), range, now, ps).scheduleBoundsCleared, undefined);
  // A kind change restating an unchanged bound keeps that bound (it was dropped by the guards as equal to the active fact).
  const fixed = active([['need.schedule_kind', 'FIXED_WINDOW'], ['need.starts_at', start], ['need.ends_at', end]]);
  const toDeadline = sandbox.settle(withLimits([fact('need.schedule_kind', 'FLEXIBLE', 'do roka')], 'KEEP'), fixed, now, ps,
    [fact('need.schedule_kind', 'FLEXIBLE', 'do roka'), fact('need.ends_at', end, 'do četvrtka')]);
  assert.deepEqual(keys(toDeadline), ['CLEAR_SCHEDULE_BOUNDS', 'need.schedule_kind=FLEXIBLE', `need.ends_at=${end}`]);
  // Without the AI-7 server state nothing is cleared.
  assert.equal(sandbox.settle(withLimits([], 'REPLACE'), deadline, now, null, said).scheduleBoundsCleared, undefined);
});

test('AI-7: the server state of the map and the review reaches the model and decides the next step', () => {
  const input = 'Treba mi pomoć da se prenesu kutije iz podruma u stan, Novi Beograd, blok 45, u četvrtak, 3000 ukupno';
  const geo = {mode:'STATIONARY',start:{city:'Beograd',area:'Blok 45',label:'Blok 45, Novi Beograd'}};
  const proposals = [fact('need.title','Prenos kutija',input), fact('need.category','Nošenje',input), fact('need.description','Prenos kutija iz podruma',input),
    fact('need.people_needed',1,input), fact('need.price_mode','MY_PRICE','3000'), fact('need.price_rsd',3000,'3000'),
    fact('need.schedule_kind','FLEXIBLE','u četvrtak'), fact('need.task_country_code','RS',input), fact('need.task_geography',geo,'Novi Beograd, blok 45')];
  const claim = 'Sve ključne detalje sam zabeležio. Možete pogledati pripremljeni nacrt zadatka.';
  // The server knows the point still waits on the map: the claim is replaced by the true next step.
  const pending = run(turn(claim, proposals, '', 'REVIEW'), input, [], [], time, false, {confirmedSlots: [], reviewPrepared: false});
  assert.match(pending.assistantMessage, /mapi/); assert.doesNotMatch(pending.assistantMessage, /pripremljeni nacrt/);
  const natural = 'Još potvrdite tačku na mapi; zatim ćete moći da pogledate nacrt.';
  const truthful = run(turn(natural, proposals, '', 'REVIEW'), input, [], [], time, false,
    {confirmedSlots: [], reviewPrepared: false}, false, true);
  assert.equal(truthful.assistantMessage, natural, 'a self-checked truthful reply is not replaced');
  assert.equal(truthful.dialogue.next, 'ACK', 'the pending map still prevents REVIEW');
  assert.match(truthful.nextStep, /mapi/, 'the server still supplies the authoritative next step');
  assert.equal(pending.dialogue.next, 'ACK', 'an unverified or false readiness claim keeps the fallback');
  const safeAck = 'Za pregled ćete još potvrditi mesto.';
  const acknowledged = run(turn(safeAck, proposals, '', 'ACK'), input, [], [], time, false, {confirmedSlots: [], reviewPrepared: false});
  assert.equal(acknowledged.assistantMessage, safeAck, 'a safe ACK keeps Gemini wording even while the map remains pending');
  assert.match(acknowledged.nextStep, /mapi/);
  // The point is already confirmed for this place (facts known before the message): the model's reply is true and stays.
  const known = active(proposals.map(p => [p.key, p.value]));
  assert.equal(run(turn(claim, [], '', 'REVIEW'), 'Hvala', known, [], time, false, {confirmedSlots: ['start'], reviewPrepared: true}).assistantMessage, claim);
  // The same reply that MOVES the place makes the old confirmation stale: the map comes again.
  const moved = proposals.map(p => p.key === 'need.task_geography' ? fact('need.task_geography', {mode:'STATIONARY',start:{city:'Beograd',area:'Zemun',label:'Zemun'}}, 'ipak Zemun') : p);
  assert.match(run(turn(claim, moved, '', 'REVIEW'), 'ipak Zemun', known, [], time, false, {confirmedSlots: ['start'], reviewPrepared: true}).assistantMessage, /mapi/);
  // No server knowledge (older SQL): nothing is replaced on a guess.
  assert.equal(run(turn(claim, proposals, '', 'REVIEW'), input).assistantMessage, claim);
  // What the model is told, in words, without coordinates.
  assert.match(sandbox.state(known, time, {confirmedSlots: [], reviewPrepared: false}), /Na mapi još nije potvrđena nijedna tačka\. Pregled zadatka još nije pripremljen\./);
  assert.match(sandbox.state(known, time, {confirmedSlots: ['start'], reviewPrepared: true}), /Sve tačke na mapi korisnik je potvrdio\. Pregled zadatka je pripremljen u aplikaciji/);
  assert.match(sandbox.state(known, time, {confirmedSlots: ['start'], reviewPrepared: false}), /Pregled zadatka još nije pripremljen; uslovi za njega su ispunjeni/);
  assert.doesNotMatch(sandbox.state(known, time, {confirmedSlots: ['start'], reviewPrepared: false}), /aplikacija upravo priprema|Pregled zadatka je pripremljen/);
  const route = active([...proposals.filter(p => p.key !== 'need.task_geography').map(p => [p.key, p.value]),
    ['need.task_geography', {mode:'POINT_TO_POINT',start:{city:'Niš',area:'',label:'Niš'},end:{city:'Novi Sad',area:'',label:'Novi Sad'}}]]);
  assert.match(sandbox.state(route, time, {confirmedSlots: ['start'], reviewPrepared: false}), /Na mapi je potvrđeno: polazište; još nije: odredište\./);
  assert.doesNotMatch(sandbox.state(route, time, {confirmedSlots: ['start'], reviewPrepared: false}), /lat|lng|latitude/);
  assert.doesNotMatch(sandbox.state(known, time), /Pregled zadatka je pripremljen|nijedna tačka/, 'without server state nothing is claimed');
  // The claim context is checked strictly.
  assert.deepEqual(JSON.parse(JSON.stringify(sandbox.claimPlace({confirmedSlots: ['start', 'waypoints/2'], reviewPrepared: false}))), {confirmedSlots: ['start', 'waypoints/2'], reviewPrepared: false});
  for (const bad of [null, {confirmedSlots: ['start']}, {confirmedSlots: 'start', reviewPrepared: true}, {confirmedSlots: ['lat'], reviewPrepared: true},
    {confirmedSlots: [], reviewPrepared: 'yes'}, {confirmedSlots: [], reviewPrepared: true, extra: 1}]) assert.equal(sandbox.claimPlace(bad), null, JSON.stringify(bad));
});

test('a contextual map turn keeps a truthful Gemini reply while refusing premature REVIEW', () => {
  const geography = {mode:'STATIONARY',start:{city:'Beograd',area:'Zemun',label:'Zemun'}};
  const facts = active([['need.title','Prenos kutija'],['need.category','Nošenje'],
    ['need.description','Prenos kutija iz stana'],['need.people_needed',1],['need.price_mode','OFFERS'],
    ['need.schedule_kind','FLEXIBLE'],['need.task_country_code','RS'],['need.task_geography',geography]]);
  const placeState = {confirmedSlots:[],reviewPrepared:false};
  const natural = 'Razumem. Pogledajte tačku na mapi i potvrdite je kada bude tačna.';
  const proposed = {...turn(natural,[],'','REVIEW'),locationAction:'CONTINUE'};
  const safe = sandbox.run(proposed,'To je ta lokacija?',[],facts,time,{phase:'PROPOSAL'},placeState,false,true);
  assert.equal(safe.assistantMessage,natural);
  assert.equal(safe.dialogue.next,'ACK');
  assert.equal(safe.locationAction,'CONTINUE');
  const unverified = sandbox.run(proposed,'To je ta lokacija?',[],facts,time,{phase:'PROPOSAL'},placeState,false,false);
  assert.match(unverified.assistantMessage,/mapi/);
  assert.notEqual(unverified.assistantMessage,natural);
  assert.equal(unverified.dialogue.next,'ACK');
  const confirmed = sandbox.run({...proposed,locationAction:'CONFIRM_DISPLAYED'},'Da',[],facts,time,
    {phase:'PROPOSAL'},placeState,false,true);
  assert.equal(confirmed.assistantMessage,natural);
  assert.equal(confirmed.dialogue.next,'REVIEW');
});

test('AI-7 DEV probe: "Može li sad pregled?" is answered honestly; a checked reply is not replaced by "still checking the work"', () => {
  const input = 'Treba mi pomoć da se prenesu kutije iz podruma u stan, Novi Beograd, blok 45, u četvrtak, 3000 ukupno';
  const geo = {mode:'STATIONARY',start:{city:'Beograd',area:'Blok 45',label:'Blok 45, Novi Beograd'}};
  const known = active([['need.title','Prenos kutija'],['need.category','Nošenje'],['need.description','Prenos kutija iz podruma'],
    ['need.people_needed',1],['need.price_mode','MY_PRICE'],['need.price_rsd',3000],['need.schedule_kind','FLEXIBLE'],
    ['need.task_country_code','RS'],['need.task_geography',geo]]);
  const ps = {confirmedSlots: [], reviewPrepared: false};
  const asked = run(turn('Sve smo zabeležili, možete pogledati pregled zadatka.', [], '', 'REVIEW'), 'Može li sad pregled?', known, [], time, false, ps);
  assert.match(asked.assistantMessage, /^Još ne: prvo označite i potvrdite mesto na mapi/);
  assert.equal(asked.stepChecked, true);
  // The checked state carries the server's own next step for the unresolved-classification guard (a01, DEV v247).
  assert.match(asked.nextStep, /Sledeći korak je mesto na mapi/);
  const placed = run(turn('U redu.', [], '', 'ACK'), 'Hvala', known, [], time, false, {confirmedSlots: ['start'], reviewPrepared: false});
  assert.equal(placed.stepChecked, true);
  assert.equal(placed.nextStep, undefined, 'no pending map point: no state reply, the classification wording stays');
  // An answer to another question stays the model's.
  const bulbs = 'Preporučljivo je da nabavite sijalice unapred. Možete nastaviti ka pregledu zadatka.';
  assert.equal(run(turn(bulbs, [], '', 'ANSWER'), 'Da li treba da kupim sijalice?', known, [], time, false, ps).assistantMessage, bulbs);
  // Without the server state, or with something still missing, nothing is marked as checked.
  assert.equal(run(turn('U redu.', [], '', 'ACK'), 'Hvala', known).stepChecked, undefined);
  assert.equal(run(turn('U redu.', [], '', 'ACK'), 'Hvala', known.filter(f => f.fact_key !== 'need.price_rsd'), [], time, false, ps).stepChecked, undefined);
  assert.equal(run(turn('U redu.', [], '', 'ACK'), 'Hvala', known.filter(f => f.fact_key !== 'need.price_rsd'), [], time, false, ps).nextStep, undefined);
  // Map guidance is not a REVIEW invitation or evidence of a classified service.
  assert.equal(asked.dialogue.next, 'ACK');
});

test('AI-8 candidate: validate the effective schedule, never clear after a rejected schedule change', () => {
  const now = sandbox.time(new Date('2026-12-06T10:00:00Z'));
  const ps = { confirmedSlots: [], reviewPrepared: false };
  const start = '2026-12-10T00:00:00+01:00', end = '2026-12-12T00:00:00+01:00', earlier = '2026-12-08T00:00:00+01:00';
  const range = active([['need.schedule_kind','FLEXIBLE'], ['need.starts_at',start], ['need.ends_at',end]]);
  const scheduleTurn = (proposals, limits = 'REPLACE', pattern = 'UNSPECIFIED') => ({
    ...turn('U redu.', proposals, '', 'ACK'),
    dialogue: { ...turn('').dialogue, next: 'ACK', scheduleLimits: limits, schedulePattern: pattern },
  });
  const execute = (raw, input, place = ps, facts = range) => {
    const checked = run(raw, input, facts, [], now, false, place);
    // Normal path is already settled; early returns only settle surviving proposals.
    return checked.scheduleSettled ? checked : sandbox.settle(checked, facts, now, place);
  };
  const persisted = r => JSON.parse(JSON.stringify(sandbox.persist(r))).map(p => p.action ?? `${p.key}=${p.value}`);
  const kind = fact('need.schedule_kind','FLEXIBLE','samo do utorka');
  for (const pattern of ['UNSPECIFIED','FLEXIBLE_RANGE']) {
    const out = execute(scheduleTurn([kind, fact('need.ends_at',earlier,'do utorka')], 'REPLACE', pattern), 'Ipak samo do utorka.');
    assert.equal(out.safety,'ALLOW');
    assert.equal(out.scheduleBoundsCleared,true);
    assert.deepEqual(persisted(out).sort(), ['CLEAR_SCHEDULE_BOUNDS','need.schedule_kind=FLEXIBLE',`need.ends_at=${earlier}`].sort());
  }
  // A genuinely reversed supplied pair remains invalid; neither old bound may be removed.
  const reversed = execute(scheduleTurn([kind,fact('need.starts_at',end,'od subote'),fact('need.ends_at',start,'do četvrtka')]),'Od subote do četvrtka.');
  assert.equal(reversed.safety,'CLARIFY'); assert.equal(reversed.scheduleBoundsCleared,undefined);
  assert.deepEqual(persisted(reversed),[]);
  const keep = execute(scheduleTurn([fact('need.ends_at',earlier,'do utorka')],'KEEP'),'Do utorka.');
  assert.equal(keep.safety,'CLARIFY'); assert.deepEqual(persisted(keep),[]);
  const retained = execute(scheduleTurn([kind,fact('need.starts_at',start,'od četvrtka')]),'Bitno je samo da ne počne pre četvrtka.');
  assert.deepEqual(persisted(retained).sort(),['CLEAR_SCHEDULE_BOUNDS','need.schedule_kind=FLEXIBLE',`need.starts_at=${start}`].sort());
  const invalidOffset = execute(scheduleTurn([kind,fact('need.ends_at','2026-12-08T10:00:00+02:00','do utorka')]),'Ipak samo do utorka.');
  assert.equal(invalidOffset.safety,'CLARIFY'); assert.deepEqual(persisted(invalidOffset),[]);
  const legacy = execute(scheduleTurn([kind,fact('need.ends_at',earlier,'do utorka')]),'Ipak samo do utorka.',null);
  assert.equal(legacy.safety,'CLARIFY'); assert.deepEqual(persisted(legacy),[]);
  assert.equal(JSON.stringify(range),JSON.stringify(active([['need.schedule_kind','FLEXIBLE'],['need.starts_at',start],['need.ends_at',end]])));
});

test('AI-8.1: rejected parser schedule facts never become intentional withdrawal or reach the writer', () => {
  const now = sandbox.time(new Date('2026-12-06T10:00:00Z'));
  const ps = { confirmedSlots: [], reviewPrepared: false };
  const range = active([['need.schedule_kind','FLEXIBLE'],
    ['need.starts_at','2026-12-10T00:00:00+01:00'], ['need.ends_at','2026-12-12T00:00:00+01:00']]);
  const prior = JSON.stringify(range);
  const wire = (key, valueJson, evidence = 'novi termin') => ({ key, valueJson, displayValue: 'Predlog', evidence, confidence: 1 });
  const kind = wire('need.schedule_kind', '"FLEXIBLE"');
  const end = wire('need.ends_at', '"2026-12-08T00:00:00+01:00"');
  const people = wire('need.people_needed', '2', 'dva čoveka');
  const publicCopy = wire('need.description', '"Novi termin"', 'novi termin');
  const raw = (facts, safety = 'ALLOW', limits = 'REPLACE', pattern = 'FLEXIBLE_RANGE') => ({
    safety, assistantMessage: 'Termin je zabeležen.', facts,
    dialogue: { next: 'ACK', questionKey: 'NONE', taskRelation: 'CONTINUE', priceUnit: 'UNSPECIFIED',
      schedulePattern: pattern, scheduleLimits: limits },
  });
  const execute = parsed => {
    // REVIEW is not eligible for change admission in callGemini/parseOutput.
    if (!['ALLOW','CLARIFY'].includes(parsed.safety)) return parsed;
    const checked = run(parsed, 'Ipak novi termin, potrebna su mi dva čoveka.', range, [], now, false, ps);
    return checked.scheduleSettled ? checked : sandbox.settle(checked, range, now, ps);
  };
  const keys = result => JSON.parse(JSON.stringify(sandbox.persist(result))).map(p => p.action ?? p.key).sort();
  for (const facts of [
    [kind,wire('need.ends_at','{'),people,publicCopy],
    [kind,wire('need.ends_at','8'),people],
    [kind,wire('need.starts_at','null'),people],
    [wire('need.schedule_kind','"INVALID"'),end,people],
    [kind,end,wire('need.starts_at','{}'),people],
    [kind,wire('need.ends_at','false'),people],
    [kind,wire('need.ends_at','[]'),people],
  ]) {
    const parsed = sandbox.parse(raw(facts));
    assert.equal(parsed.safety, 'CLARIFY');
    assert.equal(parsed.dialogue.scheduleLimits, 'KEEP');
    assert.equal(parsed.dialogue.schedulePattern, 'UNSPECIFIED');
    const result = execute(parsed);
    assert.deepEqual(keys(result), ['need.people_needed']);
    assert.equal(result.scheduleBoundsCleared, undefined);
  }
  const review = sandbox.parse(raw([kind,wire('need.ends_at','null'),people],'REVIEW'));
  assert.equal(review.safety,'REVIEW');
  assert.deepEqual(keys(execute(review)), ['need.people_needed']);
  const blocked = sandbox.parse(raw([], 'BLOCK'));
  assert.equal(blocked.safety,'BLOCK');
  assert.deepEqual(keys(execute(blocked)), []);
  // No rejected value: an explicit withdrawal remains legal.
  const withdrawn = execute(sandbox.parse(raw([kind], 'ALLOW','REPLACE','UNSPECIFIED')));
  assert.deepEqual(keys(withdrawn), ['CLEAR_SCHEDULE_BOUNDS','need.schedule_kind']);
  assert.equal(JSON.stringify(range), prior);
});

test('AI-8.2: readiness sees a withdrawn start, converts a deadline-only replacement and uses the actual write delta', () => {
  const now = sandbox.time(new Date('2026-12-06T10:00:00Z'));
  const ps = { confirmedSlots: ['start','end'], reviewPrepared: false };
  const previous = [...pljeskavica, ...active([['need.schedule_kind','FIXED_WINDOW'],
    ['need.starts_at','2026-12-10T10:00:00+01:00'],['need.ends_at','2026-12-10T12:00:00+01:00']])];
  const kind = fact('need.schedule_kind','FIXED_WINDOW','novi termin');
  const deadline = fact('need.ends_at','2026-12-08T20:00:00+01:00','do utorka u 20h');
  const response = turn('Važi, do utorka u 20h.',[kind,deadline],'','REVIEW');
  response.dialogue.scheduleLimits='REPLACE';
  const result = run(response,'Ipak mi treba samo do utorka u 20h.',previous,[],now,false,ps);
  assert.equal(result.scheduleSettled,true);
  assert.equal(result.scheduleBoundsCleared,true);
  const effective = sandbox.effective(previous,result);
  assert.equal(effective.get('need.schedule_kind'),'FLEXIBLE');
  assert.equal(effective.get('need.ends_at'),deadline.value);
  assert.equal(effective.has('need.starts_at'),false);
  assert.equal(result.stepChecked,true);
  const packed = JSON.parse(JSON.stringify(sandbox.persist(result)));
  assert.equal(packed[0].action,'CLEAR_SCHEDULE_BOUNDS');
  assert.equal(packed.find(p=>p.key==='need.schedule_kind').value,'FLEXIBLE');
  assert.equal(packed.some(p=>p.key==='need.starts_at'),false);
  assert.equal(sandbox.settle(result,previous,now,ps),result,'no second settlement after readiness');

  // An incomplete fixed replacement cannot be considered ready using the withdrawn old start.
  const incomplete = turn('Pregled je spreman.',[kind],'','REVIEW');
  incomplete.dialogue.scheduleLimits='REPLACE';
  const pending = run(incomplete,'Ipak drugi fiksni termin.',previous,[],now,false,ps);
  assert.equal(sandbox.effective(previous,pending).has('need.starts_at'),false);
  assert.equal(pending.stepChecked,undefined);
  assert.doesNotMatch(pending.assistantMessage,/Pregled je spreman/);
});

test('AI-8.2: contextual map turn uses the same deadline normalization and persistence delta', () => {
  const now = sandbox.time(new Date('2026-12-06T10:00:00Z'));
  const ps = { confirmedSlots: [], reviewPrepared: false };
  const previous = [...pljeskavica, ...active([['need.schedule_kind','FIXED_WINDOW'],
    ['need.starts_at','2026-12-10T10:00:00+01:00'],['need.ends_at','2026-12-10T12:00:00+01:00']])];
  const deadline = fact('need.ends_at','2026-12-08T20:00:00+01:00','do utorka u 20h');
  const response = turn('Važi, do utorka u 20h.',[fact('need.schedule_kind','FIXED_WINDOW','do utorka'),deadline],'','ACK');
  response.dialogue.scheduleLimits='REPLACE';
  const input='Ipak mi treba samo do utorka u 20h.';
  const normal = run(response,input,previous,[],now,false,ps);
  const contextual = sandbox.run(response,input,[],previous,now,{phase:'PROPOSAL'},ps);
  const packed = r => JSON.parse(JSON.stringify(sandbox.persist(r)));
  assert.deepEqual(packed(contextual),packed(normal));
  assert.equal(sandbox.effective(previous,contextual).get('need.schedule_kind'),'FLEXIBLE');
  assert.equal(sandbox.effective(previous,contextual).has('need.starts_at'),false);
  assert.equal(sandbox.effective(previous,contextual).get('need.ends_at'),deadline.value);
  assert.equal(contextual.assistantMessage,response.assistantMessage);
});

test('AI-8.2: effective facts mirror both supported writer actions without modifying the previous snapshot', () => {
  const now = sandbox.time(new Date('2026-12-06T10:00:00Z'));
  const ps = { confirmedSlots: [], reviewPrepared: false };
  const previous = active([['need.schedule_kind','FIXED_WINDOW'],['need.starts_at','2026-12-10T10:00:00+01:00'],
    ['need.ends_at','2026-12-10T12:00:00+01:00'],['need.price_mode','MY_PRICE'],['need.price_rsd',5000],['need.price_basis','TOTAL']]);
  const before = JSON.stringify(previous);
  const response = {...turn('U redu.',[fact('need.schedule_kind','FLEXIBLE','po dogovoru')],'','ACK'),
    safety:'CLARIFY',priceRetraction:'UNSUPPORTED_CURRENCY'};
  response.dialogue.scheduleLimits='REPLACE';
  const result = sandbox.admit(response,previous,now,ps);
  const effective = sandbox.effective(previous,result);
  const persisted = JSON.parse(JSON.stringify(sandbox.persist(result)));
  assert.deepEqual(persisted.filter(p=>p.action).map(p=>p.action),['INVALIDATE_PRICE','CLEAR_SCHEDULE_BOUNDS']);
  for (const key of ['need.starts_at','need.ends_at','need.price_mode','need.price_rsd','need.price_basis']) assert.equal(effective.has(key),false);
  assert.equal(effective.get('need.schedule_kind'),'FLEXIBLE');
  assert.equal(JSON.stringify(previous),before);
});

test('AI-8.3: contradictory relative windows never silently substitute midnight or clear the previous schedule', () => {
  const now = sandbox.time(new Date('2026-12-06T10:00:00Z'));
  const ps = { confirmedSlots: [], reviewPrepared: false };
  const prior = active([['need.schedule_kind','FLEXIBLE'],['need.starts_at','2026-12-10T10:00:00+01:00'],['need.ends_at','2026-12-10T12:00:00+01:00']]);
  const before=JSON.stringify(prior);
  const k = v => fact('need.schedule_kind',v,'novi termin');
  const start = v => fact('need.starts_at',v,'od navedenog vremena');
  const end = v => fact('need.ends_at',v,'do navedenog vremena');
  const independent = fact('need.people_needed',2,'dva čoveka');
  const cases = [
    [k('TOMORROW_FLEXIBLE'),end('2026-12-09T20:00:00+01:00')],
    [k('TODAY_FLEXIBLE'),start('2026-12-05T12:00:00+01:00')],
    [k('TOMORROW_FLEXIBLE'),start('2026-12-08T00:00:00+01:00')],
    [k('TOMORROW_FLEXIBLE'),end('2026-12-07T00:00:00+01:00')],
    [k('TOMORROW_FLEXIBLE'),start('2026-12-07T19:00:00+01:00'),end('2026-12-07T12:00:00+01:00')],
  ];
  for (const proposals of cases) {
    const message=turn('Termin je sačuvan.',[...proposals,independent],'','ACK');
    message.dialogue.scheduleLimits='REPLACE';
    const result=run(message,'Ipak novi termin, dva čoveka.',prior,[],now,false,ps);
    const settled=result.scheduleSettled ? result : sandbox.settle(result,prior,now,ps);
    assert.equal(settled.safety,'CLARIFY');
    assert.equal(settled.scheduleBoundsCleared,undefined);
    assert.deepEqual(JSON.parse(JSON.stringify(sandbox.persist(settled))).map(p=>p.key),['need.people_needed']);
    assert.equal(JSON.stringify(prior),before);
  }
});

test('AI-8.3: relative dates preserve repeated bounds, evidence, civil week and real DST midnights', () => {
  const now=sandbox.time(new Date('2026-12-06T10:00:00Z'));
  const ps={confirmedSlots:[],reviewPrepared:false};
  const k=v=>fact('need.schedule_kind',v,'novi termin');
  const byKey=r=>Object.fromEntries(r.proposals.map(p=>[p.key,p]));
  const start=fact('need.starts_at','2026-12-07T15:00:00+01:00','posle 15h');
  const end=fact('need.ends_at','2026-12-07T20:00:00+01:00','do 20h');
  const prior=active([['need.schedule_kind','FLEXIBLE'],[start.key,start.value],[end.key,end.value]]);
  const proposed=turn('U redu.',[k('TOMORROW_FLEXIBLE'),start,end],'','ACK');
  proposed.dialogue.scheduleLimits='REPLACE';
  const result=byKey(sandbox.admit(proposed,prior,now,ps));
  assert.equal(result[start.key].value,start.value);
  assert.equal(result[end.key].value,end.value);
  assert.equal(result[start.key].evidence,start.evidence);
  assert.equal(result[end.key].evidence,end.evidence);
  const weekStart=fact('need.starts_at','2026-11-30T00:00:00+01:00','od ponedeljka');
  const week=byKey(sandbox.settle(turn('U redu.',[k('WEEK_FLEXIBLE'),weekStart]),[],now,ps));
  assert.equal(week[weekStart.key].value,weekStart.value);
  assert.equal(week['need.ends_at'].value,'2026-12-07T00:00:00+01:00');
  for (const [utc,lo,hi] of [
    ['2026-03-28T10:00:00Z','2026-03-29T00:00:00+01:00','2026-03-30T00:00:00+02:00'],
    ['2026-10-24T10:00:00Z','2026-10-25T00:00:00+02:00','2026-10-26T00:00:00+01:00'],
    ['2026-12-06T23:30:00Z','2026-12-08T00:00:00+01:00','2026-12-09T00:00:00+01:00'],
  ]) {
    const actual=byKey(sandbox.settle(turn('U redu.',[k('TOMORROW_FLEXIBLE')]),[],sandbox.time(new Date(utc)),ps));
    assert.equal(actual['need.starts_at'].value,lo);
    assert.equal(actual['need.ends_at'].value,hi);
  }
});

test('a relative day with a stated completion time saves only the deadline', () => {
  const now = sandbox.time(new Date('2026-12-06T10:00:00Z'));
  const end = fact('need.ends_at', '2026-12-07T20:00:00+01:00', 'sutra do 20h');
  const reply = turn('Rok je sutra do 20h.', [fact('need.schedule_kind', 'TOMORROW_FLEXIBLE', 'sutra'), end], '', 'ACK');
  const out = run(reply, 'Treba završiti sutra do 20h.', [], [], now);
  assert.equal(out.safety, 'ALLOW');
  assert.equal(out.proposals.find(p => p.key === 'need.schedule_kind')?.value, 'FLEXIBLE');
  assert.equal(out.proposals.find(p => p.key === 'need.ends_at')?.value, end.value);
  assert.equal(out.proposals.some(p => p.key === 'need.starts_at'), false);
  assert.equal(JSON.parse(JSON.stringify(sandbox.persist(out))).some(p => p.key === 'need.starts_at'), false);
  const day = run(turn('Termin je sutra.', [fact('need.schedule_kind', 'TOMORROW_FLEXIBLE', 'sutra')], '', 'ACK'),
    'Sutra mi odgovara.', [], [], now);
  assert.equal(day.proposals.find(p => p.key === 'need.starts_at')?.value, '2026-12-07T00:00:00+01:00');
});

test('AI-8.4: day-only relative correction can use Gemini’s FLEXIBLE bounds without reserving the entire day', () => {
  const now=sandbox.time(new Date('2026-12-06T10:00:00Z'));
  const ps={confirmedSlots:[],reviewPrepared:false};
  const previous=active([['need.schedule_kind','FLEXIBLE'],['need.starts_at','2026-12-07T00:00:00+01:00'],['need.ends_at','2026-12-08T00:00:00+01:00']]);
  const kind=fact('need.schedule_kind','FLEXIBLE','prekosutra');
  const start=fact('need.starts_at','2026-12-08T00:00:00+01:00','prekosutra');
  const end=fact('need.ends_at','2026-12-09T00:00:00+01:00','prekosutra');
  const runCase=(proposals,input='Ne sutra, ipak prekosutra.')=>{
    const message=turn('U redu, prekosutra.',proposals,'','ACK');
    message.dialogue.scheduleLimits='REPLACE';
    return run(message,input,previous,[],now,false,ps);
  };
  const result=runCase([kind,start,end]);
  assert.equal(result.safety,'ALLOW');
  assert.equal(sandbox.effective(previous,result).get('need.schedule_kind'),'FLEXIBLE');
  assert.equal(sandbox.effective(previous,result).get('need.starts_at'),start.value);
  assert.equal(sandbox.effective(previous,result).get('need.ends_at'),end.value);
  // Keep the established behavior for a correction of a genuine appointment.
  const fixed=runCase([{...kind,value:'FIXED_WINDOW'},{...start,value:'2026-12-08T09:00:00+01:00'}]);
  assert.equal(fixed.safety,'ALLOW');
  assert.equal(sandbox.effective(previous,fixed).get('need.schedule_kind'),'FIXED_WINDOW');
});
test('AI-8.4: Gemini instruction differentiates day choice, deadline and explicit all-day appointment', () => {
  assert.match(source, /a day without an hour is a flexible choice during that day/i);
  assert.ok(source.includes('"do petka" = FLEXIBLE with only the exclusive midnight after Friday'));
  assert.ok(source.includes('Only an explicitly required all-day work interval or all-day event is FIXED_WINDOW'));
});

test('41ae1cb6: a place with street and number, or as workPoints, reaches the geocoder; the street never becomes the public area', () => {
  const geo = sandbox.normalizeGeo;
  const street = geo({ mode: 'STATIONARY', start: { city: 'Novi Sad', street: 'Lenke Dunđerski', number: 11 } });
  assert.equal(street.mode, 'STATIONARY');
  assert.equal(street.start.city, 'Novi Sad');
  assert.equal(street.start.label, 'Lenke Dunđerski 11, Novi Sad');
  assert.equal(street.start.area, '', 'street/number is search text only, not the public area');
  const points = geo({ mode: 'STATIONARY', workPoints: [{ city: 'Novi Sad', street: 'Lenke Dunđerski 11' }] });
  assert.equal(points.start.label, 'Lenke Dunđerski 11, Novi Sad');
  const landmark = geo({ mode: 'STATIONARY', start: { city: 'Beograd', landmark: 'Ušće šoping centar' } });
  assert.equal(landmark.start.label, 'Ušće šoping centar, Beograd');
  // Kept: an area the model gives is still the area; non-text values are refused.
  assert.equal(geo({ mode: 'STATIONARY', start: { city: 'Beograd', area: 'Vračar' } }).start.area, 'Vračar');
  assert.equal(geo({ mode: 'STATIONARY', start: { city: 'Beograd', street: { name: 'x' } } }), null);
});

test('Dopuna 7/8: no application deadline — not in the registry, never proposed, never asked, no switch', () => {
  assert.doesNotMatch(source, /USKOCI_TASK_AI_APPLICATION_DEADLINE_V1|applicationDeadlineEnabled|Samo da proverim rok za prijave|ROK ZA PRIJAVE/);
  // WI-62 (Dopuna 8): the fact is gone from the registry itself, so the Edge needs no filter and never names it.
  assert.doesNotMatch(source, /need\.response_deadline|Rok za prijave/);
  assert.equal(Object.hasOwn(contract('src/contracts/needFactsV2.ts').NEED_FACT_V2_DEFINITIONS, 'need.response_deadline'), false);
});
