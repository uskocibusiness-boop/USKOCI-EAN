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
  gms?: 'disabled'|'missing'|'error'; leaveDuringCheck?:boolean
  channelDisabled?: boolean; provisional?: boolean; loseFocus?: boolean; differentUser?: boolean
  initial?:boolean; allow?:boolean; channel?:boolean; stored?:string; choice?:string; registered?:boolean
  failToken?:boolean; tokenReady?:Promise<void>; signedOut?:boolean; loseAfterChannel?:boolean
  disputed?:boolean; mismatch?:boolean; malformedRead?:boolean; staleReceipt?:boolean
}
function device(system: 'android' | 'ios', target: Channel, state: State = {}) {
  const events: string[] = []
  let active = true
  const owner = '22222222-2222-4222-8222-222222222222'
  const granted = () => !state.initial && !state.denied && !state.provisional
  const notifications = {
    AndroidImportance:{ NONE:0,HIGH:4 }, AndroidNotificationVisibility:{ PRIVATE:0 },
    IosAuthorizationStatus:{ NOT_DETERMINED:0,PROVISIONAL:3 },
    setNotificationChannelAsync() {
      state.channel=true
      if (state.loseAfterChannel) active=false
      events.push('channel')
      return Promise.resolve()
    },
    getNotificationChannelAsync() {
      events.push('check channel')
      return Promise.resolve(state.channel ? { importance:state.channelDisabled ? 0 : 4 } : null)
    },
    getPermissionsAsync() {
      events.push('permission')
      if (state.loseFocus) active=false
      return Promise.resolve({ granted:granted(), canAskAgain:true,
        status:granted()?'granted':system==='ios' && state.initial?'undetermined':'denied',
        ios:system==='ios'?{status:state.initial?0:state.provisional?3:state.denied?1:2}:undefined })
    },
    requestPermissionsAsync(options: unknown) {
      if (system==='ios') assert.deepEqual(JSON.parse(JSON.stringify(options)),{
        ios:{ allowAlert:true, allowSound:true, allowBadge:false },
      })
      events.push('request')
      state.initial=false
      state.denied=!state.allow
      return Promise.resolve({granted:granted()})
    },
    async getExpoPushTokenAsync() {
      events.push('token')
      await state.tokenReady
      if (state.failToken) throw Error('NETWORK')
      return { data:'ExpoPushToken[synthetic_sample]' }
    },
    dismissAllNotificationsAsync(){events.push('dismiss');return Promise.resolve()},
    clearLastNotificationResponse(){events.push('clear')},
    setAutoServerRegistrationEnabledAsync(enabled:boolean){
      assert.equal(enabled,false);events.push('stop');return Promise.resolve()
    },
  }
  const mock = {
    build:{ target, androidPush:state.firebase!==false, eas:state.hasProject===false ? undefined : { projectId:owner } },
    vault:{
      getItem(key:string){return Promise.resolve((key.includes('.choice.')?state.choice:state.stored)??null)},
      setItem(key:string,value:string){
        if(key.includes('.choice.'))state.choice=value;else state.stored=value
        return Promise.resolve()
      },
    },
    backend: () => ({
      auth:{ getSession:() => Promise.resolve({data:{session:state.signedOut?null:{
        user:{id:state.differentUser ? 'another' : owner},access_token:'synthetic',
      }}}) },
      rpc:(kind:string,{op,body}:{op:string;body:{installationKey:string}}) => ({ setHeader:(name:string,value:string)=>{
        assert.equal(name,'Authorization')
        assert.equal(value,'Bearer synthetic')
        assert.equal(body.installationKey,state.stored)
        events.push(op.slice(7))
        if (op==='alerts.device') {
          assert.equal(kind,'uskoci_read')
          assert.deepEqual(Object.keys(body),['installationKey'])
          return {data:state.malformedRead ? {enabled:true} : {enabled:!!state.registered,preview:'SUMMARY'},
            abortSignal(){events.push('signal')}}
        }
        assert.equal(kind,'uskoci_commit')
        if (op==='alerts.register' && state.disputed) {
          state.registered=false
          return {data:{enabled:false,error:'DEVICE_UNAVAILABLE'}}
        }
        const enabled=op==='alerts.register'
        state.registered=state.mismatch ? !enabled : enabled
        return {data:state.staleReceipt ? {id:owner} : {id:owner,enabled}}
      } }),
    }),
  }
  const modules: Record<string,unknown> = {
    'react-native':{ Platform:{ OS:system,Version:state.version ?? 36 } },
    'expo':{requireOptionalNativeModule:(name:string)=>{
      assert.equal(name,'UskociPushCapability')
      assert.equal(system,'android')
      return state.gms==='missing' ? null : {async isAvailable(){
        if (state.leaveDuringCheck) active=false
        if (state.gms==='error') throw Error('unavailable')
        return state.gms!=='disabled'
      }}
    }},
    'expo-device':{ isDevice:state.physical!==false },
    'expo-crypto':{ randomUUID:()=>owner,getRandomBytesAsync:()=>Promise.resolve(new Uint8Array(32)) },
    'expo-notifications':notifications,
    '@/data/client':mock,
    '@/data/rpc':{ Failure:Error },
    './routes':{ isUuid },
  }
  const native = {} as typeof import('../../src/alerts/native.ts')
  runInNewContext(source,{ exports:native, require(name: string) { assert.ok(name in modules); return modules[name] } },
    { timeout:2000 })
  return { ...native, events, owner, active:()=>active, show:()=>{active=true},
    sync:(previous?:boolean,token?:{type:'android'|'ios';data:string})=>native.syncDevice(owner,()=>active,()=>previous,
      async()=>(await native.readDevice(owner)).enabled,token) }
}

