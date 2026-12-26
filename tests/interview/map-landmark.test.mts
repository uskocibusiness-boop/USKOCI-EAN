import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewInput, type MapSuggestion } from '../../supabase/functions/_shared/interview/index.ts'
import type { MapAnswer, MapOutcome } from '../../supabase/functions/_shared/interview/map-dialogue.ts'
import { newMapRequest } from '../../supabase/functions/_shared/interview/map-request.ts'
import { processGeo } from '../../supabase/functions/_shared/places/geo.ts'
import { GeoFault } from '../../supabase/functions/_shared/places/geo-provider.ts'
import { automaticStop } from '../../src/interview/point-flow.ts'
import type {Draft} from '../../src/interview/models.ts'
import { base, contextOf, envelope, ref } from './dialogue.mts'
import { checkedDecision, replayDecision } from './schema.mts'

const city='Novi Sad'
const confirm='Da li je pin na pravom mestu?'
const clarify='Ima li još neki orijentir u blizini?'
function answer(result:MapOutcome['result'],question:string):MapAnswer {
  return async outcome=>{
    assert.deepEqual(outcome,{result,townKnown:result!=='town',stop:1,count:1})
    return question
  }
}
const service={ref:ref('Snimanje video-materijala'),newLevels:[],modes:['ON_SITE']}
const decision={intent:'REQUEST',status:'ASK',missing:['time'],title:null,description:null,services:[service],
  time:null,duration:null,payment:null}
const input:InterviewInput={...base,requestId:'a',locationAllowed:true,text:'Kod Promenade u Novom Sadu.'}
const stop=(phrase:string,where:string|null=city)=>({city:where,lookup:{phrase}})
const lookup=(...stops:ReturnType<typeof stop>[])=>({action:'SEARCH',stops,next:'time'})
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
function provider(outcome:Outcome,name='TC Promenada') {
  const calls:string[]=[]
  const steps:string[]=[]
  const search=async (query:string):Promise<MapSuggestion>=>{
    const hit={lat:45.26,lon:19.82,display_name:name+', Novi Sad',class:'leisure',
      address:{city,country_code:'rs',leisure:name}}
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
      const body={...decision,reply:{...lookup(stop('Promenada')),next:'READY'},
        title:'Snimanje video materijala',description:'Treba mi jedan kratak video proizvoda.',people:1,
        time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'},missing:[topic]}
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
    },undefined,p.search,()=>assert.fail('extra decision'),undefined,answer('found',confirm))
    assert.equal(result.status,topic==='places'?'READY':'ASK')
    assert.deepEqual(result.missing,topic==='places'?[]:['time'])
    assert.deepEqual(p.calls,['Promenada, '+city])
    assert.equal(result.reply,confirm)
    assert.deepEqual(result.facts.mapNext,topic==='places'?undefined:{turnId:input.requestId,topic:'time'})
    assert.equal(result.facts.afterMap,undefined)
  }
})

