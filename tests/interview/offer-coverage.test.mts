import assert from 'node:assert/strict'
import test from 'node:test'
import {base,contextOf,envelope,ref,treeOf} from './dialogue.mts'
import {checkedDecision,previousAreaDecision} from './schema.mts'
import {runInterview,type InterviewFacts} from '../../supabase/functions/_shared/interview/index.ts'

const broad='Fizička pomoć', narrow='Pomoć pri nošenju stvari', lesson='Časovi engleskog jezika'
const site=(name:string,places?:string[],index?:number)=>({ref:ref(name),modes:['ON_SITE'],newLevels:[],capacity:'PRIVATE',
  ...(places && {places}),...(index!=null && {replaceIndex:index})})
const mixed={...site(lesson,['Srbija']),modes:['ON_SITE','REMOTE']}
const data={intent:'OFFER',services:[],bio:{action:'SKIP'},status:'READY',missing:[],reply:'Pogledajte profil.'}
const scope='Radim sve fizičke poslove u Novom Sadu, a engleski držim uživo širom Srbije i onlajn. Oboje privatno.'
async function turn(text:string,patch:Record<string,unknown>,facts?:InterviewFacts){
  let known:any, rows:any
  const result=await runInterview({...base,role:'WORKER',businessEnabled:true,text,facts},async req=>{
    known=contextOf(req).known
    rows=treeOf(req).rows
    const candidate={...data,...patch}
    const decide=facts?.services.some(row=>row.territoryIds) && 'places' in patch ? previousAreaDecision : checkedDecision
    return envelope(decide(req.generationConfig.responseJsonSchema,candidate))
  })
  return {facts:result.facts,known,rows,status:result.status}
}
const split=()=>turn(scope,{services:[site(broad,['Novi Sad']),mixed]})
test('a first area split may include a default for remaining trades and a specific exception',async()=>{
  const old=await turn('Privatno nudim fizičku pomoć u Novom Sadu.',
    {services:[site(broad)],places:['Novi Sad']})
  const next=await turn('Fizička pomoć i u Kikindi. Uz to privatno držim časove samo u Nišu.',
    {places:['Novi Sad','Kikinda'],services:[{...site(lesson,['Niš']),replaceIndex:null}]},old.facts)
  assert.deepEqual(next.facts.services.map(s=>s.areas),[['Novi Sad','Kikinda'],['Niš']])
  assert.deepEqual(next.facts.areas,['Novi Sad','Kikinda','Niš'])
  const both=[site(broad,['Novi Sad']),site(lesson,['Niš'])]
  const same=await turn('Fizička pomoć u Novom Sadu, a časovi u Nišu.',{services:both,places:['Niš','Novi Sad']})
  assert.deepEqual(same.facts.services.map(s=>s.areas),[['Novi Sad'],['Niš']])
  await assert.rejects(turn('Različita mesta.',{services:both,places:['Novi Sad','Kikinda']}),/INVALID_MODEL_RESPONSE/)
  await assert.rejects(turn('Neka ostane kako jeste.',{services:[site(lesson,['Niš'],1)],places:['Kikinda']},next.facts),
    /INVALID_MODEL_RESPONSE/)
})
test('the full catalogue allows a broad offer, a different trade and narrower coverage independently',async()=>{
  const a=await split()
  assert.ok(a.rows.some((r:string[])=>r[0]===ref(broad)))
  assert.ok(a.rows.some((r:string[])=>r[0]===ref(narrow)))
  assert.deepEqual(a.facts.services.map(s=>s.label),[broad,lesson])
  assert.deepEqual(a.facts.services.map(s=>s.areas),[['Novi Sad'],['Srbija']])
  assert.deepEqual(a.facts.areas,['Srbija'])
  const b=await turn('Samo promeni opis.',{bio:{action:'WRITE',text:'Radim sa početnicima.'}},a.facts)
  assert.deepEqual(b.known.services.map((s:any)=>s.places),[['Novi Sad'],['Srbija']])
  assert.equal(b.known.places,undefined)
  assert.deepEqual(b.facts.services,a.facts.services)
  assert.deepEqual((await turn('Za fizički posao sada i Subotica.',{services:[site(broad,['Novi Sad','Subotica'],0)]},b.facts))
    .facts.services.map(s=>s.areas),[['Novi Sad','Subotica'],['Srbija']])
})
test('one local edit preserves the untouched coverage, deleting the wide offer shrinks the union',async()=>{
  const old=await turn('Obe usluge u celoj Srbiji.',{services:[site(broad),site(lesson)],places:['Srbija']})
  const a=await turn('Samo fizičku pomoć ograniči na Novi Sad.',{services:[site(broad,['Novi Sad'],0)]},old.facts)
  assert.deepEqual(a.facts.services.map(s=>s.areas),[['Novi Sad'],['Srbija']])
  const b=await turn('Časove više ne držim.',{removeIndices:[1]},a.facts)
  assert.deepEqual(b.facts.areas,['Novi Sad'])
  assert.deepEqual(b.facts.services[0],a.facts.services[0])
})
test('removing the other local offer cannot make its sibling’s area apply to a new trade',async()=>{
  const a=await turn('Fizičku pomoć nudim samo u Novom Sadu, časove samo u Nišu.',{
    services:[site(broad,['Novi Sad']),site(lesson,['Niš'])]})
  const b=await turn('Prekidam sa časovima.',{removeIndices:[1]},a.facts)
  const change={services:[site('Krečenje zidova',undefined,0)]}
  const text='Umesto fizičke pomoći privatno krečim.'
  const together={...change,removeIndices:[1]}
  await assert.rejects(turn('Prekidam sa časovima. '+text,together,a.facts),/INCOMPLETE_FIELDS/)
  await assert.rejects(turn(text,change,b.facts),/INCOMPLETE_FIELDS/)
  const ask={status:'ASK',missing:['places'],reply:'Gde krečite?'}
  const later=await turn(text,{...change,...ask},b.facts)
  const now=await turn('Prekidam sa časovima. '+text,{...together,...ask},a.facts)
  assert.deepEqual(later.known.services[0].places,['Novi Sad'])
  assert.equal(later.known.places,undefined)
  assert.deepEqual(later.facts,now.facts)
  assert.equal(later.facts.territoryIds,undefined)
  const done=await turn('U Kikindi.',{services:[{replaceIndex:0,places:['Kikinda']}]},later.facts)
  assert.deepEqual(done.facts.areas,['Kikinda'])
})
test('only an explicit common area covers teaching when it moves from online to local',async()=>{
  const a=await turn('Fizička pomoć samo u Novom Sadu. Engleski samo na daljinu.',{
    services:[site(broad,['Novi Sad']),{...site(lesson),modes:['REMOTE']}]})
  const text='Engleski od sada i uživo, kao privatno lice.'
  const patch={services:[{replaceIndex:1,modes:['REMOTE','ON_SITE'],capacity:'PRIVATE'}]}
  await assert.rejects(turn(text,patch,a.facts),/INCOMPLETE_FIELDS/)
  const b=await turn(text,{...patch,status:'ASK',missing:['places'],reply:'Gde držite časove?'},a.facts)
  assert.deepEqual(b.facts.services.map(s=>s.areas),[['Novi Sad'],undefined])
  const c=await turn('I časovi su u Novom Sadu.',{services:[{replaceIndex:1,places:['Novi Sad']}]},b.facts)
  assert.deepEqual(c.facts.services.map(s=>s.areas),[['Novi Sad'],['Novi Sad']])
  assert.deepEqual(c.facts.areas,['Novi Sad'])
  const common=await turn('Sve usluge uživo pružam u Novom Sadu.',{replaceAllPlaces:['Novi Sad']},a.facts)
  const d=await turn(text,patch,common.facts)
  assert.deepEqual(d.known.places,['Novi Sad'])
  assert.deepEqual(d.facts.areas,['Novi Sad'])
  assert.ok(d.facts.services.every(s=>!s.territoryIds && !s.areas))
})
test('an explicit shared change resets different areas, a mere repeat or empty list cannot',async()=>{
  const a=await split()
  const b=await turn('Fizičku pomoć i dalje radim.',{services:[site(broad,[],0)]},a.facts)
  assert.deepEqual(b.facts.services,a.facts.services)
  const c=await turn('Od sada sve radim samo u Subotici.',{replaceAllPlaces:['Subotica']},a.facts)
  assert.deepEqual(c.facts.areas,['Subotica'])
  assert.ok(c.facts.services.every(s=>!s.territoryIds && !s.areas))
})
test('changing the breadth of a local job preserves territory, not the earlier narrower trade',async()=>{
  const before=await turn('Nudim nošenje i časove.',{services:[site(narrow,['Novi Sad']),mixed]})
  const a=await turn('Ne samo nošenje, radim sve fizičke poslove u istom gradu.',
    {services:[site(broad,undefined,0)]},before.facts)
  assert.deepEqual(a.facts.services.map(s=>s.label),[broad,lesson])
  assert.deepEqual(a.facts.services.map(s=>s.areas),[['Novi Sad'],['Srbija']])
})