test('the installed OS, target and provisioned transport agree, Android checks services separately', () => {
  for (const platform of ['android','ios'] as const) {
    assert.equal(device(platform,'local').supportsPush,false)
    assert.equal(device(platform,'staging',{physical:false}).supportsPush,platform==='android')
    assert.equal(device(platform,'staging',{hasProject:false}).supportsPush,false)
    assert.equal(device(platform,'staging').supportsPush,true)
  }
  assert.equal(device('android','staging',{firebase:false}).supportsPush,false)
  assert.equal(device('ios','staging',{firebase:false}).supportsPush,true)
  assert.equal(device('android','appstore').supportsPush,false)
  assert.equal(device('ios','play').supportsPush,false)
})

test('a Google Play AVD gets the same single prompt and enrollment as a supported Android phone',async()=>{
  for (const target of ['play','staging'] as const) {
    const state:State={physical:false,initial:true,allow:true}
    const app=device('android',target,state)
    assert.equal(await app.pushAvailable(),true)
    assert.equal(await app.firstPermission(app.active),true)
    assert.equal((await app.sync())?.changed,true)
    await app.firstPermission(app.active)
    assert.equal((await app.sync(true))?.changed,false)
    assert.deepEqual(app.events.filter(e=>['request','token','register'].includes(e)),['request','token','register'])
    assert.equal(state.registered,true)
  }
  assert.equal(await device('ios','appstore',{physical:false}).pushAvailable(),false)
})

test('missing, disabled or failing Play services never trigger an Android prompt, token or registration',async()=>{
  for (const physical of [false,true]) for (const gms of ['disabled','missing','error'] as const) {
    const state:State={physical,gms,initial:true,allow:true}
    const app=device('android','play',state)
    assert.equal(await app.pushAvailable(),false)
    assert.equal(await app.firstPermission(app.active),false)
    assert.equal(await app.sync(),undefined)
    await app.sync(true,{type:'android',data:'rotated'})
    await assert.rejects(app.chooseDevice(app.owner,app.active,true),/UNAVAILABLE/)
    assert.deepEqual(app.events,[])
    assert.equal(state.choice,undefined)
    assert.equal(state.stored,undefined)
  }
})

