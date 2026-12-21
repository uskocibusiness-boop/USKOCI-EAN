import test from 'node:test'
import assert from 'node:assert/strict'
import type { Draft, PendingTurn } from '../../src/interview/models.ts'
import { verifiedTurn } from '../../src/interview/recovery.ts'
import { turnReceipt, type Transport } from '../../src/interview/submit.ts'

const packet:PendingTurn = {draftId:'first',role:'NEED',version:2,requestId:'request',text:'Zemun',
  chatMediaIds:['a','b'],focus:{field:'places',placeIndex:0}}
const turn = {requestId:packet.requestId,text:packet.text,state:'DONE' as const,focus:packet.focus,
  version:packet.version,at:'',reply:'Da.',chatMediaIds:packet.chatMediaIds}
const draft:Draft = {id:'first',role:'NEED',version:3,turns:[turn],facts:{services:[]},
  market:'RS',stage:'ASK',resultId:null,updatedAt:'',points:[],pointHints:[],missing:[],mediaIds:[],baseProfileVersion:null}
const failure = (code:string,uncertain=false)=>({code,uncertain})
const network = () => {throw failure('NETWORK',true)}
const identity = {user:{id:'owner'},access_token:'synthetic'}
function callbacks(overrides:Partial<Transport>={}) {
  const log:string[]=[]
  const io:Transport = {
    failure,
    async session(){log.push('session');return identity},
    async send(value,token){
      assert.deepEqual(value,packet)
      assert.equal(token,identity.access_token)
      log.push('send')
      return network()
    },
    async status(id){log.push('status:'+id);return {state:'DONE',id:draft.id}},
    async get(id){log.push('get:'+id);return draft},
    ...overrides,
  }
  return {io,log,run:(active=()=>true)=>turnReceipt(io,'owner',packet,active,'send')}
}

test('lost acknowledgement does one read of the exact request, then verifies the turn in its draft',async()=>{
  const {run,log} = callbacks()
  const result = await run()
  assert.equal(result.state,'DONE')
  assert.deepEqual(log,['session','send','status:request','get:first'])
})
test('a verified FAILED draft returns editable input immediately, old responses still read the owned draft',async()=>{
  const failed:Draft = {...draft,version:packet.version,turns:[{...turn,state:'FAILED',reply:null,chatMediaIds:undefined}]}
  const receipt = {state:'FAILED' as const,id:packet.draftId,code:'MODEL_TIMEOUT'}
  const owned = callbacks({send:async()=>({...receipt,draft:failed})})
  assert.deepEqual(await owned.run(),{state:'FAILED',code:receipt.code,draft:failed})
  assert.deepEqual(owned.log,['session'])
  const legacy = callbacks({send:async()=>receipt,get:async id=>{legacy.log.push('get:'+id);return failed}})
  assert.deepEqual(await legacy.run(),{state:'FAILED',code:receipt.code,draft:failed})
  assert.deepEqual(legacy.log,['session','get:first'])
  const wrong = callbacks({send:async()=>({...receipt,draft:{...failed,id:'foreign'}})})
  assert.equal((await wrong.run()).state,'DONE')
  assert.deepEqual(wrong.log,['session','status:request','get:first'])
})
test('an unavailable read, mismatched draft or unsupported status cannot cause a second automatic send',async()=>{
  for (const overrides of [
    {status:async()=>network()},
    {status:async()=>({state:'DONE',id:'another'} as const)},
    {get:async()=>({...draft,turns:[]})},
    {get:async()=>({...draft,role:'WORKER' as const})},
    {get:async()=>({...draft,turns:[{...turn,reply:null}]})},
    {get:async()=>({...draft,turns:[{...turn,chatMediaIds:['b','a']}]})},
    {status:async()=>({state:'UNKNOWN',id:'other'} as const)},
  ]) {
    const {run,log} = callbacks(overrides)
    await assert.rejects(run(),{uncertain:true})
    assert.equal(log.filter(v=>v==='send').length,1)
  }
})
test('guarding the authenticated session prevents one account sending a previous account’s draft',async()=>{
  for (const session of [null,{...identity,user:{id:'other'}},{...identity,access_token:''}]) {
    const {run,log} = callbacks({session:async()=>session})
    assert.equal((await run()).state,'REJECTED')
    assert.deepEqual(log,[])
  }
  let active = true
  const {run,log} = callbacks({session:async()=>{ active=false; return identity }})
  await assert.rejects(run(()=>active),{code:'INTERVIEW_UNKNOWN'})
  assert.deepEqual(log,[])
})
test('a known rejection, an uncertain status and malformed success are distinct',async()=>{
  const rejected = callbacks({send:async()=>{throw failure('INVALID_INPUT')}})
  assert.equal((await rejected.run()).state,'REJECTED')
  assert.deepEqual(rejected.log,['session'])
  const invalid = callbacks({send:async()=>({id:'first',state:'DONE',draft:{...draft,turns:[]}})})
  assert.equal((await invalid.run()).state,'DONE')
  assert.deepEqual(invalid.log,['session','status:request','get:first'])
  const unknown = callbacks({status:async()=>({state:'UNKNOWN'})})
  assert.equal((await unknown.run()).state,'UNKNOWN')
  assert.deepEqual(unknown.log,['session','send'])
})
test('a later edit may coexist with a verified historical turn but duplicate and mismatched receipts never qualify',async()=>{
  const changed = {...draft,version:5,turns:[turn,{...turn,requestId:'later'}]}
  assert.equal(verifiedTurn(changed,packet,'DONE'),true)
  assert.equal(verifiedTurn({...draft,turns:[turn,turn]},packet,'DONE'),false)
  assert.equal(verifiedTurn({...draft,version:packet.version},packet,'DONE'),false)
  assert.equal(verifiedTurn({...draft,turns:[{...turn,reply:' '}]},packet,'DONE'),false)
  assert.equal(verifiedTurn(draft,{...packet,focus:{field:'places',placeIndex:1}},'DONE'),false)
  assert.equal(verifiedTurn(draft,{...packet,chatMediaIds:undefined},'DONE'),false)
  assert.equal(verifiedTurn(draft,{...packet,chatMediaIds:undefined},'DONE',true),true)
  const {io,log} = callbacks()
  await assert.rejects(turnReceipt(io,'owner',packet,()=>true,'send',true),{code:'INTERVIEW_UNKNOWN'})
  assert.deepEqual(log,[])
})
