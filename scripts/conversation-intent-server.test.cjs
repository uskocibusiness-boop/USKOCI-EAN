'use strict';
// The model labels below are bounded structured-output fixtures, not a claim
// that a live Gemini model classified Serbian correctly. Exercise the real
// admission/field guards and service-list owner without provider I/O.
const test=require('node:test'),assert=require('node:assert/strict');
const helper=import('../supabase/functions/_shared/conversationIntent.mjs');
const decision=async(kind,evidence,current=evidence)=>{
  const h=await helper; return h.takeConversationIntent({conversationIntent:{kind,evidence}},current);
};
const need=()=>({safety:'ALLOW',assistantMessage:'Detalji su u nacrtu.',
  facts:[{key:'need.description',valueJson:'"Pomoć"',displayValue:'Pomoć',confidence:1,evidence:'Pomoć'}],
  dialogue:{next:'REVIEW',questionKey:'NONE',taskRelation:'CONTINUE',priceUnit:'PER_HOUR',schedulePattern:'SINGLE'},
  taxonomyDecisions:[{service:'Pomoć'}],locationDecision:{action:'CONFIRM_DISPLAYED',proposalId:'id',
    explicitConfirmation:true,hasCorrection:false,hasUncertainty:false}});
const worker=()=>({safety:'ALLOW',assistantMessage:'Opis je u nacrtu.',patch:{bio:'Promenjen opis',availability:{availableNow:true}},
  availabilityChange:{kind:'PATCH',evidence:'Mogu odmah'},serviceChanges:[{action:'ADD',service:'Prevoz',replacement:'',evidence:'Mogu odmah'}],
  taxonomyDecisions:[{service:'Prevoz'}],serviceModeChangesJson:'[{"service":"Prevoz","modes":["ON_SITE"],"evidence":"Mogu odmah"}]'});
const change=(action,service,evidence,replacement='')=>({action,service,replacement,evidence});
const mutation=async({kind='WORKER_ADD_SERVICE',current,base=['Prevoz','Utovar i istovar'],changes,patch={bio:'Nova tvrdnja'},assistantMessage='Promena je u nacrtu.'})=>{
  const h=await helper; return h.applyWorkerServiceChanges({safety:'ALLOW',assistantMessage,patch},
    changes,{skills:base},current,await decision(kind,current));
};

test('provider schema requires structured intent and its own reply claim',async()=>{
  const h=await helper, old={type:'OBJECT',properties:{facts:{type:'ARRAY'}},required:['facts']};
  const next=h.withConversationIntentSchema(old);
  assert.deepEqual(next.required,['facts','conversationIntent','claimsUnperformedAction']);
  assert.equal(next.properties.claimsUnperformedAction.type,'BOOLEAN');
  assert.deepEqual(next.properties.conversationIntent.required,['kind']);
  assert.deepEqual(Object.keys(next.properties.conversationIntent.properties),['kind']);
  assert.equal(next.properties.conversationIntent.additionalProperties,false);
  assert.deepEqual(old.required,['facts']);
});

test('intent is a semantic decision without a required quote',async()=>{
  const h=await helper;
  const out=h.takeConversationIntent({conversationIntent:{kind:'WORKER_OFFER'},facts:[]},'Ја\nнудим онлајн часове француског.');
  assert.equal(out.valid,true); assert.deepEqual(out.intent,{kind:'WORKER_OFFER'}); assert.deepEqual(out.output,{facts:[]});
});

test('malformed intent fields fail closed; optional prose is never a citation gate',async()=>{
  const h=await helper, current='Nudim prevoz.';
  for(const intent of [undefined,null,{},
    {kind:'WORKER_OFFER',evidence:'Nudim prevoz',consent:true}, {kind:'UNKNOWN',evidence:current},
    {kind:'WORKER_OFFER',evidence:'x'.repeat(501)}, {kind:'WORKER_OFFER',evidence:'Nudim\u0000prevoz'}]) {
    const out=h.takeConversationIntent({conversationIntent:intent},current);
    assert.equal(out.valid,false); assert.equal(h.intentAllowsDomain(out,'WORKER'),false);
    assert.equal(h.conversationIntentHint(out,'ALLOW','WORKER'),null);
  }
  for(const evidence of ['', 'Ја нудим превоз', 'Stari citat'])
    assert.equal(h.takeConversationIntent({conversationIntent:{kind:'WORKER_OFFER',evidence}},current).valid,true);
});

test('short continuation and actionable intent need no exact quotation',async()=>{
  const h=await helper;
  for(const current of ['Ćao.','Da.','Ne.','To je to.','Sutra.','Posle četiri.','Nemam kombi.','Samo utovar.',
    'Mislim na evre.','Ne treba odvoz.','Može i petak.','I subotu bih mogao.','Променио сам мишљење.']) {
    const d=await decision('CONTINUE','',current);
    assert.equal(d.valid,true); assert.equal(h.intentAllowsDomain(d,'NEED'),true);
    assert.equal(h.intentAllowsDomain(d,'WORKER'),true);
  }
  assert.equal((await decision('UNCLEAR','','Ćao')).valid,true);
  assert.equal((await decision('WORKER_REMOVE_SERVICE','','Ne')).valid,true);
});

for(const phrase of ['Ja nudim onlajn časove francuskog.','Predajem francuski preko interneta.',
  'Ја нудим онлајн часове француског.','Nudim prevoz, ne radim utovar.']) {
  test('Need blocks task/category/map proposals for worker offer: '+phrase,async()=>{
    const h=await helper, d=await decision('WORKER_OFFER',phrase);
    const out=h.guardInterviewIntentOutput(need(),d,'NEED');
    assert.deepEqual(out.facts,[]); assert.deepEqual(out.taxonomyDecisions,[]);
    assert.equal(out.locationDecision.action,'CONTINUE'); assert.equal(out.locationDecision.explicitConfirmation,false);
    assert.deepEqual(out.dialogue,{taskRelation:'CONTINUE',priceUnit:'UNSPECIFIED',schedulePattern:'UNSPECIFIED',scheduleLimits:'KEEP'});
    assert.match(out.assistantMessage,/Koji zadatak Vam je potreban/);
    assert.doesNotMatch(out.assistantMessage,/sačuva|objavlj|prebacio/);
    assert.equal(h.intentAllowsDomain(d,'NEED'),false);
  });
}

test('Worker help request cannot become a skill, area, availability or mode',async()=>{
  const h=await helper,d=await decision('NEED_REQUEST','Treba mi neko da mi popravi slavinu.');
  const out=h.guardInterviewIntentOutput(worker(),d,'WORKER');
  assert.deepEqual(out.patch,{}); assert.deepEqual(out.serviceChanges,[]);
  assert.deepEqual(out.availabilityChange,worker().availabilityChange);
  assert.deepEqual(out.taxonomyDecisions,[]);
  assert.equal(out.serviceModeChangesJson,'[]'); assert.match(out.assistantMessage,/Koju uslugu želite da ponudite/);
});

test('mixed domains preserve separately supplied changes in the selected interview only',async()=>{
  const h=await helper,d=await decision('MIXED','Radim prevoz, ali danas mi trebaju dvojica za istovar.');
  const localNeed={safety:'CLARIFY',assistantMessage:'Kada Vam treba pomoć?',facts:[{key:'need.people_needed',value:2,evidence:'dvojica'}]};
  const localWorker={safety:'CLARIFY',assistantMessage:'Gde obavljate prevoz?',patch:{},serviceChanges:[{action:'ADD',service:'Prevoz'}]};
  for(const [domain,source] of [['NEED',localNeed],['WORKER',localWorker]]) {
    assert.equal(h.intentAllowsDomain(d,domain),true);
    assert.deepEqual(h.guardInterviewIntentOutput(source,d,domain),source);
  }
});

test('direct question keeps the actual answer without business edits',async()=>{
  const h=await helper,current='Kako se objavljuje zadatak?';
  const d=h.takeConversationIntent({conversationIntent:{kind:'QUESTION'},claimsUnperformedAction:false},current);
  const source={...need(),facts:[],taxonomyDecisions:[],assistantMessage:'Pregled proverite, a zatim Vi potvrđujete objavljivanje.'};
  const out=h.guardInterviewIntentOutput(source,d,'NEED');
  assert.equal(out.assistantMessage,source.assistantMessage); assert.deepEqual(out.facts,[]);
});