test('resume checks services again without a new choice, losing an enrollment or undoing manual off',async()=>{
  const state:State={gms:'disabled',initial:true,allow:true}
  const app=device('android','play',state)
  assert.equal(await app.firstPermission(app.active),false)
  state.gms=undefined
  assert.equal(await app.firstPermission(app.active),true)
  assert.equal((await app.sync())?.changed,true)
  const key=state.stored
  state.gms='disabled'
  assert.equal(await app.sync(true),undefined)
  assert.equal(state.choice,'auto')
  assert.equal(state.stored,key)
  assert.equal(state.registered,true)
  state.gms=undefined
  assert.equal((await app.sync())?.changed,false)
  assert.deepEqual(app.events.filter(e=>['request','token','register','unregister'].includes(e)),['request','token','register'])
  state.gms='disabled'
  assert.equal(await app.chooseDevice(app.owner,app.active,false),true)
  state.gms=undefined
  assert.equal((await app.sync())?.changed,false)
  assert.equal(state.registered,false)
  assert.equal(state.choice,'off')
  assert.equal(app.events.filter(e=>e==='register').length,1)
})

test('leaving during the native check cannot enroll the previous account or present a prompt',async()=>{
  const app=device('android','play',{initial:true,allow:true,leaveDuringCheck:true})
  assert.equal(await app.firstPermission(app.active),false)
  app.show()
  assert.equal(await app.sync(),undefined)
  app.show()
  assert.equal(await app.chooseDevice(app.owner,app.active,true),false)
  assert.deepEqual(app.events,[])
})

test('Apple delivery never touches Android channels and token registration cannot prompt', async () => {
  const ios = device('ios','appstore')
  assert.equal(await ios.register(ios.owner,ios.active),true)
  assert.deepEqual(ios.events,['permission','token','register'])
  const provisional = device('ios','staging',{provisional:true})
  assert.equal(await provisional.register(provisional.owner,provisional.active),true)
  assert.ok(!provisional.events.includes('request'))
  const denied = device('ios','staging',{denied:true})
  assert.equal(await denied.register(denied.owner,denied.active),false)
  assert.deepEqual(denied.events,['permission'])
})

test('Android uses activity on API 26 or later and respects a disabled channel', async () => {
  const latest = device('android','play')
  assert.equal(await latest.register(latest.owner,latest.active),true)
  assert.deepEqual(latest.events,['check channel','channel','permission','check channel','token','register'])
  const legacy = device('android','staging',{version:24})
  assert.equal(await legacy.register(legacy.owner,legacy.active),true)
  assert.deepEqual(legacy.events,['permission','token','register'])
  const off = device('android','play',{channel:true,channelDisabled:true})
  assert.equal(await off.register(off.owner,off.active),false)
  assert.ok(!off.events.includes('channel'))
  assert.ok(!off.events.includes('token'))
})

test('a stale screen or a changed session does not bind the wrong account',async () => {
  const hidden = device('ios','staging',{loseFocus:true})
  assert.equal(await hidden.register(hidden.owner,hidden.active),false)
  assert.deepEqual(hidden.events,['permission'])
  const changed = device('ios','appstore',{differentUser:true})
  await assert.rejects(changed.register(changed.owner,changed.active),/SESSION_EXPIRED/)
  assert.ok(!changed.events.includes('token'))
  assert.ok(!changed.events.includes('register'))
  const rotated = device('ios','appstore')
  assert.equal(await rotated.register(rotated.owner,rotated.active,{ type:'android',data:'fixture' }),false)
  assert.deepEqual(rotated.events,[])
})

