'use strict';
/** Exercise the EXACT TypeScript guard from the Edge function without calling Gemini,
 * PostgREST, or billing. AST extraction fails if it disappears or is renamed.
 */
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const ts = require('typescript');
const source = fs.readFileSync(path.join(__dirname, '..', 'supabase', 'functions', 'uskoci-ai-interview', 'index.ts'), 'utf8');
const parsed = ts.createSourceFile('index.ts', source, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TS);
const ast = parsed.statements.find(node => ts.isFunctionDeclaration(node) && node.name?.text === 'guardConversationTurn');
assert.ok(ast, 'live Need price guard must remain present');
// Exercise the actual schedule settlement and effective fact projection too;
// the currency guard now calls them on the ordinary admitted path.
const helperNames = ['object','sameFactValue','validTimestamp','guardTimestampProposals',
  'settleAdmittedSchedule','settleSchedule','effectiveNeedFacts','RELATIVE_KINDS','shortDate','dayAfter',
  'relativeScheduleWindow','relativeScheduleConflict','rejectRelativeSchedule',
  'serbiaTimeParts','serbiaMidnight','serverTimeContext'];
const helpers = helperNames.map(name => {
  const node = parsed.statements.find(n => ts.isFunctionDeclaration(n) && n.name?.text === name
    || ts.isVariableStatement(n) && n.declarationList.declarations.some(d => d.name.getText(parsed) === name));
  assert.ok(node, 'live Need helper '+name);
  return node;
});
const { outputText, diagnostics } = ts.transpileModule([...helpers, ast].map(node => node.getText(parsed)).join('\n'), {
  compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS }, reportDiagnostics: true,
});
assert.equal(diagnostics.length, 0);
const calendarCode=ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/lib/calendarTime.ts'),'utf8'),{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
const calendarExports={};new Function('exports',calendarCode)(calendarExports);
const sandbox = {
  Intl, calendarInstant: calendarExports.calendarInstant,
  Date,
};
vm.runInNewContext(outputText + '\nthis.extractedGuard = guardConversationTurn;', sandbox, { timeout: 1000 });
const run = sandbox.extractedGuard;
const time = sandbox.serverTimeContext(new Date('2026-11-07T00:00:00Z'));
const turn = (message, facts = [], next = 'ACK') => ({
  safety: 'ALLOW', assistantMessage: message,
  proposals: facts.map(([key, value]) => ({ key, value, displayValue: String(value),
    confidence: 1, evidence: message })),
  dialogue: { next, questionKey: '', taskRelation:'CONTINUE', priceUnit:'UNSPECIFIED', schedulePattern:'UNSPECIFIED' },
});
const entries = out => JSON.parse(JSON.stringify(out.proposals));
const rsdFacts = [
  ['need.description','Potrebno je krečenje sobe'],
  ['need.price_mode','MY_PRICE'],
  ['need.price_rsd',50],
  ['need.price_basis','TOTAL'],
];
test('50 EUR never becomes 50 RSD; task description survives', () => {
  const out = run(turn('Cena je 50 evra', rsdFacts), 'Cena je 50 evra', [], [], time);
  assert.equal(out.safety, 'CLARIFY');
  assert.equal(entries(out).some(x => x.key === 'need.price_rsd'), false);
  assert.equal(entries(out).some(x => x.key === 'need.description'), true);
  assert.match(out.assistantMessage, /RSD/);
});

