import assert from 'node:assert/strict'
import test from 'node:test'
import { playSession, type PlayStatus, type PlayUpdates } from '../../src/updates/play-session.ts'

const available:PlayStatus={state:'available',versionCode:51}
const downloaded:PlayStatus={state:'downloaded',versionCode:51}
function session() {
  let now=1_000
  const actions:string[]=[]
  let receive:((status:PlayStatus)=>void)|undefined
  const bridge:PlayUpdates={
    async check(){ actions.push('check'); return available },
    async start(){ actions.push('start'); return {...available,state:'downloading'} },
    async complete(){ actions.push('complete'); return {state:'unavailable',versionCode:0} },
    addListener(event,send){
      assert.equal(event,'onState')
      assert.equal(receive,undefined)
      receive=send
      return {remove:()=>{ receive=undefined }}
    },
  }
  const updates=playSession(bridge,()=>now)
  return {actions,bridge,updates,tick:(dt:number)=>{now+=dt},listener:()=>receive}
}

test('Play status is shared across home and about, and repeated focus does not poll or launch',async()=>{
  const {actions,updates,tick,listener}=session()
  const unsub=updates.subscribe(()=>{})
  const also=updates.subscribe(()=>{})
  await Promise.all([updates.check(),updates.check(),updates.check()])
  tick(60000)
  await updates.check()
  assert.deepEqual(actions,['check'])
  assert.equal(updates.current().state,'available')
  unsub()
  assert.ok(listener())
  also()
  assert.equal(listener(),undefined)
  tick(31*60_000)
  await updates.check()
  assert.deepEqual(actions,['check','check'])
})

test('download, then installation, each need a separate user action',async()=>{
  const {actions,updates,listener}=session()
  const stop=updates.subscribe(()=>{})
  await updates.activate()
  await updates.check()
  await Promise.all([updates.activate(),updates.activate()])
  assert.equal(updates.current().state,'downloading')
  await updates.activate()
  listener()!(downloaded)
  assert.equal(updates.current().state,'downloaded')
  assert.deepEqual(actions,['check','start'])
  await Promise.all([updates.activate(),updates.activate()])
  assert.deepEqual(actions,['check','start','complete'])
  assert.equal(updates.current().state,'unavailable')
  stop()
})

test('deferral applies to the current version only and cancellation does not relaunch',async()=>{
  const {updates,tick,bridge,actions}=session()
  await updates.check()
  updates.defer()
  assert.equal(updates.current().later,true)
  tick(31*60_000)
  await updates.check()
  assert.equal(updates.current().later,true)
  bridge.start=async()=>({...available,state:'cancelled'})
  await updates.activate()
  assert.equal(updates.current().later,true)
  assert.equal(updates.current().state,'available')
  bridge.check=async()=>({...available,versionCode:52})
  tick(31*60_000)
  await updates.check()
  assert.equal(updates.current().later,false)
  assert.deepEqual(actions,['check','check'])
})

test('no store, failed lookup or invalid version cannot stop entry or restart the app',async()=>{
  const noStore=playSession(null)
  const unsub=noStore.subscribe(()=>{assert.fail('no Play')})
  await noStore.check()
  await noStore.activate()
  unsub()
  assert.equal(noStore.current().state,'unavailable')
  const {updates,bridge,actions,tick}=session()
  bridge.check=async()=>{throw Error('service unavailable')}
  await updates.check()
  assert.equal(updates.current().state,'unavailable')
  tick(31*60_000)
  bridge.check=async()=>({...downloaded,versionCode:0})
  await updates.check()
  await updates.activate()
  assert.deepEqual(actions,[])
})

test('a downloaded update remains optional on resume and can be deferred',async()=>{
  const {updates,bridge,actions}=session()
  bridge.check=async()=>downloaded
  await updates.check()
  updates.defer()
  assert.equal(updates.current().later,true)
  assert.equal(updates.current().state,'downloaded')
  assert.deepEqual(actions,[])
})

test('a delayed lookup cannot undo a download that just finished',async()=>{
  const {updates,tick,bridge,listener}=session()
  const stop=updates.subscribe(()=>{})
  await updates.check()
  tick(31*60_000)
  let resolve!:(value:PlayStatus)=>void
  bridge.check=()=>new Promise(done=>{resolve=done})
  const pending=updates.check()
  assert.equal(updates.current().busy,true)
  listener()!(downloaded)
  resolve(available)
  await pending
  assert.equal(updates.current().state,'downloaded')
  assert.equal(updates.current().busy,false)
  stop()
})

test('a transient Play service failure keeps the existing action usable',async()=>{
  const {updates,tick,bridge,actions}=session()
  bridge.addListener=()=>{throw Error('unsupported')}
  const stop=updates.subscribe(()=>{})
  await updates.check()
  tick(31*60_000)
  bridge.check=async()=>{throw Error('interrupted')}
  await updates.check()
  assert.equal(updates.current().busy,false)
  await updates.activate()
  assert.deepEqual(actions,['check','start'])
  stop()
})

test('older native builds keep flexible even when the new screen requests Home mode',async()=>{
  const {updates,actions}=session()
  await updates.check()
  await updates.activate(true)
  assert.deepEqual(actions,['check','start'])
})

test('returning to the app rechecks managed progress before the normal throttle',async()=>{
  const {updates,bridge,actions}=session()
  bridge.startHome=async()=>({...available,state:'downloading',homeOnly:true})
  bridge.leaveHome=()=>{}
  await updates.check()
  await updates.activate(true)
  assert.equal(updates.installing(),true)
  await updates.check()
  assert.deepEqual(actions,['check'])
  await updates.check(true)
  assert.deepEqual(actions,['check','check'])
  assert.equal(updates.installing(),false)
})

test('a cancellation after progress is final while a completed flexible download wins',async()=>{
  for(const done of [false,true]){
    const {updates,bridge,actions,listener}=session()
    const stop=updates.subscribe(()=>{})
    let finish!:(status:PlayStatus)=>void
    bridge.startHome=()=>new Promise(resolve=>{finish=resolve})
    bridge.leaveHome=()=>{}
    await updates.check()
    const pending=updates.activate(true)
    listener()!(done?downloaded:{...available,state:'downloading',homeOnly:true})
    await updates.check(true)
    finish({...available,state:'cancelled'})
    await pending
    assert.deepEqual(actions,['check'])
    assert.equal(updates.current().later,!done)
    assert.equal(updates.current().state,done?'downloaded':'available')
    stop()
  }
})

test('foreground while starting a flexible fallback preserves the ten-second limit',async()=>{
  const {updates,bridge,actions,tick}=session()
  let finish!:(status:PlayStatus)=>void
  bridge.startHome=()=>new Promise(resolve=>{finish=resolve})
  bridge.leaveHome=()=>{}
  await updates.check()
  const pending=updates.activate(true)
  await updates.check(true)
  finish({...available,state:'downloading'})
  await pending
  await updates.check(true)
  assert.deepEqual(actions,['check'])
  tick(10_000)
  await updates.check()
  assert.deepEqual(actions,['check','check'])
})