test('Need QUESTION preserves an independent typed fact and the natural answer',async()=>{
  const h=await helper,phrase='Trebaju mi dvojica sutra. Kako se plaća?';
  const d=h.takeConversationIntent({conversationIntent:{kind:'QUESTION'},claimsUnperformedAction:false},phrase);
  const source={...need(),assistantMessage:'Možete izabrati ukupnu cenu ili ponude. Koliko ljudi Vam treba?'};
  assert.equal(h.guardInterviewIntentOutput(source,d,'NEED'),source);
  assert.equal(h.intentAllowsDomain(d,'NEED'),true);
  for(const safety of ['REVIEW','BLOCK']) {
    const blocked=h.guardInterviewIntentOutput({...source,safety},d,'NEED');
    assert.deepEqual(blocked.facts,[]);
    assert.equal(blocked.safety,safety);
  }
  const claimed=h.takeConversationIntent({conversationIntent:{kind:'QUESTION'},claimsUnperformedAction:true},phrase);
  const unsafe=h.guardInterviewIntentOutput({...source,
    assistantMessage:'Zadatak je objavljen. Koliko ljudi Vam treba?'},claimed,'NEED');
  assert.deepEqual(unsafe.facts,source.facts,'the unsafe prose does not revoke a separate typed fact');
  assert.equal(unsafe.assistantMessage,'Koliko ljudi Vam treba?');
});

test('QUESTION with an unperformed-action claim keeps independent Worker changes but never exposes that claim',async()=>{
  const h=await helper,current='Dodajte lekturu i recite kako biram područje rada?';
  const d=h.takeConversationIntent({conversationIntent:{kind:'QUESTION'},claimsUnperformedAction:true,
    biographyAction:'UNCHANGED'},current);
  const source={...worker(),safety:'ALLOW',assistantMessage:'Usluga je aktivirana. Kako želite da odredite područje rada?',
    serviceChanges:[{action:'ADD',service:'Lektura',replacement:''}],patch:{displayName:'Ana'}};
  const out=h.guardInterviewIntentOutput(source,d,'WORKER');
  assert.equal(h.intentAllowsDomain(d,'WORKER'),true);
  assert.equal(out.assistantMessage,'Kako želite da odredite područje rada?');
  assert.deepEqual(out.serviceChanges,source.serviceChanges);
  assert.deepEqual(out.patch,source.patch);
  const applied=h.applyWorkerServiceChanges(out,out.serviceChanges,{skills:['Prevoz']},current,d);
  assert.equal(applied.valid,true);
  assert.deepEqual(applied.output.patch.skills,['Prevoz','Lektura']);
  const noQuestion=h.guardInterviewIntentOutput({...source,assistantMessage:'Usluga je aktivirana.'},d,'WORKER');
  assert.equal(noQuestion.assistantMessage,'Usluga je aktivirana.',
    'the existing result-reply path must replace a claim without a safe standalone question before persistence');
});

test('unknown metadata asks intent without breaking the strict old parser shape',async()=>{
  const h=await helper,d=h.takeConversationIntent({},'Promenio sam mišljenje.');
  const source={safety:'ALLOW',assistantMessage:'U redu.',facts:[],dialogue:need().dialogue};
  const out=h.guardInterviewIntentOutput(source,d,'NEED');
  assert.equal(out.safety,'CLARIFY'); assert.equal(Object.hasOwn(out,'taxonomyDecisions'),false);
  assert.equal(Object.hasOwn(out,'locationDecision'),false);
});

test('a malformed intent freezes writes but keeps a model-owned safe question',async()=>{
  const h=await helper;
  const d=h.takeConversationIntent({conversationIntent:{kind:'UNKNOWN'},claimsUnperformedAction:false},'Promenio sam termin.');
  const out=h.guardInterviewIntentOutput({...need(),assistantMessage:'Koji termin Vam sada odgovara?'},d,'NEED');
  assert.equal(d.valid,false);
  assert.equal(out.assistantMessage,'Koji termin Vam sada odgovara?');
  assert.deepEqual(out.facts,[]);
});

test('validated UNCLEAR preserves the model-owned reply instead of restarting role selection',async()=>{
  const h=await helper,current='Promenio sam mišljenje.';
  const d=h.takeConversationIntent({conversationIntent:{kind:'UNCLEAR',evidence:current},claimsUnperformedAction:false},current);
  for(const question of ['Šta želite da promenite?','Koju postojeću uslugu želite da uklonite?','Који термин Вам сада одговара?']) {
    const out=h.guardInterviewIntentOutput({...need(),facts:[],assistantMessage:question},d,'NEED');
    assert.equal(out.assistantMessage,question); assert.deepEqual(out.facts,[]);
  }
  const unsafeDecision=h.takeConversationIntent({conversationIntent:{kind:'UNCLEAR',evidence:current},claimsUnperformedAction:true},current);
  const prefixed=h.guardInterviewIntentOutput({...need(),assistantMessage:'Profil je sačuvan. Šta želite da promenite?'},unsafeDecision,'NEED');
  assert.equal(prefixed.assistantMessage,'Šta želite da promenite?');
  const unsafe=h.guardInterviewIntentOutput({...need(),assistantMessage:'Prebacio sam Vas, šta želite da promenite?'},unsafeDecision,'NEED');
  assert.equal(unsafe.assistantMessage,'Prebacio sam Vas, šta želite da promenite?');
  assert.equal(unsafeDecision.replyClaimed,true,'the Edge handler owns local correction of a marked claim without a standalone question');
});

test('safety REVIEW/BLOCK freezes both domains and cannot emit a handoff hint',async()=>{
  const h=await helper,d=await decision('WORKER_OFFER','Nudim prevoz.');
  for(const safety of ['REVIEW','BLOCK']) for(const domain of ['NEED','WORKER']) {
    const out=h.guardInterviewIntentOutput({... (domain==='NEED'?need():worker()),safety},d,domain);
    assert.equal(out.safety,safety); assert.equal(domain==='NEED'?out.facts.length:out.serviceChanges.length,0);
    assert.equal(h.conversationIntentHint(d,safety,domain),null);
  }
});

test('valid hint remains versioned advisory metadata, never an authority token',async()=>{
  const h=await helper,d=await decision('WORKER_OFFER','Nudim prevoz.');
  assert.deepEqual(h.conversationIntentHint(d,'ALLOW','WORKER'),{
    schemaVersion:'AI_CONVERSATION_INTENT_V1',kind:'WORKER_OFFER',evidence:'Nudim prevoz.'});
  assert.equal(h.INTERVIEW_INTENT_HEADER,'x-uskoci-interview-intent');
});

for(const [current,service] of [['Takođe popravljam slavine.','Popravka slavina'],
  ['Sada radim i prevode.','Prevođenje'],['Додај и кошење траве.','Кошење траве']]) {
  test('quoted ADD preserves all existing services: '+current,async()=>{
    const out=await mutation({current,changes:[change('ADD',service,current)]});
    assert.equal(out.valid,true); assert.deepEqual(out.output.patch.skills,['Prevoz','Utovar i istovar',service]);
  });
}

test('REMOVE exact physical service keeps transport and every unrelated service',async()=>{
  const current='Prevoz radim, ali utovar više ne.';
  const out=await mutation({kind:'WORKER_REMOVE_SERVICE',current,changes:[change('REMOVE','Utovar i istovar',current)]});
  assert.equal(out.valid,true); assert.deepEqual(out.output.patch.skills,['Prevoz']);
});

test('partial combined-service correction replaces only that one service',async()=>{
  const current='Radim selidbe, ali samo kao ispomoć. Nemam kombi.';
  const out=await mutation({kind:'WORKER_EDIT_SERVICE',current,base:['Selidbe sa prevozom','Krečenje'],
    changes:[change('REPLACE','Selidbe sa prevozom',current,'Fizička pomoć pri selidbi')]});
  assert.equal(out.valid,true); assert.deepEqual(out.output.patch.skills,['Fizička pomoć pri selidbi','Krečenje']);
});

