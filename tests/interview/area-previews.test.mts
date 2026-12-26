import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {afterSearch,type MapDetail,type MapFollowup} from '../../supabase/functions/_shared/interview/map-dialogue.ts'
import {reservationSize} from '../../supabase/functions/_shared/interview/transport.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'
import {processGeo} from '../../supabase/functions/_shared/places/geo.ts'
import * as maps from '../../supabase/functions/_shared/interview/map-search.ts'

const one=(label:string,lat=43.3,lon=21.9)=>({label,latitude:lat,longitude:lon})
const park='Javni park', city='Niš', street='Vrtna 62'
const area=one('Дуваниште, Медијана, Ниш, Србија')
const choices=[one(park+' istok, Niš'),one(park+' zapad, Niš',43.31)]
const at=(name:string,where=city)=>({city:where,lookup:{phrase:name}})
type Preview=ReturnType<typeof one>
type Found={candidates:Preview[];areaOnly?:true}
async function turn(stops:ReturnType<typeof at>[],found:Found,input:Partial<InterviewInput>={}) {
  const queries:string[]=[]
  const facts={...base,locationAllowed:true,requestId:'new',mapAck:true,
    text:'Treba mi sklapanje nameštaja. '+stops.map(s=>s.lookup.phrase+', '+s.city).join(' pa '),...input}
  const messages:unknown[]=[]
  let detail:MapDetail|undefined,followup:MapFollowup|undefined
  const output=await runInterview(facts,async req=>{
    const payload={intent:'REQUEST',status:'ASK',reply:{action:'SEARCH',stops,next:'time'},
      services:[{ref:ref('Sastavljanje nameštaja'),newLevels:[],modes:['ON_SITE']}]}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,payload))
  },undefined,async query=>{
    queries.push(query)
    return maps.lookupResult(query,found)
  },undefined,undefined,async(outcome,cue,context)=>{
    detail=cue
    followup=context
    messages.push(outcome,cue)
    return 'Proba.'
  })
  return {queries,messages,detail,output,followup}
}

test('a distinct district result in another script supplies a viewport, never a point proof',async()=>{
  const row=await turn([at('Duvanište')],{candidates:[area],areaOnly:true})
  assert.deepEqual(row.queries,['Duvanište, Niš'])
  assert.deepEqual(row.output.facts.mapRequest?.previews,[[area]])
  assert.deepEqual(row.output.facts.mapRequest?.suggestions,['missing'])
  assert.equal(row.detail,'district')
  assert.ok(!row.output.mapAck)
  assert.doesNotMatch(JSON.stringify(row.messages),/Дуваниште|Ниш|latitude|longitude/)
})

test('ambiguous public labels stay with their stop, do not become verified and do not go to Gemini',async()=>{
  const row=await turn([at(park)],{candidates:choices})
  assert.deepEqual(row.queries,[park+', '+city])
  const request=row.output.facts.mapRequest!
  assert.deepEqual(request.previews,[choices])
  assert.deepEqual(request.suggestions,['several'])
  assert.equal(row.detail,'choices')
  assert.ok(!row.output.mapAck)
  assert.doesNotMatch(JSON.stringify(row.messages),/istok|zapad|latitude|longitude/)
  const follow=modelRequest({...base,requestId:'next',text:'Kad mogu da počnem?',locationAllowed:true,facts:row.output.facts})
  assert.doesNotMatch(JSON.stringify(follow.request),/Javni park istok|Javni park zapad|43\.31/)
})

test('no automatic regional view for a different city, a city fallback, or a generic single address',async()=>{
  for(const [phrase,label] of [['Duvanište','Duvanište, Kragujevac, Srbija'],['Duvanište','Niš, Srbija'],
    [street,'Vrtna, Niš, Srbija'],[street,street+', Niš, Srbija'],['Niš','Niš, Niš, Srbija']] as const)
    assert.equal(maps.lookupResult(phrase+', Niš',{candidates:[one(label)],areaOnly:true}),'missing')
  assert.equal(maps.lookupResult(street+', Niš',{candidates:[one(street+', Niš')]}),'missing')
  assert.equal(maps.lookupResult(park+', Niš',{candidates:[choices[0]!,one(choices[0]!.label,43.32)]}),'several')
  assert.equal(maps.lookupResult(park+', Niš',{candidates:[choices[0]!,one('Trg, Pančevo')]}),'several')
})

test('a regional selection uses one consented query with a real provider response shape',async()=>{
  const label='Aerodrom, Kragujevac, Srbija', query='Aerodrom, Kragujevac'
  let requests=0
  const found=await processGeo({mode:'SEARCH',inline:true,text:query,confirm:true},async step=>{
    assert.equal(step,'BEGIN')
    return {market:'RS',language:'sr-Latn'}
  },{token:'fixture-geo',enabled:'enabled',transport:async url=>{
    requests++
    assert.equal(url.searchParams.get('q'),query)
    return Response.json([{display_name:label,lat:'44.04',lon:'20.91',type:'suburb',class:'place',
      address:{suburb:'Aerodrom',city:'Kragujevac',country_code:'rs'}}])
  }})
  assert.deepEqual(maps.lookupResult(query,found),{status:'missing',previews:[one(label,44.04,20.91)]})
  assert.equal(requests,1)
})

