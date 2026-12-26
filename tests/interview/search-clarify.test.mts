import assert from 'node:assert/strict'
import test from 'node:test'
import {afterSearch,runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {reservationSize} from '../../supabase/functions/_shared/interview/transport.ts'
import {base,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const service={ref:ref('Krečenje zidova'),newLevels:[],modes:['ON_SITE']}
const city='Niš'
const answer='Mesto možete sami označiti na mapi.'
const usage={promptTokenCount:320,candidatesTokenCount:50,thoughtsTokenCount:0,totalTokenCount:370}

test('a second clarification of the same place is an unstarted search, never an invitation to replay the rejected query',async()=>{
  const input={...base,requestId:'first',locationAllowed:true,text:'Treba mi krečenje u Nišu.'}
  const previous=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
    intent:'REQUEST',status:'ASK',services:[service],
    reply:{action:'DETAIL',stops:[{city}],question:'PITANJE Koje je bliže mesto?',next:'time'},
  })))
  assert.equal(previous.facts.awaitingAddress,true)
  const history=[{role:'user' as const,text:input.text,sharedLocation:true as const},
    {role:'assistant' as const,text:previous.reply}]
  let lookups=0,calls=0
  const result=await runInterview({...input,requestId:'second',text:'Kod parka.',facts:previous.facts,history},
    async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
      intent:'REQUEST',status:'ASK',reply:{action:'SEARCH',stops:[{city,lookup:{phrase:'Druga zgrada'}}],next:'time'},
    })),undefined,async()=>{lookups++;return 'missing'},()=>assert.fail('no corrective call'),undefined,
    async(outcome,detail,followup,language)=>{
      assert.deepEqual(outcome,{result:'clarify',stop:1,count:1,townKnown:true})
      assert.equal(detail,'refined')
      assert.equal(followup,undefined)
      return afterSearch(input.language,outcome,async phase=>phase==='reserve'?{state:'RESERVED',claim:'fixture'}:{state:'DONE'},
        reserve=>async req=>{
          calls++
          const wire=JSON.stringify(req)
          const ceiling=reservationSize(wire,req.generationConfig.maxOutputTokens)
          assert.ok(ceiling<=4096 && await reserve('fixture',ceiling))
          assert.deepEqual(JSON.parse(req.contents[0]!.parts[0]!.text!),{language:input.language,...outcome})
          assert.doesNotMatch(wire,/PITANJE|Druga zgrada|parka|Niš|krečenje/u)
          const guide=req.systemInstruction.parts[0]!.text!
          assert.match(guide,/sada nije bilo pretrage/u)
          assert.match(guide,/Pitajte za jedan podatak.*ručno označi.*sama želi/u)
          assert.doesNotMatch(guide,/Umesto novog pitanja|ponudite da osoba ručno/u)
          return envelope({reply:answer},'STOP',usage)
        },detail,followup,language)
    })
  assert.equal(lookups,0)
  assert.equal(calls,1)
  assert.equal(result.reply,answer)
  assert.equal(result.facts.mapRequest,undefined)
  assert.ok(result.missing.includes('address'))
})

test('clarify cannot acquire a private exchange even if a caller supplies one',async()=>{
  const outcome={result:'clarify' as const,townKnown:true,count:1,stop:1}
  const reply=await afterSearch('sr-Latn',outcome,async op=>op==='reserve'?{state:'RESERVED',claim:'fixture'}:{state:'DONE'},
    reserve=>async req=>{
      assert.deepEqual(JSON.parse(req.contents[0]!.parts[0]!.text!),{language:'sr-Cyrl',...outcome})
      assert.doesNotMatch(JSON.stringify(req),/WITHHELD/u)
      assert.ok(await reserve('fixture',reservationSize(JSON.stringify(req),req.generationConfig.maxOutputTokens)))
      return envelope({reply:answer},'STOP',usage)
    },'refined',{previousReply:'WITHHELD_A',clarification:'WITHHELD_B'},'sr-Cyrl')
  assert.equal(reply,answer)
})
