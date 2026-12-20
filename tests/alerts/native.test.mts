import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import { isUuid } from '../../src/alerts/routes.ts'
import type { Channel } from '../../src/auth/confirmation.ts'

const source = ts.transpileModule(readFileSync(new URL('../../src/alerts/native.ts',import.meta.url),'utf8'),{
  compilerOptions:{ target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS },
}).outputText

type State = {
  physical?: boolean; version?: number; firebase?: boolean; hasProject?: boolean; denied?: boolean
  channelDisabled?: boolean; provisional?: boolean; loseFocus?: boolean; differentUser?: boolean
}
function device(system: 'android' | 'ios', target: Channel, state: State = {}) {
  const events: string[] = []
  let active = true
  const owner = '22222222-2222-4222-8222-222222222222'
  const granted = () => !state.denied && !state.provisional
  const notifications = {
    AndroidImportance:{ NONE:0,HIGH:4 }, AndroidNotificationVisibility:{ PRIVATE:0 },
    IosAuthorizationStatus:{ PROVISIONAL:3 },
    async setNotificationChannelAsync() { events.push('channel') },
    async getNotificationChannelAsync() {
      events.push('check channel')
      return { importance:state.channelDisabled ? 0 : 4 }
    },
    async getPermissionsAsync() {
      events.push('permission')
      if (state.loseFocus) active=false
      return { granted:granted(), canAskAgain:true, ios: system==='ios' ? { status:state.provisional ? 3 : 2 } : undefined }
    },
    async requestPermissionsAsync(options: unknown) {
      if (system==='ios') assert.deepEqual(JSON.parse(JSON.stringify(options)),{
        ios:{ allowAlert:true, allowSound:true, allowBadge:false },
      })
      events.push('request')
    },
    async getExpoPushTokenAsync() {
      events.push('token')
      return { data:'ExpoPushToken[synthetic_sample]' }
    },
  }
  const mock = {
    build:{ target, androidPush:state.firebase!==false, eas:state.hasProject===false ? undefined : { projectId:owner } },
    vault:{ getItem:async ()=>'0'.repeat(64) },
    backend: () => ({
      auth:{ getSession:async () => ({data:{session:{user:{id:state.differentUser ? 'another' : owner}}}}) },
      rpc:() => ({ setHeader: async () => { events.push('register'); return { data:{ id:owner } } } }),
    }),
  }
  const modules: Record<string,unknown> = {
    'react-native':{ Platform:{ OS:system,Version:state.version ?? 36 } },
    'expo-device':{ isDevice:state.physical!==false },
    'expo-crypto':{ randomUUID:()=>owner },
    'expo-notifications':notifications,
    '@/data/client':mock,
    '@/data/rpc':{ Failure:Error },
    './routes':{ isUuid },
  }
  const native = {} as typeof import('../../src/alerts/native.ts')
  runInNewContext(source,{ exports:native, require(name: string) { assert.ok(name in modules); return modules[name] } },
    { timeout:2000 })
  return { ...native, events, owner, active:()=>active }
}

test('the installed OS, target, physical device and provisioned transport all agree', () => {
  for (const platform of ['android','ios'] as const) {
    assert.equal(device(platform,'local').supportsPush,false)
    assert.equal(device(platform,'staging',{physical:false}).supportsPush,false)
    assert.equal(device(platform,'staging',{hasProject:false}).supportsPush,false)
    assert.equal(device(platform,'staging').supportsPush,true)
  }
  assert.equal(device('android','staging',{firebase:false}).supportsPush,false)
  assert.equal(device('ios','staging',{firebase:false}).supportsPush,true)
  assert.equal(device('android','appstore').supportsPush,false)
  assert.equal(device('ios','play').supportsPush,false)
})

test('Apple delivery never touches Android channels, a denied or provisional prompt stays private', async () => {
  const ios = device('ios','appstore')
  assert.equal(await ios.register(ios.owner,ios.active),true)
  assert.deepEqual(ios.events,['permission','permission','token','register'])
  const provisional = device('ios','staging',{provisional:true})
  assert.equal(await provisional.register(provisional.owner,provisional.active),true)
  assert.ok(!provisional.events.includes('request'))
  const denied = device('ios','staging',{denied:true})
  assert.equal(await denied.register(denied.owner,denied.active),false)
  assert.deepEqual(denied.events,['permission','request','permission'])
})

test('Android uses activity on API 26 or later and respects a disabled channel', async () => {
  const latest = device('android','play')
  assert.equal(await latest.register(latest.owner,latest.active),true)
  assert.deepEqual(latest.events,['channel','permission','permission','check channel','token','register'])
  const legacy = device('android','staging',{version:24})
  assert.equal(await legacy.register(legacy.owner,legacy.active),true)
  assert.deepEqual(legacy.events,['permission','permission','token','register'])
  const off = device('android','play',{channelDisabled:true})
  assert.equal(await off.register(off.owner,off.active),false)
  assert.ok(!off.events.includes('token'))
})

test('a stale screen or a changed session does not bind the wrong account',async () => {
  const hidden = device('ios','staging',{loseFocus:true})
  assert.equal(await hidden.register(hidden.owner,hidden.active),false)
  assert.deepEqual(hidden.events,['permission'])
  const changed = device('ios','appstore',{differentUser:true})
  await assert.rejects(changed.register(changed.owner,changed.active),/SESSION_EXPIRED/)
  assert.ok(!changed.events.includes('register'))
  const rotated = device('ios','appstore')
  assert.equal(await rotated.register(rotated.owner,rotated.active,{ type:'android',data:'fixture' }),false)
  assert.deepEqual(rotated.events,[])
})
