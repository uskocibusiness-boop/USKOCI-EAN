import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput,type InterviewFacts,type MapSuggestion} from '../../supabase/functions/_shared/interview/index.ts'
import {newMapRequest} from '../../supabase/functions/_shared/interview/map-request.ts'
import {base,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const city='Novi Sad'
const point={city,area:null,latitude:45.26,longitude:19.82,placeId:'gn:3194360',resolutionId:'old'}
const next={...point,resolutionId:'new'}
const text='Na drugoj stanici ipak broj 86 umesto 76.'
const input={...base,requestId:'edit',locationAllowed:true,previewQuestion:true,text}
const outcomes={ifOnMap:'Da li su oznake na pravim mestima?',ifMissing:'Koji je najbliži orijentir?',
  ifSeveral:'Koje od tih mesta ste mislili?',ifUnavailable:'Želite li da sami označite mesto?'}
const stop=(phrase:string|null,extend=false)=>({city,lookup:phrase?{phrase,...(extend && {extend})}:null})
const expiresAt=Date.parse(input.now)+120_000
const queries=['Plavi park, '+city,'Trg Kapljica 76, '+city]

function prior(first:MapSuggestion='several'):InterviewFacts {
  return {services:[],locations:[city,city],
    mapRequest:{turnId:'initial',expiresAt,queries:[...queries],suggestions:[first,point]}}
}

async function trial(first:string|null,second:string,old:MapSuggestion='several',extend=false) {
  const calls:string[]=[]
  const map={action:'SEARCH',stops:[stop(first),stop(second,extend)],next:'READY'}
  const task={intent:'REQUEST',status:'ASK',missing:[],changedStops:[2],reply:map,
    services:[{ref:ref('Prevoz robe'),modes:['ON_SITE'],newLevels:[]}],title:'Prevoz kutija',
    description:'Treba mi prevoz tri kutije.',people:1,time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'}}
  const result=await runInterview({...input,facts:prior(old)},async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,task)),
  undefined,async q=>{calls.push(q);return next},()=>assert.fail('no correction'),undefined,
    async ({result})=>result==='found'?outcomes.ifOnMap:result==='several'?outcomes.ifSeveral:outcomes.ifMissing)
  return {result,calls}
}

test('correcting a proposed number keeps the unresolved neighbour and searches only the edited slot',async()=>{
  for (const old of ['several','missing'] as const) for (const first of [null,'Plavi park']) {
    for (const second of ['86','Trg Kapljica 86','Трг Капљица 86']) {
      const {calls,result}=await trial(first,second,old,second==='86')
      assert.deepEqual(calls,['Trg Kapljica 86, '+city])
      const {mapRequest,...visible}=result.facts
      assert.deepEqual(mapRequest?.queries,[queries[0],calls[0]])
      assert.deepEqual(mapRequest?.suggestions,[old,next])
      assert.deepEqual(visible.locationChange?.stops,[2])
      assert.doesNotMatch(JSON.stringify(visible),/Plavi park|Kapljica|86/)
      assert.equal(result.status,'ASK')
      assert.ok(result.missing.includes('address'))
      assert.equal(result.reply,old==='several'?outcomes.ifSeveral:outcomes.ifMissing)
    }
  }
})

test('a repeated unchanged proposal is retained but a different unapproved neighbour cannot inherit it',async()=>{
  const same=await trial('Plavi park','Trg Kapljica 86',point)
  assert.deepEqual(same.calls,['Trg Kapljica 86, '+city])
  assert.deepEqual(same.result.facts.mapRequest?.suggestions,[point,next])
  assert.equal(same.result.reply,outcomes.ifOnMap)
  const other=await trial('Žuti park','Trg Kapljica 86',point)
  assert.deepEqual(other.calls,same.calls)
  assert.deepEqual(other.result.facts.mapRequest?.suggestions,[null,next])
  assert.ok(other.result.missing.includes('address'))
})

test('a proposed street belongs only to the same live draft, city, ordinal stop and explicit edit',()=>{
  const query=(phrase:string,meta:Partial<InterviewInput>={},changes:Partial<InterviewFacts>={})=>
    newMapRequest({...input,facts:prior(),...meta},{services:[],locations:[city,city],
      locationChange:{turnId:input.requestId,stops:[2]},...changes},[{stop:2,phrase,extend:true}])?.queries[1]
  assert.equal(query('86'),'Trg Kapljica 86, '+city)
  assert.equal(query('86A/2',{text:'Broj je 86A/2.'}),'Trg Kapljica 86A/2, '+city)
  for (const text of ['186','86A','86/2','86-2','86 2','86,2','86@example.invalid','Kontakt 060 86 222 33'])
    assert.equal(query('86',{text}),undefined,text)
  for (const phrase of ['99','Plavi park 86','Trg Kapi 86','Trg Kapljica 860']) assert.equal(query(phrase),undefined)
  for (const meta of [{locationAllowed:false},{role:'WORKER' as const},{confirmedPlaces:2},
    {focus:{field:'places' as const,placeIndex:0}},{requestId:'initial'},{now:new Date(expiresAt).toISOString()},
    {facts:undefined},{facts:{services:[],locations:[city,city]}}]) assert.equal(query('86',meta),undefined)
  for (const changes of [{locationChange:undefined},{locationChange:{turnId:'edit',stops:[1]}},
    {locations:[city,'Beograd']},{locations:[city,city,city]}]) assert.equal(query('86',{},changes),undefined)
  const facts=prior()
  delete facts.mapRequest!.expiresAt
  assert.equal(query('86',{facts}),undefined)
})