test('a landmark next to another object is one stop, never a city centre or a pin in another city',async()=>{
  for(const outcome of ['city','otherCity','mall'] as const) {
    const p=provider(outcome)
    const point=outcome==='mall'
    const result=await runInterview({...input,text:'Promenada kod pošte.',facts:{locations:[city],services:[]}},async req=>{
      const body={...decision,reply:lookup(stop('Promenada'))}
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
    },undefined,p.search,()=>assert.fail('one tool decision'),undefined,
      answer(point?'found':'missing',point?confirm:clarify))
    assert.deepEqual(p.calls,['Promenada, '+city])
    assert.deepEqual(p.steps,point?['BEGIN','RESOLVE']:['BEGIN'])
    assert.equal(result.reply,point?confirm:clarify)
    assert.deepEqual(result.facts.mapNext,{turnId:input.requestId,topic:'time'})
    assert.equal(result.facts.afterMap,undefined)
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
  const a=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {...decision,reply:lookup(stop('Promenada'))})),undefined,p.search,undefined,undefined,answer('found',confirm))
  assert.ok(a.facts.mapRequest?.suggestions?.[0])
  for (const action of ['PICK','DETAIL'] as const) {
    const detail=action==='DETAIL'
    const question=detail?'Možete li da precizirate mesto?':'Možete li da označite mesto?'
    const next=await runInterview({...input,requestId:'b',facts:a.facts,
      text:detail?'Nije to mesto.':'Neka bude po dogovoru.'},async req=>{
      assert.equal(contextOf(req).mapState,'PROPOSED')
      const body={...decision,reply:{action,stops:[{city}],next:'time',question}}
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
    },undefined,p.search)
    assert.equal(next.reply,question)
    assert.deepEqual(next.facts.locations,[city])
    assert.deepEqual(next.facts.mapRequest,detail?undefined:a.facts.mapRequest)
    assert.deepEqual(next.facts.locationChange,detail?{turnId:'b',stops:[1]}:undefined)
    assert.equal(automaticStop({facts:next.facts,missing:next.missing} as Draft,[null]),detail?undefined:0)
  }
  assert.deepEqual(p.calls,['Promenada, '+city])
})

test('a rejected or city-only query cannot fall back to confirming an earlier hit or opening a town centre',async()=>{
  const p=provider('one')
  const a=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {...decision,reply:lookup(stop('Promenada'))})),undefined,p.search,undefined,undefined,answer('found',confirm))
  for (const facts of [a.facts,{services:[],locations:[city]}]) {
    for (const phrase of ['Novom Sadu','Нови Сад','Izmišljeni objekat']) {
      const next=await runInterview({...input,text:'U Novom Sadu je, to nije to.',requestId:'b',facts},async req=>{
        const body={...decision,reply:lookup(stop(phrase))}
        return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
      },undefined,p.search,undefined,undefined,answer('clarify',clarify))
      assert.equal(next.status,'ASK')
      assert.equal(next.reply,clarify)
      assert.deepEqual(next.facts.locations,[city])
      assert.equal(next.facts.mapRequest,undefined)
      assert.ok(next.missing.includes('address'))
      assert.equal(automaticStop({facts:next.facts,missing:next.missing} as Draft,[null]),undefined)
    }
  }
  assert.deepEqual(p.calls,['Promenada, '+city])
})

test('a rejected search in a remote job only corrects the map action, never the owner wording',async()=>{
  const item={ref:ref('Pranje tepiha'),newLevels:[],modes:['REMOTE'],handoff:{ship:false,exchangeCity:city}}
  const request={...input,text:'Preuzimanje tepiha kod Futoške pijace.'}
  const prior=await runInterview({...request,text:'Mogu sam da predam tepih u Novom Sadu.',requestId:'earlier'},
    async req=>envelope(replayDecision(req.generationConfig.responseJsonSchema,
      {intent:'REQUEST',status:'ASK',services:[item],reply:'Kolike su dimenzije tepiha?'})))
  const turn={...request,facts:prior.facts}
  const p=provider('one')
  let repairs=0
  const stale={intent:'REQUEST',status:'ASK',reply:lookup(stop('Futoška pijaca'))}
  const fixed=await runInterview(turn,async req=>{
    assert.throws(()=>checkedDecision(req.generationConfig.responseJsonSchema,stale))
    return envelope(stale)
  },undefined,p.search,issue=>{
      assert.equal(issue.section,'remoteMap')
      repairs++
      return async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
        {intent:'REQUEST',status:'ASK',reply:'Da li biste odneli tepih?',description:'Preuzimanje kod Futoške pijace.'}))
    },undefined,async()=>assert.fail('a rejected lookup has no geocoder outcome'))
  assert.equal(fixed.facts.description,'Preuzimanje kod Futoške pijace.')
  assert.equal(fixed.facts.mapRequest,undefined)
  assert.equal(repairs,1)
  for(const action of ['PICK','DETAIL']) {
    const manual={...stale,reply:{action,next:'time',stops:[],question:'Možete li označiti mesto?'}}
    await assert.rejects(runInterview(turn,async req=>{
      assert.throws(()=>checkedDecision(req.generationConfig.responseJsonSchema,manual))
      return envelope(manual)
    },undefined,p.search),{section:'remoteMap'})
  }
  assert.deepEqual(p.calls,[])
  assert.equal(prior.facts.description,undefined)
})

