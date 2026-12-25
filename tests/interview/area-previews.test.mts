import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {afterSearch,type MapFollowup} from '../../supabase/functions/_shared/interview/map-dialogue.ts'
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
  let detail:string|undefined,followup:MapFollowup|undefined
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

  for(const oversized of [false,true]){
    let calls=0
    const copy=await afterSearch('sr-Latn',{result:'several',stop:1,count:1,townKnown:true},
      async phase=>phase==='reserve'?{state:'RESERVED',claim:'turn'}:{state:'DONE'},reserve=>async req=>{
        calls++
        const wire=JSON.stringify(req)
        const size=reservationSize(wire,req.generationConfig.maxOutputTokens)
        assert.ok(size<=4096 && await reserve('fixture',size))
        const data=JSON.parse(req.contents[0]!.parts[0]!.text!)
        assert.deepEqual(data.followup,oversized?undefined:row.followup)
        assert.doesNotMatch(wire,/Vrtna|Stara privatna|istok|zapad|latitude|longitude|resolutionId/)
        return envelope({reply:'Proverite koji Vam položaj odgovara.'})
      },'choices',oversized ? {...row.followup!,clarification:'Детаљ '.repeat(400)} : row.followup)
    assert.equal(calls,1)
    assert.equal(copy,'Proverite koji Vam položaj odgovara.')
  }
})