for (const os of ['android','ios'] as const) {
  test(os+' asks once before login and binds once on a supported authenticated session',async()=>{
    const state:State={initial:true,allow:true,signedOut:true}
    const app=device(os,'staging',state)
    await Promise.all([app.firstPermission(app.active),app.firstPermission(app.active)])
    assert.equal(app.events.filter(e=>e==='request').length,1)
    if (os==='android') assert.ok(app.events.indexOf('channel')<app.events.indexOf('request'))
    assert.ok(!app.events.includes('token') && !app.events.includes('register'))
    state.signedOut=false
    assert.equal((await app.sync())?.changed,true)
    assert.equal(state.registered,true)
    const before=app.events.length
    assert.equal((await app.sync(true))?.changed,false)
    assert.ok(app.events.slice(before).every(e=>e==='permission'||e==='check channel'))
    const returning=device(os,'staging',state)
    await returning.firstPermission(returning.active)
    await returning.sync()
    assert.deepEqual(returning.events.filter(e=>['request','token','register'].includes(e)),[])
    assert.equal((await returning.sync(true,{type:os,data:'mock-rotation'}))?.changed,true)
    assert.equal(returning.events.filter(e=>e==='register').length,1)
  })

  test(os+' denial survives restart, system settings restore delivery, a manual off survives both',async()=>{
    const state:State={initial:true}
    const app=device(os,'staging',state)
    await app.firstPermission(app.active)
    assert.equal((await app.sync())?.allowed,false)
    assert.equal(app.events.filter(e=>e==='request').length,1)
    assert.ok(!app.events.includes('device'))
    const restart=device(os,'staging',state)
    await restart.firstPermission(restart.active)
    assert.equal((await restart.sync())?.allowed,false)
    assert.ok(!restart.events.includes('request'))
    state.denied=false
    await restart.sync(false)
    assert.equal(state.registered,true)
    state.denied=true
    await restart.sync(true)
    assert.equal(state.registered,false)
    assert.equal(state.choice,'auto')
    state.denied=false
    await restart.sync(false)
    assert.equal(state.registered,true)
    await restart.chooseDevice(restart.owner,restart.active,false)
    assert.equal(state.choice,'off')
    const next=device(os,'staging',state)
    await next.firstPermission(next.active)
    await next.sync()
    await next.sync(true,{type:os,data:'rotated'})
    assert.equal(state.registered,false)
    assert.ok(!next.events.includes('request') && !next.events.includes('token'))
    await next.chooseDevice(next.owner,next.active,true)
    assert.equal(state.registered,true)
    assert.equal(state.choice,'auto')
  })
}

test('a native prompt does not need an Expo project and never enrolls an unconfigured device',async()=>{
  const app=device('android','staging',{initial:true,allow:true,hasProject:false,firebase:false})
  await app.firstPermission(app.active)
  assert.equal(app.events.filter(e=>e==='request').length,1)
  await app.sync()
  assert.ok(!app.events.includes('device') && !app.events.includes('token'))
})

test('respect old opt-outs, system revocations, provisional access, and Android before API 33',async()=>{
  const old:State={stored:'0'.repeat(64),channel:true}
  const previous=device('android','staging',old)
  await previous.firstPermission(previous.active)
  await previous.sync()
  assert.equal(old.choice,'off')
  assert.ok(!previous.events.includes('request') && !previous.events.includes('register'))
  const current:State={stored:'0'.repeat(64),channel:true,registered:true}
  const active=device('android','staging',current)
  await active.firstPermission(active.active)
  await active.sync()
  assert.equal(current.choice,'auto')
  assert.ok(!active.events.includes('request') && !active.events.includes('register'))
  for (const app of [device('ios','staging',{denied:true}),device('ios','staging',{provisional:true}),
    device('android','staging',{denied:true,channel:true}),device('android','staging',{initial:true,version:32})]) {
    await app.firstPermission(app.active)
    assert.ok(!app.events.includes('request'))
  }
})

