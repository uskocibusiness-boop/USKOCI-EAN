import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview, type GeminiRequest, type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {catalogRef,indexCatalog} from '../../supabase/functions/_shared/interview/catalog.ts'
import {modelTransport} from '../../supabase/functions/_shared/interview/transport.ts'
import {base,contextOf,envelope,job,task,treeOf,usage} from './dialogue.mts'
import {seedCatalog} from './seed.mts'

test('the two interviews share a complete public catalog before their own rules',()=>{
  const index=indexCatalog(seedCatalog)
  const texts=(['NEED','WORKER'] as const).map(role=>
    modelRequest({...base,role}).request.systemInstruction.parts[0]!.text)
  const parts=texts.map(text=>text.split(index.tree))
  for(const pair of parts) {
    assert.equal(pair.length,2)
    assert.ok(pair[0]?.trim() && pair[1]?.trim())
  }
  assert.equal(parts[0]![0],parts[1]![0])
  assert.notEqual(parts[0]![1],parts[1]![1])
})

for (const role of ['NEED','WORKER'] as const) {
  test(role+' every request sends all nodes, relationships and modes, with an invariant public prefix', () => {
    const prefix = modelRequest({...base,role}).request.systemInstruction
    const index=indexCatalog(seedCatalog)
    for (const text of ['Zdravo!', 'Koja je cena?', 'Krečenje', 'Servis senzora za dronove', 'Da', '6000', 'Fleksibilan sam.']) {
      const {request} = modelRequest({...base,role,text,language:'sr-Cyrl',
        now:'2026-12-23T00:00:00Z',history:[{role:'user',text:'privatna istorija'}],
        catalog:{...seedCatalog,nodes:seedCatalog.nodes.slice().reverse()}})
      assert.deepEqual(request.systemInstruction,prefix)
      assert.equal(request.generationConfig.candidateCount,1)
      assert.equal(request.generationConfig.responseMimeType,'application/json')
      assert.equal(JSON.stringify(prefix).includes('privatna istorija'),false)
      const tree=treeOf(request)
      assert.equal(tree.version,seedCatalog.version)
      assert.equal(tree.count,seedCatalog.nodes.length)
      assert.equal(tree.rows.length,seedCatalog.nodes.length)
      const nodes = new Map(index.rows.map(node=>[catalogRef(node),node]))
      for (const [choice,parent,modes] of tree.rows) {
        const node = nodes.get(choice)!
        assert.equal(nodes.delete(choice),true)
        assert.equal(node.kind,parent===null?'ROOT':'SERVICE')
        assert.equal(parent,node.parentId==null ? null : index.byId.get(node.parentId)?.label)
        for (const m of node.modes) assert.ok(modes.includes(m[0]!))
      }
    }
  })
  test(role+' every valid user turn makes exactly one model call and returns its original reply', async () => {
    let n = 0
    for (const text of ['Zdravo','Da','Ne','Moleraj','Treba mi krečenje u Novom Sadu. Fleksibilan sam. 6.000 dinara.', 'Јуче?', 'Ne znam','Promeni cenu','Moj broj je 0601234567']) {
      const reply='Razumem.\nKoji deo posla želite da razjasnimo (' + (++n) + ')?'
      let calls=0
      const answer=await runInterview({...base,role,text},async req=>{
        calls++
        assert.equal(contextOf(req).role,role)
        assert.equal(contextOf(req).text,text)
        return envelope({reply,status:'ASK',missing:['service']})
      })
      assert.equal(calls,1)
      assert.equal(answer.reply,reply)
      assert.equal(answer.source,'GEMINI')
      assert.deepEqual(answer.facts,{services:[]})
    }
  })
  test(role+' a complete turn is unchanged by the server even if phrased in a different language', async () => {
    const body = role==='NEED'?task:job
    const result = await runInterview({...base,role,text:'Како даље?'},async ()=>envelope(body))
    assert.equal(result.reply,body.reply)
    assert.equal(result.status,'READY')
    assert.equal(result.facts.services.length,1)
  })
}