test('search permission does not turn a name invented by the model into a lookup',async()=>{
  const row=await turn([at(park)],{candidates:choices},{text:'Potreban mi je stolar u Nišu.'})
  assert.deepEqual(row.queries,[])
  assert.equal(row.output.facts.mapRequest,undefined)
  assert.equal(row.detail,undefined)
})

test('a new clue can follow the last approved question without replaying a lookup or provider data',async()=>{
  const first=await turn([at('Vrtna 62')],{candidates:[]},{requestId:'original'})
  const question='Koji Vam je orijentir najbliži?',answer='Kod Javnog parka. Javni park u Nišu.'
  const prior={role:'user' as const,text:'Stara privatna poruka.',sharedLocation:true as const}
  const assistant={role:'assistant' as const,text:question}
  const again=(history:InterviewInput['history'])=>turn([at(park)],{candidates:choices},{
    text:answer,facts:first.output.facts,history})
  const row=await again([prior,assistant])
  assert.equal(row.detail,'choices')
  assert.deepEqual(row.followup,{previousReply:question,clarification:answer})
  assert.deepEqual(row.queries,[park+', '+city])
  assert.ok(!JSON.stringify(row.output.facts).includes(question))
  for(const history of [[{...prior,sharedLocation:undefined},assistant],[prior,{...assistant,privateMap:true as const}],
      [prior,{...assistant,text:''}],[]])
    assert.equal((await again(history)).followup,undefined)

  for(const [result,detail] of [['several','choices'],['missing','district']] as const)
  for(const oversized of [false,true]){
    let calls=0
    const copy=await afterSearch('sr-Latn',{result,stop:1,count:1,townKnown:true},
      async phase=>phase==='reserve'?{state:'RESERVED',claim:'turn'}:{state:'DONE'},reserve=>async req=>{
        calls++
        const wire=JSON.stringify(req)
        const size=reservationSize(wire,req.generationConfig.maxOutputTokens)
        assert.ok(size<=4096 && await reserve('fixture',size))
        const data=JSON.parse(req.contents[0]!.parts[0]!.text!)
        assert.deepEqual(data.followup,oversized?undefined:row.followup)
        // A place lookup cannot attest to providers, offers or availability.
        const guide=req.systemInstruction.parts[0]!.text
        assert.match(guide,/samo na lokacije/u)
        assert.match(guide,/Nemate podatke o izvođačima/u)
        assert.equal(guide.includes('već dopunila podatke o mestu'),oversized)
        if (oversized) assert.doesNotMatch(wire,/Детаљ|Koji Vam je orijentir/u)
        assert.doesNotMatch(wire,/Vrtna|Stara privatna|istok|zapad|latitude|longitude|resolutionId/)
        return envelope({reply:'Proverite koji Vam položaj odgovara.'})
      },detail,oversized ? {...row.followup!,clarification:'Детаљ '.repeat(400)} : row.followup)
    assert.equal(calls,1)
    assert.equal(copy,'Proverite koji Vam položaj odgovara.')
  }
})