test('backgrounding before the prompt defers its first display and an offline attempt can recover',async()=>{
  const state:State={initial:true,allow:true,loseAfterChannel:true}
  const app=device('android','staging',state)
  assert.equal(await app.firstPermission(app.active),false)
  assert.ok(!app.events.includes('request'))
  state.loseAfterChannel=false
  app.show()
  await app.firstPermission(app.active)
  state.failToken=true
  await assert.rejects(app.sync(),/NETWORK/)
  assert.ok(!app.events.includes('register'))
  state.failToken=false
  await app.sync()
  assert.equal(app.events.filter(e=>e==='request').length,1)
  assert.equal(app.events.filter(e=>e==='register').length,1)
})

test('logout while a token is in flight stops rotation and never registers another session',async()=>{
  let resume!:()=>void
  const state:State={choice:'auto',channel:true,tokenReady:new Promise(r=>{resume=r})}
  const app=device('android','staging',state)
  const pending=app.sync()
  for (let i=0;i<50 && !app.events.includes('token');i++) await Promise.resolve()
  assert.ok(app.events.includes('token'))
  state.signedOut=true
  const stop=app.stopDeviceUpdates()
  resume()
  await assert.rejects(pending,/SESSION_EXPIRED/)
  await stop
  assert.equal(app.events.at(-1),'stop')
  assert.ok(!app.events.includes('register'))
})

for (const os of ['android','ios'] as const) {
  test(os+' refuses a contested route, keeps the choice and can recover on rotation',async()=>{
    const state:State={choice:'auto',stored:'f'.repeat(64),channel:true,disputed:true}
    const app=device(os,'staging',state)
    await assert.rejects(app.sync(),/DEVICE_UNAVAILABLE/)
    assert.deepEqual(app.events.slice(-4),['register','stop','dismiss','clear'])
    assert.equal(state.registered,false)
    assert.equal(state.choice,'auto')
    const fence=app.events.length
    await app.sync(true)
    assert.ok(!app.events.slice(fence).includes('token'))
    state.disputed=false
    assert.equal((await app.sync(true,{type:os,data:'rotated'}))?.changed,true)
    assert.deepEqual(app.events.slice(-3),['token','register','device'])
    assert.equal(state.registered,true)
  })
  test(os+' does not treat a stale write or inconsistent server state as a successful registration',async()=>{
    const state:State={choice:'auto',channel:true,mismatch:true}
    const app=device(os,'staging',state)
    await assert.rejects(app.sync(),/DEVICE_UNAVAILABLE/)
    state.mismatch=false
    state.staleReceipt=true
    await assert.rejects(app.chooseDevice(app.owner,app.active,true),/NETWORK/)
    state.staleReceipt=false
    state.disputed=true
    state.choice='off'
    await assert.rejects(app.chooseDevice(app.owner,app.active,true),/DEVICE_UNAVAILABLE/)
    assert.equal(state.choice,'off')
    state.disputed=false
    assert.equal(await app.chooseDevice(app.owner,app.active,true),true)
    assert.equal(state.choice,'auto')
  })
}

test('device reads require a key and an authenticated owner, never another installation in the same session',async()=>{
  const state:State={registered:true}
  const app=device('ios','appstore',state)
  assert.equal((await app.readDevice(app.owner)).enabled,false)
  assert.deepEqual(app.events,[])
  state.stored='a'.repeat(64)
  state.differentUser=true
  await assert.rejects(app.readDevice(app.owner),/SESSION_EXPIRED/)
  assert.deepEqual(app.events,[])
  state.differentUser=false
  const response=await app.readDevice(app.owner,new AbortController().signal)
  assert.deepEqual(app.events,['device','signal'])
  assert.deepEqual(Object.keys(response).sort(),['enabled','preview'])
  assert.equal(response.enabled,true)
  state.malformedRead=true
  await assert.rejects(app.readDevice(app.owner),/NETWORK/)
})
