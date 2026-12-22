import assert from 'node:assert/strict'
import test from 'node:test'
import { worker as push } from '../../supabase/functions/push/transport.ts'
import { worker as maintenance } from '../../supabase/functions/maintenance/worker.ts'
import { runWorker } from '../../supabase/functions/_shared/signal.ts'

const base='https://test-worker.supabase.co'
const ticket='b3225140-a91f-45c2-9445-a710dadf3fbf'
const receipt='86b87cd9-e397-4eaa-8647-ea39b2f371f9'
const request=(headers:Record<string,string>={}, body='{}', query='')=>
  new Request(base+'/functions/v1/worker'+query,{ method:'POST', headers:{'x-uskoci-wake':ticket,...headers}, body })

function fake(lane='push', grant:unknown={receipt,delayMs:0}, finish:unknown=true) {
  const history:string[]=[]
  const settlement:boolean[]=[]
  let used=false
  const network:typeof fetch=async (input,init)=>{
    const {action,body}=JSON.parse(String(init?.body))
    assert.equal(String(input),base+'/rest/v1/rpc/uskoci_'+(action.endsWith('_batch')?'push_service':
      action==='claim'?'media_service':'maintenance'))
    assert.equal(init?.method,'POST')
    assert.equal(new Headers(init.headers).get('Authorization'),'Bearer private-test')
    assert.equal(init.redirect,'error')
    history.push(action)
    if (action==='take_signal') {
      assert.deepEqual(body,{lane,ticket})
      if (used) return Response.json(false)
      used=true
      return Response.json(grant)
    }
    if (action==='settle_signal') {
      assert.deepEqual(body,{lane,ticket:receipt,ok:body.ok})
      settlement.push(body.ok)
      return Response.json(finish)
    }
    if (['claim','auth_work','send_batch','receipt_batch'].includes(action)) return Response.json([])
    if (action==='housekeeping') return Response.json({completed:0})
    throw Error('Unexpected operation')
  }
  const config={base,service:'private-test',access:'',expoAuth:'standard',network,
    secret:'direct-only-'.repeat(4),purge:true,enabled:true,signals:true}
  return {config,history,settlement}
}

test('closed and ambiguous routes never open a queue',async()=>{
  const {config,history}=fake()
  assert.equal((await push(request(),{...config,enabled:false})).status,404)
  assert.equal((await push(request(),{...config,signals:false})).status,403)
  assert.equal((await push(request({'x-uskoci-job':config.secret}),config)).status,403)
  assert.equal((await push(request({'x-uskoci-wake':'wrong'}),config)).status,403)
  assert.equal((await push(request({},'{"user":"ignored"}'),config)).status,400)
  assert.equal((await push(request({},'{}','?id=ignored'),config)).status,400)
  assert.equal((await push(request(),{...config,base:'https://invalid.invalid'})).status,503)
  assert.deepEqual(history,[])
})
test('one accepted signal drains both lanes, returns no data and cannot be replayed',async()=>{
  const {config,history,settlement}=fake()
  const result=await push(request(),config)
  assert.equal(result.status,204)
  assert.equal(await result.text(),'')
  assert.deepEqual(history,['take_signal','send_batch','receipt_batch','settle_signal'])
  assert.deepEqual(settlement,[true])
  assert.equal((await push(request(),config)).status,403)
  assert.equal(history.length,5)
})
test('the existing tick never recurs in the signaled cleanup pass',async()=>{
  const {config,history,settlement}=fake('maintenance')
  assert.equal((await maintenance(request(),config)).status,204)
  assert.deepEqual(history,['take_signal','claim','auth_work','housekeeping','settle_signal'])
  assert.deepEqual(settlement,[true])
})
test('an invalid, expired or repeated receipt does not start delivery',async()=>{
  for (const grant of [ticket,false,true,[],{},'not-a-ticket',{receipt:ticket,delayMs:0},{receipt,delayMs:-1},
    {receipt,delayMs:2101},{receipt,delayMs:0.3},{receipt,delayMs:'1'}]) {
    const {config,history}=fake('push',grant)
    assert.equal((await push(request(),config)).status,grant===false?403:503)
    assert.deepEqual(history,['take_signal'])
  }
})
test('lost acknowledgement and rejected credentials never issue a second send',async()=>{
  for (const fail of ['ack','transport','provider','throw','uncertain']) {
    const {config,history,settlement}=fake('push',{receipt,delayMs:0},fail!=='ack')
    let count=0
    const result=await runWorker(request(),config,'push',async fromDb=>{
      assert.ok(fromDb)
      count++
      if (fail==='throw') throw Error('broken')
      if (fail==='transport') return new Response(null,{status:503})
      return Response.json({credentialErrors:fail==='provider'?1:0,uncertainBatch:fail==='uncertain'})
    })
    assert.equal(result.status,503)
    assert.equal(count,1)
    assert.deepEqual(settlement,[fail==='ack'])
    assert.deepEqual(history,['take_signal','settle_signal'])
  }
})

test('waiting for the grouping window is bounded and respects cancellation',async()=>{
  const {config,history,settlement}=fake('push',{receipt,delayMs:20})
  const incoming=request()
  const operation=runWorker(incoming,config,'push',async()=>Response.json({}))
  assert.equal((await operation).status,204)
  assert.deepEqual(history,['take_signal','settle_signal'])
  assert.deepEqual(settlement,[true])
  const pending=fake('push',{receipt,delayMs:30})
  const controller=new AbortController()
  const req=new Request(request(),{signal:controller.signal})
  let ran=false
  const stopped=runWorker(req,pending.config,'push',async()=>{ran=true;return Response.json({})})
  setTimeout(()=>controller.abort(),10)
  assert.equal((await stopped).status,503)
  assert.equal(ran,false)
  assert.deepEqual(pending.settlement,[false])
})
