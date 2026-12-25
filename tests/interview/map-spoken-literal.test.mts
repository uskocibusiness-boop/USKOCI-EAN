import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewFacts} from '../../supabase/functions/_shared/interview/index.ts'
import {newMapRequest} from '../../supabase/functions/_shared/interview/map-request.ts'
import {base,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const city='Zamišljigrad'
const street='Lunire Djurdjiljke'
const proper='Lunire Đurđiljke'
const original=street+' 11'
const corrected=proper+' 11'
const poi='Tržni centar Zvezdilaks'
const service={ref:ref('Krečenje zidova'),newLevels:[],modes:['ON_SITE']}
const situation=async()=>{
  const first=await runInterview({...base,text:'Treba mi krečenje.',requestId:'work',locationAllowed:true},
    async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{intent:'REQUEST',status:'ASK',
      services:[service],reply:'U kom gradu se radi?'})))
  return {...first.facts,locations:[city]}
}
async function trace(facts:InterviewFacts,text:string,phrase:string,edit=false){
  const sent:string[]=[],schemata:string[]=[]
  const input={...base,facts,text,requestId:'test',locationAllowed:true,...(edit&&{confirmedPlaces:1,confirmedLocalities:[city]})}
  let error:string|undefined
  try {
    await runInterview(input,async req=>{
      const schema=req.generationConfig.responseJsonSchema
      schemata.push(JSON.stringify(schema))
      return envelope(checkedDecision(schema,{intent:'REQUEST',status:'ASK',
        reply:{action:'SEARCH',next:'time',...(edit&&{changedStops:[1]}),stops:[{city,lookup:{phrase}}]}}))
    },undefined,async q=>{sent.push(q);return 'missing'},undefined,undefined,async()=>'Probna replika.')
  } catch(e) {if((e as {reason?:string}).reason!=='UNBOUND_LOOKUP')throw e;error='UNBOUND_LOOKUP'}
  assert.equal(schemata.length,1)
  return {sent,error,schema:schemata[0]!}
}

test('both entry and correction ask for literal street spelling and keep a complete spoken number',async()=>{
  const facts=await situation()
  for(const edit of [false,true]){
    for(const [text,phrase,want] of [
      [original,original,original],
      ['Izmišljenička broj 15','Izmišljenička broj 15','Izmišljenička 15'],
      ['Звездилићка број 15а','Звездилићка број 15а','Звездилићка 15а'],
      [street+' broj 11',street+' broj 11',original],
      [street+' broj 11 u '+city,street+' broj 11',original],
      [street+' broj 11 za dve osobe u 15 sati',street+' broj 11',original],
      ['Лунире Ђурђиљке број 11а','Лунире Ђурђиљке број 11а','Лунире Ђурђиљке 11а'],
      ['na Bulevaru Maslina Cvetnih broj 21a','Bulevar Maslina Cvetnih broj 21a','Bulevar Maslina Cvetnih 21a'],
      ['Trzni centar Zvezdilaks','Trzni centar Zvezdilaks','Trzni centar Zvezdilaks'],
      ['Tržni centar Zvedzilaks','Tržni centar Zvedzilaks','Tržni centar Zvedzilaks'],
    ] as const) {
      const {sent,schema,error}=await trace(facts,text,phrase,edit)
      assert.deepEqual(sent,[want+', '+city])
      assert.equal(error,undefined)
      assert.match(schema,/dj ostaje dj/)
      assert.match(schema,/reč „broj“/)
    }
  }
})
test('a changed street, landmark stem or number without a binding cannot start a provider request',async()=>{
  const facts=await situation()
  for(const edit of [false,true]){
    for(const [text,phrase] of [
      [original,corrected],
      ['Tržni centar Zvedzilaks',poi],
      [street+' broj 11',original],
      [street+' broj 11a',street+' broj 11'],
      [street+' broj 11',street+' broj 12'],
      [street+' broj 11 a pre podne',street+' broj 11'],
      [street+' broj 11@example.invalid',street+' broj 11'],
      [street+' broj 11 22',street+' broj 11'],
    ] as const) {
      const {sent,error}=await trace(facts,text,phrase,edit)
      assert.deepEqual(sent,[],text+' -> '+phrase)
      if(edit)assert.equal(error,'UNBOUND_LOOKUP')
    }
  }
})
test('spoken number formatting does not forward instructions, access details or contact information',()=>{
  const facts:InterviewFacts={locations:[city],services:[]}
  for(const text of [
    'Stan broj 11','Šifra za ulaz broj 11','Pristupni kod broj 11','Moj broj 11','Moj telefon broj 11',
    'Lični kontakt broj 11','Pozovi broj 11','Moje ime broj 11',street+' broj broj 11',
  ]) {
    const step={stop:1,phrase:text}
    assert.equal(newMapRequest({...base,facts,text,requestId:'a',locationAllowed:true},facts,[step]),undefined)
  }
  const text=street+' broj 11'
  for(const deny of [{locationAllowed:false},{role:'WORKER' as const},{requestId:undefined}]){
    assert.equal(newMapRequest({...base,facts,text,requestId:'a',locationAllowed:true,...deny},facts,[{stop:1,phrase:text}]),undefined)
  }
})
