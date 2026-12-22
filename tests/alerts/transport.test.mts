import test from 'node:test'
import assert from 'node:assert/strict'
import { alertCopy } from '../../supabase/functions/_shared/alert-copy.ts'
import { languages } from '../../supabase/functions/_shared/region/markets.ts'
import {
  envelope, transport, worker, type Outcome, type Receipt, type Send, type WorkerConfig,
} from '../../supabase/functions/push/transport.ts'

const send: Send = {
  eventId: '01234567-89ab-cdef-0123-456789abcdef', lease: 'fedcba98-7654-3210-fedc-ba9876543210',
  token: 'ExpoPushToken[synthetic_alpha]', priority: 0, ttl: 300, language: 'sl',
}
const receipt: Receipt = { eventId: send.eventId, lease: send.lease, ticket: 'test-ticket-01' }
const mock = (data: unknown, status = 200): typeof fetch => async () => Response.json(data,{ status })

test('transport reveals only the event id, sends one channel and localizes generic copy', () => {
  const extra = { ...send, messageText: 'do not send', name: 'hidden', phone: 'not for transport' }
  const body = envelope(extra)
  assert.deepEqual(body.data,{ eventId: send.eventId })
  assert.equal(body.tag,send.eventId)
  assert.equal(body.channelId,'activity')
  assert.equal(body.priority,'high')
  assert.equal(body.body,'Čaka vas obvestilo.')
  assert.doesNotMatch(JSON.stringify(body),/hidden|do not send|not for transport|lease/)
  const languages = ['sr-Latn','sr-Cyrl','bs','hr','sl','mk','sq','en']
  for (const language of languages) assert.ok(envelope({ ...send,language }).body)
})

const groupId = 'aabbccdd-1234-5678-abcd-0123456789ab'
const summary = {
  cue:'MESSAGE',title:'Osvežavanje zidova',amount:100001,currency:'RSD',basis:'TOTAL',byAgreement:false,
  place:'Novi Sad',text:'private message',name:'private sender',address:'hidden street',bid:765432109,
  points:[{ lat:45.25,lon:19.86 }], actorId:'hidden actor',threadId:'private thread',
}

test('only an explicit device setting can show the public task or coarse place', () => {
  const job = { ...send,language:'sr-Latn',summary,groupId }
  const generic = envelope(job)
  assert.equal(generic.body,'Nova poruka')
  assert.equal(generic.title,'USKOČI')
  assert.equal(generic.tag,groupId)
  assert.deepEqual(generic.data,{ eventId:send.eventId })
  assert.deepEqual(envelope({ ...job,preview:'SUMMARY' }),generic)
  const exact = envelope({ ...job,preview:'TASK' })
  assert.equal(exact.title,'USKOČI · Nova poruka')
  assert.equal(exact.body,'Osvežavanje zidova')
  const coarse = envelope({ ...job,preview:'PLACE' })
  assert.equal(coarse.body,exact.body + ' · Novi Sad')
  for (const notification of [generic,exact,coarse]) {
    assert.doesNotMatch(JSON.stringify(notification),/private|hidden|765432109|45\.25|19\.86|lease|token|points/)
  }
  assert.equal(envelope({ ...job,summary:{ ...summary,cue:'OFFER' } }).tag,send.eventId)
  assert.equal(envelope({ ...job,groupId:'private thread' }).tag,send.eventId)
})

