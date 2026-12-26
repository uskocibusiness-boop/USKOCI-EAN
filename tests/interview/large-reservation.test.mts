import assert from 'node:assert/strict'
import test from 'node:test'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import type { GeminiRequest } from '../../supabase/functions/_shared/interview/types.ts'
import { fitHistory, modelTransport, turnCeiling } from '../../supabase/functions/_shared/interview/transport.ts'
import { base, contextOf } from './dialogue.mts'

const photos=Array.from({length:6},(_,i)=>({mimeType:'image/jpeg' as const,data:'private-'+i}))
const exchange=[
  {role:'user' as const,text:'Radnim danima samo uveče.'},
  {role:'assistant' as const,text:'Da li imate fotografije?'},
]
function large(text='љ'.repeat(8192)) {
  return modelRequest({...base,history:exchange,language:'sr-Cyrl',locationAllowed:true,text,
    facts:{services:[],description:'Радимо увече. '.repeat(285)},chatImageCount:6}).request
}

test('mandatory overflow can expand. Restore complete exchanges and preserve every character',async()=>{
  for(const request of [large(),large('"'.repeat(8192))]) {
    const before=JSON.stringify(request)
    const calls:string[]=[]
    assert.ok(fitHistory(request,6).ceiling>turnCeiling)
    const service=modelTransport('fixture','gemini-expanded',async(_,amount)=>{
      assert.ok(amount>turnCeiling && amount<=65536)
      calls.push('reserve')
      return true
    },async (url,init)=>{
      assert.ok(String(url).endsWith(':generateContent'))
      const wire=JSON.parse(String(init?.body))
      assert.deepEqual(contextOf(wire),contextOf(request))
      assert.deepEqual(contextOf(wire).history,exchange)
      assert.deepEqual(wire.contents.at(-1).parts.slice(0,6),photos.map(inlineData=>({inlineData})))
      assert.deepEqual(wire.generationConfig,request.generationConfig)
      calls.push('generate')
      return Response.json({})
    },photos,undefined,undefined,65536)!
    await service(request)
    assert.deepEqual(calls,['reserve','generate'])
    assert.equal(JSON.stringify(request),before)
  }
})

test('restore whole exchanges as allowed, preserving the ordinary charge when no more history fits',async()=>{
  for (const count of [1,30,80,500]) {
    const history=Array.from({length:count},(_,n)=>exchange.map(m=>({...m,text:n+' '+m.text}))).flat()
    const request=modelRequest({...base,history}).request
    const ordinary=fitHistory(request)
    for (const policy of [undefined,42000,51000,65536]) {
      const larger=fitHistory(request,0,0,policy)
      const expected=larger.request.contents.length>ordinary.request.contents.length?larger:ordinary
      const calls:string[]=[]
      await modelTransport('fixture','gemini-ordinary',async(_,amount)=>{
        assert.equal(amount,expected.ceiling)
        assert.ok(amount<=(policy??turnCeiling))
        calls.push('reserve')
        return true
      },async(url,init)=>{
        assert.ok(String(url).endsWith(':generateContent'))
        assert.equal(init?.body,expected.text)
        const sent=contextOf(JSON.parse(String(init?.body))).history
        assert.equal(sent.length%2,0)
        assert.deepEqual(sent,history.slice(history.length-sent.length))
        if(count===500 && policy===65536) assert.ok(sent.length+1>ordinary.request.contents.length)
        if(count===1) assert.deepEqual(sent,history)
        calls.push('generate')
        return Response.json({})
      },[],undefined,undefined,policy)!(request)
      assert.deepEqual(calls,['reserve','generate'])
    }
  }
})

test('optional prior proposal cannot force expansion or displace recent turns on correction',async()=>{
  for (const baseline of [modelRequest({...base,history:exchange}).request,large()]) {
    const extra:GeminiRequest=structuredClone(baseline)
    extra.contents.at(-1)!.parts[0]!.text+='x'.repeat(40000)
    const expected=fitHistory(baseline,6)
    await modelTransport('fixture','gemini-optional',async(_,amount)=>{
      assert.equal(amount>turnCeiling,expected.ceiling>turnCeiling)
      return true
    },async(url,init)=>{
      assert.ok(String(url).endsWith(':generateContent'))
      assert.deepEqual(contextOf(JSON.parse(String(init?.body))),contextOf(baseline))
      return Response.json({})
    },photos,undefined,undefined,65536)!(extra,()=>baseline)
  }
})

test('no implicit expansion, no private data in a prefix count, no reservation on impossible input',async()=>{
  for(const policy of [undefined,42000,45000,NaN,1000000]) {
    const request=large()
    if(policy===1000000) request.contents.at(-1)!.parts[0]!.text+='x'.repeat(50000)
    const service=modelTransport('fixture','gemini-too-large',async()=>assert.fail('reservation'),
      async(url,init)=>{
        assert.ok(String(url).endsWith(':countTokens'))
        assert.deepEqual(JSON.parse(String(init?.body)),{contents:[{role:'user',parts:request.systemInstruction.parts}]})
        return Response.json({totalTokens:9800})
      },photos,undefined,undefined,policy)!
    await assert.rejects(service(request),/MESSAGE_SIZE/)
  }
})
