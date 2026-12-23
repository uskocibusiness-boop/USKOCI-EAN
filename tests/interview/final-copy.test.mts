import {test} from 'node:test'
import assert from 'node:assert/strict'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {assertSchema} from './schema.mts'
import {base,contextOf,envelope,ref,respond,task} from './dialogue.mts'

const reply='Da li donosite boju ili treba da je obezbedi osoba koja dolazi?'
const scope='Hodnik, 12 m². Plafon se ne radi.'
const answer={intent:'REQUEST',status:'ASK',reply}
const ready={intent:'REQUEST',status:'READY',reply:'Pogledajte pripremljeni zadatak.'}
const service={ref:ref('Krečenje zidova'),path:[],modes:['ON_SITE']}
const description='Potrebno mi je krečenje hodnika od 12 m², bez plafona. Boju sam već nabavila.'
async function send(input:InterviewInput,decision:object,knownScope?:string) {
  let count=0
  const turn=await runInterview(input, async req=>{
    count++
    assert.equal(contextOf(req).known.scope,knownScope)
    assertSchema(req.generationConfig.responseJsonSchema,decision)
    return envelope(decision)
  })
  assert.equal(count,1)
  return turn
}
test('a private work note survives a detour and a missing prior image, and is retired when writing the final copy',async()=>{
  const start=await send({...base,text:'Ovako izgleda hodnik. Ima 12 kvadrata, samo zidovi.',chatImageCount:1},
    {...answer,task:{scope,services:[service]},missing:['details']})
  assert.equal(start.facts.title,undefined)
  assert.equal(start.facts.description,undefined)
  assert.equal(start.facts.scope,scope)
  const aside=await send({...base,text:'Mogu li dodati slike kasnije?',facts:start.facts},
    {...answer,intent:'TALK',reply:'Fotografije možete da dodate na pregledu.',task:null},scope)
  assert.equal(aside.facts.scope,scope)
  assert.deepEqual(aside.facts.services,start.facts.services)
  const changed=scope+' Boja nabavljena.'
  const update=await send({...base,text:'Imam boju. Platila bih 6.000 ukupno. Ko nabavlja alat?',facts:aside.facts},
    {...answer,reply:'To birate Vi. Da li želite da osoba donese alat?',task:{scope:changed,payment:task.payment}},scope)
  assert.equal(update.facts.price?.minor,600000)
  assert.equal(update.facts.scope,changed)
  const finish=await send({...base,facts:{...update.facts,locations:['Novi Sad']},text:'Alat imam. Jedna osoba, svejedno kad.'},
    {...ready,task:{people:1,title:task.title,description:[description,'Imam i alat.'],time:{kind:'FLEXIBLE'}}},changed)
  assert.equal(finish.status,'READY')
  assert.ok(!Object.hasOwn(finish.facts,'scope'))
  assert.equal(finish.facts.description,description+' Imam i alat.')
  const edit=await send({...base,text:'Ipak 7.000.',facts:finish.facts},
    {...ready,task:{payment:{mode:'MY_PRICE',currency:'RSD',minor:700000}}})
  assert.equal(edit.facts.price?.minor,700000)
  assert.equal(edit.facts.description,finish.facts.description)
})
test('a changed scope must be resolved in the copy before either path to review',async()=>{
  const before=(await respond(task)).facts
  const facts=(await send({...base,facts:before}, {...answer,task:{scope}})).facts
  assert.equal(facts.description,before.description)
  const revert=await send({...base,facts,text:'Odustajem od dopuna, ostaje prethodno.'},
    {...ready,task:null,clear:['scope']},scope)
  assert.equal(revert.facts.scope,undefined)
  assert.equal(revert.facts.description,before.description)
  await assert.rejects(send({...base,facts},{...ready,task:null},scope),{section:'details',absent:['description']})
  const input={...base,text:'U Novom Sadu kod SPENS-a.',facts,requestId:'new',locationAllowed:true,confirmedPlaces:1}
  const map={action:'SEARCH',stops:[{city:'Novi Sad',lookup:{phrase:'SPENS'}}],next:'READY',changedStops:[1]}
  // A mapped change must keep the amendment, but cannot open the stale
  // preview. A confirmed map can now finish the copy in this conversation.
  const pending=await runInterview(input,async()=>envelope({...answer,reply:map,task:null}),undefined,
    async()=>({resolutionId:'proof',placeId:'place',city:'Novi Sad',area:null,latitude:45,longitude:20}),
    undefined,undefined,async()=> 'Da li je to mesto?')
  assert.equal(pending.status,'ASK')
  assert.equal(pending.facts.scope,scope)
  assert.equal(pending.facts.description,before.description)
  assert.deepEqual(pending.facts.mapNext,{turnId:'new',topic:'details'})
  const done=await runInterview(input,async()=>envelope({...answer,reply:map,task:{description}}),undefined,
    async()=>({resolutionId:'proof',placeId:'place',city:'Novi Sad',area:null,latitude:45,longitude:20}),
    undefined,undefined,async()=> 'Da li je to mesto?')
  assert.equal(done.status,'READY')
  assert.equal(done.facts.scope,undefined)
  assert.equal(done.facts.description,description)
})
test('echoing old public copy cannot erase an amendment, but an explicit edit works during ASK',async()=>{
  const before=(await respond(task)).facts
  const note='U cenu treba uključiti skidanje tapeta.'
  const first=await send({...base,facts:before,text:'Treba i skinuti tapete. Da li moram da navedem površinu?'},
    {...answer,task:{scope:note,description:[before.description]}})
  assert.equal(first.facts.scope,note)
  assert.equal(first.facts.description,before.description)
  const pending={...base,facts:first.facts}
  await assert.rejects(send(pending,{...ready,task:{description:[' '+before.description+' ']}},note),
    {section:'details',absent:['description']})
  const title='Krečenje i skidanje tapeta'
  const heading=await send({...pending,text:'Zasad samo promeni naslov.'},{...answer,task:{title}},note)
  assert.equal(heading.facts.title,title)
  assert.equal(heading.facts.scope,note)
  const description=before.description+' '+note
  const copy=await send({...base,text:'Dodaj i tu rečenicu u opis.',facts:heading.facts},
    {...answer,task:{description:[description]}},note)
  assert.equal(copy.facts.title,title)
  assert.equal(copy.facts.description,description)
  assert.equal(copy.facts.scope,undefined)
  const finish=await send({...base,text:'U redu.',facts:copy.facts},{...ready,task:null})
  assert.equal(finish.status,'READY')
})