test('private offers, unsafe public labels and invented event names fail closed', () => {
  const offer = alertCopy({ ...summary,cue:'OFFER',byAgreement:true },'sr-Latn','TASK')
  assert.equal(offer.detail,'Osvežavanje zidova')
  for (const cue of ['SUPPORT','ACCOUNT','UNKNOWN','__proto__','toString']) {
    const item = alertCopy({ ...summary,cue },'sr-Latn','PLACE')
    assert.equal(item.detail,'')
    assert.doesNotMatch(item.headline,/UNKNOWN|__proto__|toString/)
  }
  for (const title of ['Ulica Save', 'Булевар цара', 'Cara Lazara 15', 'https://example.test', '070000000',
    'Ulaz levo', 'Centar\n', 'Centar\u200b', 'a'.repeat(101)]) {
    assert.equal(alertCopy({ ...summary,title,place:title,amount:undefined },'en','PLACE').detail,'')
  }
  const listing = { ...summary,cue:'TASK_MATCH' }
  assert.equal(alertCopy({ ...listing,basis:'OTHER' },'en','TASK').detail,summary.title)
  assert.equal(alertCopy({ ...listing,byAgreement:undefined },'en','TASK').detail,summary.title)
  assert.equal(alertCopy({ ...listing,currency:'USD' },'en','TASK').detail,summary.title)
  assert.match(alertCopy({ ...listing,basis:'HOURLY' },'en','TASK').detail,/1,000.01 RSD per hour/)
  assert.match(alertCopy({ ...listing,basis:'PER_PERSON' },'sl','TASK').detail,/1.000,01 RSD na osebo/)
})

test('all supported events have eight localized headlines, sensitive actions stay inside the app', () => {
  const cues = [
    'MESSAGE','TASK_MATCH','APPLICATION','OFFER','SELECTION','AGREEMENT','QUESTION','ANSWER',
    'REVIEW','REMINDER','SUPPORT','ACCOUNT','DECLINED','SUBMITTED','CONFIRMED','AUTO_CONFIRMED',
    'WITHDRAWN','TASK_CANCELLED','TASK_UNAVAILABLE','APPLICATION_UNAVAILABLE',
    'PROBLEM','CANCEL_PROPOSED','CANCEL_ACCEPTED','CANCELLED','CANCEL_DECLINED','CANCEL_EXPIRED','CANCEL_RETRACTED',
  ]
  for (const language of languages) {
    const fallback = alertCopy(undefined,language).headline
    for (const cue of cues) {
      const inbox = alertCopy({ cue },language,'PLACE',true).headline
      const locked = alertCopy({ cue },language).headline
      assert.ok(inbox && locked && inbox !== fallback && locked !== fallback,language + ' ' + cue)
      if (cue.startsWith('CANCEL') || cue === 'PROBLEM') {
        assert.equal(locked,alertCopy({ cue:'AGREEMENT' },language).headline)
        assert.notEqual(locked,inbox)
      }
      if (['DECLINED','WITHDRAWN','TASK_CANCELLED','TASK_UNAVAILABLE','APPLICATION_UNAVAILABLE'].includes(cue)) {
        const device=alertCopy({...summary,cue},language,'PLACE')
        assert.equal(device.detail,'')
        assert.equal(device.headline,locked)
        assert.notEqual(locked,inbox)
        if (language === 'sr-Latn') assert.equal(locked,'Proverite prijavu')
        else if (language === 'sr-Cyrl') assert.equal(locked,'Проверите пријаву')
        else assert.equal(locked,alertCopy({ cue:'APPLICATION' },language).headline)
      }
    }
  }
})

const id = (i:number) => '0a234567-89ab-cdef-0123-' + String(i).padStart(12,'0')
function message(i:number):Send {
  return { ...send,eventId:id(i),lease:id(i+5000),priority:i%3,language:languages[i%languages.length],
    token:'ExpoPushToken[synthetic_device_'+i+']',preview:i%2?'PLACE':'SUMMARY',
    summary:{ ...summary,title:i%3?'Osvežavanje zidova':'Prenos stvari',cue:i%3?'TASK_MATCH':'MESSAGE' } }
}
function prior(i:number):Receipt {
  return {eventId:id(i+10000),lease:id(i+15000),ticket:'old-ticket-'+i}
}

