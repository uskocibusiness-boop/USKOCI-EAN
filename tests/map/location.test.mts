import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { setImmediate as settled } from 'node:timers/promises'
import ts from 'typescript'
import { validPoint } from '../../src/map/geometry.ts'
import { readOnce } from '../../src/map/location.ts'

function fake() {
  const calls: string[] = []
  const reader = {
    permission: async () => { calls.push('check'); return { granted: false, canAskAgain: true } },
    request: async () => { calls.push('request'); return { granted: true, canAskAgain: true } },
    enabled: async () => { calls.push('services'); return true },
    locate: async () => {
      calls.push('position')
      return { coords: { latitude: 44, longitude: 20, accuracy: 31, altitude: 75, speed: 3 } }
    },
  }
  return { calls, reader }
}

test('one foreground request returns only a point and accuracy, with no implicit second read', async () => {
  const { calls, reader } = fake()
  assert.deepEqual(calls, [])
  assert.deepEqual(await readOnce(reader), { status: 'ok', point: { latitude: 44, longitude: 20 }, accuracy: 31 })
  assert.deepEqual(calls, ['check', 'request', 'services', 'position'])
})

test('denial and disabled services stop before a position request', async () => {
  const { calls, reader } = fake()
  const blocked = async () => ({ granted: false, canAskAgain: false })
  assert.deepEqual(await readOnce({ ...reader, permission: blocked }), { status: 'denied' })
  assert.deepEqual(await readOnce({ ...reader, request: blocked }), { status: 'denied' })
  assert.deepEqual(await readOnce({ ...reader, enabled: async () => false }), { status: 'disabled' })
  assert.ok(!calls.includes('position'))
  assert.equal(calls.filter(call => call === 'request').length, 1)
})

test('malformed positions, timeouts and native failures never manufacture a user position', async () => {
  const { reader } = fake()
  const invalid = async () => ({ coords: { latitude: 95, longitude: 20, accuracy: -1 } })
  assert.deepEqual(await readOnce({ ...reader, locate: invalid }), { status: 'unavailable' })
  assert.deepEqual(await readOnce({ ...reader, locate: () => new Promise(() => {}) }, 5), { status: 'unavailable' })
  assert.deepEqual(await readOnce({ ...reader, locate: async () => { throw new Error('fixture') } }), { status: 'unavailable' })
})

for (const stage of ['permission', 'request', 'enabled', 'locate'] as const) {
  test('a stalled ' + stage + ' expires without continuing on a late native answer', async t => {
    t.mock.timers.enable({apis:['setTimeout','Date'],now:1000})
    const {reader,calls}=fake()
    const pause=Promise.withResolvers<void>()
    const run=readOnce({...reader,[stage]:async()=>{
      const result=await reader[stage]()
      await pause.promise
      return result
    }})
    await settled()
    const before=[...calls]
    assert.equal(before.at(-1),{permission:'check',request:'request',enabled:'services',locate:'position'}[stage])
    t.mock.timers.tick(15_000)
    assert.deepEqual(await Promise.race([run,settled()]),{status:'unavailable'})
    pause.resolve()
    await settled()
    assert.deepEqual(calls,before)
  })
}

test('the permission dialog and GPS share one budget, even before a delayed timer runs',async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date'],now:1000})
  const {reader,calls}=fake()
  const run=readOnce({...reader,request:async()=>{
    t.mock.timers.setTime(16_000)
    return reader.request()
  }})
  assert.deepEqual(await run,{status:'unavailable'})
  assert.deepEqual(calls,['check','request'])
})

// Exercise the Expo adapter too. Only its native imports are simulated.
const compiled=ts.transpileModule(readFileSync(new URL('../../src/map/location.ts',import.meta.url),'utf8'),
  {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,esModuleInterop:false}}).outputText
function device(load:(id:string)=>unknown) {
  const api={} as typeof import('../../src/map/location.ts')
  new Function('exports','require',compiled)(api,(id:string)=>id==='./geometry.ts'?{validPoint}:load(id))
  return api.readDeviceLocation
}

test('held grants work directly, including approximate access when placing a pin', async()=>{
  for (const [purpose,accuracy,expected] of [
    ['nearby','fine','balanced'],['pin','coarse','balanced'],['pin','fine','high'],
  ] as const) {
    const {reader,calls}=fake()
    const read=device(id=>{
      assert.equal(id,'expo-location')
      return {
        Accuracy:{High:'high',Balanced:'balanced'},
        getForegroundPermissionsAsync:async()=>({granted:true,canAskAgain:true,android:{accuracy}}),
        requestForegroundPermissionsAsync:reader.request,
        hasServicesEnabledAsync:reader.enabled,
        getCurrentPositionAsync:(options:unknown)=>{
          assert.deepEqual(options,{accuracy:expected,mayShowUserSettingsDialog:false})
          return reader.locate()
        },
      }
    })
    assert.deepEqual(calls,[])
    const result=await read(purpose)
    assert.equal(result.status,'ok')
    assert.equal(result.reduced,expected==='balanced'?true:undefined)
    assert.deepEqual(calls,['services','position'])
  }
})

test('a late approval belongs to the next tap and never restarts the expired one',async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date'],now:1000})
  for (const purpose of ['nearby','pin'] as const) {
    const {reader,calls}=fake()
    const pause=Promise.withResolvers<void>()
    let granted=false
    const grant=()=>({granted,canAskAgain:true,ios:{accuracy:granted?'full':'reduced'}})
    const request=async()=>{
      calls.push('request')
      await pause.promise
      granted=true
      return grant()
    }
    const read=device(id=>id==='expo-location'?{
      Accuracy:{High:'high',Balanced:'balanced'},
      getForegroundPermissionsAsync:async()=>{calls.push('check');return grant()},
      requestForegroundPermissionsAsync:request,
      hasServicesEnabledAsync:reader.enabled,
      getCurrentPositionAsync:reader.locate,
    }:{
      RequestPermissionsAccuracyOption:{REDUCED:'reduced'},
      Location:{requestForegroundPermissions:(options:unknown)=>{
        assert.equal(purpose,'nearby')
        assert.deepEqual(options,{accuracy:'reduced'})
        return request()
      }},
    })
    const current=read(purpose)
    await settled()
    t.mock.timers.tick(15_000)
    assert.deepEqual(await current,{status:'unavailable'})
    pause.resolve()
    await settled()
    assert.deepEqual(calls,['check','request'])
    const next=await read(purpose)
    assert.equal(next.status,'ok')
    assert.equal(next.reduced,purpose==='nearby'?true:undefined)
    assert.deepEqual(calls,['check','request','check','services','position'])
  }
})

for (const stage of ['expo-location','expo-location/next']) {
  test('loading '+stage+' too late cannot open a system dialog',async t=>{
    t.mock.timers.enable({apis:['setTimeout','Date'],now:1000})
    const {reader,calls}=fake()
    const pause=Promise.withResolvers<void>()
    let waiting=false
    const read=device(async id=>{
      if (id===stage) { waiting=true; await pause.promise }
      return id==='expo-location'
        ? {getForegroundPermissionsAsync:reader.permission,hasServicesEnabledAsync:reader.enabled}
        : {Location:{requestForegroundPermissions:reader.request},RequestPermissionsAccuracyOption:{REDUCED:'reduced'}}
    })
    const run=read('nearby')
    await settled()
    assert.equal(waiting,true)
    t.mock.timers.tick(15_000)
    assert.deepEqual(await Promise.race([run,settled()]),{status:'unavailable'})
    pause.resolve()
    await settled()
    assert.deepEqual(calls,stage==='expo-location'?[]:['check'])
  })
}
