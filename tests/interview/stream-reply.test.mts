import test from 'node:test'
import assert from 'node:assert/strict'
import { setImmediate as turn } from 'node:timers/promises'
import { requestInterview } from '../../src/data/interview-stream.ts'

const build={url:'https://fixture.invalid',publishableKey:'fixture'}
const packet={draftId:'draft',requestId:'same',version:2,text:'Dopuna',role:'NEED'}
const result={id:packet.draftId,state:'DONE',draft:{turns:[{reply:'Ćao 👋'}]}}
const headers={'content-type':'application/x-ndjson; charset=UTF-8'}
const preview=(text:string)=>JSON.stringify({type:'preview',text})+'\r\n'
const complete=JSON.stringify({type:'result',value:result})
const error=(status:number)=>({type:'error',status,value:{error:'UNAVAILABLE'}})
const utf8=new TextEncoder()
const noop=()=>{}
function flow() {
  let controller!:ReadableStreamDefaultController<Uint8Array>
  const response=new Response(new ReadableStream<Uint8Array>({start(c){controller=c}}),{headers})
  const push=(value:Uint8Array|string)=>controller.enqueue(typeof value==='string'?utf8.encode(value):value)
  const seen:string[]=[]
  const receipt=requestInterview(async()=>response,build,packet,'synthetic',text=>seen.push(text))
  return {push,seen,receipt,close:()=>controller.close()}
}

test('one request carries the same id, a transient capability and auth headers, JSON still works',async()=>{
  const raw=JSON.stringify(packet)
  let calls=0
  const reply=await requestInterview(async(url,init)=>{
    calls++
    assert.equal(url,build.url+'/functions/v1/interview')
    assert.equal(init.method,'POST')
    assert.equal(init.credentials,'omit')
    assert.equal(init.redirect,'error')
    assert.deepEqual(JSON.parse(init.body),{...packet,streamReply:true})
    assert.equal(init.headers.Authorization,'Bearer synthetic')
    assert.equal(init.headers.apikey,build.publishableKey)
    return Response.json(result)
  },build,packet,'synthetic',()=>assert.fail('Unexpected preview'))
  assert.deepEqual(reply,{type:'result',value:result})
  assert.equal(JSON.stringify(packet),raw)
  assert.equal(calls,1)
})

test('UTF-8 split at every byte, full cumulative prefixes and terminal result without waiting for EOF',async()=>{
  const {push,seen,receipt}=flow()
  for(const byte of utf8.encode(preview('Ћао 👋'))) push(Uint8Array.of(byte))
  await turn()
  assert.deepEqual(seen,['Ћао 👋'])
  push('\r\n'+preview('Ћао 👋')+preview('Ћао 👋 с')+preview('Ћао 👋 свима.'))
  await turn()
  assert.deepEqual(seen,['Ћао 👋','Ћао 👋 свима.'])
  push(preview('Друго')+preview('Ћао')+preview('Ћао 👋 свима.'+'a'.repeat(4000)))
  await turn()
  assert.equal(seen.length,2)
  push(complete+'\n')
  assert.deepEqual(await receipt,{type:'result',value:result})
})

test('a buffered terminal line wins over a preview, also with a missing final newline',async()=>{
  for(const terminal of [complete,JSON.stringify(error(409))]) {
    const {push,seen,receipt}=flow()
    push(preview('Proba')+terminal+'\n')
    assert.deepEqual(await receipt,JSON.parse(terminal))
    assert.deepEqual(seen,[])
    const last=flow()
    last.push(terminal)
    last.close()
    assert.deepEqual(await last.receipt,JSON.parse(terminal))
  }
})

test('premature EOF, non-JSON, invalid terminal events and malformed UTF-8 never become successful receipts',async()=>{
  for(const value of [new Response('html'),new Response(preview('Deo'),{headers}),
    new Response(new Uint8Array([0xff,10]),{headers}), new Response(complete.slice(0,-2),{headers}),
    new Response('{"type":"result"}\n',{headers}),new Response(JSON.stringify(error(200)),{headers}),
    new Response(JSON.stringify(error(700)),{headers}),new Response(JSON.stringify({type:'unknown'}),{headers})]) {
    await assert.rejects(requestInterview(async()=>value,build,packet,'synthetic',noop))
  }
})

test('standard and streamed error bodies preserve the HTTP status',async()=>{
  for(const status of [400,401,408,409,429,499,502,504]){
    const payload=error(status)
    for(const response of [Response.json(payload.value,{status}),new Response(JSON.stringify(payload)+'\n',{headers})]){
      const reply=await requestInterview(async()=>response,build,packet,'synthetic',noop)
      assert.deepEqual(reply,payload)
    }
  }
})

test('the 50 s timeout covers a hung connection and a stalled body, never opening a second connection',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  for (const open of [false,true]) {
    let calls=0
    let signal:AbortSignal|undefined
    const receipt=requestInterview(async(_,init)=>{
      calls++;signal=init.signal
      if (!open) return new Promise<Response>(()=>{})
      return new Response(new ReadableStream<Uint8Array>({start(c){c.enqueue(utf8.encode(preview('Deo')))}}),{headers})
    },build,packet,'synthetic',noop)
    await turn()
    t.mock.timers.tick(49_999)
    assert.equal(signal?.aborted,false)
    const expected=assert.rejects(receipt,/INTERVIEW_INTERRUPTED/)
    t.mock.timers.tick(1)
    await expected
    assert.equal(signal?.aborted,true)
    assert.equal(calls,1)
  }
})
