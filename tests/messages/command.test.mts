import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import * as auth from '../../src/data/account-action.ts'
import * as send from '../../src/data/message-send.ts'
import { failedRead, pauseComposer } from '../../src/messages/refresh.ts'

// Exercise one mounted useCommand instance and real RPC wrappers. The SDK,
// React storage and UUID source are local fixtures, with no network or timers.
function load(file:string, imports:Record<string,unknown>) {
  const source=readFileSync(new URL('../../src/data/'+file,import.meta.url),'utf8')
  const js=ts.transpileModule(source,{fileName:file,compilerOptions:{
    target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText
  const api={}
  new Function('exports','require',js)(api,(key:string)=>{assert.ok(key in imports,key);return imports[key]})
  return api
}
const success={status:200,error:null,data:{id:'post',position:1}}
const fail=(status:number,code='GATEWAY')=>({status,error:{code,message:'CHAT_CLOSED'},data:null})
const intent={userId:'a',threadId:'thread',active:()=>true}
const message={id:'thread',kind:'TEXT',text:'Primer'}

function setup(...responses:unknown[]) {
  const packets:{request_id:string;body:unknown}[]=[]
  let serial=0
  const client={
    auth:{getSession:async()=>({data:{session:{user:{id:'a'},access_token:'fixture'}}})},
    rpc(_name:string,params:typeof packets[number]){
      packets.push(structuredClone(params))
      assert.ok(responses.length,'unexpected RPC')
      return Object.assign(Promise.resolve(responses.shift()),{setHeader:()=>{}})
    },
  }
  const crypto={randomUUID:()=>String(++serial)}
  const rpc=load('rpc.ts',{'expo-crypto':crypto,'./client':{backend:()=>client},
    './account-action.ts':auth,'./message-send.ts':send}) as typeof import('../../src/data/rpc.ts')
  const {useCommand}=load('requests.ts',{'expo-crypto':crypto,'./rpc':rpc,
    '@tanstack/react-query':{useQueryClient:()=>({})},
    react:{useCallback:(fn:unknown)=>fn,useRef:(current:unknown)=>({current}),useState:()=>[undefined,()=>{}]},
  }) as typeof import('../../src/data/requests.ts')
  return {rpc,packets,...useCommand()}
}

test('ambiguous RPCs keep a message ID until explicit retry succeeds, including after a cancelled attempt',async()=>{
  for(const first of [fail(0),fail(408),fail(499),fail(504),
    ...[null,{}, {id:'post'},{id:'post',position:0},{id:' ',position:2},{id:'post',position:1.5}].map(data=>({...success,data}))]) {
    const {run,packets}=setup(first,success,success)
    assert.equal(await run('messages.send',message,[],intent),undefined)
    assert.equal(packets.length,1)
    assert.equal(await run('messages.send',message,[],{...intent,active:()=>false}),undefined)
    assert.equal(packets.length,1)
    assert.deepEqual(await run('messages.send',message,[],intent),success.data)
    assert.deepEqual(packets[0],packets[1])
    await run('messages.send',message,[],intent)
    assert.notEqual(packets[2].request_id,packets[0].request_id)
  }
})

test('a timeout does not send again or change an attachment or quote',async()=>{
  for(const kind of ['MESSAGE_PHOTO','MESSAGE_VOICE']) {
    const {run,packets}=setup(fail(499),success)
    const body={id:'thread',kind,mediaId:'original',replyTo:'parent'}
    await run('messages.send',body,[],intent)
    assert.equal(packets.length,1)
    await run('messages.send',body,[],intent)
    assert.deepEqual(packets[0],packets[1])
    assert.deepEqual(packets[1].body,body)
  }
})

test('another payload starts a new intention and unrelated writes never auto-retry on pool exhaustion',async()=>{
  const {run,packets}=setup(fail(408),success,fail(504,'PGRST003'),success)
  await run('messages.send',message,[],intent)
  await run('messages.send',{...message,text:'Drugo'},[],intent)
  assert.notEqual(packets[0].request_id,packets[1].request_id)
  await run('applications.apply',{taskId:'task'})
  assert.equal(packets.length,3)
  await run('applications.apply',{taskId:'task'})
  assert.deepEqual(packets[2],packets[3])
})

test('a timeout pauses a private editor, while access denial discards it',async()=>{
  for(const status of [408,499,504,401,403,400]){
    const {rpc}=setup(fail(status,status===400?'P0001':'GATEWAY'))
    const error=await rpc.read('messages.thread').then(()=>assert.fail(),failure=>failure)
    const state={isError:true,isFetchNextPageError:false,error}
    const timedOut=[408,499,504].includes(status)
    assert.ok(error instanceof rpc.Failure)
    assert.equal(error.uncertain,timedOut)
    assert.equal(failedRead(state),true)
    assert.equal(pauseComposer('thread',state,{id:'thread',kind:'AGREEMENT',writable:true}),timedOut)
    assert.equal(failedRead({...state,isFetchNextPageError:true}),!timedOut)
    if(status===400)assert.equal(error.code,'CHAT_CLOSED')
    if(status===401)assert.equal(error.code,'SESSION_EXPIRED')
  }
})