test('explicit withdrawal can remove the final service without inventing a replacement',async()=>{
  const current='Više ne radim selidbe.';
  const out=await mutation({kind:'WORKER_REMOVE_SERVICE',current,base:['Selidbe'],changes:[change('REMOVE','Selidbe',current)]});
  assert.equal(out.valid,true); assert.deepEqual(out.output.patch.skills,[]);
});

test('vehicle absence or ownership with no service plan adds nothing',async()=>{
  for(const current of ['Nemam kombi.','Imam kombi, ali ne radim utovar.']) {
    const out=await mutation({kind:'CONTINUE',current,changes:[],patch:{bio:current}});
    assert.equal(out.valid,true); assert.equal(Object.hasOwn(out.output.patch,'skills'),false);
  }
});

test('missing owned labels and malformed operations cannot mutate services or biography',async()=>{
  const current='Više ne radim selidbe.';
  const cases=[undefined,[change('REMOVE','Selidbe',current)], // no exact owned target
    [change('REMOVE','Nepostojeći prevoz','Stari citat')],
    [change('REMOVE','Prevoz',current),change('REMOVE','Prevoz',current)],
    [change('REMOVE','Prevoz',current,'Nova usluga')],
    [{...change('REMOVE','Prevoz',current),categoryId:'untrusted'}]];
  for(const changes of cases) {
    const out=await mutation({kind:'WORKER_REMOVE_SERVICE',current,changes,patch:{bio:'Prevoz je uklonjen.',displayName:'Ime'}});
    assert.equal(out.valid,false); assert.equal(out.output.safety,'CLARIFY');
    assert.deepEqual(out.output.patch,{displayName:'Ime'});
    assert.match(out.output.assistantMessage,/Koju uslugu/);
  }
});

test('an invalid service change does not revoke a separately authorized biography choice',async()=>{
  const h=await helper;
  const text='Dodajte programiranje. Moj opis neka bude: Pouzdan sam i tačan.';
  const decision=h.takeConversationIntent({conversationIntent:{kind:'WORKER_ADD_SERVICE'},
    biographyAction:'SET',claimsUnperformedAction:false},text);
  const bio='Pouzdan sam i tačan.';
  const admitted=h.guardWorkerBiographyOutput({safety:'ALLOW',assistantMessage:'Koju uslugu nudite?',
    patch:{bio,displayName:'Milan'}},decision,'Stari opis.',false,true);
  assert.equal(admitted.authorized,true);
  const rejected=h.applyWorkerServiceChanges(admitted.output,
    [{action:'ADD',service:'Programiranje',replacement:'Nevažeće'}],
    {skills:[]},text,decision);
  assert.equal(rejected.valid,false);
  assert.deepEqual(rejected.output.patch,{bio,displayName:'Milan'});
  assert.equal(Object.hasOwn(rejected.output.patch,'skills'),false);
});

test('a rejected service edit keeps the model question without its unconfirmed claim',async()=>{
  const out=await mutation({kind:'WORKER_REMOVE_SERVICE',current:'Više ne radim selidbe.',
    changes:[change('REMOVE','Selidbe','Više ne radim selidbe.')],
    assistantMessage:'Uklonio sam selidbe. Koju od Vaših postojećih usluga želite da uklonimo?'});
  assert.equal(out.valid,false);
  assert.equal(out.output.assistantMessage,'Koju od Vaših postojećih usluga želite da uklonimo?');
  assert.deepEqual(out.output.patch,{});
});

test('a rejected service plan preserves a truthful Gemini reply without a template',async()=>{
  const h=await helper;
  const current='Više ne radim selidbe.';
  const reply='Još nisam promenio Vaše usluge. U profilu trenutno stoji Prevoz; koju od ponuđenih usluga želite da uklonimo?';
  const decision=h.takeConversationIntent({conversationIntent:{kind:'WORKER_REMOVE_SERVICE'},
    claimsUnperformedAction:false},current);
  const out=h.applyWorkerServiceChanges({safety:'ALLOW',assistantMessage:reply,patch:{displayName:'Ana'}},
    [change('REMOVE','Selidbe',current)],{skills:['Prevoz']},current,decision);
  assert.equal(out.valid,false);
  assert.equal(out.output.safety,'CLARIFY');
  assert.deepEqual(out.output.patch,{displayName:'Ana'});
  assert.equal(out.output.assistantMessage,reply);

  const claimed=h.takeConversationIntent({conversationIntent:{kind:'WORKER_REMOVE_SERVICE'},
    claimsUnperformedAction:true},current);
  const unsafe=h.applyWorkerServiceChanges({safety:'ALLOW',
    assistantMessage:'Uklonio sam Selidbe, koju uslugu još želite da uklonimo?',patch:{}},
    [change('REMOVE','Selidbe',current)],{skills:['Prevoz']},current,claimed);
  assert.equal(unsafe.valid,false);
  assert.doesNotMatch(unsafe.output.assistantMessage,/Uklonio sam/);
});

test('legacy provider complete-list patch cannot erase services beside a valid new plan',async()=>{
  const current='Dodaj košenje trave.';
  const out=await mutation({current,changes:[change('ADD','Košenje trave',current)],patch:{skills:['Košenje trave'],bio:'Samo košenje'}});
  assert.equal(out.valid,false); assert.deepEqual(out.output.patch,{});
});

test('invalid service label is withheld before the strict writer rejects the whole turn',async()=>{
  const current='Dodaj košenje trave.';
  for(const service of ['Košenje\ntrave','<Košenje trave>','Ko','x'.repeat(121)]) {
    const out=await mutation({current,changes:[change('ADD',service,current)]});
    assert.equal(out.valid,false); assert.equal(Object.hasOwn(out.output.patch,'skills'),false);
  }
});

test('retired availability intent is invalid and cannot smuggle a service mutation',async()=>{
  const current='Mogu odmah.';
  const h=await helper,d=await decision('WORKER_AVAILABILITY',current);
   assert.equal(d.valid,false,'retired intent is outside the current provider schema');
  assert.equal(h.intentAllowsDomain(d,'WORKER'),false);
  const guarded=h.guardInterviewIntentOutput({...worker(),providerCapacityChangesJson:'[{"service":"Prevođenje","capacity":"PRIVATE"}]'},d,'WORKER');
  assert.deepEqual(guarded.patch,{});
  assert.deepEqual(guarded.serviceChanges,[]);
  assert.deepEqual(guarded.taxonomyDecisions,[]);
  assert.equal(guarded.serviceModeChangesJson,'[]');
  assert.equal(guarded.providerCapacityChangesJson,'[]');
  assert.equal(h.conversationIntentHint(d,'ALLOW','WORKER'),null);
  assert.equal(h.conversationIntentHint(d,'ALLOW','NEED'),null);
  assert.match(guarded.assistantMessage,/Koju uslugu želite da ponudite/);
});

test('rejected mode metadata cannot reclassify an unmentioned preserved service',async()=>{
  const {indexFullCatalog,buildWorkerFullTreeTaxonomyProposals}=await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const current='Prevoz radim, ali utovar više ne.';
  const changed=await mutation({kind:'WORKER_REMOVE_SERVICE',current,changes:[change('REMOVE','Utovar i istovar',current)]});
  const catalog=indexFullCatalog(8,'test-fingerprint',[
    {categoryId:'10000000-0000-0000-0000-000000000001',parentId:null,label:'Prevoz',isLeaf:true,modes:['ON_SITE'],aliases:[]},
    {categoryId:'10000000-0000-0000-0000-000000000002',parentId:null,label:'Utovar i istovar',isLeaf:true,modes:['ON_SITE'],aliases:[]},
  ],true);
  const built=await buildWorkerFullTreeTaxonomyProposals({skills:changed.output.patch.skills,
    messages:[{role:'USER',body:current}],serviceModeChangesJson:'[]',draftRevision:3,
    serviceModeContext:{savedServices:[{service:'Prevoz',mode:'ON_SITE',categoryId:'10000000-0000-0000-0000-000000000001'},
      {service:'Utovar i istovar',mode:'ON_SITE',categoryId:'10000000-0000-0000-0000-000000000002'}],draftServices:[],unresolvedServices:[]},
    suppliedCatalog:catalog,suppliedDecisions:[{service:'Prevoz',mode:'ON_SITE',action:'REUSE_EXISTING',
      categoryId:'10000000-0000-0000-0000-000000000002',reason:'Unsolicited wrong category.'}]});
  assert.equal(built.proposals.length,1); assert.equal(built.proposals[0].service,'Prevoz');
  assert.equal(built.proposals[0].categoryId,'10000000-0000-0000-0000-000000000001');
});

