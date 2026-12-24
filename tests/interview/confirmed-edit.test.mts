import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { reviewStep } from '../../src/interview/draft-summary.ts'
import type { Draft } from '../../src/interview/models.ts'
import { base, envelope, ref, respond, task } from './dialogue.mts'

const point = {latitude:45,longitude:20,city:'Novi Sad',area:'Centar',
  privateLabel:'Primer',resolutionId:'r',placeId:'p'}
const outcomes = {ifOnMap:'Pogledajte novu tačku.',ifMissing:'Ima li bližeg mesta?',
  ifSeveral:'U kom delu grada?',ifUnavailable:'Možete li sami označiti mesto?'}
const nextTopic='READY'
const done = {intent:'REQUEST',status:'READY',missing:[],reply:'Pregledajte sve izmene.'}
const pick = {action:'PICK',stops:[{city:point.city}],next:nextTopic,question:done.reply}

test('a price-only change with an echoed ready map keeps confirmation, an explicit move does not', async()=>{
  const facts=(await respond(task)).facts
  const next={...base,requestId:'m2',facts,locationAllowed:true,confirmedPlaces:1,text:'Neka svi pošalju ponude.'}
  const answer={...done,payment:{mode:'OFFERS'},reply:pick}
  const edited=await runInterview(next,async()=>envelope(answer))
  assert.equal(edited.status,'READY')
  assert.deepEqual(edited.missing,[])
  assert.equal(edited.facts.priceMode,'OFFERS')
  assert.equal(edited.facts.price,undefined)
  assert.equal(edited.facts.locationChange,undefined)
  assert.deepEqual(edited.facts.locations,facts.locations)
  const manual=await runInterview({...next,text:'Želim sam da premestim tačku.'},async()=>
    envelope({...answer,reply:{...pick,question:'Označite željeno mesto.'},changedStops:[1]}))
  assert.deepEqual(manual.facts.locationChange?.stops,[1])
  // The model has the remaining facts (next READY). No usable point
  // exists for this version, so only the inline map can be offered.
  const draft:Draft={id:'trial',version:2,updatedAt:base.now,resultId:null,baseProfileVersion:null,
    stage:manual.status,role:'NEED',market:'RS',facts:manual.facts,pointHints:[],mediaIds:[],
    turns:[],points:[],missing:manual.missing}
  assert.equal(reviewStep(draft),'points')
})

test('one confirmed stop changes to the new landmark in the same town, without resending the old street',async()=>{
  const facts=(await respond(task)).facts
  const next={...base,requestId:'m3',facts,locationAllowed:true,confirmedPlaces:1,
    text:'Ipak mi treba kod SPENS-a u istom gradu.'}
  const answer={...done,changedStops:[1],reply:{action:'SEARCH',stops:[{city:point.city,lookup:null}],next:nextTopic}}
  const fixed={...answer,reply:{...answer.reply,stops:[{city:point.city,lookup:{phrase:'SPENS'}}]}}
  for (const correct of [false,true]) {
    const queries:string[]=[]
    let repairs=0
    const edited=await runInterview(next,async()=>envelope(correct?answer:fixed),undefined,async q=>{
      queries.push(q)
      return point
    },issue=>{
      repairs++
      assert.equal(issue.section,'mapStops')
      assert.equal(issue.reason,'MISSING_LOOKUP')
      return async()=>envelope(fixed)
    },undefined,async outcome=>{assert.equal(outcome.result,'found');return outcomes.ifOnMap})
    assert.equal(repairs,Number(correct))
    assert.deepEqual(queries,['SPENS, Novi Sad'])
    assert.equal(edited.reply,outcomes.ifOnMap)
    assert.equal(edited.facts.price?.minor,task.payment.minor)
    assert.deepEqual(edited.facts.locationChange?.stops,[1])
    assert.deepEqual(edited.facts.mapRequest?.suggestions,[point])
  }
})

test('a completed card separates the earlier private search from a new question without fabricated speech',async()=>{
  const facts=(await respond(task)).facts
  const search='Menjamo mesto, sala kod stare pijace.'
  const question='Da li smo ostavili ostale uslove?'
  const reply='Da, cena i termin su ostali isti.'
  const context={...base,facts,requestId:'next',text:question,confirmedPlaces:1,locationAllowed:true}
  for (const allowed of [true,false]) {
    const got=await runInterview({...context,locationAllowed:allowed,history:[
      {role:'user',text:search,sharedLocation:true},
      {role:'assistant',text:'',...(!allowed && {privateMap:true as const})},
    ]},async req=>{
      const turns=req.contents
      assert.deepEqual(turns.map(t=>t.role),allowed?['user','model','user']:['user'])
      if (allowed) assert.deepEqual(JSON.parse(turns[1].parts[0].text!),{mapAck:true})
      else assert.ok(!JSON.stringify(turns).includes('pijace'))
      assert.equal(JSON.parse(turns.at(-1)!.parts[0].text!).text,question)
      return envelope({intent:'TALK',status:'ASK',task:null,reply})
    },undefined,async()=>assert.fail('no new search'),()=>assert.fail('no correction'))
    assert.equal(got.reply,reply)
    assert.equal(got.facts.locationChange,undefined)
    assert.deepEqual(got.facts.locations,facts.locations)
    assert.deepEqual(got.facts.price,facts.price)
  }
})

