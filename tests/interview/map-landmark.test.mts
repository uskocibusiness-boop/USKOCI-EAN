import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewInput, type MapSuggestion } from '../../supabase/functions/_shared/interview/index.ts'
import { copiesLookupName, newMapRequest } from '../../supabase/functions/_shared/interview/map-request.ts'
import { processGeo } from '../../supabase/functions/_shared/places/geo.ts'
import { GeoFault } from '../../supabase/functions/_shared/places/geo-provider.ts'
import { automaticStop } from '../../src/interview/point-flow.ts'
import type {Draft} from '../../src/interview/models.ts'
import { base, contextOf, envelope, ref } from './dialogue.mts'
import { assertSchema } from './schema.mts'

const city='Novi Sad'
const outcomes={ifOnMap:'Da li je pin na pravom mestu?',ifMissing:'Ima li još neki orijentir u blizini?',
  ifSeveral:'Kod kog ulaza se nalazimo?',ifUnavailable:'Možete li sami da označite mesto na mapi?'}
const afterMap={step:'ASK',topic:'time',question:'Kada počinje snimanje?'}
const reply='Možete li da precizirate mesto?'
const service={ref:ref('Snimanje video-materijala'),path:[],modes:['ON_SITE']}
const decision={intent:'REQUEST',status:'ASK',reply,missing:['time'],title:null,description:null,services:[service],
  time:null,duration:null,payment:null}
const input:InterviewInput={...base,requestId:'a',locationAllowed:true,text:'Kod Promenade u Novom Sadu.'}
const stop=(phrase:string,where:string|null=city)=>({city:where,lookup:{phrase,...outcomes}})
const lookup=(...stops:ReturnType<typeof stop>[])=>({action:'SEARCH',stops,afterMap})
const examples=[
  ['Kod Promenade u Novom Sadu.','Promenada'],
  ['Kod TC Promenada u Novom Sadu.','TC Promenada'],
  ['Код ТЦ-а Променада у Новом Саду.','TC Promenada'],
  ['Kod Tržnog centra Promenada u Novom Sadu.','Tržni centar Promenada'],
  ['Код тржног центра Променаде.','Tržni centar Promenada'],
  ['Tržni centar Promenada.','Тржни центар Променада'],
  ['Ispred Srpskog narodnog pozorišta.','Српско народно позориште'],
] as const

type Outcome='one'|'many'|'none'|'territory'|'offline'|'mall'|'city'|'otherCity'

// Only the provider response and account-bound proof RPC are synthetic.
// Keep the classification identical to the inline interview adapter.
function provider(outcome:Outcome) {
  const calls:string[]=[]
  const steps:string[]=[]
  const search=async (query:string):Promise<MapSuggestion>=>{
    const hit={lat:45.26,lon:19.82,display_name:'Primer objekta',class:'leisure',
      address:{city,country_code:'rs',leisure:'Primer objekta'}}
    try {
      const found=await processGeo({mode:'SEARCH',text:query,inline:true,confirm:true},async step=>{
        steps.push(step)
        if (step==='BEGIN') return {market:'RS',language:'sr-Latn'}
        if (outcome==='territory') throw new GeoFault('GEO_UNRESOLVED')
        return {resolutionId:'00000000-0000-4000-8000-000000000001',
          placeId:outcome==='otherCity'?'gn:792680':'gn:3194360'}
      },{enabled:'enabled',token:'fixture',transport:async url=>{
        calls.push(url.searchParams.get('q')!)
        if (outcome==='offline') throw Error('fixture offline')
        if (outcome==='city') return Response.json([{...hit,class:'place',type:'city',
          display_name:city+', Srbija',address:{city,country_code:'rs'}}])
        if (outcome==='otherCity') return Response.json([{...hit,lat:44.81,lon:20.46,
          address:{...hit.address,city:'Beograd'}}])
        if (outcome==='mall') return Response.json([{...hit,class:'shop',type:'mall',
          display_name:'Променада, Нови Сад, Србија',address:{city,country_code:'rs',shop:'Променада'}}])
        return Response.json(outcome==='none'?[]:outcome==='many'?[hit,{...hit,lat:45.29}]:[hit])
      }})
      if (!('candidates' in found)) return 'unavailable'
      if (found.candidates.length>1) return 'several'
      if (!found.verified) return 'missing'
      const {label:_,...proof}=found.verified
      return proof
    } catch (error) {
      if (error instanceof GeoFault) return error.code==='GEO_UNRESOLVED'?'missing':'unavailable'
      throw error
    }
  }
  return {search,calls,steps}
}