test('Worker conflicting prior identities are not mislabeled as an unanswered execution mode',async()=>{
  const {indexFullCatalog,buildWorkerFullTreeTaxonomyProposals}=await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
  const first='10000000-0000-0000-0000-000000000001',second='10000000-0000-0000-0000-000000000002';
  const catalog=indexFullCatalog(8,'test-fingerprint',[
    {categoryId:first,parentId:null,label:'Lektura uživo',isLeaf:true,modes:['ON_SITE'],aliases:[]},
    {categoryId:second,parentId:null,label:'Lektura onlajn',isLeaf:true,modes:['REMOTE'],aliases:[]},
  ],true);
  const built=await buildWorkerFullTreeTaxonomyProposals({skills:['Lektura'],messages:[],serviceModeChangesJson:'[]',draftRevision:3,
    serviceModeContext:{savedServices:[{service:'Lektura',mode:'ON_SITE',categoryId:first},
      {service:'Lektura',mode:'REMOTE',categoryId:second}],draftServices:[],unresolvedServices:[]},
    suppliedCatalog:catalog,suppliedDecisions:[]});
  assert.deepEqual(built.proposals,[]);
  assert.deepEqual(built.unresolvedServices,['Lektura']);
  assert.deepEqual(built.unconfirmedModeServices,[],'Both modes were already supplied; the identity conflict is technical');
});

test('actual Need invalid-fact diagnostic never logs private provider values',()=>{
  const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),ts=require('typescript');
  const source=fs.readFileSync(path.join(__dirname,'../supabase/functions/uskoci-ai-interview/index.ts'),'utf8');
  const ast=ts.createSourceFile('index.ts',source,ts.ScriptTarget.ES2022,true,ts.ScriptKind.TS);
  const fn=ast.statements.find(node=>ts.isFunctionDeclaration(node)&&node.name?.text==='parseV2Output');
  assert.ok(fn,'exercise the actual current Edge parser');
  const {outputText,diagnostics}=ts.transpileModule(fn.getText(ast),{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},reportDiagnostics:true});
  assert.equal(diagnostics.length,0);
  const logged=[],dialogue={next:'ACK',questionKey:'NONE',taskRelation:'CONTINUE',priceUnit:'UNSPECIFIED',schedulePattern:'UNSPECIFIED'};
  const sandbox={rejectManualOnlyFacts:()=>{},exact:(v,keys)=>v&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k)),
    LEGACY_DIALOGUE_VALUES:{next:['ACK'],questionKey:['']},DIALOGUE_VALUES:{taskRelation:['CONTINUE'],priceUnit:['UNSPECIFIED'],schedulePattern:['UNSPECIFIED']},
    SCHEDULE_LIMITS:['KEEP','REPLACE'],
    parseSafety:value=>value,interviewFactKeySet:new Set(['need.exact_address']),valueMatchesContract:()=>false,
    console:{info:(...args)=>logged.push(args),warn:(...args)=>logged.push(args)}};
  vm.runInNewContext(outputText+'\nthis.run = parseV2Output;',sandbox,{timeout:1000});
  const secret='Privatna adresa korisnika koja ne sme u log';
  const out=sandbox.run({safety:'ALLOW',assistantMessage:'Koje je mesto zadatka?',dialogue,facts:[{
    key:'need.exact_address',valueJson:JSON.stringify({privateAddress:secret}),displayValue:secret,evidence:secret,confidence:1}]});
  assert.equal(out.proposals.length,0);
  assert.deepEqual(logged,[['NEED_AI_OUTPUT_GATE_FACT_SKIPPED','need.exact_address']]);
  assert.equal(JSON.stringify(logged).includes(secret),false);
});


test('selected domain is fixed; incidental role words never veto a validated local continuation',async()=>{
  const h=await helper;
  for(const [domain,current] of [
    ['NEED','Radim kao nastavnik, treba mi pomoć oko računara.'],
    ['NEED','Nudim prevoz do mesta zadatka, a tražim pomoć sa utovarom.'],
    ['WORKER','Treba mi neko da objasni kako da ponudim časove.'],
    ['WORKER','Треба ми помоћ око описа услуге.'],
    ['NEED','Нудим 2000 динара за помоћ.'],
  ]) for(const kind of ['CONTINUE','CORRECTION']) {
    const d=await decision(kind,kind==='CONTINUE'?'':current,current);
    const source=domain==='NEED'?need():worker();
    assert.equal(d.valid,true);
    assert.equal(h.intentAllowsDomain(d,domain,current),true);
    assert.equal(h.guardInterviewIntentOutput(source,d,domain,current),source);
    assert.equal(h.intentAllowsDomain(d,'INVALID',current),false);
  }
});

test('structured opposite and questions missing a safety signal freeze every write path',async()=>{
  const h=await helper,current='Potvrđena poruka.';
  for(const domain of ['NEED','WORKER']) for(const kind of [
    ...(domain==='NEED'?['WORKER_OFFER','WORKER_ADD_SERVICE','WORKER_FINISH']:['NEED_REQUEST','NEED_EDIT']),
    'QUESTION'
  ]) for(const safety of ['ALLOW','CLARIFY','REVIEW','BLOCK']) {
    const d=await decision(kind,current),source={...(domain==='NEED'?need():worker()),safety};
    const out=h.guardInterviewIntentOutput(source,d,domain,current);
    assert.equal(h.intentAllowsDomain(d,domain,current),false);
    assert.deepEqual(out.taxonomyDecisions,[]);
    if(domain==='NEED') {assert.deepEqual(out.facts,[]);assert.equal(out.locationDecision.explicitConfirmation,false);}
    else {assert.deepEqual(out.patch,{});assert.deepEqual(out.serviceChanges,[]);assert.equal(out.serviceModeChangesJson,'[]');}
    if(safety==='REVIEW'||safety==='BLOCK') {assert.equal(out.safety,safety);assert.equal(out.assistantMessage,source.assistantMessage);}
  }
});

test('ordinary continuation, same-domain correction, negation, questions and quoted third-party offers stay precise',async()=>{
  const h=await helper;
  for(const [domain,current] of [
    ['NEED','Sutra.'],
    ['NEED','Termin pomerite na petak.'],
    ['WORKER','Bez vozila.'],
    ['WORKER','Ne nudim prevoz, samo imam kombi.'],
    ['NEED','Ne treba mi odvoz, samo utovar.'],
    ['WORKER','Da li mogu da nudim prevoz?'],
    ['NEED','Komšija kaže „nudim prevoz“, a meni treba majstor za slavinu.'],
    ['NEED','Treba mi neko da prenese ormar, nudim 2.000 dinara.'],
    ['WORKER','Treba mi pomoć.'],
    ['WORKER','Imam kombi, ali ne radim utovar.'],
  ]) {
    const d=await decision('CONTINUE','',current);
    assert.equal(d.valid,true);
    assert.equal(h.intentAllowsDomain(d,domain,current),true,domain+': '+current);
  }
});

for(const [kind,current] of [
  ['WORKER_ADD_SERVICE','Dodaj i košenje trave.'],
  ['WORKER_REMOVE_SERVICE','Više ne radim selidbe.'],
  ['WORKER_EDIT_SERVICE','Zameni selidbe fizičkom pomoći.'],
  ['WORKER_OFFER','Nudim prevoz.'],
]) test('explicit '+kind+' with an empty service plan cannot pass a new bio claim',async()=>{
  const h=await helper,d=await decision(kind,current);
  const source={safety:'ALLOW',assistantMessage:'U redu.',patch:{bio:'Nudim prevoz i selidbe.',displayName:'Ana'}};
  const guarded=h.guardWorkerBiographyOutput(source,d,'Stari opis.',false,true);
  assert.equal(guarded.authorized,false);
  const out=h.applyWorkerServiceChanges(guarded.output,[],{skills:['Lektura']},current,d);
  assert.equal(out.valid,true);
  assert.equal(out.output.safety,'CLARIFY');
  assert.deepEqual(out.output.patch,{displayName:'Ana'});
});