test('choosing remote work drops the visit, handoff city stays with its service only',async()=>{
  const facts=(await respond(task)).facts
  const next={...base,requestId:'m4',facts,locationAllowed:true,confirmedPlaces:1,text:'Treba mi samo izrada na daljinu.'}
  const digital={...done,services:[{ref:ref('Grafički dizajn'),modes:['REMOTE']}]}
  const edited=await runInterview(next,async()=>envelope(digital))
  assert.equal(edited.status,'READY')
  assert.equal(edited.facts.locations,undefined)
  assert.equal(edited.facts.locationChange,undefined)
  const tailor={...done,services:[{ref:ref('Krojačke usluge'),path:[],modes:['REMOTE'],handoff:{ship:false,exchangeCity:point.city}}]}
  const visits:string[]=[]
  const handoff=await runInterview(next,async()=>envelope({...tailor,reply:pick}),undefined,
    async q=>{visits.push(q);return point},issue=>{
      assert.equal(issue.section,'remoteMap')
      return async()=>envelope({...tailor})
    })
  assert.deepEqual(visits,[])
  assert.equal(handoff.status,'READY')
  assert.equal(handoff.facts.locations,undefined)
  assert.equal(handoff.facts.services[0]?.handoff?.localExchange?.city,point.city)
})

test('a task owner may privately confirm the amended place only once the lookup is complete',async()=>{
  const facts=(await respond(task)).facts
  const next={...base,requestId:'m4',facts,locationAllowed:true,confirmedPlaces:1,
    text:'Ipak kod Gradske pijace. Želim ponude.'}
  const phrase='Gradska pijaca'
  const ifOnMap='Je li to kod Gradske pijace?'
  for(const [found,expected] of [[point,ifOnMap],['missing',outcomes.ifMissing],
    ['several',outcomes.ifSeveral],['unavailable',outcomes.ifUnavailable]] as const) {
    const calls:string[]=[]
    const result=await runInterview(next,async request=>{
      calls.push('model')
      const schema=request.generationConfig.responseJsonSchema as any
      assert.ok(!('confirmMove' in schema.properties.reply.anyOf[2].properties))
      return envelope({...done,changedStops:[1],payment:{mode:'OFFERS'},
        reply:{action:'SEARCH',next:nextTopic,stops:[{city:point.city,lookup:{phrase}}]}})
    },undefined,async q=>{calls.push(q);return found},()=>assert.fail('an approved name must not cause a correction'),
    undefined,async outcome=>{
      calls.push('answer')
      assert.equal(outcome.result,typeof found==='string'?found:'found')
      return expected
    })
    assert.deepEqual(calls,['model',phrase+', Novi Sad','answer'])
    assert.equal(result.reply,expected)
    assert.deepEqual(result.facts.mapRequest?.suggestions,[found])
    assert.equal(result.facts.priceMode,'OFFERS')
    assert.equal(result.facts.price,undefined)
    assert.equal('confirmMove' in result.facts,false)
  }
})

test('separate lookup response never replaces the main bill and never repeats the search',async()=>{
  const facts=(await respond(task)).facts
  const next={...base,requestId:'m5',facts,locationAllowed:true,confirmedPlaces:1,
    text:'Ipak kod Gradske pijace. Želim ponude.'}
  const sensitive='Je li to kod Gradske pijace, šifra ulaza 452?'
  const clean='Da li je oznaka na odgovarajućem mestu?'
  const phrase='Gradska pijaca'
  for (const reply of [clean,sensitive]) {
    const calls:string[]=[]
    const result=runInterview(next,async()=>{
      calls.push('model')
      return envelope({...done,changedStops:[1],payment:{mode:'OFFERS'},
        reply:{action:'SEARCH',next:nextTopic,stops:[{city:point.city,lookup:{phrase}}]}})
    },charge=>calls.push('charge:'+charge.totalTokenCount),async q=>{calls.push(q);return point},
    ()=>assert.fail('no second full interview'),undefined,async outcome=>{
      calls.push('question')
      assert.equal(outcome.result,'found')
      assert.doesNotMatch(JSON.stringify(outcome),/pijac|Novi Sad|ponude|history|inlineData/i)
      return reply
    })
    {
      const value=await result
      assert.equal(value.reply,reply)
      assert.ok(!JSON.stringify(value.facts).includes(sensitive))
      assert.equal(value.usage.totalTokenCount,7636)
      assert.equal(value.facts.priceMode,'OFFERS')
      assert.deepEqual(value.facts.mapRequest?.suggestions,[point])
    }
    assert.deepEqual(calls,['model','charge:7636','Gradska pijaca, Novi Sad','question'])
  }
})