test('a failed answer after a landmark lookup never repeats the decision or invents a fallback',async()=>{
  const p=provider('none')
  const stages:string[]=[]
  await assert.rejects(runInterview(input,async req=>{
    stages.push('decision')
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,
      {...decision,reply:lookup(stop('Promenada'))}))
  },undefined,p.search,()=>assert.fail('a lookup has already run'),undefined,async outcome=>{
    stages.push(outcome.result)
    assert.deepEqual(p.calls,['Promenada, '+city])
    throw Error('MODEL_UNAVAILABLE')
  }),/MODEL_UNAVAILABLE/)
  assert.deepEqual(stages,['decision','missing'])
  assert.deepEqual(p.calls,['Promenada, '+city])
})

test('authorize only a complete place for the external search in either script',()=>{
  const find=(text:string,phrase:string,options:Partial<InterviewInput>={})=>newMapRequest({...input,text,...options},{services:[],locations:[city]},
    [{stop:1,phrase}])?.queries[0]
  for (const [text,phrase] of examples) {
    assert.equal(find(text,phrase),phrase+', '+city,text)
    assert.equal(find(text,phrase,{locationAllowed:false}),undefined)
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

test('an unrelated local landmark with no street is a miss, not a verified proposal',async()=>{
  const p=provider('one','Primer objekta')
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {...decision,reply:lookup(stop('Promenada'))})),undefined,p.search,
    ()=>assert.fail('one tool decision'),undefined,answer('missing',clarify))
  assert.equal(result.reply,clarify)
  assert.deepEqual(p.calls,['Promenada, '+city])
  assert.deepEqual(p.steps,['BEGIN'])
  assert.deepEqual(result.facts.mapRequest?.suggestions,['missing'])
  assert.equal(automaticStop({facts:result.facts,missing:result.missing} as Draft,[null]),undefined)
})

test('a known city distinguishes one verified hit, ambiguity, absence, failed verification and an outage',async()=>{
  for (const [text,phrase] of examples) for (const [outcome,expected,question] of [
    ['one','found',confirm],['many','several','Kod kog ulaza se nalazimo?'],['none','missing',clarify],
    ['territory','missing',clarify],['offline','unavailable','Možete li sami da označite mesto na mapi?'],
  ] as const) {
    const p=provider(outcome,phrase==='Српско народно позориште'?'Srpsko narodno pozorište':'TC Promenada')
    const steps:string[]=[]
    const result=await runInterview({...input,text,facts:{locations:[city],services:[]}},async req=>{
      steps.push('decision')
      assert.deepEqual(contextOf(req).known.places,[city])
      const body={...decision,reply:lookup(stop(phrase))}
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
    },undefined,async q=>{const value=await p.search(q);steps.push('result');return value},
      ()=>assert.fail('do not repeat the main decision'),undefined,async actual=>{
        steps.push('answer')
        return answer(expected,question)(actual)
      })
    assert.deepEqual(steps,['decision','result','answer'])
    assert.deepEqual(p.calls,[phrase+', '+city],text)
    assert.deepEqual(p.steps,outcome==='one'||outcome==='territory'?['BEGIN','RESOLVE']:['BEGIN'])
    assert.equal(result.reply,question)
    const suggestion=result.facts.mapRequest?.suggestions?.[0]
    if (expected==='found') assert.ok(suggestion && typeof suggestion==='object' && !('confirmed' in suggestion))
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
      const body={...decision,reply:{action:'PICK',stops:[{city}],next:'time',question:'Možete li označiti mesto?'}}
      return envelope(checkedDecision(schema,body))
    },undefined,p.search)
    assert.equal(result.facts.mapRequest,undefined)
    assert.deepEqual(result.facts.locations,[city])
    assert.deepEqual(p.steps,[])
  }
})