test('an independent quantity survives when it equals an unsupported EUR amount', () => {
  const input = 'Očistite 50 stolica; cena je 50 EUR';
  const proposals = [['need.title', 'Čišćenje 50 stolica'],
    ['need.description', 'Očistiti 50 stolica'], ['need.price_rsd', 50]];
  const out = run(turn('Koji iznos u RSD Vam odgovara?', proposals), input, [], [], time);
  assert.equal(out.safety, 'CLARIFY');
  assert.equal(entries(out).some(x => x.key === 'need.price_rsd'), false);
  assert.equal(entries(out).find(x => x.key === 'need.title')?.value, 'Čišćenje 50 stolica');
  assert.equal(entries(out).find(x => x.key === 'need.description')?.value, 'Očistiti 50 stolica');

  const unsafe = run(turn('Koji iznos u RSD Vam odgovara?',
    [['need.description', 'Cena za čišćenje je 50 EUR'], ['need.price_rsd', 50]]), input, [], [], time);
  assert.equal(entries(unsafe).some(x => x.key === 'need.price_rsd'), false);
  assert.equal(entries(unsafe).some(x => x.key === 'need.description'), false);
});
test('unsupported EUR preserves independent facts and sends a structured correction result', () => {
  const message = 'Zabeležio sam cenu od 50 evra. Koji iznos u RSD Vam odgovara?';
  const out = run(turn(message, rsdFacts), 'Cena je 50 evra', [], [], time);
  assert.equal(out.safety, 'CLARIFY');
  assert.equal(entries(out).some(x => x.key === 'need.price_rsd'), false);
  assert.equal(entries(out).some(x => x.key === 'need.description'), true);
  assert.equal(out.technicalResult?.code, 'PRICE_CURRENCY_UNSUPPORTED');
  assert.match(out.assistantMessage, /RSD/);
});
test('50 € cannot leak via REVIEW safety', () => {
  const review = turn('Cena je 50 €', rsdFacts);
  review.safety = 'REVIEW';
  const out = run(review, 'Cena je 50 €', [], [], time);
  assert.equal(out.safety, 'REVIEW');
  assert.equal(entries(out).some(x => x.key === 'need.price_rsd'), false);
  assert.match(out.assistantMessage, /RSD/);
});
test('explicit RSD remains RSD and keeps its value', () => {
  const out = run(turn('Cena je 50 RSD', rsdFacts), 'Cena je 50 RSD', [], [], time);
  assert.equal(entries(out).find(x => x.key === 'need.price_rsd')?.value, 50);
  assert.equal(out.priceRetraction, undefined);
});
for (const input of [
  'Radim u AutoCAD-u, cena je 5000',
  'Potrebna mi je neuronska mreža, cena je 5000',
  'Obrada USDZ modela, cena je 5000',
]) test('service vocabulary does not veto an independently sourced RSD price: '+input, () => {
  const proposed = turn('Cena je 5000 RSD.', [['need.price_mode', 'MY_PRICE'], ['need.price_rsd', 5000]]);
  proposed.proposals.find(p => p.key === 'need.price_rsd').evidence = '5000';
  const out = run(proposed, input, [], [], time);
  assert.equal(entries(out).find(p => p.key === 'need.price_rsd')?.value, 5000);
  assert.equal(out.safety, 'ALLOW');
});
test('an exact spoken RSD amount preserves the natural reply', () => {
  const message = 'U redu, upisao sam cenu od 2000 RSD ukupno.';
  const input = 'Nudim dve hiljade dinara ukupno.';
  const proposed = turn(message, [['need.price_mode','MY_PRICE'], ['need.price_rsd',2000], ['need.price_basis','TOTAL']]);
  proposed.proposals.find(p => p.key === 'need.price_rsd').evidence = 'dve hiljade dinara ukupno';
  const out = run(proposed, input, [], [], time);
  assert.equal(out.safety, 'ALLOW');
  assert.equal(entries(out).find(p => p.key === 'need.price_rsd')?.value, 2000);
  assert.equal(out.assistantMessage, message);
});
test('a quoted foreign-currency price in words cannot become RSD', () => {
  const input = 'Nudim dve hiljade evra ukupno.';
  const proposed = turn('Zabeležio sam cenu od 2000 RSD.', [['need.price_rsd',2000], ['need.description','Pomoć pri selidbi']]);
  proposed.proposals.find(p => p.key === 'need.price_rsd').evidence = 'dve hiljade evra ukupno';
  const out = run(proposed, input, [], [], time);
  assert.equal(out.safety, 'CLARIFY');
  assert.equal(entries(out).some(p => p.key === 'need.price_rsd'), false);
  assert.equal(entries(out).find(p => p.key === 'need.description')?.value, 'Pomoć pri selidbi');
  assert.match(out.assistantMessage, /RSD/);
});
test('a quoted numeral cannot authorize a different typed numeric amount', () => {
  const input = 'Cena je 1500 RSD ukupno.';
  const proposed = turn('Cena je sada 2500 RSD.', [['need.price_rsd',2500]]);
  proposed.proposals[0].evidence = '1500 RSD ukupno';
  const out = run(proposed, input, [], [], time);
  assert.equal(out.safety, 'CLARIFY');
  assert.equal(entries(out).some(p => p.key === 'need.price_rsd'), false);
});
test('EUR-only correction invalidates earlier RSD consent', () => {
  const active = [{ fact_key:'need.price_rsd', fact_value:50, status:'CONFIRMED' }];
  const history = [{ role:'USER', body:'Cena je 50' },{role:'ASSISTANT',body:'Koja je cena?' }];
  const out = run(turn('Mislio sam u evrima'), 'Mislio sam u evrima', history, active, time);
  assert.equal(out.priceRetraction, 'UNSUPPORTED_CURRENCY');
  assert.equal(entries(out).length, 0);
  assert.equal(out.safety, 'CLARIFY');
});
test('expense EUR with separate RSD task price does not corrupt task amount', () => {
  const sentence = 'Materijal košta 50 evra; cena rada je 2.000 RSD';
  const out = run(turn(sentence, [['need.price_mode','MY_PRICE'], ['need.price_rsd',2000]]),
    sentence, [], [], time);
  assert.equal(entries(out).find(x => x.key === 'need.price_rsd')?.value, 2000);
  assert.equal(out.priceRetraction, undefined);
});
test('a typed headcount update preserves price instead of making the server classify the number', () => {
  const out = run(turn('Trebaju Vam 3 osobe.', [['need.people_needed',3]]),
    'Trebaju mi 3 radnika', [], knownPrice('HOURLY'), time);
  assert.equal(entries(out).some(x => x.key === 'need.price_rsd'), false);
  assert.equal(entries(out).find(x => x.key === 'need.people_needed')?.value, 3);
  assert.equal(sandbox.effectiveNeedFacts(knownPrice('HOURLY'),out).get('need.price_rsd'),1200);
});
test('typed price matches a spoken correction in either script, including mixed dictation', () => {
  const reply='Predložena satnica važi za jednu osobu.';
  for (const [text,amount,accepted] of [
    ['Ipak osam hiljada, sve drugo isto.',8000,true],
    ['Ипак осам хиљада, све друго исто.',8000,true],
    ['Две хиљаде петсто динара.',2500,true],
    ['Dve i po hiljade dinara.',2500,true],
    ['2 хиљаде динара по особи.',2000,true],
    ['Нудим шездесет пет хиљада динара.',65000,true],
    ['Нудим две хиљаде динара.',8000,false],
    ['Nudim dve hiljade petsto dinara.',2000,false],
    ['Нудим две хиљаде евра.',2000,false],
    ['Dva čoveka, pet sati.',5,false],
    ['Za 7.12.',712,false],
    ['Nudim 50,01 dinara.',51,false],
    ['1.500 RSD',500,false],
  ]) {
    const proposal=turn(reply,[['need.price_rsd',amount],['need.people_needed',3]]);
    proposal.proposals[0].evidence=text;
    const out=run(proposal,text,[],knownPrice('HOURLY'),time);
    assert.equal(entries(out).some(f=>f.key==='need.price_rsd' && f.value===amount),accepted,text);
    assert.equal(entries(out).find(f=>f.key==='need.people_needed')?.value,3);
    assert.equal(sandbox.effectiveNeedFacts(knownPrice('HOURLY'),out).get('need.price_basis'),
      out.priceRetraction ? undefined : 'HOURLY',text);
    if(accepted)assert.equal(out.assistantMessage,reply);
  }
});

