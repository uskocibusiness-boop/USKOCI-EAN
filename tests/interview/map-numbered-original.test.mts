import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewFacts,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {newMapRequest} from '../../supabase/functions/_shared/interview/map-request.ts'
import {base,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const city='Zamišljigrad'
const original:InterviewFacts={services:[],locations:[city]}
const active=():InterviewFacts=>({services:[],locations:[city],locationChange:{turnId:'edit',stops:[1]}})
const input:InterviewInput={...base,requestId:'edit',locationAllowed:true,confirmedPlaces:1,facts:original,text:''}
const find=(text:string,phrase:string,patch:Partial<InterviewInput>={},updated=active(),extend=false)=>
  newMapRequest({...input,text,...patch},updated,[{stop:1,phrase,extend}])?.queries[0]
const pairs=[
  ['Ulica Cvorokrilna 26','Ulica Čvorokrilna 26'],
  ['Ulica Djuskavica 26','Ulica Đuskavica 26'],
  ['Улица Ђускавица 26а','Ulica Đuskavica 26a'],
  ['Ulica Čvorokrilna broj 26','Ulica Čvorokrilna 26'],
  ['Ulica Djuskavica broj 26','Ulica Đuskavica 26'],
  ['Улица Ђускавица број 26а','Ulica Đuskavica 26a'],
] as const

async function confirmed(){
  const first=await runInterview({...base,text:'Krečenje u izmišljenom gradu.',requestId:'first',locationAllowed:true},
    async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{intent:'REQUEST',status:'ASK',
      services:[{ref:ref('Krečenje zidova'),newLevels:[],modes:['ON_SITE']}],
      reply:{action:'PICK',next:'time',stops:[{city}],question:'Označite mesto.'}})))
  const {mapNext,...facts}=first.facts
  return facts
}

function edit(facts:InterviewFacts,text:string,phrase:string,sent:string[]){
  return runInterview({...input,text,facts},async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {intent:'REQUEST',status:'ASK',reply:{action:'SEARCH',next:'time',changedStops:[1],stops:[{city,lookup:{phrase}}]}})),
    undefined,async query=>{sent.push(query);return 'missing'},undefined,undefined,async()=>'Probna replika.')
}

const expected=(text:string)=>text.replace(/ (broj|број) (?=\d)/iu,' ')+', '+city

test('first entry and confirmed edit use the same original number and source spelling',async()=>{
  const facts=await confirmed()
  for (const [source,phrase] of pairs) {
    const text='Izmena mesta. '+source+'. Pre podne.'
    const sent:string[]=[]
    const result=await edit(facts,text,phrase,sent)
    assert.deepEqual(sent,[expected(source)])
    assert.deepEqual(result.facts.mapRequest?.queries,sent)
    assert.deepEqual(result.facts.mapRequest?.suggestions,['missing'])
    assert.equal(result.mapAck,undefined)
    assert.equal(result.reply,'Probna replika.')
    assert.deepEqual(result.facts.locations,[city])
    const queries:string[]=[]
    const first=await runInterview({...base,text:source+', '+city+'.',requestId:'first',locationAllowed:true},
      async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{intent:'REQUEST',status:'ASK',
        services:[{ref:ref('Krečenje zidova'),newLevels:[],modes:['ON_SITE']}],
        reply:{action:'SEARCH',next:'time',stops:[{city,lookup:{phrase}}]}})),
      undefined,async q=>{queries.push(q);return 'missing'},undefined,undefined,async()=>'Probna replika.')
    assert.deepEqual(queries,sent)
    assert.deepEqual(first.facts.mapRequest?.queries,sent)
    assert.equal(first.mapAck,undefined)
  }
})

test('case and spelling can differ on separate words, never on a weakened stem',()=>{
  for (const [source,phrase,query] of [
    ['na Bulevaru Maslina Cvetnih 21a','Bulevar Maslina Čvetnih 21a','Bulevar Maslina Cvetnih 21a'],
    ['na Bulevaru Maslina Cvetnih broj 21a','Bulevar Maslina Čvetnih 21a','Bulevar Maslina Cvetnih 21a'],
    ['na Bulevaru Maslina Cvetnih broj 21a','Bulevar Maslina Čvetnih broj 21a','Bulevar Maslina Cvetnih 21a'],
    ['Улица Ђускавица број 26а','Улица Ђускавица број 26а','Улица Ђускавица 26а'],
    ['Ulica Čvorokrilna broj 26','Ulica Čvorokrilna broj 26','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrilna broj 26A','Ulica Čvorokrilna 26a','Ulica Cvorokrilna 26A'],
  ] as const) {
    assert.equal(find(source,phrase),query+', '+city)
    assert.equal(find(source,phrase,{confirmedPlaces:0},original),query+', '+city)
    assert.equal(find(source+', '+city,phrase,{facts:undefined,confirmedPlaces:0},original),query+', '+city)
  }
  assert.equal(find('Na Cvetnom 21a','Čvetni 21a'),undefined)
  assert.equal(find('Na Bulevaru Maslina Cvetnih 21a','Bulevar Maslina Čvetnih 21b'),undefined)
})
test('forward the actual source, never a new spelling, interpolated number or neighbouring instructions',()=>{
  for(const [text,name] of [...pairs,
    ['Ulica Đuskavica 26','Ulica Djuskavica 26'],
    ['Улица Ђускавица 26','Ulica Djuskavica 26'],
    ['Ulica Sarenozuta 26a','Улица Шареножута 26а'],
    ['Ulica Dzukrilasta 26','Ulica Džukrilasta 26'],
    ['Улица Шареножута број 26','Ulica Šarenožuta 26'],
  ]) {
    assert.equal(find('Izmena. '+text+'. Ujutru.',name),expected(text))
    assert.equal(find('Izmena. '+text+'. Ujutru.',name,{focus:{field:'places',placeIndex:0}}),expected(text))
  }
})

