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
const helperNames = ['needMissingFacts','needNextStepMessage','mapStepPending','NEED_MISSING_WORDS',
  'settleAdmittedSchedule','settleSchedule','effectiveNeedFacts','RELATIVE_KINDS','shortDate','dayAfter',
  'relativeScheduleWindow','relativeDateKindMatches','relativeScheduleConflict','rejectRelativeSchedule',
  'serbiaTimeParts','serbiaMidnight','SLOT_NAME','slotName'];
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
  guardTimestampProposals: turn => turn,
  taskFinishOnly: () => false,
  applicationDeadlineEnabled: () => false,
  sameFactValue: (a, b) => JSON.stringify(a) === JSON.stringify(b),
  decodeServiceHandoff: () => null,
  clarificationQuestion: require('../supabase/functions/_shared/conversationIntent.mjs').clarificationQuestion,
  NEED_FACT_V2_DEFINITIONS: {},
  mapCanOpen: () => false,
  placeSlots: () => [],
  confirmedSlots: () => [],
  Date,
};
vm.runInNewContext(outputText + '\nthis.extractedGuard = guardConversationTurn;', sandbox, { timeout: 1000 });
const run = sandbox.extractedGuard;
const time = { nowUtc:'2026-11-07T00:00:00Z', localDate:'2026-11-07', timeZone:'Europe/Belgrade' };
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
test('unsupported EUR keeps Gemini’s RSD question but drops its false saved-price claim', () => {
  const message = 'Zabeležio sam cenu od 50 evra. Koji iznos u RSD Vam odgovara?';
  const out = run(turn(message, rsdFacts), 'Cena je 50 evra', [], [], time);
  assert.equal(out.safety, 'CLARIFY');
  assert.equal(entries(out).some(x => x.key === 'need.price_rsd'), false);
  assert.equal(entries(out).some(x => x.key === 'need.description'), true);
  assert.equal(out.assistantMessage, 'Koji iznos u RSD Vam odgovara?');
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
test('plain 2 workers do not silently become a price', () => {
  const out = run(turn('Trebaju mi 2 radnika', [['need.price_rsd',2], ['need.people_needed',2]]),
    'Trebaju mi 2 radnika', [], [], time);
  assert.equal(entries(out).some(x => x.key === 'need.price_rsd'), false);
  assert.equal(entries(out).find(x => x.key === 'need.people_needed')?.value, 2);
});
test('prompt does not instruct Gemini to store EUR as a RSD fact', () => {
  assert.doesNotMatch(source, /store the exact stated amount \(50\)/);
  assert.match(source, /never store the foreign numeral or an unconfirmed conversion/i);
});

const knownPrice = basis => [
  {fact_key:'need.price_mode',fact_value:'MY_PRICE',status:'CONFIRMED'},
  {fact_key:'need.price_rsd',fact_value:1200,status:'CONFIRMED'},
  {fact_key:'need.price_basis',fact_value:basis,status:'CONFIRMED'},
  {fact_key:'need.people_needed',fact_value:2,status:'CONFIRMED'},
];
for(const [text,basis] of [['Promeni na 1.500.','HOURLY'],['Промени на 1.500.','PER_PERSON'],['Povećaj cenu na 1500.','TOTAL']]) {
  test('amount-only correction keeps known units and unrelated facts: '+text,()=>{
    const input=turn('Sada je ukupno 1.500 RSD za jednu osobu.',[
      ['need.price_rsd',1500],['need.price_basis','TOTAL'],['need.people_needed',1],
      ['need.starts_at','2026-11-11T09:00:00+01:00']]);
    input.dialogue.priceUnit='WHOLE_JOB';
    const facts=knownPrice(basis),before=JSON.stringify(facts);
    const out=run(input,text,[{role:'ASSISTANT',body:'Koji iznos želite da postavite?'}],facts,time);
    assert.equal(entries(out).find(p=>p.key==='need.price_rsd')?.value,1500);
    assert.equal(entries(out).some(p=>p.key!=='need.price_rsd'),false);
    assert.equal(JSON.stringify(facts),before);
    assert.doesNotMatch(out.assistantMessage,/za jednu osobu/);
    if(basis==='HOURLY') assert.match(out.assistantMessage,/RSD\/sat po osobi/);
    if(basis==='PER_PERSON') assert.match(out.assistantMessage,/po osobi/);
  });
}

test('bare price answer cannot silently change the established unit',()=>{
  const input=turn('Cena je ukupno 1500 RSD.',[['need.price_rsd',1500],['need.price_basis','TOTAL']]);
  input.dialogue.priceUnit='WHOLE_JOB';
  const out=run(input,'1500',[{role:'ASSISTANT',body:'Koju satnicu u dinarima nudite?'}],knownPrice('HOURLY'),time);
  assert.equal(entries(out).find(p=>p.key==='need.price_rsd')?.value,1500);
  assert.equal(entries(out).some(p=>p.key==='need.price_basis'),false);
  assert.doesNotMatch(out.assistantMessage,/ukupno/);
});

test('amount-only correction refuses an ungrounded model value including independent-looking fields',()=>{
  const input=turn('Cena je 2500 RSD za jednu osobu.',[['need.price_rsd',2500],['need.price_basis','TOTAL'],['need.people_needed',1]]);
  const out=run(input,'Promeni cenu na 1500 RSD.',[],knownPrice('HOURLY'),time);
  assert.equal(out.safety,'CLARIFY');
  assert.equal(entries(out).length,0);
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

test('an explicit new price unit is not frozen by the amount-only correction guard',()=>{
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
  const input=turn('Cena je ukupno 1500 RSD.',[['need.price_rsd',1500],['need.price_basis','TOTAL']]);
  input.safety='REVIEW';
  const out=run(input,'Promeni cenu na 1500 RSD.',[],knownPrice('HOURLY'),time);
  assert.equal(out.safety,'REVIEW');
  assert.equal(entries(out).some(p=>p.key==='need.price_basis'),false);
  assert.doesNotMatch(out.assistantMessage,/Iznos u nacrtu je/);
});

test('bounded amount correction keeps the maximum supported integer and never guesses a missing unit',()=>{
  const maximum=run(turn('Cena je 100000000 RSD.',[['need.price_rsd',100000000],['need.price_basis','TOTAL']]),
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


test('explicit small amount correction preserves existing RSD basis without weakening ambiguous numbers',()=>{
  for(const text of ['Promeni cenu na 50.','Промени цену на 50.','Cena je 50']) {
    const input=turn('Cena je 50 RSD ukupno.',[['need.price_rsd',50],['need.price_basis','TOTAL'],['need.people_needed',1]]);
    input.dialogue.priceUnit='WHOLE_JOB';
    const out=run(input,text,[],knownPrice('HOURLY'),time);
    assert.equal(entries(out).find(p=>p.key==='need.price_rsd')?.value,50,text);
    assert.equal(entries(out).some(p=>p.key!=='need.price_rsd'),false,text);
    assert.match(out.assistantMessage,/RSD\/sat po osobi/);
  }
  for(const [text,amount,facts] of [['2',2,knownPrice('HOURLY')],['Trebaju mi 2 radnika',2,knownPrice('HOURLY')],
    ['Promeni cenu na 50.',40,knownPrice('HOURLY')],['Promeni cenu na 50.',50,[]]]) {
    const out=run(turn('U redu.',[['need.price_rsd',amount]]),text,[],facts,time);
    assert.equal(entries(out).some(p=>p.key==='need.price_rsd'),false,text);
  }
});


test('daily-rate clarification keeps the actual RSD question, not a false saved-price claim',()=>{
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
    assert.equal(out.assistantMessage,question);
  }
});
test('natural daily-rate calculation survives, unrelated question following a false claim does not',()=>{
  const genuine='To je 5 dana po 1000 dinara, ukupno 5000 dinara. Važi li tako?';
  const date='Zabeležio sam dnevnicu od 1000 dinara. Da li je 10. decembar dobar termin?';
  for(const [message,expected] of [[genuine,true],[date,false]]){
    const input=turn(message,[['need.price_rsd',1000],['need.description','Berba malina']],'ASK');
    input.dialogue.priceUnit='PER_DAY';
    const out=run(input,'1000 dinara dnevno',[],[],time);
    assert.equal(out.safety,'CLARIFY');assert.equal(entries(out).some(p=>p.key==='need.price_rsd'),false);
    assert.equal(entries(out).find(p=>p.key==='need.description')?.value,'Berba malina');
    if(expected)assert.equal(out.assistantMessage,genuine);
    else {assert.match(out.assistantMessage,/Cenu po danu ne upisujemo posebno/);assert.doesNotMatch(out.assistantMessage,/Zabeležio sam/);}
  }
});