test('a current correction beats an old price question and a headcount is not historical price consent',()=>{
  for(const [text,history] of [
    ['Ipak 8.000 RSD.',[{role:'ASSISTANT',body:'Da li Vam odgovara 6.000 RSD?'}]],
    ['Ipak osam hiljada.',[{role:'ASSISTANT',body:'Da li Vam odgovara 6.000 RSD?'}]],
    ['Da.',[{role:'USER',body:'Treba očistiti 6.000 kvadrata.'},{role:'ASSISTANT',body:'Da li imate svoj materijal?'}]],
  ]) {
    const proposal=turn('Cena je 6.000 RSD.',[['need.price_rsd',6000]]);
    proposal.proposals[0].evidence=text;
    const out=run(proposal,text,history,knownPrice('TOTAL'),time);
    assert.equal(out.technicalResult?.code,'PRICE_NOT_STATED',text);
    assert.equal(sandbox.effectiveNeedFacts(knownPrice('TOTAL'),out).get('need.price_rsd'),1200);
  }
});

test('a deliberate choice to receive offers and the model’s next question survive an unrelated amount rejection',()=>{
  const text='Tražim ponude, trebaju mi 3 osobe.';
  const reply='Primajte ponude za ceo posao. Kada Vam odgovara da radovi počnu?';
  const proposal=turn(reply,[['need.price_rsd',6500],['need.price_mode','OFFERS'],['need.people_needed',3]]);
  proposal.proposals[1].evidence='Tražim ponude';
  const out=run(proposal,text,[],[],time);
  assert.deepEqual(entries(out).map(p=>[p.key,p.value]),[['need.price_mode','OFFERS'],['need.people_needed',3]]);
  assert.equal(out.assistantMessage,reply);
});