test('a confirmed search can open review when only the place was pending',async()=>{
  for (const topic of ['places','time']) {
    const p=provider('mall')
    const result=await runInterview(input,async req=>{
      const body={...decision,map:{...lookup(stop('Promenada')),afterMap:{step:'READY'}},
        title:'Snimanje video materijala',description:'Treba mi jedan kratak video proizvoda.',people:1,
        time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'},missing:[topic]}
      assertSchema(req.generationConfig.responseJsonSchema,body)
      return envelope(body)
    },undefined,p.search,()=>assert.fail('extra call'))
    assert.equal(result.status,topic==='places'?'READY':'ASK')
    assert.deepEqual(result.missing,topic==='places'?[]:['time'])
    assert.deepEqual(p.calls,['Promenada, '+city])
    assert.equal(result.reply,outcomes.ifOnMap)
  }
})

test('a landmark next to another object is one stop, never a city centre or a pin in another city',async()=>{
  for(const outcome of ['city','otherCity','mall'] as const) {
    const p=provider(outcome)
    const point=outcome==='mall'
    const result=await runInterview({...input,text:'Promenada kod pošte.',facts:{locations:[city],services:[]}},async req=>{
      const body={...decision,map:lookup(stop('Promenada'))}
      assertSchema(req.generationConfig.responseJsonSchema,body)
      return envelope(body)
    },undefined,p.search,()=>assert.fail('the original decision has a safe question for each outcome'))
    assert.deepEqual(p.calls,['Promenada, '+city])
    assert.deepEqual(p.steps,point?['BEGIN','RESOLVE']:['BEGIN'])
    assert.equal(result.reply,point?outcomes.ifOnMap:outcomes.ifMissing)
    assert.equal(automaticStop({facts:result.facts,missing:result.missing} as Draft,[null]),point?0:undefined)
    const {mapRequest,...publicFields}=result.facts
    const suggestion=mapRequest?.suggestions?.[0]
    assert.deepEqual(publicFields.locations,[city])
    assert.doesNotMatch(JSON.stringify(publicFields),/promenad|променад|pošt/iu)
    if (point) {
      assert.ok(suggestion && typeof suggestion==='object')
      assert.equal(suggestion.privateLabel,'Променада')
      assert.equal(suggestion.city,city)
      assert.equal(suggestion.area,null)
      assert.equal(suggestion.latitude,45.26)
      assert.ok(!('label' in suggestion))
    } else assert.equal(suggestion,'missing')
  }
})

test('a same-town DETAIL retires the sole unconfirmed result while price-only follow-ups keep it',async()=>{
  const p=provider('one')
  const a=await runInterview(input,async()=>envelope({...decision,map:lookup(stop('Promenada'))}),undefined,p.search)
  assert.ok(a.facts.mapRequest?.suggestions?.[0])
  for (const action of ['PICK','DETAIL'] as const) {
    const detail=action==='DETAIL'
    const next=await runInterview({...input,requestId:'b',facts:a.facts,
      text:detail?'Nije to mesto.':'Neka bude po dogovoru.'},async req=>{
      assert.equal(contextOf(req).mapState,'PROPOSED')
      const body={...decision,map:{action,stops:[{city,lookup:null}],afterMap}}
      assertSchema(req.generationConfig.responseJsonSchema,body)
      return envelope(body)
    },undefined,p.search)
    assert.equal(next.reply,reply)
    assert.deepEqual(next.facts.locations,[city])
    assert.deepEqual(next.facts.mapRequest,detail?undefined:a.facts.mapRequest)
    assert.deepEqual(next.facts.locationChange,detail?{turnId:'b',stops:[1]}:undefined)
    assert.equal(automaticStop({facts:next.facts,missing:next.missing} as Draft,[null]),detail?undefined:0)
  }
  assert.deepEqual(p.calls,['Promenada, '+city])
})

test('a rejected or city-only query cannot fall back to confirming an earlier hit or opening a town centre',async()=>{
  const p=provider('one')
  const a=await runInterview(input,async()=>envelope({...decision,map:lookup(stop('Promenada'))}),undefined,p.search)
  for (const facts of [a.facts,{services:[],locations:[city]}]) {
    for (const phrase of ['Novom Sadu','Нови Сад','Izmišljeni objekat']) {
      const next=await runInterview({...input,text:'U Novom Sadu je, to nije to.',requestId:'b',facts},async req=>{
        const body={...decision,map:lookup(stop(phrase))}
        assertSchema(req.generationConfig.responseJsonSchema,body)
        return envelope(body)
      },undefined,p.search)
      assert.equal(next.status,'ASK')
      assert.equal(next.reply,reply)
      assert.deepEqual(next.facts.locations,[city])
      assert.equal(next.facts.mapRequest,undefined)
      assert.ok(next.missing.includes('address'))
      assert.equal(automaticStop({facts:next.facts,missing:next.missing} as Draft,[null]),undefined)
    }
  }
  assert.deepEqual(p.calls,['Promenada, '+city])
})

test('a named place is authorized only as a complete phrase, in both scripts and both copy directions',()=>{
  const find=(text:string,phrase:string)=>newMapRequest({...input,text},{services:[],locations:[city]},
    [{stop:1,phrase}])?.queries[0]
  for (const [text,phrase] of examples) {
    assert.equal(find(text,phrase),phrase+', '+city,text)
    assert.ok(copiesLookupName(text,phrase,[city]),text)
  }
  for (const [text,phrase] of [
    ['Kod TC-a Promenada','TZ Promenada'],['Kod TC-ba Promenada','TC Promenada'],
    ['Код ТЦ-а Променада','TC Provenada'],['Код ТЦ Променада 19','TC Promenada 1'],
    ['Kod Tržnog starog centra Promenada','Tržni centar Promenada'],
    ['Kod Tržnog centra Promenada','Tržni centar Panorama'],
    ['Kod Tržnog centra Promenada','Tržni centar Promenada 19'],
    ['Kod Tržnog centra Promenada 19a','Tržni centar Promenada 19'],
  ] as const) assert.equal(find(text,phrase),undefined,text)
})

test('a known city distinguishes one verified hit, ambiguity, absence, failed verification and an outage',async()=>{
  for (const [text,phrase] of examples) for (const [outcome,expected,question] of [
    ['one','point',outcomes.ifOnMap],['many','several',outcomes.ifSeveral],['none','missing',outcomes.ifMissing],
    ['territory','missing',outcomes.ifMissing],['offline','unavailable',outcomes.ifUnavailable],
  ] as const) {
    const p=provider(outcome)
    let generations=0
    const result=await runInterview({...input,text,facts:{locations:[city],services:[]}},async req=>{
      generations++
      assert.deepEqual(contextOf(req).known.places,[city])
      const body={...decision,map:lookup(stop(phrase))}
      assertSchema(req.generationConfig.responseJsonSchema,body)
      return envelope(body)
    },undefined,p.search,()=>assert.fail('the corresponding Gemini question is already usable'))
    assert.equal(generations,1)
    assert.deepEqual(p.calls,[phrase+', '+city],text)
    assert.deepEqual(p.steps,outcome==='one'||outcome==='territory'?['BEGIN','RESOLVE']:['BEGIN'])
    assert.equal(result.reply,question)
    const suggestion=result.facts.mapRequest?.suggestions?.[0]
    if (expected==='point') assert.ok(suggestion && typeof suggestion==='object' && !('confirmed' in suggestion))
    else assert.equal(suggestion,expected)
    const next=automaticStop({facts:result.facts,missing:result.missing} as Draft,[null])
    assert.equal(next,expected==='missing'||expected==='several'?undefined:0)
  }
})

test('denied and undecided permission cannot expose a search, even for a matching public landmark',async()=>{
  for(const offerAddress of [true,false]){
    const p=provider('one')
    const result=await runInterview({...input,offerAddress,locationAllowed:false},async req=>{
      const schema=req.generationConfig.responseJsonSchema
      const ctx=contextOf(req)
      assert.equal(ctx.manualMap,!offerAddress)
      assert.equal(ctx.locationAllowed,false)
      assert.doesNotMatch(JSON.stringify(schema),/"lookup"|"SEARCH"/)
      const body={...decision,map:{action:'PICK',stops:[{city}],afterMap}}
      assertSchema(schema,body)
      return envelope(body)
    },undefined,p.search)
    assert.equal(result.facts.mapRequest,undefined)
    assert.deepEqual(result.facts.locations,[city])
    assert.deepEqual(p.steps,[])
  }
})

test('no-town fallback asks for the missing town, never for an entrance inferred before a search',async()=>{
  const phrase='TC Promenada'
  const initial=stop(phrase,null)
  const question=initial.lookup.ifMissing='U kom gradu je ovaj objekat?'
  const p=provider('one')
  const a=await runInterview({...input,text:'Ispred TC Promenada.'},async req=>{
    const body={...decision,map:lookup(initial),reply:'Mislite na TC Promenada?',missing:['places']}
    assertSchema(req.generationConfig.responseJsonSchema,body)
    return envelope(body)
  },undefined,p.search)
  assert.equal(a.reply,question)
  assert.deepEqual(p.calls,[])
  const b=await runInterview({...input,text:city,requestId:'b',facts:a.facts,history:[
    {role:'user',text:'Ispred TC Promenada.'},{role:'assistant',text:a.reply},
  ]},async req=>{
    assert.doesNotMatch(JSON.stringify(req.contents),/promenad/iu)
    const body={...decision,map:{action:'RESUME',city,...outcomes,afterMap}}
    assertSchema(req.generationConfig.responseJsonSchema,body)
    return envelope(body)
  },undefined,p.search)
  assert.equal(b.reply,outcomes.ifOnMap)
  assert.deepEqual(p.calls,['tc promenada, '+city])
})

test('only a contradiction between unambiguous registered cities can veto an automatic suggestion',async()=>{
  for (const [asked,returned,placeId,rejected] of [
    ['Novi Sad','Beograd','gn:792680',true],
    ['Београд','Нови Сад','gn:3194360',true],
    ['Novi Sad','Niš','gn:787657',true],
    ['Novi Sad','Нови Сад','gn:3194360',false],
    ['Novi Sad','Futog','gn:3194360',false],
    ['Futog','Novi Sad','gn:3194360',false],
    ['Grbavica','Novi Sad','gn:3194360',false],
    ['Beograd','Novi Beograd','gn:787607',false],
    ['Zemun','Beograd','gn:792680',false],
    ['Subotica','Novi Sad','gn:3194360',false], // Multiple settlements share this name.
    ['Novi Sad','Subotica','gn:3189595',false],
    ['Novi Sad','Nepoznati zaseok','gn:3194360',false],
  ] as const){
    let requests=0
    const candidate={city:returned,area:null,placeId,latitude:45,longitude:20,resolutionId:'fixture'}
    const result=await runInterview({...input,text:'Kod glavne pošte.',facts:{services:[],locations:[asked]}},async req=>{
      const body={...decision,map:lookup(stop('Glavna pošta',asked))}
      assertSchema(req.generationConfig.responseJsonSchema,body)
      return envelope(body)
    },undefined,async()=>{requests++;return candidate})
    assert.equal(requests,1)
    assert.equal(result.reply,rejected?outcomes.ifMissing:outcomes.ifOnMap,asked+' → '+returned)
    assert.deepEqual(result.facts.mapRequest?.suggestions,[rejected?'missing':candidate])
    assert.deepEqual(result.facts.locations,[asked])
  }
})

test('a street correction keeps the known town, suppresses the private question and does not repeat a lookup',async()=>{
  const first=provider('many')
  const a=await runInterview(input,async req=>{
    const body={...decision,map:lookup(stop('Promenada'))}
    assertSchema(req.generationConfig.responseJsonSchema,body)
    return envelope(body)
  },undefined,first.search)
  assert.equal(a.reply,outcomes.ifSeveral)
  assert.deepEqual(first.calls,['Promenada, Novi Sad'])
  const calls:string[]=[]
  const text='Ipak ispred Ulice Primera 17 u Novom Sadu.'
  const next=await runInterview({...input,text,requestId:'b',facts:a.facts,history:[
    {role:'user',text:''},{role:'assistant',text:a.reply,privateMap:true},
  ]},async req=>{
    assert.doesNotMatch(JSON.stringify(req.contents),/Promenad/iu)
    assert.deepEqual(contextOf(req).clarifyStops,[{stop:1,result:'several'}])
    const body={...decision,map:lookup(stop('Ulica Primera 17')),changedStops:[1],
      reply:'Da li je to Ulica Primera 17?'}
    assertSchema(req.generationConfig.responseJsonSchema,body)
    return envelope(body)
  },undefined,async q=>{calls.push(q);return 'missing'},()=>assert.fail('the first generation has a safe question'))
  assert.equal(next.reply,outcomes.ifMissing)
  assert.deepEqual(calls,['Ulica Primera 17, Novi Sad'])
  assert.deepEqual(next.facts.locations,[city])
  assert.deepEqual(next.facts.mapRequest?.queries,calls)
  assert.doesNotMatch(JSON.stringify(next),/Promenad/iu)
})