test('multiple cities for each named offer and online-only teaching stay independent across edits',async()=>{
  const a=await turn('Fizičku pomoć u Novom Sadu i Kikindi, dostave u Somboru, časovi samo na daljinu.',
    {services:[site(broad,['Novi Sad','Kikinda']),site('Dostava paketa i dokumenata',['Sombor']),
      {...site(lesson),modes:['REMOTE']}]})
  assert.deepEqual(a.facts.services.map(s=>s.areas),[['Novi Sad','Kikinda'],['Sombor'],undefined])
  assert.equal(a.facts.services[2]?.territoryIds,undefined)
  const b=await turn('Sve terenske usluge radim širom Srbije.',{replaceAllPlaces:['Cela Srbija']},a.facts)
  assert.deepEqual(b.facts.areas,['Srbija'])
  assert.ok(b.facts.services.every(s=>!s.territoryIds && !s.areas))
  assert.deepEqual(b.facts.services[2]?.modes,['REMOTE'])
})

test('a new offer in a split profile does not inherit the union, and a contradictory shared update cannot erase it',async()=>{
  const a=await split()
  const incomplete={services:[{...site('Dostava paketa i dokumenata'),replaceIndex:null}]}
  await assert.rejects(turn('Radim i dostavu.',incomplete,a.facts),/INCOMPLETE_FIELDS/)
  const partial=await turn('Radim i dostavu.',{...incomplete,status:'ASK',missing:['places'],
    reply:'U kojim mestima dostavljate?'},a.facts)
  assert.deepEqual(partial.facts.services.slice(0,2),a.facts.services)
  assert.equal(partial.facts.areas,undefined)
  assert.equal(partial.facts.services[2]?.territoryIds,undefined)
  const b=await turn('Samo u Kikindi.',{services:[site('Dostava paketa i dokumenata',['Kikinda'],2)]},partial.facts)
  assert.deepEqual(b.facts.services.map(s=>s.areas),[['Novi Sad'],['Srbija'],['Kikinda']])
  await assert.rejects(turn('Ostavi kako jeste.',{places:['Srbija']},a.facts),/INVALID_MODEL_RESPONSE/)
  assert.deepEqual(a.facts.services[0]?.areas,['Novi Sad'])
})