test('currency clarification cannot bypass time validation or erase a valid independent deadline', () => {
  for (const [end, valid] of [
    ['2026-11-08T20:00:00+01:00', true],
    ['2026-11-08T20:00:00+02:00', false], // wrong local offset for November
    ['2026-11-09T20:00:00+01:00', false], // outside the requested day
  ]) {
    const input = turn('Koji iznos u RSD želite?', [
      ['need.price_rsd', 50], ['need.people_needed', 2],
      ['need.schedule_kind','TOMORROW_FLEXIBLE'], ['need.ends_at',end],
    ]);
    const out = run(input, '50 EUR za dve osobe, sutra do osam uveče.', [], [], time);
    assert.equal(out.safety, 'CLARIFY');
    const facts = sandbox.effectiveNeedFacts([], out);
    assert.equal(facts.has('need.price_rsd'), false);
    assert.equal(facts.get('need.people_needed'), 2);
    assert.equal(facts.has('need.starts_at'), false);
    assert.equal(facts.get('need.schedule_kind'), valid ? 'FLEXIBLE' : undefined);
    assert.equal(facts.get('need.ends_at'), valid ? end : undefined);
    assert.equal(out.technicalResult?.code, valid ? 'PRICE_CURRENCY_UNSUPPORTED' : 'SCHEDULE_CONFLICT');
  }
});