test('empty service plan remains valid for non-service Worker changes',async()=>{
  for(const [kind,current] of [
    ['WORKER_AREA','Radim u Novom Sadu.'],
    ['CONTINUE','Imam kombi, ali ne radim utovar.'],
  ]) {
    const out=await mutation({kind,current,changes:[],patch:{displayName:'Ana'}});
    assert.equal(out.valid,true,kind);
    assert.deepEqual(out.output.patch,{displayName:'Ana'});
  }
});



test('biography edits need their structured intent, without a lexical service classifier',async()=>{
  const h=await helper;
  const cases=[
    {kind:'CONTINUE',current:'Nudim košenje trave.'},
    {kind:'CONTINUE',current:'Dodaj i košenje trave.'},
    {kind:'CORRECTION',current:'Više ne radim selidbe.'},
    {kind:'CORRECTION',current:'Ukloni uslugu selidbe.'},
  ];
  for(const item of cases) {
    const intent=await decision(item.kind,item.current);
    const admitted=h.guardWorkerBiographyOutput({safety:'ALLOW',assistantMessage:'Promena je u nacrtu.',
      patch:{bio:'Nudim košenje trave.',displayName:'Ana'}},intent,'Stari opis.');
    const out=h.applyWorkerServiceChanges(admitted.output,[],{skills:['Prevoz']},item.current,intent);
    assert.equal(out.valid,true,item.current);
    assert.equal(out.output.safety,'CLARIFY',item.current);
    assert.deepEqual(out.output.patch,{displayName:'Ana'},item.current);
    assert.equal(admitted.authorized,false);
  }
});

test('an idempotent ADD reuses an already-owned service while preserving independent bio details',async()=>{
  const current='Nudim prevoz, imam kombi.';
  const out=await mutation({kind:'WORKER_OFFER',current,base:['Prevoz'],
    changes:[change('ADD','Prevoz',current)],
    patch:{bio:'Nudim prevoz i posedujem kombi.'}});
  assert.equal(out.valid,true);
  assert.deepEqual(out.output.patch.skills,['Prevoz']);
  assert.equal(out.output.patch.bio,'Nudim prevoz i posedujem kombi.');
});

test('generic bio edits retain ordinary vehicle facts without classifying them as service edits',async()=>{
  for(const current of ['Imam kombi.','Imam kombi, ali ne radim utovar.','Posedujem alat za montažu.']) {
    const out=await mutation({kind:'CONTINUE',current,changes:[],patch:{bio:'Imam kombi i sopstveni alat.',displayName:'Ana'}});
    assert.equal(out.valid,true,current);
    assert.deepEqual(out.output.patch,{bio:'Imam kombi i sopstveni alat.',displayName:'Ana'});
  }
});

test('typed Worker service edits survive CONTINUE and CORRECTION intent labels',async()=>{
  const cases=[
    {action:'ADD',service:'Košenje trave',current:'Dodaj košenje trave.',base:['Prevoz']},
    {action:'REMOVE',service:'Selidbe',current:'Više ne radim selidbe.',base:['Prevoz','Selidbe']},
    {action:'REPLACE',service:'Selidbe sa prevozom',replacement:'Fizička pomoć pri selidbi',
      current:'Selidbe sada radim samo kao fizičku pomoć.',base:['Selidbe sa prevozom','Prevoz']},
  ];
  for(const kind of ['CONTINUE','CORRECTION']) for(const item of cases) {
    const out=await mutation({kind,current:item.current,base:item.base,
      changes:[change(item.action,item.service,item.current,item.replacement??'')]});
    assert.equal(out.valid,true,kind+' admits '+item.action);
    assert.equal(out.output.safety,'ALLOW');
    assert.equal(Object.hasOwn(out.output.patch,'skills'),true);
  }
});

test('one typed service plan may add and remove services under one primary intent',async()=>{
  const current='Više ne radim selidbe, ali nudim lekturu.';
  for(const kind of ['WORKER_ADD_SERVICE','WORKER_REMOVE_SERVICE','CORRECTION','CONTINUE']) {
    const out=await mutation({kind,current,base:['Selidbe','Prevoz'],patch:{displayName:'Ana'},changes:[
      change('REMOVE','Selidbe',current),change('ADD','Lektura',current),
    ]});
    assert.equal(out.valid,true,kind);
    assert.deepEqual(out.output.patch,{displayName:'Ana',skills:['Prevoz','Lektura']});
  }
  const missing=await mutation({kind:'CORRECTION',current,base:['Selidbe','Prevoz'],changes:[
    change('REMOVE','Nepostojeća usluga',current),change('ADD','Lektura',current),
  ],patch:{displayName:'Ana'}});
  assert.equal(missing.valid,false,'an unknown owned target still rejects the entire service plan');
  assert.deepEqual(missing.output.patch,{displayName:'Ana'});
  const h=await helper;
  const opposite=h.takeConversationIntent({conversationIntent:{kind:'NEED_REQUEST'},claimsUnperformedAction:false},current);
  const guarded=h.guardInterviewIntentOutput({safety:'ALLOW',assistantMessage:'U redu.',patch:{},serviceChanges:[
    change('REMOVE','Selidbe',current),change('ADD','Lektura',current),
  ]},opposite,'WORKER');
  assert.deepEqual(guarded.serviceChanges,[],'a different interview domain still freezes writes');
});

test('QUESTION without an explicit safe-reply signal preserves prose but freezes proposals',async()=>{
  const h=await helper;
  for(const [domain,current,reply] of [
    ['NEED','Nudim prevoz kao primer za opis usluge. Zanima me način obračuna.','Cena može biti ukupna, po osobi ili po satu.'],
    ['WORKER','Treba mi neko kao primer za objašnjenje. Zanima me rad aplikacije.','Ponudu usluge uređujete u svom profilu.'],
    ['NEED','Нудим превоз као пример.','Цена се договара за конкретан задатак.'],
  ]) {
    const d=await decision('QUESTION',current),source={...(domain==='NEED'?need():worker()),assistantMessage:reply,
      ...(domain==='WORKER'?{providerCapacityChangesJson:'[{"service":"Prevoz","capacity":"BUSINESS"}]'}:{})};
    const out=h.guardInterviewIntentOutput(source,d,domain,current);
    assert.equal(out.assistantMessage,reply);
    assert.equal(h.intentAllowsDomain(d,domain,current),false);
    assert.deepEqual(out.taxonomyDecisions,[]);
    if(domain==='NEED'){assert.deepEqual(out.facts,[]);assert.equal(out.locationDecision.explicitConfirmation,false);}
    else {assert.deepEqual(out.serviceChanges,[]);assert.equal(out.serviceModeChangesJson,'[]');assert.equal(out.providerCapacityChangesJson,'[]');assert.deepEqual(out.patch,{});}
  }
  const current='Da li je zadatak objavljen?';
  const claimed=h.takeConversationIntent({conversationIntent:{kind:'QUESTION',evidence:current},claimsUnperformedAction:true},current);
  const unsafe=h.guardInterviewIntentOutput({...need(),assistantMessage:'Da, zadatak je objavljen.'},claimed,'NEED');
  assert.equal(h.intentAllowsDomain(claimed,'NEED'),true);
  assert.equal(unsafe.assistantMessage,'Da, zadatak je objavljen.',
    'with no safe standalone question the existing Gemini result-reply path must correct the claim before persistence');
});
test('MIXED keeps a local natural clarification and strips an unperformed Save claim without losing facts',async()=>{
  const h=await helper,current='Nudim prevoz, ali treba mi neko da utovari nameštaj.';
  const d=h.takeConversationIntent({conversationIntent:{kind:'MIXED',evidence:current},claimsUnperformedAction:false},current);
  const unsafeDecision=h.takeConversationIntent({conversationIntent:{kind:'MIXED',evidence:current},claimsUnperformedAction:true},current);
  for(const domain of ['NEED','WORKER']){
    const source=domain==='NEED'?need():{...worker(),providerCapacityChangesJson:'[{"service":"Prevoz"}]'};
    const reply='Šta Vam je sada važnije: pomoć pri utovaru ili ponuda prevoza?';
    const out=h.guardInterviewIntentOutput({...source,assistantMessage:reply},d,domain,current);
    assert.equal(out.assistantMessage,reply);assert.equal(out.safety,source.safety);
    assert.equal(h.intentAllowsDomain(d,domain,current),true);assert.deepEqual(out.taxonomyDecisions,source.taxonomyDecisions);
    if(domain==='NEED')assert.deepEqual(out.facts,source.facts);
    else {assert.deepEqual(out.serviceChanges,source.serviceChanges);assert.equal(out.providerCapacityChangesJson,source.providerCapacityChangesJson);}
    const prefixed=h.guardInterviewIntentOutput({...source,assistantMessage:'Profil je sačuvan. '+reply},unsafeDecision,domain,current);
    assert.equal(prefixed.assistantMessage,reply);
    assert.deepEqual(prefixed,out);
  }
});