test('no-town fallback asks for the missing town, never for an entrance inferred before a search',async()=>{
  const phrase='TC Promenada'
  const initial=stop(phrase,null)
  const question='U kom gradu je ovaj objekat?'
  const p=provider('one')
  const a=await runInterview({...input,text:'Ispred TC Promenada.'},async req=>{
    const body={...decision,reply:lookup(initial),missing:['places']}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
  },undefined,p.search,undefined,undefined,answer('town',question))
  assert.equal(a.reply,question)
  assert.deepEqual(p.calls,[])
  const b=await runInterview({...input,text:city,requestId:'b',facts:a.facts,history:[
    {role:'user',text:'Ispred TC Promenada.'},{role:'assistant',text:a.reply},
  ]},async req=>{
    assert.doesNotMatch(JSON.stringify(req.contents),/promenad/iu)
    const body={...decision,reply:{action:'RESUME',city,next:'time'}}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
  },undefined,p.search,undefined,undefined,answer('found',confirm))
  assert.equal(b.reply,confirm)
  assert.deepEqual(p.calls,['tc promenada, '+city])
})

test('only disjoint registered cities can veto an automatic suggestion, including namesakes',async()=>{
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
    ['Subotica','Novi Sad','gn:3194360',true],
    ['Novi Sad','Subotica','gn:3189595',true],
    ['Leskovac','Niš','gn:787657',true],
    ['Leskovac','Beograd','gn:792680',false], // The Lazarevac branch is still possible.
    ['Subotica','Palić','gn:3189595',false],
    ['Novi Sad','Nepoznati zaseok','gn:3194360',false],
  ] as const){
    let requests=0
    const candidate={city:returned,area:null,placeId,latitude:45,longitude:20,resolutionId:'fixture'}
    const result=await runInterview({...input,text:'Kod glavne pošte.',facts:{services:[],locations:[asked]}},async req=>{
      const body={...decision,reply:lookup(stop('Glavna pošta',asked))}
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
    },undefined,async()=>{requests++;return candidate},undefined,undefined,
      answer(rejected?'missing':'found',rejected?clarify:confirm))
    assert.equal(requests,1)
    assert.equal(result.reply,rejected?clarify:confirm,asked+' → '+returned)
    assert.deepEqual(result.facts.mapRequest?.suggestions,[rejected?'missing':candidate])
    assert.deepEqual(result.facts.locations,[asked])
  }
})

test('a street correction keeps the known town, suppresses the private question and does not repeat a lookup',async()=>{
  const first=provider('many')
  const question='Kod kog ulaza se nalazimo?'
  const a=await runInterview(input,async req=>{
    const body={...decision,reply:lookup(stop('Promenada'))}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
  },undefined,first.search,undefined,undefined,answer('several',question))
  assert.equal(a.reply,question)
  assert.deepEqual(first.calls,['Promenada, Novi Sad'])
  const calls:string[]=[]
  const text='Ipak ispred Ulice Primera 17 u Novom Sadu.'
  const next=await runInterview({...input,text,requestId:'b',facts:a.facts,history:[
    {role:'user',text:''},{role:'assistant',text:a.reply,privateMap:true},
  ]},async req=>{
    assert.doesNotMatch(JSON.stringify(req.contents),/Promenad/iu)
    assert.deepEqual(contextOf(req).clarifyStops,[{stop:1,result:'several'}])
    const body={...decision,reply:lookup(stop('Ulica Primera 17')),changedStops:[1]}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
  },undefined,async q=>{calls.push(q);return 'missing'},()=>assert.fail('do not repeat the search'),undefined,answer('missing',clarify))
  assert.equal(next.reply,clarify)
  assert.deepEqual(calls,['Ulica Primera 17, Novi Sad'])
  assert.deepEqual(next.facts.locations,[city])
  assert.deepEqual(next.facts.mapRequest?.queries,calls)
  assert.doesNotMatch(JSON.stringify(next),/Promenad/iu)
})