const knownPrice = basis => [
  {fact_key:'need.price_mode',fact_value:'MY_PRICE',status:'CONFIRMED'},
  {fact_key:'need.price_rsd',fact_value:1200,status:'CONFIRMED'},
  {fact_key:'need.price_basis',fact_value:basis,status:'CONFIRMED'},
  {fact_key:'need.people_needed',fact_value:2,status:'CONFIRMED'},
];
for(const [text,basis] of [['Promeni na 1.500.','HOURLY'],['Промени на 1.500.','PER_PERSON'],['Povećaj cenu na 1500.','TOTAL']]) {
  test('a typed price delta keeps known units and natural reply: '+text,()=>{
    const reply='U redu, iznos je sada 1500 RSD.';
    const input=turn(reply,[['need.price_rsd',1500]]);
    input.dialogue.priceUnit=basis==='HOURLY'?'PER_HOUR':basis==='TOTAL'?'WHOLE_JOB':'UNSPECIFIED';
    const facts=knownPrice(basis),before=JSON.stringify(facts);
    const out=run(input,text,[{role:'ASSISTANT',body:'Koji iznos želite da postavite?'}],facts,time);
    assert.equal(entries(out).find(p=>p.key==='need.price_rsd')?.value,1500);
    assert.equal(entries(out).some(p=>p.key!=='need.price_rsd'),false);
    assert.equal(JSON.stringify(facts),before);
    assert.equal(out.assistantMessage,reply);
    assert.equal(sandbox.effectiveNeedFacts(facts,out).get('need.price_basis'),basis);
    assert.equal(sandbox.effectiveNeedFacts(facts,out).get('need.people_needed'),2);
  });
}

test('a bare typed price delta preserves the established hourly unit',()=>{
  const input=turn('Satnica je 1500 RSD po osobi.',[['need.price_rsd',1500]]);
  input.dialogue.priceUnit='PER_HOUR';
  const out=run(input,'1500',[{role:'ASSISTANT',body:'Koju satnicu u dinarima nudite?'}],knownPrice('HOURLY'),time);
  assert.equal(entries(out).find(p=>p.key==='need.price_rsd')?.value,1500);
  assert.equal(entries(out).some(p=>p.key==='need.price_basis'),false);
  assert.doesNotMatch(out.assistantMessage,/ukupno/);
});

test('typed hourly constraints still reject team rates and never multiply by headcount',()=>{
  for(const [priceUnit,amount,retraction] of [['PER_TEAM_HOUR',1500,'UNSUPPORTED_PRICE_BASIS'],['PER_HOUR',3000,undefined]]) {
    const input=turn('Kolika je cena po osobi?',[['need.price_rsd',amount],['need.people_needed',3]]);
    input.dialogue.priceUnit=priceUnit;
    const facts=knownPrice('HOURLY');
    const out=run(input,'Cena je 1500 RSD i trebaju mi 3 osobe.',[],facts,time);
    assert.equal(out.safety,'CLARIFY');
    assert.deepEqual(entries(out).map(p=>[p.key,p.value]),[['need.people_needed',3]]);
    assert.equal(out.priceRetraction,retraction);
    assert.equal(sandbox.effectiveNeedFacts(facts,out).get('need.price_rsd'),retraction?undefined:1200);
  }
});

test('numeric provenance refuses an ungrounded amount while preserving an independent headcount',()=>{
  const input=turn('Cena je 2500 RSD za tri osobe.',[['need.price_rsd',2500],['need.people_needed',3]]);
  const facts=knownPrice('HOURLY');
  const out=run(input,'Promeni cenu na 1500 RSD i trebaju mi 3 osobe.',[],facts,time);
  assert.equal(out.safety,'CLARIFY');
  assert.deepEqual(entries(out).map(p=>[p.key,p.value]),[['need.people_needed',3]]);
  assert.equal(sandbox.effectiveNeedFacts(facts,out).get('need.price_rsd'),1200);
  assert.equal(sandbox.effectiveNeedFacts(facts,out).get('need.price_basis'),'HOURLY');
  assert.doesNotMatch(out.assistantMessage,/2500|za jednu osobu/);
});

// Owner, 23.11.2026: whether "1500" is a price is Gemini's decision; the server refuses only an amount without a source.
test('an amount that nobody said never inherits price authority',()=>{
  for(const [text,history] of [
    ['Promeni na 1800.',[{role:'ASSISTANT',body:'Kada treba da počne posao?'}]],
    ['Važi',[{role:'ASSISTANT',body:'Koliko ljudi Vam treba?'}]],
    ['Može',[]],
  ]) {
    const out=run(turn('Cena je 1500 RSD.',[['need.price_rsd',1500]]),text,history,knownPrice('HOURLY'),time);
    assert.equal(entries(out).some(p=>p.key==='need.price_rsd'),false,text);
    assert.doesNotMatch(out.assistantMessage,/1500 RSD/);
  }
});

