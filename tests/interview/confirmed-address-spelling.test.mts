import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type GeminiRequest } from '../../supabase/functions/_shared/interview/index.ts'
import { liveScript } from '../../src/dictation/script.ts'
import { base, contextOf, envelope, respond, task } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

const city='Novi Sad'
const standard='Bulevar Prolećnog buđenja 28a'
const answer='Kako glasi cela ulica s kućnim brojem i oznakom?'
const synthetic={city,area:null,latitude:45.26,longitude:19.82,placeId:'gn:3194360',resolutionId:'test'}
async function attempt(text:string, retry:string|null, calls:string[]) {
  const {facts}=await respond(task)
  const input={...base,text,requestId:'changed',facts,locationAllowed:true,mapAck:true,
    confirmedPlaces:1,confirmedLocalities:[city]}
  const generate=(phrase:string|null,correction=false)=>async (req:GeminiRequest)=>{
    const context=contextOf(req)
    assert.equal(context.text,text)
    assert.equal(context.mapState,'CONFIRMED')
    assert.doesNotMatch(JSON.stringify(context),/privateLabel|mapSpans|resolutionId/)
    assert.match(JSON.stringify(req.generationConfig.responseJsonSchema),/dj ostaje dj/)
    if(correction){
      assert.equal(context.correction.reason,'UNBOUND_LOOKUP')
      assert.match(JSON.stringify(req.systemInstruction),/Sačuvajte svaki znak broja/)
      assert.match(JSON.stringify(req.systemInstruction),/REQUEST ASK bez radnje mape/)
    }
    const action=phrase===null ? {status:'ASK',intent:'REQUEST',missing:[],reply:answer}
      : {status:'READY',intent:'REQUEST',missing:[],reply:{action:'SEARCH',changedStops:[1],
          stops:[{city,lookup:{phrase}}],next:'READY'}}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,action))
  }
  return runInterview(input,generate(standard),undefined,async q=>{calls.push(q);return synthetic},
    issue=>{
      assert.equal(issue.section,'mapStops')
      assert.equal(issue.reason,'UNBOUND_LOOKUP')
      assert.deepEqual(calls,[])
      return generate(retry,true)
    },undefined,async()=>assert.fail('verified card or a direct question expected'))
}

test('a changed confirmed address uses the owner spelling after one correction',async()=>{
  for(const [text,phrase] of [
    ['Sad je na Bulevaru Prolećnog buđenja 28a.',standard],
    ['Sad je na Bulevaru Prolećnog budjenja 28a.','Bulevar Prolećnog budjenja 28a'],
    ['Sad je na Bulevaru Prolecnog buđenja 28a.','Bulevar Prolecnog buđenja 28a'],
    ['Sad je na Bulevaru Prolecnog budjenja 28a.','Bulevar Prolecnog budjenja 28a'],
    [liveScript('Сад је на Булевару Пролећног буђења 28а.','sr-Latn'),standard],
  ] as const){
    const calls:string[]=[]
    const result=await attempt(text,phrase,calls)
    assert.deepEqual(calls,[phrase+', '+city])
    assert.deepEqual(result.facts.mapRequest?.queries,calls)
    assert.deepEqual(result.facts.locationChange?.stops,[1])
    assert.equal(result.mapAck,true)
    assert.equal('mapSpans' in result,false)
    assert.equal('mapSpans' in result.facts,false)
  }
})

test('dictation uses the same house suffix as the lookup without a corrective turn',async()=>{
  const text=liveScript('Сад је на Булевару Пролећног буђења 28а.','sr-Latn')
  assert.ok(text.endsWith('28a.'))
  const calls:string[]=[]
  // A correction would return a question and never reach the geocoder.
  const result=await attempt(text,null,calls)
  assert.equal(result.mapAck,true)
  assert.deepEqual(calls,[standard+', '+city])
  for (const tail of ['28б','28в','28','28 а','28́а','128а','28а/1']) {
    const denied:string[]=[]
    await assert.rejects(attempt('Sad je na Bulevaru Prolećnog buđenja '+tail,standard,denied),
      {section:'mapStops',reason:'UNBOUND_LOOKUP'})
    assert.deepEqual(denied,[])
  }
})

test('no joining a separated house suffix, credential, contact or unrelated number',async()=>{
  for(const tail of ['28 a','28b','28a/2','šifra ulaza 28a','stan 28a','28a@example.invalid','u drugoj ulici 28a']){
    const calls:string[]=[]
    await assert.rejects(attempt('Sad je na Bulevaru Prolećnog buđenja '+tail,standard,calls),
      {section:'mapStops',reason:'UNBOUND_LOOKUP'})
    assert.deepEqual(calls,[])
  }
  const calls:string[]=[]
  const asked=await attempt('Sad je na Bulevaru Prolećnog buđenja 28 a.',null,calls)
  assert.equal(asked.status,'ASK')
  assert.equal(asked.reply,answer)
  assert.deepEqual(asked.facts.locations,[city])
  assert.equal(asked.facts.locationChange,undefined)
  assert.equal(asked.facts.mapRequest,undefined)
  assert.deepEqual(calls,[])
})