test('one message uses the batch path and supports either documented ticket representation',async()=>{
  const ticket = { status:'ok',id:receipt.ticket }
  for(const data of [ticket,[ticket]])
    assert.deepEqual(await transport('send',[send],'test',mock({data})),[{result:'TICKET',ticket:receipt.ticket}])
  for(const response of [mock({data:{}}),mock({},502),async()=>{throw Error('offline')}]) {
    assert.deepEqual(await transport('send',[send],'test',response),[{result:'UNCERTAIN'}])
    assert.deepEqual(await transport('receipt',[receipt],'test',response),[{result:'PENDING'}])
  }
  assert.deepEqual(await transport('send',[send],'test',mock({},400)),[{result:'REJECTED'}])
  assert.deepEqual(await transport('send',[send],'test',mock({},429)),[{result:'RATE_LIMIT'}])
})

test('rejection and malformed inputs never shift later outcomes or enter another envelope',async()=>{
  const jobs = [message(1),{...message(2),ttl:0},message(3),{...message(4),token:'private'},message(5)]
  const bodies:unknown[]=[]
  const network:typeof fetch=async(_url,init)=>{
    bodies.push(JSON.parse(String(init?.body)))
    return Response.json({data:[{status:'ok',id:'first-ticket'},{status:'error',details:{error:'DeviceNotRegistered'}},
      {status:'ok',id:'fifth-ticket'}]})
  }
  assert.deepEqual(await transport('send',jobs,'test',network),[
    {result:'TICKET',ticket:'first-ticket'},{result:'REJECTED'},{result:'DEVICE_GONE'},
    {result:'REJECTED'},{result:'TICKET',ticket:'fifth-ticket'},
  ])
  assert.deepEqual(bodies,[[envelope(jobs[0]),envelope(jobs[2]),envelope(jobs[4])]])
  assert.doesNotMatch(JSON.stringify(bodies),/private|hidden|lease|765432109|45\.25|19\.86/)
  for(const invalid of [[{...send,lease:'bad'}],[{...send,eventId:'bad'}],[receipt],[send,send],
    Array.from({length:101},(_,i)=>message(i))]) {
    assert.ok((await transport('send',invalid,'test',network)).every(({result})=>result==='UNCERTAIN'))
  }
  await transport('receipt',[send,{...receipt,ticket:'?'}],'test',network)
  await transport('send',[send],'',network)
  assert.equal(bodies.length,1)
})

test('untrustworthy send responses cannot reassign a ticket or revoke the wrong device',async()=>{
  const jobs=[message(1),message(2),message(3)]
  const a={status:'ok',id:'receipt-first'},b={status:'ok',id:'receipt-last'}
  const bad={status:'error',details:{error:'DeviceNotRegistered'}}
  for(const data of [[bad,a],[bad,a,b,a],bad,{0:bad,1:a,2:b}]) {
    const reports=await transport('send',jobs,'test',mock({data}))
    assert.deepEqual(reports.map(x=>x.result),['UNCERTAIN','UNCERTAIN','UNCERTAIN'])
  }
  const duplicate=await transport('send',jobs,'test',mock({data:[a,b,a]}))
  assert.deepEqual(duplicate,[{result:'UNCERTAIN'},{result:'TICKET',ticket:b.id},{result:'UNCERTAIN'}])
  const partial=await transport('send',jobs,'test',mock({data:[a,null,b]}))
  assert.deepEqual(partial,[{result:'TICKET',ticket:a.id},{result:'UNCERTAIN'},{result:'TICKET',ticket:b.id}])
})

test('receipts are matched by ID even when unordered, missing, extraneous or rejected',async()=>{
  const jobs=[prior(1),prior(2),prior(3),prior(4)]
  const data={
    [jobs[3].ticket]:{status:'ok'},other:{status:'ok'},[jobs[2].ticket]:{status:'error',details:{error:'DeviceNotRegistered'}},
    [jobs[0].ticket]:{status:'ok'},
  }
  assert.deepEqual((await transport('receipt',jobs,'test',mock({data}))).map(x=>x.result),
    ['PROVIDER_ACCEPTED','PENDING','DEVICE_GONE','PROVIDER_ACCEPTED'])
  for(const [error,result] of Object.entries({
    DeviceNotRegistered:'DEVICE_GONE',MessageRateExceeded:'RATE_LIMIT',MessageTooBig:'PAYLOAD',
    MismatchSenderId:'CREDENTIALS',InvalidCredentials:'CREDENTIALS',Unknown:'REJECTED',
  })) {
    const entry={status:'error',details:{error}}
    assert.deepEqual(await transport('send',[send],'test',mock({data:[entry]})),[{result}])
    assert.deepEqual(await transport('receipt',[receipt],'test',mock({data:{[receipt.ticket]:entry}})),[{result}])
  }
})