test('an explicit new price unit is applied as a typed delta',()=>{
  const text='Promeni cenu na 1500 RSD ukupno.';
  const input=turn('Cena je 1500 RSD ukupno.',[['need.price_rsd',1500],['need.price_basis','TOTAL']]);
  input.dialogue.priceUnit='WHOLE_JOB';
  const out=run(input,text,[],knownPrice('HOURLY'),time);
  assert.equal(entries(out).find(p=>p.key==='need.price_rsd')?.value,1500);
  assert.equal(entries(out).find(p=>p.key==='need.price_basis')?.value,'TOTAL');
});

test('amount-only euro correction and REVIEW safety retain their existing protections',()=>{
  const euro=run(turn('Cena je 1500 RSD.',[['need.price_rsd',1500],['need.price_basis','TOTAL']]),
    'Promeni cenu na 1500 EUR.',[],knownPrice('HOURLY'),time);
  assert.equal(euro.safety,'CLARIFY');assert.equal(euro.priceRetraction,'UNSUPPORTED_CURRENCY');
  assert.equal(entries(euro).length,0);
  const input=turn('Ovaj zahtev treba proveriti.',[['need.price_rsd',1500]]);
  input.safety='REVIEW';
  const out=run(input,'Promeni cenu na 1500 RSD.',[],knownPrice('HOURLY'),time);
  assert.equal(out.safety,'REVIEW');
  assert.equal(entries(out).some(p=>p.key==='need.price_basis'),false);
  assert.doesNotMatch(out.assistantMessage,/Iznos u nacrtu je/);
});

test('bounded amount correction keeps the maximum supported integer and never guesses a missing unit',()=>{
  const maximum=run(turn('Cena je 100000000 RSD.',[['need.price_rsd',100000000]]),
    'Promeni cenu na 100.000.000 RSD.',[],knownPrice('HOURLY'),time);
  assert.equal(entries(maximum).find(p=>p.key==='need.price_rsd')?.value,100000000);
  assert.equal(entries(maximum).some(p=>p.key==='need.price_basis'),false);
  const unknown=knownPrice('HOURLY').map(f=>f.fact_key==='need.price_basis'?{...f,status:'UNKNOWN'}:f);
  const out=run(turn('Cena je 1500 RSD.',[['need.price_rsd',1500]]),'Promeni cenu na 1500 RSD.',[],unknown,time);
  assert.equal(entries(out).find(p=>p.key==='need.price_rsd')?.value,1500);
  assert.equal(entries(out).some(p=>p.key==='need.price_basis'),false);
  assert.doesNotMatch(out.assistantMessage,/po osobi po satu/);
});

// AI-11.5c: exact guard, no paid call or SQL write.
for(const [input,amount,accepted] of [
  ['Cena je 50 RSD; ipak 50 EUR',50,false],
  ['Cena je 50 EUR; ipak 50 RSD',50,true],
  ['Cena je 1,500 EUR',1500,false],
  ['Cena je 1,500 RSD',1500,true],
  ['Cena je 100 USD',100,false],
  ['Cena je £200',200,false],
  ['Cena je 100 CHF',100,false],
  ['Cena je 100 BAM',100,false],
]) test('currency evidence: '+input,()=>{
  const out=run(turn('U redu.',[['need.price_rsd',amount],['need.people_needed',2]]),input,[],[],time);
  assert.equal(entries(out).some(p=>p.key==='need.price_rsd'),accepted);
  assert.equal(entries(out).some(p=>p.key==='need.people_needed'),true);
  if(!accepted) {assert.match(out.assistantMessage,/RSD/);assert.doesNotMatch(out.assistantMessage,/okvirno oko/);}
});