test('user-supplied private context stays separate from account, gallery and map metadata', () => {
  const request = modelRequest({...base, text:'Imam dvorište. Javite se na kontakt@example.org.',
    focus:{field:'price'},confirmedPlaces:1,...{photoCount:3,selectedPhotoCount:2},
    history:Array.from({length:13},(_,i)=>[
      {role:'user' as const,text:i===12?'0601112233':'poruka '+i},
      {role:'assistant' as const,text:'Odgovor '+i},
    ]).flat(),
    ...{latitude:45.230012,photos:['private/blob'],rawEmail:'user@invalid.test'},
  }).request
  const current=contextOf(request)
  assert.deepEqual(current.focus,{field:'price'})
  assert.equal(current.confirmedPlaces,1)
  assert.equal(current.photoCount,undefined)
  assert.equal(current.selectedPhotoCount,undefined)
  assert.equal(current.redacted,undefined)
  assert.equal(current.text,'Imam dvorište. Javite se na kontakt@example.org.')
  assert.equal(current.history.at(-2).text,'0601112233')
  assert.equal(current.history.length,26)
  assert.equal(current.history[0].text,'poruka 0')
  assert.equal(current.today,'2026-12-20')
  assert.doesNotMatch(JSON.stringify(request),/private\/blob|user@invalid|45\.230012/)
  assert.doesNotMatch(JSON.stringify(request.systemInstruction),/kontakt@example|0601112233/)
  assert.equal(modelRequest({...base,role:'NEED'}).request.systemInstruction.parts[0]!.text.includes('photoCount'),false)
})

test('Google cache hits are a subset of input, unknown, zero and positive remain distinct', async () => {
  for (const cached of [undefined,0,6342]) {
    let settled
    const receipt=cached==null ? usage : {...usage,cachedContentTokenCount:cached}
    const answer=await runInterview(base,async ()=>envelope(task,'STOP',receipt),u=>{settled=u})
    assert.deepEqual(answer.usage,receipt)
    assert.deepEqual(settled,receipt)
    assert.equal(answer.usage.totalTokenCount,7636)
  }
  for (const bad of [null, -1, 2.5, '3', usage.promptTokenCount+1]) {
    await assert.rejects(runInterview(base,async ()=>envelope(task,'STOP',{...usage,cachedContentTokenCount:bad})))
  }
})

test('timeouts, refusals, invalid content and transport failures never yield a synthetic assistant turn', async () => {
  await assert.rejects(runInterview(base),/MODEL_UNAVAILABLE/)
  for (const result of [
    undefined,{}, {promptFeedback:{blockReason:'SAFETY'},usageMetadata:usage},
    envelope(task,'SAFETY'),envelope(task,'MAX_TOKENS'),envelope(task,'STOP',{}),
    envelope({...task,reply:''}),
    envelope({...task,reply:'<script>text</script>'}),envelope({...task,reply:123}),
    envelope({...task,status:'PUBLISHED'}),envelope({...task,publish:true}),
    envelope({...task,source:'LOCAL'}),
    {candidates:[...envelope(task).candidates,...envelope(task).candidates],usageMetadata:usage},
  ]) {
    let calls=0
    await assert.rejects(runInterview(base,async()=>{calls++;return result}))
    assert.equal(calls,1)
  }
  await assert.rejects(runInterview(base,async()=>{throw Error('timeout')}),/timeout/)
  let billed
  await assert.rejects(runInterview(base,async()=>envelope(task,'MAX_TOKENS'),u=>{billed=u}))
  assert.deepEqual(billed,usage)
})

test('no implicit offline seed or partial catalogue is used when context is missing', async () => {
  let called=false
  for(const override of [
    {catalog:undefined},{catalog:{version:1,nodes:[]}}, {catalog:{version:1,nodes:seedCatalog.nodes.slice(1)}},
    {language:'unknown'},{market:'XX'},{currency:'EUR'},{role:'OTHER'},{text:''},{text:'a'.repeat(8193)},
  ]) await assert.rejects(runInterview({...base,...override} as InterviewInput,async()=>{called=true;return envelope(task)}))
  assert.equal(called,false)
})