const testKey = 'only-synthetic-job-test'.repeat(2)
const request = (secret = testKey) => new Request('http://127.0.0.1/functions/v1/push',{
  method: 'POST',headers: { 'x-uskoci-job': secret },
})
const config: WorkerConfig = {
  base: 'https://test.supabase.co', service: 'synthetic-service', secret: testKey, access: 'synthetic-access',
  enabled: true,network: async () => { throw Error('Network must remain outside these tests') },
}

test('off by default, rejects wrong secret, local endpoint and missing setup before claiming', async () => {
  let calls = 0
  const network: typeof fetch = async () => { calls++; return new Response(null) }
  for (const [opts,expected] of [
    [{ enabled: false },404],[{ access: '' },503],[{ expoAuth:'token',access:'' },503],
    [{ expoAuth:'standard' },503],[{ expoAuth:'other' },503],[{ expoAuth:'' },503],
    [{ expoAuth:'standard',access:' ' },503],[{ access:'\t' },503],[{ service:'\n' },503],[{ secret: '' },403],[{ base: 'http://127.0.0.1:57521' },503],
  ] as const) {
    assert.equal((await worker(request(),{ ...config,...opts,network })).status,expected)
  }
  assert.equal((await worker(request('wrong'),{ ...config,network })).status,403)
  assert.equal(calls,0)
})

test('only empty scheduler calls can start a shared send and receipt pass',async()=>{
  const actions:string[]=[]
  const network:typeof fetch=async(_url,init)=>{
    actions.push(JSON.parse(String(init?.body)).action)
    return Response.json([])
  }
  const invoke=(req:Request)=>worker(req,{ ...config,network })
  const {url,headers}=request()
  for (const body of [
    '[]','null','{}\n','{"limit":1}',JSON.stringify({eventId:send.eventId}),
    '{"action":"single_target"}','{"action":"single_target_receipt"}',
    new Uint8Array([255]),
  ]) {
    assert.equal((await invoke(new Request(url,{method:'POST',headers,body}))).status,400)
  }
  assert.equal((await invoke(new Request(url+'?id=one',{method:'POST',headers}))).status,400)
  const unauthorized=new Request(request('wrong'),{body:'{"id":"one"}'})
  assert.equal((await invoke(unauthorized)).status,403)
  assert.equal(unauthorized.bodyUsed,false)
  assert.deepEqual(actions,[])
  for (const body of [undefined,'','{}']) {
    assert.equal((await invoke(new Request(url,{method:'POST',headers,body}))).status,200)
    assert.deepEqual(actions.splice(0).sort(),['receipt_batch','send_batch'])
  }
})

test('a lost finish retries only the identical lease list, stale acknowledgements are not counted',async()=>{
  const jobs=[message(1),message(2)]
  const attempts:unknown[]=[]
  const uploads:unknown[]=[]
  let claimed=false
  const network:typeof fetch=async(url,init)=>{
    const data=JSON.parse(String(init?.body))
    if (String(url).endsWith('/send')) {
      uploads.push(data)
      return Response.json({data:[{status:'ok',id:'first-ticket'},{status:'ok',id:'last-ticket'}]})
    }
    if (data.action==='send_batch' && !claimed) {
      claimed=true
      return Response.json([jobs[0],{skipped:true},jobs[1]])
    }
    if (data.action==='finish_batch') {
      attempts.push(data.body.items)
      if (attempts.length===1) throw Error('Acknowledgement lost')
      return Response.json([{recorded:false},{recorded:true}])
    }
    return Response.json([])
  }
  const response=await worker(request(),{...config,network})
  const rows=jobs.map(({eventId,lease},i)=>({eventId,lease,result:'TICKET',ticket:i?'last-ticket':'first-ticket'}))
  assert.deepEqual(uploads,[jobs.map(envelope)])
  assert.deepEqual(attempts,[rows,rows])
  assert.equal(response.status,200)
  assert.deepEqual(await response.json(),{tickets:1,receipts:0,skipped:1,deferred:1})
})