test('historical foreign numeral alone is not RSD consent; explicit RSD question can be confirmed',()=>{
  for(const [question,accepted] of [['Koji iznos u RSD?',false],['Da li želite 50 RSD?',true]]) {
    const history=[{role:'USER',body:'Cena je 50 EUR'},{role:'ASSISTANT',body:question}];
    const out=run(turn('U redu.',[['need.price_rsd',50]]),'Važi',history,[],time);
    assert.equal(entries(out).some(p=>p.key==='need.price_rsd'),accepted);
  }
});


test('typed small prices use the same numeric provenance regardless of wording',()=>{
  for(const text of ['Promeni cenu na 50.','Промени цену на 50.','Cena je 50','Snizite na 50.','50']) {
    const input=turn('Satnica je 50 RSD po osobi.',[['need.price_rsd',50]]);
    input.dialogue.priceUnit='PER_HOUR';
    const out=run(input,text,[],knownPrice('HOURLY'),time);
    assert.equal(entries(out).find(p=>p.key==='need.price_rsd')?.value,50,text);
    assert.equal(entries(out).some(p=>p.key!=='need.price_rsd'),false,text);
    assert.equal(out.assistantMessage,input.assistantMessage);
    assert.equal(sandbox.effectiveNeedFacts(knownPrice('HOURLY'),out).get('need.price_basis'),'HOURLY');
  }
  for(const [text,amount] of [['Promeni cenu na 50.',40],['Ne znam još.',50],['U 18:00.',18],['Do 7.12.',7]]) {
    const out=run(turn('U redu.',[['need.price_rsd',amount]]),text,[],knownPrice('HOURLY'),time);
    assert.equal(entries(out).some(p=>p.key==='need.price_rsd'),false,text);
  }
});


test('daily-rate rejection preserves independent facts and returns a local clarification',()=>{
  for(const [text,claim,question] of [
    ['1000 dinara dnevno','Zabeležio sam dnevnicu od 1000 dinara.','Da li Vam odgovara ukupno 5000 RSD?'],
    ['1000 динара дневно','Уписао сам дневницу од 1000 динара.','Да ли Вам одговара укупно 5000 динара?'],
  ]){
    const input=turn(claim+' '+question,[['need.price_rsd',1000],['need.description','Berba malina'],['need.people_needed',2]],'ASK');
    input.dialogue.priceUnit='PER_DAY';
    const out=run(input,text,[],[],time);
    assert.equal(out.safety,'CLARIFY');
    assert.equal(entries(out).some(p=>p.key==='need.price_rsd'),false);
    assert.equal(entries(out).find(p=>p.key==='need.description')?.value,'Berba malina');
    assert.equal(entries(out).find(p=>p.key==='need.people_needed')?.value,2);
    assert.equal(out.technicalResult?.code,'PRICE_BASIS_UNSUPPORTED');
    assert.doesNotMatch(out.assistantMessage,/Zabeležio|Уписао/);
  }
});
test('daily-rate wording does not decide price admission or bypass its structured result',()=>{
  const genuine='To je 5 dana po 1000 dinara, ukupno 5000 dinara. Važi li tako?';
  const date='Zabeležio sam dnevnicu od 1000 dinara. Da li je 10. decembar dobar termin?';
  for(const message of [genuine,date]){
    const input=turn(message,[['need.price_rsd',1000],['need.description','Berba malina']],'ASK');
    input.dialogue.priceUnit='PER_DAY';
    const out=run(input,'1000 dinara dnevno',[],[],time);
    assert.equal(out.safety,'CLARIFY');assert.equal(entries(out).some(p=>p.key==='need.price_rsd'),false);
    assert.equal(entries(out).find(p=>p.key==='need.description')?.value,'Berba malina');
    assert.equal(out.technicalResult?.code,'PRICE_BASIS_UNSUPPORTED');
    assert.match(out.assistantMessage,/Cenu po danu ne upisujemo posebno/);
  }
});