test('changing service allows new public copy or consciously retaining a still accurate title',async()=>{
  const starting={...task,title:'Privatan čas',description:'Treba mi čas engleskog na daljinu.',
    services:[{ref:ref('Časovi engleskog jezika'),path:[],modes:['REMOTE']}],places:[]}
  const before=(await respond(starting)).facts
  const services=[{ref:ref('Časovi italijanskog jezika'),path:[],modes:['REMOTE']}]
  const description='Treba mi čas italijanskog na daljinu.'
  const changed=await send({...base,facts:before,text:'Ipak italijanski. Da li mogu posle da izmenim cenu?'},
    {...ready,reply:'Da, pre objave možete promeniti cenu.',task:{services,description:[description]}})
  assert.equal(changed.facts.services[0]?.label,'Časovi italijanskog jezika')
  assert.equal(changed.facts.description,description)
  assert.equal(changed.facts.title,starting.title)
  assert.deepEqual(changed.facts.price,before.price)
})

test('notes cannot carry contact data, private landmarks or edits to the other role',async()=>{
  const input={...base,text:'U Novom Sadu kod SPENS-a.',requestId:'one',locationAllowed:true}
  const map={action:'SEARCH',stops:[{city:'Novi Sad',lookup:{phrase:'SPENS'}}],next:'details'}
  await assert.rejects(send(input,{...answer,reply:map,task:{scope:'SPENS',services:[service]}}),{section:'privateDescription'})
  await assert.rejects(send(base,{...answer,task:{scope:'Javite se na test@example.com'}}),{section:'privateDescription'})
  await assert.rejects(runInterview({...base,role:'WORKER'},async()=>envelope({...answer,intent:'OFFER',profile:{services:[],scope}})))
})
test('a simple conversation has no mandatory field placeholders or service change in either role',async()=>{
  for(const role of ['NEED','WORKER'] as const) {
    const changes=role==='NEED'?{task:null}:{profile:null}
    const response=await send({...base,role,text:'Ćao.'},{intent:'TALK',status:'ASK',reply:'Dobar dan!',...changes})
    assert.deepEqual(response.facts,{services:[],intent:'TALK'})
    assert.equal(response.reply,'Dobar dan!')
  }
})