test('a profile draft can suggest an optional professional summary without claiming it was saved',async()=>{
  const suggestion='Pomažem pri različitim fizičkim poslovima i držim časove engleskog jezika.'
  const a=await turn(scope,{services:[site(broad,['Novi Sad']),mixed],bio:{action:'SUGGEST',text:suggestion},
    reply:'Da li Vam odgovara ovaj opis ili želite da ga sami napišete?'})
  assert.equal(a.status,'ASK')
  assert.equal(a.facts.bioSuggestion,suggestion)
  assert.equal(a.facts.bio,undefined)
  const b=await turn('Ostavi profil bez opisa.',{},a.facts)
  assert.equal(b.status,'READY')
  assert.equal(b.facts.bioSuggestion,undefined)
  assert.equal(b.facts.bio,undefined)
  assert.deepEqual(b.facts.services,a.facts.services)
})

test('a failed attempt to replace all locations cannot convert their union into shared coverage',async()=>{
  const a=await split()
  const b=await turn('Od sada sve u mom kraju.',{status:'ASK',missing:['places'],
    replaceAllPlaces:['Nepoznat kraj'],reply:'Na koje mesto mislite?'},a.facts)
  assert.deepEqual(b.facts.services,a.facts.services)
  const c=await turn('Ne menjaj mesta. Opiši me.',{},b.facts)
  assert.deepEqual(c.facts.services.map(s=>s.areas),[['Novi Sad'],['Srbija']])
})

