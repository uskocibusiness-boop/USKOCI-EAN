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
const afterMap={step:'READY'}
const done = {intent:'REQUEST',status:'READY',missing:[],reply:'Pregledajte sve izmene.'}
const pick = {action:'PICK',stops:[{city:point.city,lookup:null}],afterMap}

test('a price-only change with an echoed ready map keeps confirmation, an explicit move does not', async()=>{
  const facts=(await respond(task)).facts
  const next={...base,requestId:'m2',facts,locationAllowed:true,confirmedPlaces:1,text:'Neka svi pošalju ponude.'}
  const answer={...done,payment:{mode:'OFFERS'},map:pick}
  const edited=await runInterview(next,async()=>envelope(answer))
  assert.equal(edited.status,'READY')
  assert.deepEqual(edited.missing,[])
  assert.equal(edited.facts.priceMode,'OFFERS')
  assert.equal(edited.facts.price,undefined)
  assert.equal(edited.facts.locationChange,undefined)
  assert.deepEqual(edited.facts.locations,facts.locations)
  const manual=await runInterview({...next,text:'Želim sam da premestim tačku.'},async()=>
    envelope({...answer,reply:'Označite željeno mesto.',changedStops:[1]}))
  assert.deepEqual(manual.facts.locationChange?.stops,[1])
  // The model has the remaining facts (afterMap READY). No usable point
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
  const answer={...done,changedStops:[1],map:{...pick,action:'SEARCH'}}
  const fixed={...answer,map:{...answer.map,stops:[{city:point.city,lookup:{...outcomes,phrase:'SPENS'}}]}}
  for (const correct of [false,true]) {
    const queries:string[]=[]
    let repairs=0
    const edited=await runInterview(next,async()=>envelope(correct?answer:fixed),undefined,async q=>{
      queries.push(q)
      return point
    },issue=>{
      repairs++
      assert.equal(issue.section,'mapStops')
      return async()=>envelope(fixed)
    })
    assert.equal(repairs,Number(correct))
    assert.deepEqual(queries,['SPENS, Novi Sad'])
    assert.equal(edited.reply,outcomes.ifOnMap)
    assert.equal(edited.facts.price?.minor,task.payment.minor)
    assert.deepEqual(edited.facts.locationChange?.stops,[1])
    assert.deepEqual(edited.facts.mapRequest?.suggestions,[point])
  }
})

test('choosing remote work drops the visit, handoff city stays with its service only',async()=>{
  const facts=(await respond(task)).facts
  const next={...base,requestId:'m4',facts,locationAllowed:true,confirmedPlaces:1,text:'Treba mi samo izrada na daljinu.'}
  const digital={...done,services:[{ref:ref('Grafički dizajn'),modes:['REMOTE']}],map:null}
  const edited=await runInterview(next,async()=>envelope(digital))
  assert.equal(edited.status,'READY')
  assert.equal(edited.facts.locations,undefined)
  assert.equal(edited.facts.locationChange,undefined)
  const tailor={...done,services:[{ref:ref('Krojačke usluge'),path:[],modes:['REMOTE'],exchangeCity:point.city}]}
  const visits:string[]=[]
  const handoff=await runInterview(next,async()=>envelope({...tailor,map:pick}),undefined,
    async q=>{visits.push(q);return point},issue=>{
      assert.equal(issue.section,'remoteMap')
      return async()=>envelope({...tailor,map:null})
    })
  assert.deepEqual(visits,[])
  assert.equal(handoff.status,'READY')
  assert.equal(handoff.facts.locations,undefined)
  assert.equal(handoff.facts.services[0]?.handoff?.localExchange?.city,point.city)
})