test('a repeated ambiguous destination can keep its district and retry signals without forwarding the route',async()=>{
  const town='Novi Sad', district='Detelinara', origin='Plava česma', names=['istok','zapad','sever','jug','gornji','donji']
  const route=async (n:number,facts?:InterviewInput['facts'],shared=true)=>{
    const target=facts?park:street
    const input={...base,locationAllowed:true,mapAck:true,requestId:facts?'second':'first',
      text:'Sastavljanje nameštaja. '+origin+', '+town+'. Na Detelinari. '+target+', '+town+'.',
      ...(facts?{facts,history:[{role:'user' as const,text:'HIDDEN_INPUT',sharedLocation:shared?true as const:undefined},
        {role:'assistant' as const,text:'HIDDEN_QUESTION'}]}:{})}
    const stops=[at(origin,town),{...at(target,town),neighborhood:district}]
    let calls=0,queries=0
    const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
      {intent:'REQUEST',status:'ASK',reply:{action:'SEARCH',stops,next:'time'},
        ...(!facts&&{services:[{ref:ref('Sastavljanje nameštaja'),newLevels:[],modes:['ON_SITE']}]})})),
      undefined,async query=>{
        queries++
        if(query.startsWith(origin))return {latitude:45.3,longitude:19.8,placeId:'local',resolutionId:'local',city:town,area:null}
        if(!facts)return 'missing'
        return maps.lookupResult(query,{candidates:names.slice(0,n).map((name,i)=>one(park+' '+name+', '+town,45.3+i/100,19.8))})
      },undefined,undefined,async (outcome,detail,followup)=>{
        calls++
        assert.equal(outcome.stop,2)
        assert.equal(followup,undefined)
        if(!facts)return 'Pitanje o odredištu.'
        assert.equal(outcome.result,'several')
        return afterSearch(input.language,outcome,async phase=>phase==='reserve'?{state:'RESERVED',claim:'test'}:{state:'DONE'},
          reserve=>async req=>{
            const raw=JSON.stringify(req)
            const size=reservationSize(raw,req.generationConfig.maxOutputTokens)
            assert.ok(size<=4096 && await reserve('fixture',size))
            assert.doesNotMatch(raw,/HIDDEN|Vrtna|Plava|Detelinara|Javni park|Novi Sad|istok|zapad|latitude|resolutionId/)
            assert.deepEqual(JSON.parse(req.contents[0]!.parts[0]!.text!),{language:input.language,...outcome})
            const guide=req.systemInstruction.parts[0]!.text
            assert.match(guide,/detalj koji razlikuje.*odredište/u)
            assert.match(guide,/Grad i kraj|Deo grada je već poznat/u)
            assert.equal(guide.includes('Bilo je i dopune.'),shared)
            return envelope({reply:'Pitanje o razlici.'})
          },detail)
      })
    assert.deepEqual([queries,calls],[2,1])
    assert.ok(!result.mapAck)
    return result.facts
  }
  const first=await route(0)
  for(const n of [2,5,6])for(const shared of [true,false])await route(n,first,shared)
})

test('ambiguous stops share only the form of the approved search, keeping the original followup boundary',async()=>{
  const outcome={result:'several' as const,stop:1,count:1,townKnown:true}
  async function capture(detail:MapDetail,followup?:MapFollowup,language='sr-Latn'){
    let size=0,guide='',data:Record<string,unknown>={},calls=0
    await afterSearch('sr-Latn',outcome,async phase=>phase==='reserve'?{state:'RESERVED',claim:'turn'}:{state:'DONE'},
      reserve=>async req=>{
        calls++
        const wire=JSON.stringify(req)
        size=reservationSize(wire,req.generationConfig.maxOutputTokens)
        assert.ok(size<=4096 && await reserve('fixture',size))
        data=JSON.parse(req.contents[0]!.parts[0]!.text!)
        guide=req.systemInstruction.parts[0]!.text
        assert.doesNotMatch(wire,/Vrtna|Вртна|Niš|istok|zapad|latitude|longitude|resolutionId/u)
        return envelope({reply:'Proba.'})
      },detail,followup,language)
    assert.equal(calls,1)
    return {size,guide,data}
  }
  const small={previousReply:'Pitanje?',clarification:'a'}
  const limit=4097-(await capture('choices',small)).size
  for(const [phrase,form] of [['Ulica Vrtna','street'],['Трг 1. маја','street'],['Vrtna 62','number'],
    ['Улица Вртна 62А','number']] as const){
    const row=await turn([at(phrase)],{candidates:[one(phrase+' istok, Niš'),one(phrase+' zapad, Niš',43.31)]})
    assert.deepEqual(row.queries,[phrase+', Niš'])
    assert.deepEqual(row.detail,{cue:'choices',form})
    assert.ok(!row.output.mapAck)
    const prompt=await capture(row.detail!)
    assert.match(prompt.guide,form==='street'?/Ulica ili trg/u:/broj na kraju/u)
    assert.deepEqual(prompt.data,{language:'sr-Latn',...outcome})
    const landmark={...at(phrase),lookup:{phrase,landmark:true}}
    const noted=await turn([landmark],{candidates:[one(phrase+' istok, Niš'),one(phrase+' zapad, Niš',43.31)]},
      {text:'Treba mi sklapanje nameštaja. '+phrase+', Niš, ispred pozorišta.'})
    assert.deepEqual(noted.queries,row.queries)
    assert.deepEqual(noted.output.facts,row.output.facts)
    assert.deepEqual(noted.detail,{cue:'choices',form,landmark:true})
    const next=await capture(noted.detail!)
    assert.match(next.guide,/dat orijentir/u)
    assert.doesNotMatch(next.guide,/pozorišta/u)
    assert.deepEqual(next.data,prompt.data)
    for(const extra of [0,1]){
      const pair={...small,clarification:'a'.repeat(limit+extra)}
      const follow=await capture(row.detail!,pair,'sr-Cyrl')
      assert.deepEqual(follow.data.followup,extra?undefined:pair)
      assert.deepEqual(await capture(noted.detail!,pair,'sr-Cyrl'),follow)
      assert.match(follow.guide,extra?/već dopunila/u:/followup/u)
    }
  }
})
