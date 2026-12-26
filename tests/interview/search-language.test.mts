import assert from 'node:assert/strict'
import test from 'node:test'
import {afterSearch,runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {reservationSize} from '../../supabase/functions/_shared/interview/transport.ts'
import {languageNames,languages,type Language} from '../../supabase/functions/_shared/region/markets.ts'
import {base,contextOf,envelope,task} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const city='Niš',phrase='Javni park'
const input={...base,requestId:'a',locationAllowed:true}
const services=task.services.map(service=>({...service,newLevels:[]}))
const usage={promptTokenCount:300,candidatesTokenCount:22,thoughtsTokenCount:0,totalTokenCount:322}

test('the optional code belongs to SEARCH only and needs a permitted lookup',()=>{
  for (const role of ['NEED','WORKER'] as const) for (const allowed of [false,true]) {
    const req=modelRequest({...input,role,locationAllowed:allowed}).request
    const reply=(req.generationConfig.responseJsonSchema as any).properties.reply
    const variants=reply.anyOf??[reply]
    for(const v of variants) {
      const isSearch=v.properties?.action.enum.includes('SEARCH')??false
      assert.equal(!!v.properties?.replyLanguage,isSearch)
      if(isSearch) {
        assert.deepEqual(v.properties.replyLanguage.enum,languages)
        assert.ok(!v.required.includes('replyLanguage'))
      }
    }
    assert.equal(JSON.stringify(reply).includes('"replyLanguage"'),role==='NEED'&&allowed)
  }
})

async function probe(language:Language,message:string,chosen:unknown,expected:Language) {
  const text=message+' '+phrase+', '+city
  const calls:string[]=[]
  const result=await runInterview({...input,text,language},async req=>{
    calls.push('main')
    assert.equal(contextOf(req).text,text)
    const proposal={intent:'REQUEST',status:'ASK',task:{services},reply:{
      action:'SEARCH',stops:[{city,lookup:{phrase}}],next:'time',
      ...(chosen!==undefined&&{replyLanguage:chosen}),
    }}
    if(expected===chosen || chosen===undefined) checkedDecision(req.generationConfig.responseJsonSchema,proposal)
    else assert.throws(()=>checkedDecision(req.generationConfig.responseJsonSchema,proposal))
    return envelope(proposal)
  },undefined,async query=>{
    assert.equal(query,phrase+', '+city)
    calls.push('lookup')
    return 'missing'
  },()=>assert.fail('unexpected repair'),undefined,async(outcome,detail,followup,selected)=>{
    assert.equal(selected,expected)
    assert.equal(followup,undefined)
    return afterSearch(language,outcome,async step=>{
      calls.push(step)
      return step==='reserve'?{state:'RESERVED',claim:'stub'}:{state:'DONE'}
    },reserve=>async req=>{
      assert.ok(await reserve('fixture',3000))
      calls.push('helper')
      assert.deepEqual(JSON.parse(req.contents[0]!.parts[0]!.text!),{language:expected,...outcome})
      assert.ok(req.systemInstruction.parts[0]!.text.includes(languageNames[expected]))
      assert.doesNotMatch(JSON.stringify(req),/DO_NOT_FORWARD|Javni park|Niš|replyLanguage/u)
      return envelope({reply:'OK.'},'STOP',usage)
    },detail,followup,selected)
  })
  assert.deepEqual(calls,['main','lookup','reserve','helper','finish'])
  assert.doesNotMatch(JSON.stringify(result),/replyLanguage|DO_NOT_FORWARD/u)
  assert.equal(result.reply,'OK.')
}

test('the chosen reply can differ from both the script hint and the account',async()=>{
  await probe('sr-Cyrl','Молим Вас да одговорите латиницом. Кречење.','sr-Latn','sr-Latn')
  await probe('sr-Latn','Želim krečenje. Pišite ćirilicom.','sr-Cyrl','sr-Cyrl')
  for (const code of languages) await probe('sr-Latn','Потребно је кречење целог стана.',code,code)
})

test('older or invalid optional choices use the primary hint without passing arbitrary text',async()=>{
  for(const value of [undefined,'DO_NOT_FORWARD',{value:'DO_NOT_FORWARD'},null]){
    await probe('sr-Latn','Потребно је кречење целог стана.',value,'sr-Cyrl')
    await probe('en','Krečenje.',value,'en')
  }
})

test('the 4096 grant keeps exactly the same consented pair for all reply languages',async()=>{
  for (const result of ['missing','several'] as const) for (const language of languages) {
    const outcome={result,townKnown:true,count:1,stop:1}
    async function measure(n:number,send:boolean,chosen?:Language) {
      let calls=0,amount=0
      const followup={previousReply:'Koji kraj je u pitanju?',clarification:'x'.repeat(n)}
      await afterSearch(language,outcome,
        async step=>step==='reserve'?{state:'RESERVED',claim:'stub'}:{state:'DONE'},
        reserve=>async req=>{
          calls++
          amount=reservationSize(JSON.stringify(req),req.generationConfig.maxOutputTokens)
          assert.ok(amount<=4096 && await reserve('fixture',amount))
          const code=chosen??language
          assert.ok(req.systemInstruction.parts[0]!.text.includes(languageNames[code]))
          assert.deepEqual(JSON.parse(req.contents[0]!.parts[0]!.text!),{
            language:code,...outcome,...(send&&{followup})})
          return envelope({reply:'OK.'},'STOP',usage)
        },'retried',followup,chosen)
      assert.equal(calls,1)
      return amount
    }
    const limit=4097-await measure(1,true)
    assert.equal(await measure(limit,true),4096)
    for (const code of languages) {
      await measure(limit,true,code)
      await measure(limit+1,false,code)
    }
  }
})