test('a concurrent narrower service ID preserves its location when editing the declaration',async()=>{
  const original={...base.catalog!,nodes:base.catalog!.nodes.filter(s=>s.label!==narrow)}
  const proposal={...site('Selidbe, prevoz i fizička pomoć',['Novi Sad']),newLevels:[narrow]}
  const first=await runInterview({...base,role:'WORKER',catalog:original,
    text:'Nudim nošenje u Novom Sadu i časove engleskog širom Srbije, privatno.'},async req=>{
    const answer={...data,services:[proposal,site(lesson,['Srbija'])]}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,answer))
  })
  assert.equal(first.facts.services[0]?.id,null)
  const changed=await turn('Nošenje ipak radim kao trgovac.',{
    services:[{...site(narrow,undefined,0),capacity:'BUSINESS'}]},first.facts)
  assert.equal(changed.facts.services[0]?.id,base.catalog!.nodes.find(n=>n.label===narrow)?.id)
  assert.equal(changed.facts.services[0]?.capacity,'BUSINESS')
  assert.deepEqual(changed.facts.services[0]?.territoryIds,['gn:3194360'])
  assert.deepEqual(changed.facts.services.map(s=>s.areas),[['Novi Sad'],['Srbija']])
})

test('a site scope stays with the mode when sibling declarations swap or overlap',async()=>{
  const first=await turn('Fizička pomoć po Srbiji, časovi u Novom Sadu i na daljinu.',{
    services:[site(broad,['Srbija']),site(lesson,['Novi Sad']),{...site(lesson),modes:['REMOTE']}]})
  for (const capacity of [null,'PRIVATE']) {
    const online={...site(lesson,undefined,1),modes:['REMOTE'],capacity}
    const visit={...site(lesson,undefined,2),capacity}
    const swapped=await turn('Prvo onlajn, zatim časovi uživo.',{services:[online,visit]},first.facts)
    assert.deepEqual(swapped.facts.services.map(s=>s.areas),[['Srbija'],undefined,['Novi Sad']])
    const combined=await turn('Nastavljam i uživo i na daljinu.',{
      services:[{...visit,modes:['REMOTE','ON_SITE']}]},first.facts)
    assert.deepEqual(combined.facts.services,first.facts.services)
    const updated=await turn('Sad časove držim uživo samo u Nišu.',{
      services:[online,{...visit,places:['Niš']}]},first.facts)
    assert.deepEqual(updated.facts.services.map(s=>s.areas),[['Srbija'],undefined,['Niš']])
  }
  const reset=await turn('Ukloni prethodnu ponudu uživo, uvodim nove časove na terenu.',{
    status:'ASK',missing:['places'],removeIndices:[1],services:[site(lesson,undefined,2)],
    reply:'Gde držite nove časove?'},first.facts)
  assert.equal(reset.facts.territoryIds,undefined)
  assert.equal(reset.facts.services[1]?.territoryIds,undefined)
})

test('only clarification may keep the known part of a single offer, never the whole profile area',async()=>{
  const first=await split()
  const service=site(broad,['Leskovac','Južna Srbija'],0)
  const ask={status:'ASK',missing:['places'],reply:'Gde još radite na jugu Srbije?'}
  const partial=await turn('Fizička pomoć u Leskovcu i na jugu Srbije.',{...ask,services:[service]},first.facts)
  assert.deepEqual(partial.facts.services.map(s=>s.areas),[['Leskovac'],['Srbija']])
  assert.deepEqual(partial.facts.services[1],first.facts.services[1])
  await assert.rejects(turn('Radim i na jugu.',{services:[service]},first.facts),/INVALID_COVERAGE/)
  await assert.rejects(turn('Radim i na jugu.',{...ask,missing:['capacity'],services:[service]},first.facts),/INVALID_COVERAGE/)
  const shared=await turn('Pomažem po celoj Srbiji.',{services:[site(broad)],places:['Srbija']})
  await assert.rejects(turn('Berem voće samo u svom kraju.',{
    ...ask,services:[{...site('Berba voća',['Nepoznat kraj']),replaceIndex:null}]},shared.facts),/INVALID_COVERAGE/)
})

test('a different occupation cannot silently inherit the replaced service’s personal territory',async()=>{
  const before=await split()
  const service=site('Krečenje zidova',undefined,0)
  const text='Neću više nuditi fizičke poslove. Umesto toga privatno krečim.'
  const asking=await turn(text,{status:'ASK',missing:['places'],services:[service],
    reply:'U kojim mestima krečite?'},before.facts)
  assert.equal(asking.facts.services[0]?.areas,undefined)
  assert.equal(asking.facts.territoryIds,undefined)
  assert.deepEqual(asking.facts.services[1],before.facts.services[1])
  await assert.rejects(turn(text,{services:[service]},before.facts),/INCOMPLETE_FIELDS/)
  const next=await turn('U Kikindi.',{services:[{replaceIndex:0,places:['Kikinda']}]},asking.facts)
  assert.deepEqual(next.facts.services.map(s=>s.areas),[['Kikinda'],['Srbija']])
})