test('a lost response for the wave is uncertain once, never resent or followed by another claim',
  {timeout:5000}, async()=>{
    for (const loss of ['headers','body','broken']) {
      let sent=0, claimed=0, aborted=false
      const finishes:unknown[]=[]
      const jobs=Array.from({length:100},(_,i)=>message(i))
      if (loss==='broken') jobs[12].token='invalid'
      const network:typeof fetch=async(url,init)=>{
        if (String(url).startsWith('https://exp.host/')) {
          sent++
          init?.signal?.addEventListener('abort',()=>{aborted=true})
          if (loss==='headers') return new Promise<Response>(()=>{})
          if (loss==='body') return new Response(new ReadableStream({start(){}}))
          return new Response('not json')
        }
        const data=JSON.parse(String(init?.body))
        if (data.action==='send_batch') {claimed++;return Response.json(jobs)}
        if (data.action==='finish_batch') {
          finishes.push(data.body.items)
          return Response.json(jobs.map(()=>({recorded:true})))
        }
        return Response.json([])
      }
      const response=await worker(request(),{...config,network,budgetMs:1050})
      assert.equal(response.status,200)
      assert.equal((await response.json()).uncertainBatch,true)
      assert.equal(aborted,loss!=='broken')
      assert.equal(sent,1)
      assert.equal(claimed,1)
      assert.deepEqual(finishes,[jobs.map(({eventId,lease,token})=>
        ({eventId,lease,result:token==='invalid'?'REJECTED':'UNCERTAIN'}))])
    }
    const stalled:typeof fetch=async()=>new Promise<Response>(()=>{})
    assert.deepEqual(await transport('receipt',[receipt],'test',stalled,{timeoutMs:50}),[{result:'PENDING'}])
  })

test('a lost acknowledgement twice cannot claim or submit another group',async()=>{
  const counts={claims:0,uploads:0,finishes:0}
  const network:typeof fetch=async(url,init)=>{
    if (String(url).startsWith('https://exp.host/')) {
      counts.uploads++
      return Response.json({data:[{status:'ok',id:'one-ticket'}]})
    }
    const {action}=JSON.parse(String(init?.body))
    if (action==='send_batch') {counts.claims++;return Response.json([send])}
    if (action==='finish_batch') {counts.finishes++;return Response.json([])}
    return Response.json([])
  }
  const response=await worker(request(),{...config,network})
  assert.equal(response.status,503)
  assert.deepEqual(counts,{claims:1,uploads:1,finishes:2})
})

test('caller cancellation before delivery never starts an Expo request', async()=>{
  const cancel=new AbortController()
  let sent=0
  const network:typeof fetch=async url=>{
    if (String(url).startsWith('https://exp.host/')) sent++
    cancel.abort()
    return Response.json([send])
  }
  const response=await worker(new Request(request(),{signal:cancel.signal}),{...config,network})
  assert.equal(response.status,503)
  await new Promise(resolve=>setTimeout(resolve,0))
  assert.equal(sent,0)
})

test('a malformed SQL batch or lost queue request is not claimed a second time',async()=>{
  for(const mode of ['oversized','network','missingLease']) {
    let attempts=0, external=0
    const network:typeof fetch=async(url,init)=>{
      if (String(url).startsWith('https://exp.host/')) external++
      const {action}=JSON.parse(String(init?.body))
      if (action!=='send_batch') return Response.json([])
      attempts++
      if (mode==='network') throw Error('Lost claim')
      return Response.json(mode==='missingLease'?[{eventId:id(1)}]:Array.from({length:101},(_,i)=>message(i)))
    }
    const response=await worker(request(),{...config,network})
    assert.equal(response.status,503)
    assert.equal(attempts,1)
    assert.equal(external,0)
  }
})