test('Need finish is model-owned, read-only for Worker, and advisory to existing clients',async()=>{
 const h=await helper,text='Hajde da pogledamo zadatak.';
 const d=await decision('NEED_FINISH',text);
 assert.equal(d.valid,true);
 assert.equal(h.intentAllowsDomain(d,'NEED'),true);
 assert.equal(h.intentAllowsDomain(d,'WORKER'),false);
 assert.deepEqual(h.conversationIntentHint(d,'ALLOW','NEED'),{
  schemaVersion:'AI_CONVERSATION_INTENT_V1',kind:'CONTINUE',evidence:text});
 const wrong=h.guardInterviewIntentOutput(worker(),d,'WORKER');
 assert.deepEqual(wrong.serviceChanges,[]);
});

// Owner 06.12.2026: old V1 clients may use the optional opposite-domain hint to offer navigation.
test('final intent metadata never offers the opposite interview, even to V1 clients',async()=>{
  const h=await helper,text='Potvrđena poruka.';
  for(const domain of ['NEED','WORKER']) for(const safety of ['ALLOW','CLARIFY','REVIEW','BLOCK']) {
    for(const kind of [...h.CONVERSATION_INTENT_KINDS,'WORKER_FINISH']) {
      const d=await decision(kind,text);
      const out=h.conversationIntentHint(d,safety,domain);
      const opposite=kind.startsWith(domain==='NEED'?'WORKER_':'NEED_');
      if(opposite || safety==='REVIEW' || safety==='BLOCK') assert.equal(out,null,domain+': '+kind+' '+safety);
      else assert.deepEqual(out,{schemaVersion:'AI_CONVERSATION_INTENT_V1',kind:['NEED_FINISH','WORKER_FINISH'].includes(kind)?'CONTINUE':kind,evidence:text});
    }
  }
  const d=await decision('WORKER_OFFER',text);
  assert.equal(h.conversationIntentHint(d,'ALLOW'),null);
  assert.equal(h.conversationIntentHint(d,'ALLOW','UNKNOWN'),null);
});

// AI-11.7a: mutations target one identity, not a spelling variant.
test('exact duplicate and conflicting operations are atomic, not silently combined',async()=>{
  const current='Promeni usluge.';
  for(const changes of [
    [change('ADD','Košenje trave',current),change('ADD','Košenje trave',current)],
    [change('ADD','Prevoz',current),change('REMOVE','Prevoz',current)],
    [change('REMOVE','Prevoz',current),change('ADD','Prevoz',current)],
    [change('REPLACE','Prevoz',current,'Košenje trave'),change('ADD','Košenje trave',current)],
    [change('REMOVE','Prevoz',current),change('REPLACE','Utovar i istovar',current,'Prevoz')],
  ]) {
    const out=await mutation({kind:'WORKER_EDIT_SERVICE',current,changes,patch:{bio:'Novo.',displayName:'Ana'}});
    assert.equal(out.valid,false);assert.deepEqual(out.output.patch,{displayName:'Ana'});assert.equal(out.output.safety,'CLARIFY');
  }
});
test('only exact owned service labels may be removed or replaced',async()=>{
  const current='Ukloni uslugu.';
  const base=['Šivenje','Sivenje','Prevoz'];
  for(const action of ['REMOVE','REPLACE']) {
    const out=await mutation({kind:'WORKER_EDIT_SERVICE',current,base,changes:[change(action,'SIVENJE',current,action==='REPLACE'?'Krojenje':'')]});
    assert.equal(out.valid,false);assert.equal(Object.hasOwn(out.output.patch,'skills'),false);
  }
  const exact=await mutation({kind:'WORKER_REMOVE_SERVICE',current,base,changes:[change('REMOVE','Šivenje',current)]});
  assert.equal(exact.valid,true);assert.deepEqual(exact.output.patch.skills,['Sivenje','Prevoz']);
  const independent=await mutation({current,base,changes:[change('ADD','Lektura',current)]});
  assert.equal(independent.valid,true);assert.deepEqual(independent.output.patch.skills,[...base,'Lektura']);
});
test('exact owned reuse is idempotent and unrelated edits remain independent',async()=>{
  const current='Nudim prevoz i lekturu.';
  const out=await mutation({current,changes:[change('ADD','Prevoz',current),change('ADD','Lektura',current)]});
  assert.equal(out.valid,true);assert.deepEqual(out.output.patch.skills,['Prevoz','Utovar i istovar','Lektura']);
});

test('service operations do not require a quote but cannot infer a different owned label',async()=>{
  const current='Nudim košenje trave.';
  for(const evidence of ['nudim kosenje trave','Nudim kosenje trave.','Nudim košenje trave!']) {
    const out=await mutation({current,changes:[change('ADD','Košenje trave',evidence)]});
    assert.equal(out.valid,true);assert.deepEqual(out.output.patch.skills,['Prevoz','Utovar i istovar','Košenje trave']);
  }
  const out=await mutation({kind:'WORKER_REMOVE_SERVICE',current,base:['Košenje trave'],changes:[change('REMOVE','KOSENJE TRAVE',current)]});
  assert.equal(out.valid,false);assert.equal(Object.hasOwn(out.output.patch,'skills'),false);
});

test('AI-12.13 retired availability intent is invalid in both domains and freezes all writes',async()=>{
 const h=await helper;
 for(const workerFinish of [false,true]){
   const schema=h.withConversationIntentSchema({properties:{},required:[]},workerFinish);
   assert.ok(!schema.properties.conversationIntent.properties.kind.enum.includes('WORKER_AVAILABILITY'));
   assert.equal(schema.properties.conversationIntent.properties.kind.enum.includes('WORKER_FINISH'),workerFinish);
 }
 for(const current of ['Mogu odmah.','Доступан сам викендом.']) for(const domain of ['NEED','WORKER']){
   const d=await decision('WORKER_AVAILABILITY',current);
   assert.equal(d.valid,false);
   assert.equal(h.intentAllowsDomain(d,domain),false);
   const out=h.guardInterviewIntentOutput(domain==='NEED'?need():worker(),d,domain);
   if(domain==='NEED'){assert.deepEqual(out.facts,[]);assert.equal(out.locationDecision.explicitConfirmation,false);}
   else {assert.deepEqual(out.patch,{});assert.deepEqual(out.serviceChanges,[]);}
   assert.deepEqual(out.taxonomyDecisions,[]);assert.equal(h.conversationIntentHint(d,'ALLOW',domain),null);
 }
});