test('a transport requires one successful reservation and cannot be reused after success or denial', async()=>{
  const body: GeminiRequest = modelRequest(base).request
  for(const approved of [true,false]){
    let reservations=0, sends=0
    const fakeSend = async (_url:unknown,init?:RequestInit)=>{
      sends++
      assert.equal(init?.body,JSON.stringify(body))
      return Response.json(envelope(task))
    }
    const transport=modelTransport('fixture','gemini-fixture',async (_model,amount)=>{
      reservations++
      assert.ok(amount>usage.totalTokenCount && amount<42000)
      return approved
    },fakeSend as typeof fetch)!
    if(approved) await transport(body)
    else await assert.rejects(transport(body),/MODEL_BUDGET/)
    await assert.rejects(transport(body),/ALREADY_SENT/)
    assert.equal(reservations,1)
    assert.equal(sends,approved ? 1:0)
  }
})

test('a private reply can discuss a supplied address or contact without a correction or public edit',async()=>{
  for (const value of ['Ulica Izmišljena 18','kontakt@example.invalid','0601234567','45.12345, 20.12345']) {
    const text='Možete li ponoviti ovaj podatak? '+value
    const reply='Naveli ste '+value+'.'
    let calls=0
    const result=await runInterview({...base,locationAllowed:true,requestId:'current',text},async request=>{
      calls++
      assert.equal(contextOf(request).text,text)
      return envelope({...task,reply})
    },undefined,async()=>assert.fail('a private reply must not start a lookup'),
      ()=>assert.fail('a private reply must not trigger a second call'))
    assert.equal(calls,1)
    assert.equal(result.reply,reply)
    assert.equal(result.facts.title,task.title)
    assert.equal(result.facts.description,task.description)
    assert.equal(result.facts.mapRequest,undefined)
  }
})

test('Gemini safety decisions keep their wording and never commit a proposed branch or payment', async()=>{
  for(const status of ['BLOCK','REVIEW']) {
    const reply='Ne mogu da pomognem s tim zahtevom.'
    const result=await runInterview(base,async()=>envelope({...task,status,reply}))
    assert.equal(result.reply,reply)
    assert.equal(result.status,status)
    assert.deepEqual(result.facts,{services:[]})
  }
})

test('prior turns retain their speaker while only the current message carries the saved draft',()=>{
  const original='Zadržite tri tabele iz materijala.'
  const reply='Da li Vam odgovara taj format?'
  const last='Ipak promenite broj strana.'
  const extra='Postojeći opis sa merama.'
  const {request}=modelRequest({...base,text:last,facts:{services:[],description:extra},history:[
    {role:'user',text:'test@example.invalid'},
    {role:'assistant',text:'Da li želite da nastavimo?'},
    {role:'user',text:original},
    {role:'assistant',text:reply},
  ]})
  const calls=request.contents
  assert.deepEqual(calls.map(c=>c.role),['user','model','user','model','user'])
  assert.deepEqual(JSON.parse(calls[0]!.parts[0]!.text),{text:'test@example.invalid'})
  assert.doesNotMatch(JSON.stringify(request.systemInstruction),/example[.]invalid/)
  assert.deepEqual(JSON.parse(calls[2]!.parts[0]!.text),{text:original})
  assert.equal(calls[3]!.parts[0]!.text,reply)
  const active=JSON.parse(calls[4]!.parts[0]!.text)
  assert.equal(active.known.description,extra)
  assert.equal(active.text,last)
  assert.equal(active.history,undefined)
  assert.equal(JSON.stringify(calls).split(extra).length,2)
})

test('early requirements stay available in a long dialogue without repeating private map exchanges',()=>{
  const history=Array.from({length:11},(_,i)=>[
    {role:'user' as const,text:i===1?'[skriven unos]':i===0?'Bez skraćivanja pauza.':'Nastavak '+i},
    {role:'assistant' as const,text:i===1?'[skriven odgovor]':'Odgovor '+i,...(i===1 && {privateMap:true as const})},
  ]).flat()
  const request=modelRequest({...base,text:'Dopuna.',history}).request
  const ctx=contextOf(request)
  assert.equal(ctx.history.length,20)
  assert.equal(ctx.history[0].text,'Bez skraćivanja pauza.')
  assert.equal(ctx.history.at(-1).text,'Odgovor 10')
  assert.doesNotMatch(JSON.stringify(request.contents),/skriven|privateMap/)
})
