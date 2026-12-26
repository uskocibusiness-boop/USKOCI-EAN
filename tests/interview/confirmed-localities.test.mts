import test from 'node:test'
import assert from 'node:assert/strict'
import { runInterview, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { newMapRequest } from '../../supabase/functions/_shared/interview/map-request.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { base, envelope, task, respond, contextOf } from './dialogue.mts'
import { reviewStep } from '../../src/interview/draft-summary.ts'
import { checkedDecision } from './schema.mts'

async function move():Promise<InterviewInput> {
  const {facts}=await respond({...task,places:['Novi Sad','Novi Sad']})
  return {...base,requestId:'relocate',confirmedPlaces:2,locationAllowed:true,
    confirmedLocalities:['Kikinda','Beograd'],text:'Neka mi pošalju ponude.',facts}
}

test('a moved pin supplies its registry town, never a new route on price correction or a repeated PICK',async()=>{
  const input=await move()
  for (const reply of ['Pregledajte izmenu.',{action:'PICK',next:'READY',question:'Pogledajte izmenu.',
    stops:[{city:'Кикинда'},{city:'Beograd'}]}]) {
    const result=await runInterview(input,async r=>{
      const c=contextOf(r)
      assert.deepEqual(c.known.places,['Kikinda','Beograd'])
      assert.equal(c.mapState,'CONFIRMED')
      assert.doesNotMatch(JSON.stringify(c),/Novi Sad|confirmedLocalities|privateLabel|resolutionId/)
      return envelope(checkedDecision(r.generationConfig.responseJsonSchema,{
        intent:'REQUEST',status:'READY',reply,payment:{mode:'OFFERS'},
      }))
    })
    assert.deepEqual(result.facts.locations,['Novi Sad','Novi Sad'])
    assert.equal(result.facts.locationChange,undefined)
    assert.equal(result.facts.mapRequest,undefined)
    assert.equal(result.facts.priceMode,'OFFERS')
    assert.ok(!('confirmedLocalities' in result.facts))
  }
  const old=contextOf(modelRequest({...input,confirmedLocalities:undefined}).request)
  assert.deepEqual(old.known.places,['Novi Sad','Novi Sad'])
})

test('an unchanged neighbour keeps its pin when correcting a moved stop, then amending only its new number',async()=>{
  const input=await move()
  const street='Ulica Zamišljena'
  const calls:string[]=[]
  async function shift(prior:InterviewInput,phrase:string) {
    return runInterview(prior,async r=>{
      const c=contextOf(r)
      assert.deepEqual(c.known.places,['Kikinda','Beograd'])
      return envelope(checkedDecision(r.generationConfig.responseJsonSchema,{
        intent:'REQUEST',status:'READY',payment:{mode:'OFFERS'},
        reply:{action:'SEARCH',next:'READY',changedStops:[2],
          stops:[{city:'Kikinda',lookup:null},{city:'Beograd',lookup:{phrase,...(phrase==='86'?{extend:true}:{})}}]},
      }))
    },undefined,async q=>{
      calls.push(q)
      return {city:'Beograd',area:null,placeId:'gn:792680',latitude:44.8,longitude:20.46,
        resolutionId:'new',privateLabel:'Tajna oznaka'}
    },()=>assert.fail('no extra interview'),undefined,async outcome=>{
      assert.equal(outcome.result,'found')
      return 'Proverite novu oznaku.'
    })
  }
  const first=await shift({...input,text:'Samo drugu menjam na '+street+' 76.'},street+' 76')
  assert.deepEqual(first.facts.locations,['Novi Sad','Beograd'])
  assert.deepEqual(first.facts.locationChange?.stops,[2])
  assert.equal(first.facts.mapRequest?.queries[0],null)
  const next=await shift({...input,text:'Ipak broj 86.',requestId:'correct',confirmedPlaces:0,
    confirmedLocalities:['Kikinda',null],facts:{...first.facts,
      mapRequest:{...first.facts.mapRequest!,expiresAt:Date.parse(base.now)+60_000}}},'86')
  assert.deepEqual(next.facts.locations,first.facts.locations)
  assert.deepEqual(next.facts.locationChange?.stops,[2])
  assert.equal(next.facts.mapRequest?.queries[0],null)
  assert.deepEqual(calls.map(q=>q.toLowerCase()),[street.toLowerCase()+' 76, beograd',street.toLowerCase()+' 86, beograd'])
  // A registry town alone never authorizes extracting an old street.
  assert.equal(newMapRequest({...input,text:'Ipak broj 86.'},input.facts!,[{stop:2,phrase:'86'}]),undefined)
})

test('an unknown stop never inherits a withdrawn pin while resolving the neighbouring town',async()=>{
  const input=await move()
  const start=await runInterview({...input,text:'Još ne znam tačan grad za drugu stanicu.'},async r=>
    envelope(checkedDecision(r.generationConfig.responseJsonSchema,{
      status:'ASK',intent:'REQUEST',reply:{action:'DETAIL',next:'READY',changedStops:[2],
        question:'U kom je gradu drugo mesto?',stops:[{city:'Kikinda'},{city:null}]},
    })))
  const after={...input,requestId:'other',confirmedPlaces:0,confirmedLocalities:['Kikinda',null],
    facts:start.facts,text:'Druga je kod Centra u Beogradu.'}
  assert.deepEqual(contextOf(modelRequest(after).request).known.partialRoute,['Kikinda',null])
  const done=await runInterview(after,async r=>envelope(checkedDecision(r.generationConfig.responseJsonSchema,{
    status:'READY',intent:'REQUEST',reply:{action:'SEARCH',next:'READY',
      stops:[{city:'Kikinda',lookup:null},{city:'Beograd',lookup:{phrase:'Centra'}}]},
  })),undefined,async()=> 'several',undefined,undefined,async outcome=>{
    assert.equal(outcome.stop,2)
    return 'Koji deo grada je u pitanju?'
  })
  assert.deepEqual(done.facts.locations,['Novi Sad','Beograd'])
  assert.deepEqual(done.facts.locationChange?.stops,[2])
  assert.deepEqual(done.facts.mapRequest?.suggestions,[null,'several'])
  assert.equal(reviewStep({id:'trial',stage:done.status,role:'NEED',market:'RS',version:3,points:[],
    pointHints:[],baseProfileVersion:null,resultId:null,turns:[],updatedAt:'',mediaIds:[],
    missing:done.missing,facts:done.facts}),'points')
})

test('returning to the previous town must not silently accept the moved pin, even without a stop number',async()=>{
  const input=await move()
  for (const action of ['PICK','DETAIL','SEARCH']) {
    const result=await runInterview({...input,text:'Prvu tačku vraćamo u Novi Sad kod Sajma.'},async r=>
      envelope(checkedDecision(r.generationConfig.responseJsonSchema,{
        status:'READY',intent:'REQUEST',reply:{action,next:'READY',
          ...(action==='SEARCH'?{}:{question:'Potvrdite tačku na mapi.'}),
          stops:[{city:'Novi Sad',...(action==='SEARCH'?{lookup:{phrase:'Sajma'}}:{})},
            {city:'Beograd',...(action==='SEARCH'?{lookup:null}:{})}]},
      })),undefined,async()=>({city:'Novi Sad',area:null,placeId:'gn:3194360',
        latitude:45.26,longitude:19.83,resolutionId:'found',privateLabel:'Primer'}),
        undefined,undefined,async()=> 'Da li je ovo tačno mesto?')
    assert.deepEqual(result.facts.locations,input.facts?.locations)
    assert.deepEqual(result.facts.locationChange?.stops,[1],action)
    assert.equal(result.facts.locationChange?.turnId,input.requestId)
  }
})

test('a confirmed neighbour keeps its exact key across scripts only when unchanged',async()=>{
  const {facts}=await respond({...task,places:['Beograd','Beograd']})
  const input={...base,facts,requestId:'move',locationAllowed:true,mapAck:true,confirmedPlaces:2,
    text:'Samo odredište menjam na SPENS u Novom Sadu.'}
  const point={city:'Novi Sad',area:null,placeId:'gn:3194360',latitude:45.25,longitude:19.84,resolutionId:'new'}
  for (const [city,changedStops,keep] of [
    ['Београд',[2],true],['BEOGRAD',[2],true],['Београд',[1,2],false],['Zemun',[2],false],
  ] as const) {
    const calls:string[]=[]
    const result=await runInterview(input,async r=>{
      assert.deepEqual(contextOf(r).known.places,['Beograd','Beograd'])
      return envelope(checkedDecision(r.generationConfig.responseJsonSchema,{
        intent:'REQUEST',status:'READY',task:null,
        reply:{action:'SEARCH',next:'READY',changedStops,
          stops:[{city,lookup:null},{city:'Novi Sad',lookup:{phrase:'SPENS'}}]},
      }))
    },undefined,async q=>{calls.push(q);return point},undefined,undefined,async outcome=>{
      assert.equal(outcome.result,keep?'found':'clarify')
      assert.equal(outcome.stop,keep?2:1)
      return 'Proverite mesto.'
    })
    assert.deepEqual(calls,['SPENS, Novi Sad'])
    assert.deepEqual(result.facts.mapRequest?.queries,[null,calls[0]])
    assert.equal(result.facts.mapRequest?.suggestions?.[0],null)
    assert.equal(!!result.facts.awaitingAddress,!keep)
    assert.equal(result.missing.includes('address'),!keep)
    assert.equal(result.facts.locationChange?.stops.includes(1),!keep)
    if (keep) {
      assert.deepEqual(result.facts.locationChange?.stops,[2])
      assert.deepEqual(result.facts.locations,['Beograd','Novi Sad'])
    }
  }
})