test('another script for the suffix alone, a new stem or a fragment still cannot authorize a search',()=>{
  for (const [source,name] of [
    ['Kod Trga Iskriljaka 759a','Trg Iskriljaka 759а'],
    ['Ulica Cvorokrilna 26a','Ulica Čvorokrilna 26а'],
    ['Улица Ђускавица 26а','Улица Ђускавица 26a'],
    ['Улица Ђускавица 26а','Ulica Đuskavica 26b'],
    ['Улица Ђускавица 26а','Ulica Đuskavica 26'],
    ['Ulica Ćvorokrilna 26','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrina 26','Ulica Čvorokrilna 26'],
    ['Ulica Cvorоkrilna 26','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrilna levog krila 26','Ulica Čvorokrilna 26'],
    ['Cvorokrilna Ulica 26','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrilna','Ulica Čvorokrilna'],
    ['Ulica Cvorokrilna 26','Ulica Čvorokrilna'],
    ['Ulica Cvorokrilna 26','Ulica Čvorokrilna broj 26'],
    ['Ulica Cvorokrilna dvadeset šest','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrilna broj stana 26','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrilna šifra 26','Ulica Čvorokrilna šifra 26'],
    ['Ulica Cvorokrilna broj 26@example.invalid','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrilna 26, Ulica Cvorokrilna 26','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrilna 26, rok 27','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrilna, 26','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrilna broj 26 a danas.','Ulica Čvorokrilna 26'],
    ['Ulica Velikih Zvezdocica broj 26','Zvezdočica 26'],
    ['Ulica Velikih Zvezdocica 26','Zvezdočica 26'],
    ['Ulica Cvorokrilna broj broj 26','Ulica Čvorokrilna broj broj 26'],
    ['Moj broj 26','Moj 26'],
    ['Stan broj 26','Stan 26'],
    ['Ulaz broj 26','Ulaz 26'],
    ['Sifra za ulaz broj 26','Šifra za ulaz 26'],
    ['Pristupni kod broj 26','Pristupni kod 26'],
    ['Ulica Cvorokrilna pristupni kod broj 26','Ulica Čvorokrilna pristupni kod 26'],
    ['Ulica Cvorokrilna broj 26 A, ulaz sa strane','Ulica Čvorokrilna 26'],
    ['Ulica Cvorokrilna\n26','Ulica Čvorokrilna 26'],
  ]) assert.equal(find(source,name),undefined)
  for(const n of ['126','260','26а','26A','26-29','26/2','26 ⁄ 2','26.2','26:30','26,20','26 A.','26 000','26_B','26-27b'])
    assert.equal(find('Ulica Cvorokrilna '+n,'Ulica Čvorokrilna 26'),undefined,n)
})

test('the extra binding is limited to this single approved, same-town change',()=>{
  const [text,name]=pairs[1]
  const deny:Partial<InterviewInput>[]=[
    {role:'WORKER'},{locationAllowed:false},{market:'HR'},{requestId:undefined},{confirmedPlaces:0},{confirmedPlaces:2},
    {facts:undefined},{facts:{...original,locations:['Grad Izmaštani']}},{confirmedLocalities:['Grad Izmaštani']},
    {facts:{...original,partialRoute:[city,null]}},{focus:{field:'places',placeIndex:1}},
  ]
  for (const patch of deny) assert.equal(find(text,name,patch),undefined)
  for (const patch of [{locationChange:undefined},{locations:[city,city]},{locations:[]},
    {locationChange:{turnId:'edit',stops:[2]}},{locationChange:{turnId:'old',stops:[1]}},
    {locationChange:{turnId:'edit',stops:[1,2]}}]) assert.equal(find(text,name,{},{...active(),...patch}),undefined)
  assert.equal(find(text,name,{},active(),true),undefined)
  assert.equal(find('Ipak druga.',name,{history:[{role:'user',text}]}),undefined)
  const pending:InterviewFacts={services:[]}
  assert.equal(find(text,name,{},pending),undefined)
  assert.ok(!pending.pendingStreet)
  assert.equal(find(text,name,{facts:undefined,confirmedPlaces:0},original),undefined)
  assert.equal(find(text,name,{facts:{...original,pendingStreet:{stop:1,start:0,size:5,length:5,expiresAt:1}},confirmedPlaces:0},original),undefined)
  assert.equal(find(text,name,{facts:{...original,mapRequest:{turnId:'stale',queries:['Probni unos']}},confirmedPlaces:0},original),undefined)
  assert.equal(find(text,name,{confirmedPlaces:0,confirmedLocalities:['Drugi Grad']},original),undefined)
})

test('an unbound change remains a failed turn before any provider invocation',async()=>{
  const facts=await confirmed()
  for(const text of ['Ulica Cvorokrilna broj 27','Ulica Cvorokrilna broj 26a','Ulica Cvorokrilna broj 26/2']){
    const sent:string[]=[]
    await assert.rejects(edit(facts,text,'Ulica Čvorokrilna 26',sent),{reason:'UNBOUND_LOOKUP'})
    assert.deepEqual(sent,[])
  }
})
