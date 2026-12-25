import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import * as query from '@tanstack/react-query'
import React, {act,createElement as h} from 'react'
import ts from 'typescript'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const pass=({children}:React.PropsWithChildren)=>children
const t=(s:string,vars?:{n?:number})=>s.replace('{n}',String(vars?.n))
class Failure extends Error {
  code:string
  uncertain:boolean
  constructor(code:string,uncertain=false){super(code);this.code=code;this.uncertain=uncertain}
}

// Exercise both startup gates with a real React Query observer and delayed local replies.
test('a slow launch stays neutral through both reads, a failed read offers recovery',async ctx=>{
  ctx.mock.timers.enable({apis:['Date','setTimeout'],now:10_000})
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const visible=new Map<string,undefined|(()=>void)>()
  const item=(name?:string)=>({label,children,onPress}:{label?:string;children?:string;onPress?:()=>void})=>{
    const key=name??label??children!
    React.useLayoutEffect(()=>{visible.set(key,onPress);return ()=>{visible.delete(key)}})
    return null
  }
  const account={userId:'a',ready:true,profile:{id:'a',status:'ACTIVE'},preferences:{}}
  const session={user:{id:'a',email:'sample@example.invalid'}}
  const reads:PromiseWithResolvers<unknown>[]=[]
  const signals:AbortSignal[]=[]
  const checks:PromiseWithResolvers<unknown>[]=[]
  let changed!:(event:string,s:typeof session|null)=>void
  const foreground=new Set<(status:string)=>void>()
  const state=(status:string)=>act(async()=>{for(const change of foreground) change(status)})
  let network!:(state:{isConnected:boolean})=>void
  const controls={T:item(),LinkButton:item(),Button:item(),Notice:noop}
  let hardware:(()=>void)|undefined
  const exits:PromiseWithResolvers<void>[]=[]
  let closureVisits=0
  const enterName=item('enter-name')
  const backButton=item('setup-back')
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'@tanstack/react-query':query,
    'react-native':{Keyboard:{dismiss:noop},View:pass,ActivityIndicator:item('spinner'),AppState:{currentState:'active',
      addEventListener:(_:string,change:(status:string)=>void)=>{
        foreground.add(change)
        return {remove:()=>foreground.delete(change)}
      }},
      StyleSheet:{create:(v:unknown)=>v}},
    'react-native-gesture-handler':{GestureHandlerRootView:pass},'react-native-reanimated':{useReducedMotion:()=>false},
    'react-native-safe-area-context':{SafeAreaProvider:pass},'expo-status-bar':{StatusBar:noop},
    '@react-native-community/netinfo':{__esModule:true,default:{addEventListener:(change:typeof network)=>{network=change;return noop}}},
    'expo-router':{Stack:Object.assign(item('routes'),{Screen:noop})},
    '@supabase/supabase-js':{isAuthRetryableFetchError:(e:unknown)=>e==='offline'},
    '@/data/client':{configured:true,signOut:()=>{
      const exit=Promise.withResolvers<void>();exits.push(exit);return exit.promise
    },backend:()=>({auth:{
      onAuthStateChange:(cb:typeof changed)=>{changed=cb;return {data:{subscription:{unsubscribe:noop}}}},
      getSession:()=>{const r=Promise.withResolvers();checks.push(r);return r.promise},
      startAutoRefresh:noop,stopAutoRefresh:noop}})},
    '@/i18n':{LocaleProvider:pass,initialLanguage:async()=>'sr-Latn',useT:()=>t,useLocale:()=>({t,setLanguage:noop,language:'sr-Cyrl'})},
    '@/entry/intro':{Intro:pass,useIntroReady:noop},'@/entry/guide-origin':{useGuideOrigin:noop},
    '@/data/read-retry':{watchBusyReads:()=>noop},'@/alerts/runtime':{useAlertRuntime:noop,useNotificationEntry:noop},
    '@/auth/use-mail-language':{useMailLanguage:noop},'@/auth/access':{Access:item('access')},
    '@/data/rpc':{Failure},'./rpc':{Failure,read:(op:string,_body:object,signal:AbortSignal)=>{
      assert.equal(op,'account.self')
      signals.push(signal)
      const r=Promise.withResolvers();reads.push(r);return r.promise
    }},
    '@/ui/controls':controls,'./controls':controls,'./art':{Logo:item('logo')},'./theme':{color:{}},'@/ui/theme':{color:{}},
    '@/data/session-identity':{emailRegistrationSession:()=>false},
    './registration':{clearAfterActivation:async()=>{}},'./changes':{Changes:noop},
    '@/media/visible-photos':{usePortraitSession:noop},'@/media/portrait':{clearPortraitFiles:noop},
    './welcome':{
      AccessTitle:({title}:{title:string})=>h(controls.T,{label:title}),
      AccessHeader:({back}:{back:()=>void})=>h(backButton,{onPress:back}),
    },
    './consent':{LanguageSheet:noop,PrivacyContact:item('privacy-contact'),emptyConsent:{},
      Consent:({identityOnly,onChange,value}:{identityOnly?:boolean;onChange:(v:object)=>void;value:object})=>
        identityOnly ? h(enterName,{onPress:()=>onChange({...value,name:'Proba'})}) : null},
    './document-service':{useConsentDocuments:()=>({docs:{},preview:{}})},
    '@/account/rights-actions':{
      ClosureAction:({restricted,blockedContact,unfinished,back,retrySetup}:{restricted:boolean;blockedContact?:React.ReactNode;
        unfinished?:unknown;back:()=>void;retrySetup?:()=>void})=>{
        const setup=!!unfinished
        React.useEffect(()=>{ if(setup) closureVisits++ },[setup])
        assert.ok(restricted)
        if(unfinished){
          assert.deepEqual(unfinished,{market:'RS',language:'sr-Cyrl'})
          if(retrySetup) return h(item('recheck-closure'),{onPress:retrySetup})
          return h(item('unfinished-closure'),{onPress:back})
        }
        return blockedContact??null
      },
    },
    '@/interview/journal':{forgetAccountInterviews:async()=>{}},
  }
  function load(src:string){
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+src,import.meta.url),'utf8'),{
      fileName:src,compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
    }).outputText
    const out:Record<string,React.ComponentType<any>>={}
    new Function('exports','require',code)(out,(key:string)=>modules[key]??{})
    return out
  }
  modules['@/ui/page']={...load('ui/page.tsx'),useBack:(back?:()=>void)=>{if(back)hardware=back},
    Screen:({header,children}:React.PropsWithChildren<{header?:React.ReactNode}>)=>h(React.Fragment,null,header,children),
    Sheet:({visible,children,onClose}:React.PropsWithChildren<{visible:boolean;onClose:()=>void}>)=>
      visible?h(React.Fragment,null,children,h(item('sheet-close'),{onPress:onClose})):null}
  modules['./access-help']=modules['@/auth/access-help']=load('auth/access-help.tsx')
  modules['@/data/errors']=load('data/errors.ts')
  modules['@/data/requests']=load('data/requests.ts')
  modules['@/auth/account']=load('auth/account.tsx')
  const App=load('app/_layout.tsx').default!
  const tick=(ms:number)=>act(async()=>{ctx.mock.timers.tick(ms)})
  const busy=()=>assert.deepEqual([...visible.keys()].sort(),['Otvaramo aplikaciju…','logo','spinner'].sort())
  const retry='Pokušajte ponovo'
  const help='Pomoć pri prijavi'
  try {
    await act(async()=>root.render(h(App)))
    await tick(7999)
    assert.deepEqual([...visible.keys()].sort(),['logo','spinner'])
    await tick(1)
    assert.ok(visible.has('Otvaramo aplikaciju…') && visible.has('spinner'))
    assert.equal(checks.length,0)
    await act(async()=>changed('INITIAL_SESSION',session))
    await tick(51_000)
    busy()
    assert.equal(reads.length,1)
    await act(async()=>reads[0]!.reject(new Failure('NETWORK')))
    await tick(1)
    assert.ok(visible.has('Nalog nije učitan') && visible.has(retry) && !visible.has('routes'))
    assert.ok(!visible.has('Brisanje naloga') && !visible.has('Privatnost i moja prava'))
    assert.ok(visible.has(help))
    await act(async()=>{visible.get(retry)!()})
    await tick(1)
    busy()
    assert.equal(reads.length,2)
    await act(async()=>reads[1]!.resolve(account))
    await tick(1)
    assert.deepEqual([...visible.keys()],['routes'])

    await act(async()=>root.render(h(App,{key:'refresh'})))
    await act(async()=>changed('INITIAL_SESSION',null))
    await tick(0)
    await tick(8100)
    busy()
    await act(async()=>checks[0]!.resolve({error:'offline'}))
    const waiting=(seconds:number)=>'Proverite vezu sa internetom. Pokušajte ponovo za '+seconds+' s.'
    assert.ok(visible.has(waiting(60)) && !visible.has(retry))
    assert.ok(visible.has(help))
    await tick(1_000)
    assert.ok(visible.has(waiting(59)))
    await state('background')
    await tick(12_000)
    assert.ok(visible.has(waiting(59)))
    await state('active')
    assert.ok(visible.has(waiting(47)))
    await act(async()=>{network({isConnected:false});network({isConnected:true})})
    await tick(46_999)
    assert.ok(visible.has(waiting(1)) && !visible.has(retry))
    assert.equal(checks.length,1)
    await tick(1)
    assert.ok(visible.has(retry) && !visible.has(waiting(1)))
    const tryNow=visible.get(retry)!
    await act(async()=>{tryNow();tryNow()})
    assert.equal(checks.length,2)
    busy()
    await act(async()=>checks[1]!.resolve({data:{session:null}}))
    assert.deepEqual([...visible.keys()],['access'])
    assert.deepEqual([checks.length,reads.length],[2,2])

    // A genuine session change has priority. A network signal alone must
    // never grant access, mint a session or call getSession again.
    for (const event of ['TOKEN_REFRESHED','SIGNED_OUT','RESUME']) {
      const count:number=checks.length, profiles:number=reads.length
      await act(async()=>root.render(h(App,{key:event})))
      await act(async()=>changed('INITIAL_SESSION',null))
      await tick(0)
      await act(async()=>checks[count]!.resolve({error:'offline'}))
      assert.ok(visible.has(waiting(60)) && !visible.has('routes'))
      if(event==='RESUME'){
        await state('background')
        await tick(64_000)
        await state('active')
        assert.ok(visible.has(retry) && !visible.has(waiting(60)))
        await act(async()=>changed('SIGNED_OUT',null))
      } else {
        await tick(7_500)
        await act(async()=>changed(event,event==='SIGNED_OUT'?null:session))
      }
      if(event==='TOKEN_REFRESHED'){
        assert.equal(reads.length,profiles+1)
        assert.ok(!visible.has('routes') && !visible.has(waiting(53)))
        await act(async()=>reads[profiles]!.resolve(account))
        await tick(1)
      } else assert.equal(reads.length,profiles)
      await tick(60_001)
      assert.deepEqual([...visible.keys()],[event==='TOKEN_REFRESHED'?'routes':'access'])
      assert.equal(checks.length,count+1)
    }

    const launch=async(key:string)=>{
      const i=reads.length
      await act(async()=>root.render(h(App,{key})))
      await act(async()=>changed('INITIAL_SESSION',session))
      await tick(12_000)
      busy()
      assert.equal(reads.length,i+1)
      await act(async()=>reads[i]!.reject(new Failure('NETWORK',true)))
      return i
    }
    const slow=await launch('delayed-first-read')
    await tick(999)
    busy()
    assert.equal(reads.length,slow+1)
    await tick(1)
    assert.equal(reads.length,slow+2)
    await act(async()=>reads[slow+1]!.resolve(account))
    await tick(1)
    assert.deepEqual([...visible.keys()],['routes'])

    const stuck=await launch('delayed-retry')
    await tick(1000)
    await tick(8000)
    await tick(1)
    assert.equal(signals[stuck+1]!.aborted,true)
    assert.equal(reads.length,stuck+2)
    assert.ok(visible.has(retry) && visible.has('Nalog nije učitan'))
    assert.ok(!visible.has('Veza je prekinuta. Proverite mrežu pa pokušajte ponovo.'))
    await act(async()=>reads[stuck+1]!.resolve(account))
    await tick(1)
    assert.ok(!visible.has('routes'))
    await act(async()=>{visible.get(retry)!()})
    await tick(6000)
    assert.equal(signals[stuck+2]!.aborted,false)
    await act(async()=>reads[stuck+2]!.resolve(account))
    await tick(1)
    assert.deepEqual([...visible.keys()],['routes'])

    const exit=await launch('signed-out-during-retry')
    await tick(1000)
    await act(async()=>changed('SIGNED_OUT',null))
    assert.equal(signals[exit+1]!.aborted,true)
    await act(async()=>reads[exit+1]!.resolve(account))
    await tick(1)
    assert.deepEqual([...visible.keys()],['access'])
    const offline=await launch('offline-during-backoff')
    await act(async()=>query.onlineManager.setOnline(false))
    await tick(1000)
    await tick(1)
    assert.equal(reads.length,offline+1)
    assert.ok(visible.has('Proverite vezu sa internetom.') && !visible.has('routes'))
    await act(async()=>changed('SIGNED_OUT',null))
    await act(async()=>query.onlineManager.setOnline(true))
    await act(async()=>changed('SIGNED_IN',session))
    await act(async()=>reads.at(-1)!.reject(new Failure('SESSION_EXPIRED')))
    await tick(1000)
    assert.equal(reads.length,offline+2)
    assert.ok(visible.has('Prijava je istekla. Prijavite se ponovo.') && !visible.has('routes'))
    assert.ok(visible.has(help))

    for(const [status,market] of [['SUSPENDED','RS'],['SUSPENDED','ME'],['PENDING','RS'],['CLOSING','RS'],['REMOVED','RS']]) {
      await act(async()=>root.render(h(App,{key:status+market})))
      await act(async()=>changed('INITIAL_SESSION',session))
      await act(async()=>reads.at(-1)!.resolve({...account,ready:false,markets:[{id:'RS'}],
        preferences:status==='PENDING'?null:account.preferences,
        profile:status==='PENDING'?null:{...account.profile,status,market}}))
      await tick(1)
      assert.equal(visible.has(help),status==='SUSPENDED',status)
      assert.ok(!visible.has('privacy-contact'))
      assert.equal(visible.has('Privatnost i moja prava'),status==='PENDING',status)
      if(status==='SUSPENDED'){
        await act(async()=>visible.get('Brisanje naloga')!())
        assert.equal(visible.has('privacy-contact'),market==='RS')
        assert.ok(!visible.has('routes'))
        await act(async()=>hardware!())
        assert.ok(!visible.has('privacy-contact') && visible.has(help))
      }
      if (status==='PENDING') {
        assert.ok(visible.has('Završi prijavu') && visible.has('Nastavi'))
        assert.ok(!visible.has('Odjavite se'))
        await act(async()=>visible.get('Privatnost i moja prava')!())
        assert.ok(visible.has('privacy-contact') && visible.has('Brisanje naloga'))
        assert.ok(!visible.has('Izvoz podataka'))
        await act(async()=>visible.get('Brisanje naloga')!())
        assert.ok(visible.has('unfinished-closure') && !visible.has('Nastavi'))
        // Keep the same visit on return. A stale null profile allows a read only.
        await state('background')
        await state('active')
        await tick(1)
        assert.ok(visible.has('recheck-closure') && !visible.has('Nastavi'))
        await act(async()=>reads.at(-1)!.reject(new Failure('NETWORK')))
        await tick(1)
        assert.ok(visible.has('recheck-closure') && !visible.has('unfinished-closure'))
        await act(async()=>visible.get('recheck-closure')!())
        await act(async()=>reads.at(-1)!.resolve({...account,ready:false,markets:[{id:'RS'}],preferences:null,profile:null}))
        await tick(1)
        assert.ok(visible.has('unfinished-closure') && !visible.has('Nastavi'))
        assert.equal(closureVisits,1)
        await act(async()=>hardware!())
        assert.ok(visible.has('Nastavi') && !visible.has('unfinished-closure'))
        await act(async()=>visible.get('Privatnost i moja prava')!())
        const before:number=reads.length
        await state('background')
        await state('active')
        await tick(1)
        assert.equal(reads.length,before+1)
        assert.ok(!visible.has('Brisanje naloga'))
        await act(async()=>reads.at(-1)!.reject(new Failure('NETWORK')))
        await tick(1)
        assert.ok(visible.has('privacy-contact') && !visible.has('Brisanje naloga'))
        await act(async()=>hardware!())
        assert.ok(!visible.has('privacy-contact'))
        assert.equal(exits.length,0)
        const back=visible.get('setup-back')!
        await act(async()=>{back();back()})
        assert.equal(exits.length,1)
        assert.ok(!visible.has('Prekini prijavu'))
        await act(async()=>exits[0]!.reject(new Failure('NETWORK')))
        assert.ok(visible.has('Nastavi') && visible.has(help))
        await act(async()=>visible.get('enter-name')!())
        await act(async()=>hardware!())
        assert.ok(visible.has('Prekini prijavu'))
        assert.ok(!visible.has('Ostani ovde'))
        await act(async()=>visible.get('sheet-close')!())
        assert.ok(!visible.has('Prekini prijavu') && visible.has('Nastavi'))
        assert.equal(exits.length,1)
        await act(async()=>visible.get('setup-back')!())
        const leave=visible.get('Prekini prijavu')!
        await act(async()=>{leave();leave()})
        assert.equal(exits.length,2)
        await act(async()=>{changed('SIGNED_OUT',null);exits[1]!.resolve()})
        assert.ok(visible.has('access') && !visible.has('Nastavi'))
      }
      assert.ok(!visible.has('routes'))
    }
  } finally {
    await act(async()=>root.unmount())
    query.onlineManager.setOnline(true)
  }
})