test('Worker biography intent admits semantic consent while preserving description-only structural guards',async()=>{
  const h=await helper;
  const schema=h.withConversationIntentSchema({properties:{}},true);
  assert.ok(schema.properties.conversationIntent.properties.kind.enum.includes('WORKER_BIO'));
  assert.ok(!h.withConversationIntentSchema({properties:{}}).properties.conversationIntent.properties.kind.enum.includes('WORKER_BIO'));
  const bio='Diplomirao sam u Srbiji. Imam automobil.';
  const current='Odgovara mi.';
  const d=await decision('WORKER_BIO',current);
  assert.equal(h.intentAllowsDomain(d,'NEED'),false);
  assert.equal(h.conversationIntentHint(d,'ALLOW','WORKER').kind,'CONTINUE');
  const output={safety:'ALLOW',assistantMessage:'Odlično.',patch:{bio}};
  const admitted=h.guardWorkerBiographyOutput(output,d,'Stari opis.');
  assert.equal(admitted.authorized,true);
  assert.deepEqual(admitted.output.patch,{bio});
  assert.deepEqual(h.applyWorkerServiceChanges(admitted.output,[],{skills:['Lektura']},current,d).output.patch,{bio});
  for(const [candidate,extra] of [
    [{...output,patch:{bio,areaRequests:[]}},false],
    [{...output,patch:{bio,displayName:'Ana'}},false],
    [{...output,patch:{bio:'\u0000'}},false],
    [output,true],
  ]){
    const rejected=h.guardWorkerBiographyOutput(candidate,d,'Stari opis.',extra);
    assert.equal(rejected.authorized,false);assert.equal(rejected.output.safety,'CLARIFY');assert.deepEqual(rejected.output.patch,{});
  }
  const own='Ovaj tekst neka bude moj opis.';
  const direct=h.guardWorkerBiographyOutput(output,await decision('WORKER_BIO',own),'');
  assert.equal(direct.authorized,true);
  assert.deepEqual(direct.output.patch,{bio});
  const clear='Uklonite moj opis.';
  assert.deepEqual(h.guardWorkerBiographyOutput({...output,patch:{bio:''}},await decision('WORKER_BIO',clear),bio).output.patch,{bio:''});
  const hold=h.guardWorkerBiographyOutput({...output,safety:'BLOCK'},d,'Stari opis.');
  assert.equal(hold.authorized,false);assert.equal(hold.output.safety,'BLOCK');
});

test('an unowned service removal under WORKER_BIO cannot erase independently confirmed biography',async()=>{
  const h=await helper, current='Odgovara mi.',bio='Radim lekturu i korekturu.';
  const source={safety:'ALLOW',assistantMessage:'Opis odgovara Vašem izboru.',patch:{bio}};
  const d=h.takeConversationIntent({conversationIntent:{kind:'WORKER_BIO'},biographyAction:'SET',
    claimsUnperformedAction:false},current);
  const admitted=h.guardWorkerBiographyOutput(source,d,'Stari opis.',false,true);
  assert.equal(admitted.authorized,true);
  const result=h.applyWorkerServiceChanges(admitted.output,[change('REMOVE','Lektura',current)],
    {skills:['Prevoz']},current,d);
  assert.equal(result.valid,false);
  assert.deepEqual(result.output.patch,{bio});
  assert.equal(result.output.safety,'CLARIFY');
  assert.equal(result.output.assistantMessage,source.assistantMessage);
  const legacy=await decision('WORKER_BIO',current);
  const old=h.applyWorkerServiceChanges(source,[change('REMOVE','Lektura',current)],{skills:['Prevoz']},current,legacy);
  assert.deepEqual(old.output.patch,{},'an old prepared schema cannot claim independent biography consent');
});

test('invalid biography-only writes keep safe Gemini prose but never claim a blocked edit',async()=>{
  const h=await helper, current='Predložite mi opis.';
  const proposal='Predlažem: „Radim lekturu i korekturu.“ Da li Vam ovaj opis odgovara?';
  const output={safety:'ALLOW',assistantMessage:proposal,patch:{bio:'Radim lekturu i korekturu.',displayName:'Ana'}};
  const safe=h.takeConversationIntent({conversationIntent:{kind:'WORKER_BIO'},claimsUnperformedAction:false},current);
  const guarded=h.guardWorkerBiographyOutput(output,safe,'Stari opis.');
  const final=h.applyWorkerServiceChanges(guarded.output,[],{skills:['Lektura']},current,safe);
  assert.equal(guarded.authorized,false);
  assert.equal(final.valid,true);
  assert.equal(final.output.safety,'CLARIFY');
  assert.deepEqual(final.output.patch,{},'the mixed biography/name write is still rejected');
  assert.equal(final.output.assistantMessage,proposal,'the unsaved proposal remains a truthful question');
  assert.doesNotMatch(final.output.assistantMessage,/promenjen|sačuvan|upisan/i);
  for(const marker of [true,undefined]){
    const claimed={...output,assistantMessage:'Sačuvao sam novi opis i ime.'};
    const decision=h.takeConversationIntent({conversationIntent:{kind:'WORKER_BIO'},
      ...(marker===undefined?{}:{claimsUnperformedAction:marker})},current);
    const rejected=h.guardWorkerBiographyOutput(claimed,decision,'Stari opis.');
    assert.equal(rejected.output.safety,'CLARIFY');
    assert.deepEqual(rejected.output.patch,{});
    assert.match(rejected.output.assistantMessage,/Opis nije promenjen/);
    assert.doesNotMatch(rejected.output.assistantMessage,/Sačuvao sam/);
  }
});

test('a new model biography proposal is displayed but not written before approval',async()=>{
  const h=await helper;
  const text='Predložite opis.';
  const d=await decision('CONTINUE',text);
  const bio='Obrađujem fotografije, video i zvuk.';
  const message='Predlažem: „'+bio+'“ Da li Vam odgovara?';
  const proposal=h.guardWorkerBiographyOutput({safety:'CLARIFY',assistantMessage:message,patch:{bio}},d,'Stari opis.');
  assert.deepEqual(proposal.output.patch,{});
  assert.equal(proposal.output.assistantMessage,message);
  assert.equal(proposal.output.safety,'CLARIFY');
  const unrelated='Promenite ime u Ana.';
  const result=h.guardWorkerBiographyOutput({safety:'ALLOW',assistantMessage:'U redu.',patch:{bio,displayName:'Ana'}},await decision('CORRECTION',unrelated),'Stari opis.');
  assert.deepEqual(result.output.patch,{displayName:'Ana'});
  assert.equal(result.output.safety,'CLARIFY');
  assert.equal(result.output.assistantMessage,'U redu.');
  assert.equal(Object.hasOwn(result,'followup'),false);
});

test('one Worker response admits explicit biography independently of its service intent, never from a proposal alone',async()=>{
  const h=await helper;
  const schema=h.withConversationIntentSchema({properties:{},required:[]},true);
  assert.deepEqual(schema.properties.biographyAction.enum,['UNCHANGED','SET','CLEAR']);
  assert.ok(schema.required.includes('biographyAction'));
  assert.equal(Object.hasOwn(h.withConversationIntentSchema({properties:{}}).properties,'biographyAction'),false);
  const text='Dodajte lekturu. Moj opis neka bude: Imam iskustva.',bio='Imam iskustva.';
  const output={safety:'ALLOW',assistantMessage:'Izmene su u nacrtu.',patch:{bio,displayName:'Ana'}};
  const changes=[{action:'ADD',service:'Lektura',replacement:''}];
  for(const [biographyAction,value,accepted] of [['SET',bio,true],['CLEAR','',true],['UNCHANGED',bio,false],
    ['SET','',false],['CLEAR',bio,false],['INVALID',bio,false],[undefined,bio,false]]){
    const d=h.takeConversationIntent({conversationIntent:{kind:'WORKER_ADD_SERVICE'},biographyAction,claimsUnperformedAction:false},text);
    assert.equal(Object.hasOwn(d.output,'biographyAction'),false);
    const guarded=h.guardWorkerBiographyOutput({...output,patch:{...output.patch,bio:value}},d,'Stari opis.',false,true);
    assert.equal(guarded.authorized,accepted,String(biographyAction));
    const applied=h.applyWorkerServiceChanges(guarded.output,changes,{skills:[]},text,d);
    assert.deepEqual(applied.output.patch,{displayName:'Ana',...(accepted?{bio:value}:{}),skills:['Lektura']});
  }
  const d=h.takeConversationIntent({conversationIntent:{kind:'WORKER_ADD_SERVICE'},biographyAction:'SET'},text);
  assert.equal(h.guardWorkerBiographyOutput(output,d,'Stari opis.').authorized,false,
    'a frozen request without the independent signal schema keeps its original admission contract');
  const old=h.takeConversationIntent({conversationIntent:{kind:'WORKER_BIO'}},'Odgovara mi.');
  assert.equal(h.guardWorkerBiographyOutput({...output,patch:{bio}},old,'Stari opis.').authorized,true);
  assert.equal(h.guardWorkerBiographyOutput({...output,patch:{bio}},old,'Stari opis.',false,true).authorized,false,
    'a fresh schema requires its explicit biography choice even for description-only intent');
  for(const kind of ['NEED_EDIT','NEED_REQUEST']){
    const readOnly=h.takeConversationIntent({conversationIntent:{kind},biographyAction:'SET',claimsUnperformedAction:false},text);
    const guarded=h.guardInterviewIntentOutput({...output,serviceChanges:changes},readOnly,'WORKER');
    assert.deepEqual(guarded.patch,{},'a biography choice never overrides the selected-domain/read-only gate');
    assert.equal(h.guardWorkerBiographyOutput(guarded,readOnly,'Stari opis.',false,true).authorized,false);
  }
});

