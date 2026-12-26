import assert from 'node:assert/strict'
import test from 'node:test'
import { confirmedMap, InterviewCatalog, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { modelRequest, readHistory } from '../../supabase/functions/_shared/interview/gemini.ts'
import { fitHistory, modelTransport } from '../../supabase/functions/_shared/interview/transport.ts'
import { base, contextOf, envelope } from './dialogue.mts'

const pairs=Array.from({length:160},(_,n)=>[
  {role:'user' as const,text:n+' '+'Љ'.repeat(120)},
  {role:'assistant' as const,text:n+' '+'ž'.repeat(70)},
])

test('under pressure the model sees a continuous tail, never an opener separated from its correction',()=>{
  for (const role of ['NEED','WORKER'] as const) {
    const input={...base,role,...readHistory({history:pairs})}
    const {request}=modelRequest(input)
    const body=JSON.stringify(request)
    const ordinary=fitHistory(request)
    const recent=ordinary.request.contents.slice(0,-1)
    assert.ok(recent.length>=2 && recent.length<request.contents.length-3)
    for (const cap of [42000,42001,43000,48000,65536]) {
      const result=fitHistory(request,0,0,cap)
      assert.ok(result.ceiling<=cap)
      assert.deepEqual(result.request.contents.slice(-recent.length-1),ordinary.request.contents)
      const kept=contextOf(result.request).history
      assert.deepEqual(kept,pairs.flat().slice(-kept.length))
      assert.notDeepEqual(kept.slice(0,2),pairs[0])
      if (cap===42000) assert.equal(result.text,ordinary.text)
      if (cap===65536) assert.ok(kept.length>recent.length)
    }
    const short=pairs.slice(0,48)
    const complete=modelRequest({...base,role,...readHistory({history:short})}).request
    assert.deepEqual(contextOf(fitHistory(complete,0,0,65536).request).history,short.flat())
    assert.equal(JSON.stringify(request),body)
  }
})

test('malformed, unshared and private pairs stay out of the history even with an expanded budget',()=>{
  const hidden={role:'user',text:'withheld'}
  const input=readHistory({history:[
    undefined,[],[hidden],[pairs[0]![1],hidden],
    [hidden,{...pairs[0]![1],privateMap:true}],
    [{...hidden,sharedLocation:true},pairs[0]![1]],
    ...pairs.slice(-24)
  ],canRepeatMapQuestion:true})
  assert.equal(input.canRepeatMapQuestion,false)
  const safe=modelRequest({...base,...input,locationAllowed:false})
  const result=fitHistory(safe.request,0,0,65536)
  assert.doesNotMatch(result.text,/withheld/)
  assert.deepEqual(contextOf(result.request).history,pairs.slice(-24).flat())
})

test('the real sender uses one budget check and one generation, including optional corrections',async()=>{
  const {request}=modelRequest({...base,...readHistory({history:pairs})})
  for(const original of [true,false]) {
    const full=structuredClone(request)
    if (!original) full.contents.at(-1)!.parts[0]!.text+=' '.repeat(8000)
    let reserves=0,sends=0
    await modelTransport('fixture','gemini-history',async(_,amount)=>{
      reserves++
      assert.ok(amount>42000 && amount<=65536)
      return true
    },async(url,init)=>{
      sends++
      assert.ok(String(url).endsWith(':generateContent'))
      assert.equal(init?.body,fitHistory(request,0,0,65536).text)
      return Response.json({})
    },[],undefined,undefined,65536)!(full,original?undefined:()=>request)
    assert.deepEqual([reserves,sends],[1,1])
  }
})

test('a shared budget only narrows optional history and never schedules a second reservation',async()=>{
  for (const role of ['NEED','WORKER'] as const) {
    const {request}=modelRequest({...base,role,...readHistory({history:pairs})})
    const historyLengths:number[]=[]
    for (const limit of [52_000,52_000-4096,52_000-7636,42_000,52_000-7636-4096,48_000-7636-4096]) {
      let calls=0,grants=0
      await modelTransport('fixture','gemini-history-limits',async(_,amount)=>{
        grants++
        assert.ok(amount<=limit)
        return true
      },async(_,init)=>{
        calls++
        const history=contextOf(JSON.parse(String(init?.body))).history
        assert.deepEqual(history,pairs.flat().slice(-history.length))
        historyLengths.push(history.length)
        return Response.json({})
      },[],undefined,undefined,52_000,limit)!(request)
      assert.deepEqual([calls,grants],[1,1])
    }
    for(let i=1;i<historyLengths.length;i++)
      assert.ok(historyLengths[i-1]!>historyLengths[i]!)
  }
})

test('the pin follow-up receives the grant only from its own authorized map context',async()=>{
  for (const turnLimit of [undefined,65536]) {
    let calls=0
    const facts:InterviewInput['facts']={services:[],locations:['Futog']}
    const result=await confirmedMap(async phase=>{
      if (phase==='map.begin') return {...base,state:'ACQUIRED',topic:'details',turnId:'origin',facts,
        history:pairs,turnLimit,confirmedPlaces:1,confirmedLocalities:['Futog']}
      if (phase==='map.reserve') return {state:'RESERVED',claim:'one'}
      assert.equal(phase,'map.finish')
      return {state:'DONE'}
    },(reserve,allowed)=>{
      assert.equal(allowed,turnLimit)
      return modelTransport('fixture','gemini-history-map',reserve,async (url,init)=>{
        assert.ok(String(url).endsWith(':generateContent'))
        const body=String(init?.body)
        assert.doesNotMatch(body,/historyHasStart|turnLimit/)
        const history=contextOf(JSON.parse(body)).history
        assert.deepEqual(history.slice(-2),pairs.at(-1))
        assert.deepEqual(history,pairs.flat().slice(-history.length))
        assert.ok(history.length<2*pairs.length && history.length>0)
        calls++
        return Response.json(envelope({reply:'Koliko ljudi vam je potrebno?'}))
      },[],undefined,undefined,allowed)
    },new InterviewCatalog())
    assert.equal(result,'CURRENT')
    assert.equal(calls,1)
  }
})