// Two independent synthetic queues. No native registration or external traffic.
async function wave(sends:number,checks:number,refusal?:number|string,budgetMs?:number,
  expoAuth?:'standard'|'token') {
  const claimed=new Map<string,Send|Receipt>()
  const outcomes=new Map<string,Outcome>()
  const posts:number[]=[],lookups:number[]=[]
  const started=performance.now()
  let active=0,peak=0,sent=0,checked=0,rpc=0
  const network:typeof fetch=async(url,init)=>{
    const entered=performance.now()-started
    peak=Math.max(peak,++active)
    await Promise.resolve()
    active--
    const data=JSON.parse(String(init?.body))
    assert.equal(init?.redirect,'error')
    const headers=new Headers(init?.headers)
    if (String(url).startsWith('https://exp.host/')) {
      assert.equal(headers.get('authorization'),expoAuth==='standard'?null:'Bearer '+config.access)
      assert.equal(headers.get('x-uskoci-job'),null)
      assert.equal(headers.get('apikey'),null)
      const isCheck=String(url).endsWith('/getReceipts')
      if (isCheck) {
        lookups.push(data.ids.length)
        assert.deepEqual(Object.keys(data),['ids'])
        for(const ticket of data.ids) assert.equal(ticket,prior(checked++).ticket)
      } else {
        posts.push(entered)
        assert.equal(String(url),'https://exp.host/--/api/v2/push/send')
        assert.ok(Array.isArray(data) && data.length>0 && data.length<=100)
        for(const entry of data) assert.deepEqual(entry,envelope(message(sent++)))
      }
      if (typeof refusal==='number') return new Response(null,{status:refusal})
      const entry=(key:string)=>refusal ? {status:'error',details:{error:refusal}} : {status:'ok',id:'issued-'+key}
      return Response.json({data:isCheck
        ? Object.fromEntries(data.ids.map((ticket:string)=>[ticket,entry(ticket)]).reverse())
        : data.map((value:{data:{eventId:string}})=>entry(value.data.eventId))})
    }
    rpc++
    assert.equal(String(url),config.base+'/rest/v1/rpc/uskoci_push_service')
    assert.equal(headers.get('authorization'),'Bearer '+config.service)
    assert.equal(headers.get('apikey'),config.service)
    if(data.action==='finish_batch') {
      const {items}=data.body
      assert.ok(items.length>0 && items.length<=100)
      for(const item of items) {
        assert.ok(claimed.has(item.eventId))
        assert.equal(item.lease,claimed.get(item.eventId)?.lease)
        assert.equal(outcomes.has(item.eventId),false)
        const fields=['eventId','lease','result']
        if(item.result==='TICKET') {
          fields.push('ticket')
          assert.equal(item.ticket,'issued-'+item.eventId)
        }
        assert.deepEqual(Object.keys(item).sort(),fields)
        outcomes.set(item.eventId,item)
      }
      return Response.json(items.map(()=>({recorded:true})))
    }
    const isSend=data.action==='send_batch'
    assert.ok(isSend || data.action==='receipt_batch')
    assert.deepEqual(data.body,{limit:100})
    const rows=Array.from({length:Math.min(100,isSend?sends-sent:checks-checked)},(_,i)=>
      isSend?message(sent+i):prior(checked+i))
    for (const row of rows) {
      assert.equal(claimed.has(row.eventId),false)
      claimed.set(row.eventId,row)
    }
    return Response.json(rows)
  }
  const response=await worker(request(),{
    ...config,network,budgetMs,expoAuth,access:expoAuth==='standard'?'':config.access,
  })
  const summary=await response.json()
  assert.equal(response.headers.get('cache-control'),'no-store')
  assert.ok(peak<=2)
  assert.equal(claimed.size,outcomes.size)
  assert.equal(claimed.size,sent+checked)
  return {sent,checked,rpc,posts,lookups,elapsed:Math.round(performance.now()-started),peak,status:response.status,
    summary,outcomes:[...outcomes.values()].map(x=>x.result)}
}