test('a replacement has a private-name-free confirmation from the same generation, only after a resolved search',async()=>{
  const facts=(await respond(task)).facts
  const next={...base,requestId:'m4',facts,locationAllowed:true,confirmedPlaces:1,
    text:'Ipak kod Gradske pijace. Želim ponude.'}
  const phrase='Gradska pijaca'
  const sensitive='Je li to kod Gradske pijace?'
  const question='Da li odgovara novo mesto na mapi?'
  async function attempt(confirmMove:unknown, found:typeof point|'missing'|'several'|'unavailable',onMap=sensitive,
    expectedCorrections=0) {
    const calls:string[]=[]
    let corrections=0
    try {
      return await runInterview(next,async request=>{
        calls.push('model')
        const schema=request.generationConfig.responseJsonSchema as any
        assert.ok(schema.properties.map.anyOf[1].required.includes('confirmMove'))
        return envelope({...done,reply:sensitive,changedStops:[1],payment:{mode:'OFFERS'},
          map:{action:'SEARCH',afterMap,confirmMove,stops:[{city:point.city,
            lookup:{...outcomes,phrase,ifOnMap:onMap}}]}})
      },undefined,async q=>{calls.push(q);return found},feedback=>{
        corrections++
        assert.deepEqual(feedback,{issue:'PRIVATE_REPLY',section:'mapQuestion'})
        return undefined
      })
    } finally {
      assert.deepEqual(calls,['model',phrase+', Novi Sad'])
      assert.equal(corrections,expectedCorrections)
    }
  }
  const ok=await attempt(question,point)
  assert.equal(ok.reply,question)
  assert.deepEqual(ok.facts.mapRequest?.suggestions,[point])
  assert.equal(ok.facts.priceMode,'OFFERS')
  assert.equal(ok.facts.price,undefined)
  assert.equal('confirmMove' in ok.facts,false)
  assert.equal((await attempt(question,point,outcomes.ifOnMap)).reply,outcomes.ifOnMap)
  for(const [result,expected] of [['missing',outcomes.ifMissing],['several',outcomes.ifSeveral],
    ['unavailable',outcomes.ifUnavailable]] as const)
    assert.equal((await attempt(question,result)).reply,expected)
  for(const bad of [null,'',sensitive,'Pozovite me na 061 111 2233.',outcomes.ifSeveral,outcomes.ifUnavailable])
    await assert.rejects(attempt(bad,point,sensitive,1),{message:'PRIVATE_REPLY'})
})

test('only Gemini rephrases a rejected map question without a second search or a second draft',async()=>{
  const facts=(await respond(task)).facts
  const next={...base,requestId:'m5',facts,locationAllowed:true,confirmedPlaces:1,
    text:'Ipak kod Gradske pijace. Želim ponude.'}
  const sensitive='Je li to kod Gradske pijace?'
  const clean='Da li je oznaka na odgovarajućem mestu?'
  const phrase='Gradska pijaca'
  for (const reply of [clean,sensitive]) {
    const calls:string[]=[]
    const result=runInterview(next,async()=>{
      calls.push('model')
      return envelope({...done,reply:sensitive,changedStops:[1],payment:{mode:'OFFERS'},
        map:{action:'SEARCH',afterMap,confirmMove:sensitive,stops:[{city:point.city,
          lookup:{...outcomes,phrase,ifOnMap:sensitive}}]}})
    },charge=>calls.push('charge:'+charge.totalTokenCount),async q=>{calls.push(q);return point},
    (feedback,first)=>{
      assert.equal(first.totalTokenCount,7636)
      assert.deepEqual(feedback,{issue:'PRIVATE_REPLY',section:'mapQuestion'})
      return async request=>{
        calls.push('question')
        assert.doesNotMatch(JSON.stringify(request),/pijac|Novi Sad|ponude|history|inlineData/i)
        assert.equal(request.contents.length,1)
        return envelope({reply},'STOP',{promptTokenCount:125,candidatesTokenCount:25,totalTokenCount:150})
      }
    })
    if (reply===sensitive) await assert.rejects(result,/PRIVATE_REPLY/)
    else {
      const value=await result
      assert.equal(value.reply,clean)
      assert.equal(value.usage.totalTokenCount,150)
      assert.equal(value.facts.priceMode,'OFFERS')
      assert.deepEqual(value.facts.mapRequest?.suggestions,[point])
    }
    assert.deepEqual(calls,['model','charge:7636','Gradska pijaca, Novi Sad','question','charge:150'])
  }
})