test('Worker QUESTION keeps independent service and biography proposals with a natural question',async()=>{
  const h=await helper,current='Dodajte lekturu. Moj opis neka bude: Imam iskustva. Kako biram područje rada?';
  const d=h.takeConversationIntent({conversationIntent:{kind:'QUESTION'},biographyAction:'SET',
    claimsUnperformedAction:false},current);
  const source={safety:'ALLOW',assistantMessage:'Područje rada birate u profilu. Gde želite da radite?',
    patch:{bio:'Imam iskustva.',displayName:'Ana'},
    serviceChanges:[change('ADD','Lektura',current)]};
  const guarded=h.guardInterviewIntentOutput(source,d,'WORKER');
  assert.equal(guarded,source);
  const biography=h.guardWorkerBiographyOutput(guarded,d,'Stari opis.',true,true);
  assert.equal(biography.authorized,true);
  const applied=h.applyWorkerServiceChanges(biography.output,source.serviceChanges,{skills:['Prevoz']},current,d);
  assert.equal(applied.valid,true);
  assert.equal(applied.output.assistantMessage,source.assistantMessage);
  assert.deepEqual(applied.output.patch,{bio:'Imam iskustva.',displayName:'Ana',skills:['Prevoz','Lektura']});
  const invalid=h.applyWorkerServiceChanges(biography.output,[change('REMOVE','Nepostojeća usluga',current)],
    {skills:['Prevoz']},current,d);
  assert.equal(invalid.valid,false,'QUESTION does not bypass exact owned-service validation');
  for(const safety of ['REVIEW','BLOCK']) {
    const blocked=h.guardInterviewIntentOutput({...source,safety},d,'WORKER');
    assert.deepEqual(blocked.patch,{});
    assert.deepEqual(blocked.serviceChanges,[]);
    assert.equal(blocked.safety,safety);
  }
});

test('ROOT MASTER 09.12.2026: no 12-service limit; the one technical profile bound (100) holds and a reduction is always written',async()=>{
  const {WORKER_SERVICE_LIMIT:LIMIT}=await import('../supabase/functions/_shared/workerRegions.mjs');
  assert.equal(LIMIT,100);
  const list=n=>Array.from({length:n},(_,i)=>`Usluga broj ${i+1}`);
  // The case that used to get stuck: a draft of 13 grows to 14.
  const thirteen=list(13);
  const grow=await mutation({current:'Dodajte i časove matematike preko interneta',base:thirteen,
    changes:[change('ADD','Časovi matematike','Dodajte i časove matematike preko interneta')]});
  assert.equal(grow.valid,true);assert.equal(grow.output.patch.skills.length,14);
  const full=list(LIMIT);
  const add=await mutation({current:'Dodajte i časove matematike preko interneta',base:full,patch:{bio:'Nova tvrdnja',displayName:'Ana'},
    changes:[change('ADD','Časovi matematike','Dodajte i časove matematike preko interneta')]});
  assert.equal(add.valid,false);assert.equal(add.output.safety,'CLARIFY');
  assert.equal(Object.hasOwn(add.output.patch,'skills'),false,'the over-bound list is never written');
  assert.equal(Object.hasOwn(add.output.patch,'bio'),false);assert.equal(add.output.patch.displayName,'Ana');
  assert.match(add.output.assistantMessage,new RegExp(`najviše ${LIMIT} usluga`));
  const fill=await mutation({current:'Dodajte i časove matematike',base:full.slice(0,LIMIT-1),changes:[change('ADD','Časovi matematike','Dodajte i časove matematike')]});
  assert.equal(fill.valid,true);assert.equal(fill.output.patch.skills.length,LIMIT);
  const swap=await mutation({kind:'WORKER_EDIT_SERVICE',current:'Umesto usluge broj 1 nudim časove matematike',base:full,
    changes:[change('REPLACE','Usluga broj 1','Umesto usluge broj 1 nudim časove matematike','Časovi matematike')]});
  assert.equal(swap.valid,true);assert.equal(swap.output.patch.skills[0],'Časovi matematike');
  const over=[...full,'Krečenje zidova','Gletovanje zidova'];
  const shrink=await mutation({kind:'WORKER_REMOVE_SERVICE',current:'Uklonite gletovanje zidova',base:over,
    changes:[change('REMOVE','Gletovanje zidova','Uklonite gletovanje zidova')]});
  assert.equal(shrink.valid,true);assert.equal(shrink.output.patch.skills.length,LIMIT+1);
});

test('provider capacity context follows the same profile bound as SQL review',async()=>{
  const {readWorkerProviderCapacityContext}=await import('../supabase/functions/_shared/workerServiceModeContext.mjs');
  const {WORKER_SERVICE_LIMIT:LIMIT}=await import('../supabase/functions/_shared/workerRegions.mjs');
  const ctx=n=>{const skills=Array.from({length:n},(_,i)=>`Usluga broj ${i+1}`);return {revision:3,candidate:{skills},providerCapacityContext:{
    schemaVersion:'WORKER_PROVIDER_CAPACITY_CONTEXT_V1',revision:3,services:skills.map(service=>({service,capacity:'UNKNOWN',categoryId:null,previousRevision:0}))}};};
  assert.ok(readWorkerProviderCapacityContext(ctx(14)));
  assert.ok(readWorkerProviderCapacityContext(ctx(LIMIT)));
  assert.equal(readWorkerProviderCapacityContext(ctx(LIMIT+1)),null);
});


test('ADD and REMOVE omit the unused replacement; REPLACE and unknown keys remain strict', async () => {
  const h=await helper;
  assert.deepEqual(h.workerServiceChangesSchema.items.required,['action','service']);
  for (const [kind, action, service, current, expected] of [
    ['WORKER_ADD_SERVICE','ADD','Lektura','Dodajte lekturu.',['Prevoz','Utovar i istovar','Lektura']],
    ['WORKER_REMOVE_SERVICE','REMOVE','Prevoz','Više ne nudim prevoz.',['Utovar i istovar']],
  ]) {
    for (const extra of [{},{replacement:''},{evidence:current}]) {
      const out=await mutation({kind,current,changes:[{action,service,...extra}]});
      assert.equal(out.valid,true);
      assert.deepEqual(out.output.patch.skills,expected);
    }
    for (const extra of [{replacement:null},{replacement:'Nedozvoljena zamena'},{unknown:true}]) {
      const out=await mutation({kind,current,changes:[{action,service,...extra}],patch:{displayName:'Ana'}});
      assert.equal(out.valid,false);
      assert.deepEqual(out.output.patch,{displayName:'Ana'});
    }
  }
  for(const extra of [{},{replacement:''},{replacement:null}]) {
    const out=await mutation({kind:'WORKER_EDIT_SERVICE',current:'Promenite prevoz.',changes:[{action:'REPLACE',service:'Prevoz',...extra}]});
    assert.equal(out.valid,false);
  }
  const out=await mutation({kind:'WORKER_EDIT_SERVICE',current:'Umesto prevoza nudim lekturu.',changes:[{action:'REPLACE',service:'Prevoz',replacement:'Lektura'}]});
  assert.equal(out.valid,true);
  assert.deepEqual(out.output.patch.skills,['Lektura','Utovar i istovar']);
});
