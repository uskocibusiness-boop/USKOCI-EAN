import assert from 'node:assert/strict'
import test from 'node:test'
import { sendMessageRpc, type MessageIntent } from '../../src/data/message-send.ts'

const requestId='one-intention'
const intent:MessageIntent={userId:'author',threadId:'room',active:()=>true}
const session=(user='author',token='fixture')=>({user:{id:user},access_token:token})
const text={id:'room',kind:'TEXT',text:'Primer'}
const timeout={status:504,error:{code:'PGRST003',message:'pool'},data:null}
const saved={status:200,error:null,data:{id:'one-post',position:42}}
type Result=typeof timeout|typeof saved

function transport(responses:Result[]) {
  const sent:{op:string;body:Record<string,unknown>;request_id:string}[]=[]
  const headers:string[]=[]
  function create(params:typeof sent[number]) {
    sent.push(structuredClone(params))
    const result=responses.shift()
    assert.ok(result,'unexpected extra request')
    return Object.assign(Promise.resolve(result),{
      setHeader(name:string,value:string){assert.equal(name,'Authorization');headers.push(value)},
    })
  }
  return {sent,headers,create}
}

test('one pool retry uses the same UUID, immutable text or media and quote, and refreshed owner credentials',async()=>{
  for (const original of [text,{id:'room',kind:'MESSAGE_PHOTO',mediaId:'photo',replyTo:'source'},
    {id:'room',kind:'MESSAGE_VOICE',mediaId:'voice'}]) {
    const body={...original}
    const {sent,headers,create}=transport([timeout,saved])
    let calls=0
    const result=await sendMessageRpc(body,requestId,intent,async()=>session('author','test-'+(++calls)),create,
      async ms=>{assert.ok(ms>=500&&ms<2000);body.id='other-room'})
    assert.deepEqual(sent,[0,1].map(()=>({op:'messages.send',body:original,request_id:requestId})))
    assert.deepEqual(headers,['Bearer test-1','Bearer test-2'])
    assert.equal(result,saved)
  }
})

test('never retry an ambiguous 504, network error, 429, permission error, successful send or non-504 PGRST003',async()=>{
  for (const reply of [saved,...[0,401,403,429,500,503].map(status=>({...timeout,status})),
    {...timeout,error:{code:'GATEWAY_TIMEOUT',message:'PGRST003'}}]) {
    const {sent,create}=transport([reply])
    assert.equal(await sendMessageRpc(text,requestId,intent,async()=>session(),create,async()=>assert.fail()),reply)
    assert.equal(sent.length,1)
  }
  const {sent,create}=transport([timeout,timeout])
  assert.equal(await sendMessageRpc(text,requestId,intent,async()=>session(),create,async()=>{}),timeout)
  assert.equal(sent.length,2)
})

test('a switch, sign-out, stopped visit or stale timer leaves the original failure for manual retry',async()=>{
  for (const reason of ['switch','sign-out','auth-error','left','during-auth','late']) {
    let active=true
    const {sent,create}=transport([timeout])
    let reads=0
    const current=async()=>{
      if (!reads++) return session()
      if (reason==='switch') return session('other')
      if (reason==='sign-out') return null
      if (reason==='auth-error') throw new Error('session unavailable')
      if (reason==='during-auth') active=false
      return session()
    }
    const now=Date.now
    try {
      const result=await sendMessageRpc(text,requestId,{...intent,active:()=>active},current,create,async()=>{
        if (reason==='left') active=false
        if (reason==='late') Date.now=()=>now()+20_000
      })
      assert.equal(result,timeout)
      assert.equal(sent.length,1)
    } finally { Date.now=now }
  }
})

test('no initial dispatch for a stale thread, account or inactive composer',async()=>{
  const {sent,create}=transport([])
  for (const stale of [{...intent,threadId:'another'}, {...intent,userId:'another'}, {...intent,active:()=>false}]) {
    assert.equal(await sendMessageRpc(text,requestId,stale,async()=>session(),create),undefined)
  }
  assert.equal(sent.length,0)
})
