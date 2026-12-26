// Run the actual runtime and receipt effect without a device, account or network.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { setImmediate } from 'node:timers/promises'
import { type QueryClient } from '@tanstack/react-query'
import test from 'node:test'
import ts from 'typescript'
import * as routes from '../../src/alerts/routes.ts'
import { ForegroundAlerts } from '../../src/alerts/presence.ts'

const owner='owner', event='11111111-1111-4111-8111-111111111111'
const task='22222222-2222-4222-8222-222222222222', question='33333333-3333-4333-8333-333333333333'
class Failure extends Error { get code(){return this.message} }
function deferred(){
  let release!:()=>void
  const promise=new Promise<void>(r=>{release=r})
  return {promise,release}
}
function fixture(platform='android') {
  const paths:string[]=[], writes:unknown[]=[], reads:unknown[]=[], invalidations:unknown[]=[]
  const controls={
    foreground:true, source:true, focused:true, owner, sessionId:'first', issue:'', writeError:false,
    kind:'QUESTION',data:{taskId:task,questionId:question} as Record<string,string>,
    afterRead:undefined as Promise<void>|undefined,afterWrite:undefined as Promise<void>|undefined,
    duringSession:undefined as Promise<void>|undefined,
  }
  const cache={invalidateQueries:(p:unknown)=>invalidations.push(p),getQueryData:()=>undefined} as unknown as QueryClient
  const current=()=>({user:{id:controls.owner},sessionId:controls.sessionId,access_token:'fixture'})
  const session=async()=>{await controls.duringSession;return {data:{session:current()}}}
  const stop=()=>({remove(){}})
  const listeners=new Set<(state:string)=>void>()
  const pane=new Map<string,Set<(state:string)=>void>>()
  function shade(value:boolean){
    for(const fn of pane.get(value?'blur':'focus')??[])fn(value?'blur':'focus')
  }
  function foreground(active:boolean) {
    controls.foreground=active
    for(const fn of listeners) fn(active?'active':'background')
  }
  let route=new URL('https://example.invalid/')
  let stamp=0, frame:(()=>void)|undefined, response:(value:unknown)=>void=()=>{}
  let cleanup:(()=>void)|undefined
  const releases=new Set<()=>void>()
  let mounting=false
  function effect(run:()=>undefined|(()=>void)) {
    cleanup=run()
    if (mounting && cleanup) releases.add(cleanup)
  }
  const mocks:Record<string,unknown>={
    react:{useRef:(current:unknown)=>({current}),useEffect:effect},
    'react-native':{Platform:{OS:platform},AppState:{get currentState(){return controls.foreground?'active':'background'},
      addEventListener:(type:string,fn:(state:string)=>void)=>{
        if(type==='change'){listeners.add(fn);return {remove:()=>listeners.delete(fn)}}
        if(!pane.has(type))pane.set(type,new Set())
        const group=pane.get(type)!
        group.add(fn)
        return {remove:()=>group.delete(fn)}
      }}},
    'expo-crypto':{randomUUID:()=>String(++stamp)},
    'expo-router':{router:{push:(url:string)=>paths.push(url)},usePathname:()=>route.pathname,
      useLocalSearchParams:()=>Object.fromEntries(route.searchParams),useIsFocused:()=>controls.focused},
    'expo-notifications':{DEFAULT_ACTION_IDENTIFIER:'tap',setNotificationHandler(){},addNotificationReceivedListener:stop,
      addNotificationsDroppedListener:stop,getLastNotificationResponse:()=>null,
      addNotificationResponseReceivedListener:(fn:(value:unknown)=>void)=>{response=fn;return stop()}},
    '@tanstack/react-query':{useQueryClient:()=>cache},'./routes':routes,'./presence':{ForegroundAlerts},
    './native':{supportsPush:true},'@/auth/account':{useAccount:()=>({account:{userId:owner},session:current()})},
    '@/data/session-identity':{sessionIdentity:(s:ReturnType<typeof current>)=>({owner:s.user.id,sessionId:s.sessionId})},
    '@/data/client':{backend:()=>({auth:{getSession:session,onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}})}}),
      bindPushSignOut:()=>()=>{}},
    '@/data/rpc':{Failure,async read(op:string,body:object){
      reads.push([op,body]); await controls.afterRead
      if(controls.issue)throw new Failure(controls.issue)
      return {id:(body as {id:string}).id,kind:controls.kind,data:controls.data,visible:false}
    },async commit(op:string,body:object){
      writes.push([op,body]); await controls.afterWrite
      if(controls.writeError)throw new Failure('NETWORK')
    }},
  }
  function load<T>(file:string) {
    const source=readFileSync(new URL('../../src/'+file,import.meta.url),'utf8')
    const code=ts.transpileModule(source,{fileName:file,compilerOptions:{
      module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText
    const out={}
    new Function('exports','require','requestAnimationFrame','cancelAnimationFrame',code)(
      out,(key:string)=>mocks[key],(fn:()=>void)=>{frame=fn;return 1},()=>{frame=undefined})
    return out as T
  }
  const destination=load<typeof import('../../src/ui/arrival.ts')>('ui/arrival.ts')
  mocks['@/ui/arrival']=destination
  const api=load<typeof import('../../src/alerts/runtime.ts')>('alerts/runtime.ts')
  const start=()=>api.openAlert(event,owner,()=>controls.source,cache)
  function mount(path=paths.at(-1)!) {
    route=new URL(path,'https://example.invalid')
    cleanup=undefined;frame=undefined
    destination.Arrival()
    return {show:()=>{const fn=frame;frame=undefined;fn?.()},leave:()=>cleanup?.()}
  }
  function root(){
    mounting=true
    api.useAlertRuntime(false)
    mounting=false
  }
  function release(){
    for (const stop of releases) stop()
    releases.clear()
  }
  root()
  function push() {
    response({actionIdentifier:'tap',notification:{request:{identifier:'local',content:{data:{eventId:event}}}}})
  }
  const watches=()=>[pane.get('blur')?.size??0,pane.get('focus')?.size??0]
  return {api,start,paths,writes,reads,invalidations,controls,mount,push,cache,foreground,shade,root,release,watches}
}
for(const when of ['before request','during lookup','before mount','remount'] as const) test('Android shade '+when+' does not consume an unseen notification',async()=>{
  const app=fixture(),delay=deferred()
  app.controls.kind='SUPPORT'
  app.controls.data={caseId:task}
  if(when==='before request') app.shade(true)
  app.controls.afterRead=delay.promise
  const opening=app.start()
  await setImmediate()
  if(when==='during lookup') app.shade(true)
  delay.release()
  await opening
  if(when==='before mount') app.shade(true)
  if(when==='remount'){
    const first=app.mount()
    app.shade(true)
    first.leave()
  }
  assert.equal(app.paths.length,1)
  const view=app.mount()
  view.show()
  await setImmediate()
  assert.deepEqual(app.writes,[])
  app.shade(false)
  view.show()
  await setImmediate()
  assert.deepEqual(app.writes,[['alerts.read',{id:event}]])
  view.leave()
  app.release()
  assert.deepEqual(app.watches(),[0,0])
})

test('a replacement navigator has no pending notification or covered state from its predecessor',async()=>{
  const app=fixture()
  await app.start()
  const old=app.mount()
  app.shade(true)
  app.release()
  assert.deepEqual(app.watches(),[0,0])
  app.root()
  app.shade(false)
  old.show()
  await setImmediate()
  old.leave()
  app.mount().show()
  await setImmediate()
  assert.deepEqual(app.writes,[])
  await app.start()
  app.mount().show()
  await setImmediate()
  assert.deepEqual(app.writes,[['alerts.read',{id:event}]])
  app.release()
})

test('iOS waits for an active foreground frame without an Android focus event',async()=>{
  const app=fixture('ios')
  await app.start()
  app.foreground(false)
  const view=app.mount()
  assert.deepEqual(app.watches(),[0,0])
  view.show()
  await setImmediate()
  assert.deepEqual(app.writes,[])
  app.foreground(true)
  view.show()
  await setImmediate()
  assert.deepEqual(app.writes,[['alerts.read',{id:event}]])
  view.leave()
  app.release()
})

for(const when of ['before frame','during session'] as const) test('Android shade '+when+' must defer receipt until uncovered',async()=>{
  const app=fixture(),delay=deferred()
  app.controls.kind='SUPPORT'
  app.controls.data={caseId:task}
  await app.start()
  const view=app.mount()
  if(when==='during session'){
    app.controls.duringSession=delay.promise
    view.show()
  }
  app.shade(true)
  if(when==='before frame')view.show()
  delay.release()
  await setImmediate()
  assert.equal(app.controls.focused,true)
  assert.equal(app.controls.foreground,true)
  assert.deepEqual(app.writes,[],'covered in an active window')
  app.shade(false)
  view.show()
  await setImmediate()
  assert.deepEqual(app.writes,[['alerts.read',{id:event}]])
  view.leave()
})

test('leaving during a slow write cannot consume an alert without opening its target',async()=>{
  const app=fixture(),delay=deferred()
  app.controls.afterWrite=delay.promise
  const opening=app.start()
  await setImmediate()
  app.controls.source=false
  delay.release()
  await opening
  assert.deepEqual({reads:app.writes.length,opened:app.paths.length},{reads:0,opened:1})
})

test('a stale origin, dropped session or unavailable route sends no read and no navigation',async()=>{
  for(const reason of ['source','background','account','session','route']){
    const app=fixture(), delay=deferred()
    app.controls.afterRead=delay.promise
    const opening=app.start()
    await setImmediate()
    if(reason==='source')app.controls.source=false
    if(reason==='background')app.controls.foreground=false
    if(reason==='account')app.controls.owner='other'
    if(reason==='session')app.controls.sessionId='next'
    if(reason==='route')app.controls.data={}
    delay.release()
    if(reason==='route')await assert.rejects(opening,/UNAVAILABLE/)
    else await opening
    assert.deepEqual([app.writes,app.paths],[[],[]])
  }
})

test('only the exact ready question on a focused screen acknowledges once, even after remount',async()=>{
  const app=fixture()
  await app.start()
  app.controls.source=false
  const path=app.paths[0]!
  assert.ok(path.startsWith('/zadatak/'+task+'?tab=overview&questionId='+question+'&arrival='))
  assert.ok(!path.includes(event))
  for(const wrong of [path.replace(task,event),path.replace(question,event),path+'9']){
    app.mount(wrong).show()
    await setImmediate()
    assert.deepEqual(app.writes,[])
  }
  app.controls.focused=false
  app.mount().show()
  app.controls.focused=true
  app.mount().leave()
  await setImmediate()
  assert.deepEqual(app.writes,[])
  app.mount().show()
  await setImmediate()
  app.mount().show()
  await setImmediate()
  assert.deepEqual(app.writes,[['alerts.read',{id:event}]])
  assert.equal(app.invalidations.length,1)
})

test('back, background, sign-in change or a competing tap before session verification cannot confirm the old target',async()=>{
  for(const reason of ['leave','background','account','session','other']){
    const app=fixture()
    await app.start()
    const shown=app.mount(), delay=deferred()
    app.controls.duringSession=delay.promise
    shown.show()
    if(reason==='leave')shown.leave()
    if(reason==='background')app.controls.foreground=false
    if(reason==='account')app.controls.owner='other'
    if(reason==='session')app.controls.sessionId='new'
    if(reason==='other'){ app.controls.duringSession=undefined;await app.start() }
    delay.release()
    await setImmediate()
    assert.deepEqual(app.writes,[])
  }
})

test('push transport failure preserves just the event and retry always re-resolves it for the same account',async()=>{
  const app=fixture()
  app.controls.issue='NETWORK'
  app.push()
  await setImmediate()
  const path=app.paths[0]!
  assert.ok(path.startsWith('/obavestenja?status=retry&retryKey='))
  assert.ok(!path.includes(event))
  const key=new URL(path,'https://example.invalid').searchParams.get('retryKey')!
  assert.equal(app.api.retryAlert(app.cache,'other',key),undefined)
  assert.equal(app.api.retryAlert({} as QueryClient,owner,key),undefined)
  assert.equal(app.api.retryAlert(app.cache,owner,key+'1'),undefined)
  assert.equal(app.api.retryAlert(app.cache,owner,key),event)
  app.controls.issue=''
  app.controls.kind='SUPPORT';app.controls.data={caseId:task}
  await app.start()
  assert.equal(app.api.retryAlert(app.cache,owner,key),undefined)
  assert.ok(app.paths[1]!.startsWith('/podrska/'+task+'?arrival='))
  assert.deepEqual(app.reads,[['alerts.open',{id:event}],['alerts.open',{id:event}]])
  assert.deepEqual(app.writes,[])
  app.mount().show()
  await setImmediate()
  assert.equal(app.writes.length,1)
})

test('a missing push target, a failed receipt and a chat tap do not invent successful reads',async()=>{
  const absent=fixture()
  absent.controls.issue='UNAVAILABLE'
  absent.push()
  await setImmediate()
  assert.deepEqual(absent.paths,['/obavestenja?status=unavailable'])
  assert.deepEqual(absent.writes,[])
  const chat=fixture()
  chat.controls.kind='MESSAGE';chat.controls.data={threadId:task}
  chat.push()
  await setImmediate()
  assert.deepEqual(chat.paths,['/razgovor/'+task])
  assert.deepEqual(chat.writes,[])
  const lost=fixture()
  lost.controls.writeError=true
  lost.push()
  await setImmediate()
  assert.deepEqual(lost.writes,[])
  lost.mount().show()
  await setImmediate()
  assert.equal(lost.writes.length,1)
  assert.equal(lost.invalidations.length,0)
  assert.equal(lost.paths.length,1)
})

test('each permitted non-chat destination records only its own event after arrival',async()=>{
  const app=fixture()
  const data={applicationId:task,taskId:task,agreementId:task,caseId:task,questionId:question}
  const examples:[string,string][]=[
    ['TASK_MATCH','/zadatak/'+task+'?tab=overview'],
    ['QUESTION','/zadatak/'+task+'?tab=overview&questionId='+question],
    ['APPLICATION','/prijava/'+task], ['OFFER','/prijava/'+task],
    ['SELECTION','/dogovor/'+task+'?tab=overview'], ['AGREEMENT','/dogovor/'+task+'?tab=overview'],
    ['REVIEW','/dogovor/'+task+'?tab=overview'], ['REMINDER','/raspored?agreementId='+task],
    ['REMINDER','/raspored'], ['SUPPORT','/podrska/'+task], ['ACCOUNT','/profil'],
  ]
  for(const [kind,route] of examples){
    const before=app.writes.length
    app.controls.kind=kind
    app.controls.data=route==='/raspored'?{}:data
    await app.start()
    assert.equal(app.paths.at(-1)?.split(/[?&]arrival=/)[0],route)
    assert.equal(app.writes.length,before)
    app.mount().show()
    await setImmediate()
    assert.equal(app.writes.length,before+1)
  }
})

test('resume the same focused destination after an interrupted arrival, never a closed or replaced one',async()=>{
  for(const reason of ['resume','leave','session','other']) {
    const app=fixture(),delay=deferred()
    await app.start()
    const shown=app.mount()
    app.controls.duringSession=delay.promise
    shown.show()
    app.foreground(false)
    delay.release()
    await setImmediate()
    assert.deepEqual(app.writes,[])
    if(reason==='leave')shown.leave()
    if(reason==='session')app.controls.sessionId='second'
    app.foreground(true)
    if(reason==='other')await app.start()
    shown.show()
    await setImmediate()
    app.foreground(false)
    app.foreground(true)
    shown.show()
    await setImmediate()
    assert.deepEqual(app.writes,reason==='resume'?[['alerts.read',{id:event}]]:[],reason)
  }
})

test('opening a group and returning to the inbox preserves retry of a different failed push',async()=>{
  const app=fixture()
  app.controls.issue='NETWORK'
  app.push()
  await setImmediate()
  const key=new URL(app.paths[0]!,'https://example.invalid').searchParams.get('retryKey')!
  app.controls.issue=''
  app.controls.kind='MESSAGE';app.controls.data={threadId:task}
  await app.api.openAlert(question,owner,()=>true,app.cache)
  assert.equal(app.paths.at(-1),'/razgovor/'+task)
  assert.deepEqual(app.writes,[])
  assert.equal(app.api.retryAlert(app.cache,owner,key),event)
  app.controls.issue='UNAVAILABLE'
  await assert.rejects(app.start(),/UNAVAILABLE/)
  assert.equal(app.api.retryAlert(app.cache,owner,key),undefined)
})

test('a support notification cannot be acknowledged by an older cached version during refresh',()=>{
  const source=readFileSync(new URL('../../src/support/case.tsx',import.meta.url),'utf8')
  const query={data:{id:task,version:1,mine:true,events:[]},fetchStatus:'fetching',isError:false,
    get isFetching(){return this.fetchStatus==='fetching'}}
  const element=(type:unknown,props:unknown)=>({type,props})
  const mocks:Record<string,unknown>={
    react:{useState:()=>[],useEffect(){}},'react/jsx-runtime':{jsx:element,jsxs:element},
    'react-native':{StyleSheet:{create:()=>({})}},'expo-router':{useLocalSearchParams:()=>({id:task})},
    '@tanstack/react-query':{useQuery:()=>query},'@/alerts/routes':routes,'@/data/rpc':{Failure},
    '@/auth/account':{useAccount:()=>({account:{userId:owner}})},'@/i18n':{useT:()=>String},
    '@/ui/theme':{color:{}},'./copy':{statusLabel:String,topicLabel:String},'./model':{actions:()=>[]},
    './access':{useExpired:()=>false,useAccessState:()=>({enabled:true,focused:true,offline:false})},
  }
  const out={} as {CaseScreen():{type:(props:object)=>{props:{arrived:boolean}},props:object}}
  const code=ts.transpileModule(source,{fileName:'case.tsx',compilerOptions:{jsx:ts.JsxEmit.ReactJSX,
    module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText
  new Function('exports','require',code)(out,(key:string)=>mocks[key]??{})
  const arrival=()=>{const view=out.CaseScreen();return view.type(view.props).props.arrived}
  assert.equal(arrival(),false)
  query.fetchStatus='paused'
  assert.equal(arrival(),false)
  query.fetchStatus='idle';query.isError=true
  assert.equal(arrival(),false)
  query.isError=false;query.data.version=2
  assert.equal(arrival(),true)
})