test('only explicit standard mode omits the Expo header on both routes, without changing database auth',async()=>{
  for (const mode of ['standard','token'] as const) {
    const ok=await wave(1,1,undefined,undefined,mode)
    assert.equal(ok.status,200)
    assert.deepEqual(ok.summary,{tickets:1,receipts:1,skipped:0,deferred:0})
    const rejected=await wave(125,125,403,undefined,mode)
    assert.equal(rejected.status,503)
    assert.equal(rejected.summary.stopped,'CREDENTIALS')
    assert.equal(rejected.posts.length,1)
    assert.equal(rejected.lookups.length,1)
  }
})

test('1,000 sends and 1,000 older receipts use independent batches and leave excess work unclaimed',async t=>{
  const run=await wave(1037,1000)
  assert.equal(run.status,200)
  assert.deepEqual(run.summary,{tickets:1000,receipts:1000,skipped:0,deferred:0})
  assert.equal(run.posts.length,10)
  assert.deepEqual(run.lookups,Array(10).fill(100))
  assert.equal(run.rpc,41) // 20 claims, 20 acknowledgements, one empty receipt read
  assert.equal(1037-run.sent,37)
  for (let i=1;i<run.posts.length;i++) {
    assert.ok(run.posts[i]-run.posts[i-1]>=245)
    if (i>=6) assert.ok(run.posts[i]-run.posts[i-6]>=1000)
  }
  t.diagnostic(JSON.stringify({sent:run.sent,checked:run.checked,providerPosts:run.posts.length+run.lookups.length,
    rpc:run.rpc,left:1037-run.sent,peak:run.peak,elapsedMs:run.elapsed,startsMs:run.posts.map(Math.round)}))
  const delayed=await wave(0,1234)
  assert.equal(delayed.checked,1200)
  assert.equal(1234-delayed.checked,34)
  assert.equal((await wave(0,0)).rpc,2)
})

test('late starts leave time for both acknowledgements and preserve unclaimed jobs',async()=>{
  const run=await wave(1000,0,undefined,1400)
  assert.equal(run.status,200)
  assert.ok(run.sent>=200 && run.sent<=400)
  assert.equal(run.summary.tickets,run.sent)
})

test('systemic HTTP refusal stops both lanes, settles in-flight leases and reports only the reason',async()=>{
  for(const code of [401,403,429]) for(const [pending,due] of [[250,0],[0,250],[250,250]]) {
    const result=await wave(pending,due,code)
    const stopped=code===429?'RATE_LIMIT':'CREDENTIALS'
    assert.equal(result.status,503)
    assert.equal(result.sent,Math.min(pending,100))
    assert.equal(result.checked,Math.min(due,100))
    assert.deepEqual(result.summary,{tickets:0,receipts:0,skipped:0,deferred:result.sent+result.checked,stopped})
    assert.equal(result.outcomes.filter(x=>x==='PENDING').length,result.checked)
    assert.equal(result.outcomes.filter(x=>x===stopped).length,result.sent)
  }
})

test('individual device errors do not stop the batch or other devices',async()=>{
  for(const reason of ['DeviceNotRegistered','MessageRateExceeded','InvalidCredentials','MismatchSenderId']) {
    const result=await wave(103,102,reason)
    assert.equal(result.status,200)
    assert.equal(result.sent,103)
    assert.equal(result.checked,102)
    const failures=['InvalidCredentials','MismatchSenderId'].includes(reason)?{credentialErrors:205}:{}
    assert.deepEqual(result.summary,{tickets:0,receipts:0,skipped:0,deferred:205,...failures})
  }
})
