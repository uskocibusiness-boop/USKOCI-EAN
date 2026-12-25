import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import { createClient } from '@supabase/supabase-js'
import ts from 'typescript'
import * as confirmation from '../../src/auth/confirmation.ts'
import * as recovery from '../../src/auth/recovery.ts'
import * as policy from '../../src/auth/document-policy.ts'
import * as providers from '../../src/auth/providers.ts'
import * as layout from '../../src/entry/layout.ts'
import * as region from '../../src/region/index.ts'
import { chunkedStorage } from '../../src/data/secure-storage.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const email='person@example.invalid'
const relay='synthetic-alias@privaterelay.appleid.com'
const callback='uskociapp://auth?code='+'a'.repeat(32)
type Control={testID?:string;label?:string;disabled?:boolean;children?:React.ReactNode;selectable?:boolean;value?:string
  onPress?():void;onChangeText?(value:string):void}

// Keep the real entry component, Auth SDK and secure storage adapter across a
// simulated process restart. No network or platform service handles the test.
function phone(provider:boolean|{apple:'cancel'|'interrupt'|'success'},onSignup:()=>void=noop) {
  const apple=typeof provider==='object'?provider.apple:undefined
  const browser:{provider:string|null;redirect:string;callback:string|null}[]=[]
  const opened=Promise.withResolvers<void>()
  async function openAuthSessionAsync(url:string,redirect:string) {
    if(!apple)assert.fail('Unexpected provider login')
    const params=new URL(url).searchParams
    browser.push({provider:params.get('provider'),redirect,callback:params.get('redirect_to')})
    opened.resolve()
    // Suspend the old process while a fresh copy of Access handles the return.
    if(apple==='interrupt')return new Promise<never>(()=>{})
    return apple==='cancel'?{type:'cancel'}:{type:'success',url:callback}
  }
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  const saved=new Map<string,string>()
  const calls:string[]=[]
  const sent=Promise.withResolvers<void>()
  const cleanup=()=>{for(const key of ['window','IS_REACT_ACT_ENVIRONMENT'])Reflect.deleteProperty(globalThis,key)}
  const vault=chunkedStorage({
    getItem:async key=>saved.get(key)??null,setItem:async (key,value)=>{saved.set(key,value)},
    removeItem:async key=>{saved.delete(key)},
  })
  const network:typeof fetch=async (input,init)=>{
    const request=new URL(String(input))
    const action=request.searchParams.get('grant_type')??request.pathname.split('/').at(-1)!
    calls.push(action)
    const body=JSON.parse(String(init?.body))
    const login=(address:string)=>Response.json({access_token:'test',refresh_token:'fixture',expires_in:3600,
      user:{id:'synthetic',email:address}})
    if(action==='password') {
      if(!apple)return Response.json({error_code:'email_not_confirmed'},{status:400})
      assert.equal(body.email,email)
      return login(email)
    }
    if(['resend','signup','recover'].includes(action)) {
      if(action==='signup')onSignup()
      sent.resolve()
      if(action!=='recover')assert.equal(request.searchParams.get('redirect_to'),'uskociapp://auth')
      assert.equal(body.code_challenge_method,'s256')
      assert.equal(body.email,email)
      return Response.json({})
    }
    assert.equal(action,'pkce')
    assert.equal(body.auth_code,'a'.repeat(32))
    assert.ok(body.code_verifier)
    return login(apple?relay:email)
  }
  function start(initial:string|null=null,openURL:(url:string)=>Promise<void>=async()=>assert.fail('Unexpected external link')) {
    const backend=createClient('https://auth.invalid','fixture',{
      auth:{storage:vault,storageKey:'test.auth',persistSession:true,flowType:'pkce',
        autoRefreshToken:false,detectSessionInUrl:false},global:{fetch:network},
    })
    const reset=createClient('https://auth.invalid','fixture',{
      auth:{storageKey:'test.reset',persistSession:false,flowType:'pkce',
        autoRefreshToken:false,detectSessionInUrl:false},global:{fetch:network},
    })
    Object.assign(globalThis,{window:doc.defaultView,IS_REACT_ACT_ENVIRONMENT:true})
    const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
    const controls=new Map<string,Control>()
    function capture(p:Control) {
      React.useLayoutEffect(()=>{
        const id=p.testID??p.label??(typeof p.children==='string'?p.children:undefined)
        if(!id)return
        if(id==='access-help')assert.ok(!controls.has(id),'duplicate access help')
        controls.set(id,p)
        return ()=>{controls.delete(id)}
      })
      return null
    }
    const frame=(p:Control)=>h(React.Fragment,null,p.children)
    const transitions={duration:()=>transitions,withInitialValues:()=>transitions,easing:()=>transitions}
    const modules:Record<string,unknown>={
      react:React,'react/jsx-runtime':require('react/jsx-runtime'),
      'react-native':{View:frame,ScrollView:frame,ActivityIndicator:noop,StyleSheet:{create:(s:unknown)=>s},Keyboard:{dismiss:noop},
        useWindowDimensions:()=>({width:320,height:568,fontScale:1.8}),Platform:{OS:apple?'ios':'android'},
        Linking:{openURL,getInitialURL:async()=>initial,addEventListener:()=>({remove:noop})}},
      'react-native-reanimated':{__esModule:true,default:{View:frame},FadeIn:transitions,Easing:{out:noop},useReducedMotion:()=>true},
      '@tanstack/react-query':{useQueryClient:noop,useQuery:()=>({data:[{id:'RS',termsVersion:'trial.1',privacyVersion:'trial.1'}]})},
      '@/data/client':{build:{target:apple?'appstore':'play',url:'https://auth.invalid',
        signIn:apple?{apple:true}:{google:provider}},authStorageKey:'test.auth',backend:()=>backend,recoveryClient:()=>reset,vault},
      'expo-web-browser':{openAuthSessionAsync},'@/data/rpc':{},
      '@/data/errors':{explain:(_:unknown,error?:Error)=>error?.message},'@/account/logic':{displayName:String},
      '@/i18n':{useLocale:()=>({language:'sr-Latn',t:(s:string,data?:{n:number})=>s.replace('{n}',String(data?.n))})},
      '@/entry/layout':layout,'@/entry/intro':{useIntroReveal:noop},'./providers':providers,
      '@/ui/art':{Logo:noop,Art:noop},'@/ui/icons':{},'expo-image':{Image:noop},
      '@/ui/controls':{Button:capture,Touch:capture,IconButton:noop,Field:capture,LinkButton:capture,Notice:noop,T:capture},
      '@/ui/page':{Screen:frame,useBack:noop,Sheet:(p:Control & {visible:boolean;onClose():void})=>p.visible?
        h(React.Fragment,null,p.children,h(capture,{testID:'sheet-close',onPress:p.onClose})):null},
      '@/ui/theme':{type:{},color:{}},'@/region':region,
      './consent':{emptyConsent:{},Consent:(p:{identityOnly?:boolean;onChange:(v:unknown)=>void})=>p.identityOnly?null:
        h(capture,{testID:'fill-consent',onPress:()=>p.onChange({name:'Primer',market:'RS',adult:true,agreed:true})})},
      './confirmation':confirmation,'./document-policy.ts':policy,'./document-policy':policy,
      './document-service':{useConsentDocuments:()=>({agreed:true,docs:{},preview:{}}),verifyChoice:async()=>true},
      './recovery':recovery,
    }
    function load(file:string) {
      const source=readFileSync(new URL('../../src/auth/'+file,import.meta.url),'utf8')
      const code=ts.transpileModule(source,{fileName:file,compilerOptions:{
        target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,
      }}).outputText
      const exports:Record<string,React.ComponentType>={}
      new Function('exports','require',code)(exports,(name:string)=>modules[name])
      return exports
    }
    modules['./registration']=load('registration.ts')
    const login=load('provider-login.ts')
    modules['./provider-login']=apple?login:{...login,providerLogin:async()=>{throw new Error('fixture')}}
    modules['./access-help']=load('access-help.tsx')
    modules['./welcome']=load('welcome.tsx')
    const {Access}=load('access.tsx')
    const select=(id:string)=>{const p=controls.get(id);assert.ok(p,id);return p}
    return {
      show:()=>act(async()=>root.render(h(Access))),
      press:(id:string)=>act(async()=>{
        const p=select(id)
        assert.ok(!p.disabled)
        p.onPress!()
        if(id==='welcome-apple')await opened.promise
        if(id==='Pošaljite kod za potvrdu' || (id==='access-submit' && ['Napravi nalog','Pošaljite kod'].includes(p.label!)))
          await sent.promise
      }),
      fill:(id:string,value:string)=>act(async()=>select(id).onChangeText!(value)),
      close:async()=>{await act(async()=>root.unmount());await backend.auth.dispose();await reset.auth.dispose();cleanup()},select,controls,
      session:async()=>(await backend.auth.getSession()).data.session,
    }
  }
  return {calls,start,browser,applePending:()=>vault.getItem('test.auth.provider.appstore')}
}

for(const apple of ['success','interrupt'] as const) test('App Store Apple-only sign-in accepts a relay address: '+apple,async()=>{
  const app=phone({apple})
  let current=app.start()
  try {
    await current.show()
    assert.ok(!current.controls.has('welcome-google'))
    await current.press('welcome-apple')
    assert.deepEqual(app.browser,[{provider:'apple',redirect:'uskociapp://auth',callback:'uskociapp://auth'}])
    if(apple==='interrupt'){
      assert.ok(await app.applePending())
      assert.equal(current.select('welcome-login').disabled,true)
      assert.deepEqual(app.calls,[])
      await current.close()
      current=app.start(callback)
      await current.show()
    }
    assert.deepEqual(app.calls,['pkce'])
    assert.equal((await current.session())?.user.email,relay)
    assert.equal(await app.applePending(),null)
  } finally {await current.close()}
})

for(const apple of ['cancel','interrupt'] as const) test('App Store email login remains available after Apple '+apple,async()=>{
  const app=phone({apple})
  let current=app.start()
  try {
    await current.show()
    await current.press('welcome-apple')
    assert.equal(app.browser.length,1)
    assert.deepEqual(app.calls,[])
    if(apple==='interrupt'){
      await current.close()
      current=app.start()
      await current.show()
      assert.ok(await app.applePending())
    } else {
      assert.equal(await app.applePending(),null)
      assert.ok(!current.controls.has('access-help'))
    }
    await current.press('welcome-login')
    assert.ok(current.controls.has('welcome-apple'))
    assert.ok(!current.controls.has('welcome-google'))
    await current.fill('email',email)
    await current.fill('password','fixture password')
    await current.press('access-submit')
    assert.deepEqual(app.calls,['password'])
    assert.equal((await current.session())?.user.email,email)
    assert.equal(await app.applePending(),null)
  } finally {await current.close()}
})

test('signup requires ten characters without character classes, existing sign-in is unaffected',async()=>{
  for (const signup of [true,false]) {
    const app=phone(false)
    const current=app.start()
    try {
      await current.show()
      await current.press(signup?'welcome-new':'welcome-login')
      await current.fill('email',email)
      if (signup) {
        await current.press('fill-consent')
        await current.fill('password','abcdefgh😀')
        await act(async()=>current.select('access-submit').onPress!())
        assert.deepEqual(app.calls,[])
        assert.ok(!current.controls.has('access-help'))
      }
      await current.fill('password',signup?'abcdefghij':'abcdef')
      await current.press('access-submit')
      assert.deepEqual(app.calls,[signup?'signup':'password'])
    } finally { await current.close() }
  }
})

test('sign-in help keeps drafts private and usable without an email app',async()=>{
  const app=phone(true)
  const urls:string[]=[]
  const current=app.start(null,async url=>{urls.push(url);if(urls.length===1)throw new Error('No mail client')})
  const fallback='Nije moguće otvoriti vezu. Možete da kopirate adresu.'
  try {
    await current.show()
    assert.ok(!current.controls.has('access-help'))
    await current.press('welcome-google')
    assert.equal(current.select('access-help').label,'Pomoć pri prijavi')
    await current.press('welcome-login')
    assert.ok(!current.controls.has('access-help'))
    await current.press('access-submit')
    assert.ok(!current.controls.has('access-help'),'ordinary field validation is not a support incident')
    await current.press('welcome-google')
    assert.ok(current.controls.has('access-help'))
    await current.fill('email',email)
    await current.fill('password','fixture password')
    await current.press('access-help')
    assert.deepEqual(urls,[])
    assert.ok(current.controls.has('Ukratko opišite problem. Ne šaljite lozinku ni kod.'))
    assert.equal(current.select('access-help-address').children,'podrska@uskoci.rs')
    await current.press('access-help-write')
    assert.deepEqual(urls,['mailto:podrska@uskoci.rs'])
    assert.ok(current.controls.has(fallback))
    assert.equal(current.select('access-help-address').selectable,true)
    await current.press('sheet-close')
    assert.ok(!current.controls.has('access-help-address'))
    assert.equal(current.select('email').value,email)
    assert.equal(current.select('password').value,'fixture password')
    await current.press('access-help')
    assert.ok(!current.controls.has(fallback))
    await current.press('access-help-write')
    assert.deepEqual(urls,['mailto:podrska@uskoci.rs','mailto:podrska@uskoci.rs'])
    assert.ok(!current.controls.has(fallback))
    await current.press('sheet-close')
    await current.press('Zaboravili ste lozinku?')
    assert.ok(!current.controls.has('access-help'))
    assert.deepEqual(app.calls,[])
  } finally {await current.close()}
})

for (const google of [false,true]) test(`mail requested at login survives a cold start (Google enabled: ${google})`,async context=>{
  let now=Date.now()
  context.mock.method(Date,'now',()=>now)
  const app=phone(google)
  let current=app.start()
  try {
    await current.show()
    await current.press('welcome-login')
    await current.fill('email',email)
    await current.fill('password','fixture password')
    await current.press('access-submit')
    await current.press('Pošaljite kod za potvrdu')
    assert.ok(current.select('resend').disabled)
    assert.deepEqual(app.calls,['password','resend'])
    await current.close()
    current=app.start(callback.replace('uskociapp','uskoci-staging'))
    await current.show()
    assert.ok(current.controls.has('access-code'))
    assert.ok(current.select('resend').disabled)
    assert.equal(await current.session(),null)
    await current.close()
    now+=46_000
    current=app.start()
    await current.show()
    assert.equal(current.select('resend').label,'Novi kod za 14 s')
    assert.ok(current.select('resend').disabled)
    await current.close()
    now+=14_000
    current=app.start()
    await current.show()
    assert.equal(current.select('resend').disabled,false)
    await current.close()
    current=app.start(callback)
    await current.show()
    assert.deepEqual(app.calls,['password','resend','pkce'])
    assert.equal((await current.session())?.user.id,'synthetic')
  } finally {
    await current.close()
  }
})

for(const action of ['signup','recover']) test(`${action}: resend waits a minute from delivery even after timer suspension`,async context=>{
  let now=Date.now()
  context.mock.method(Date,'now',()=>now)
  context.mock.timers.enable({apis:['setTimeout']})
  const app=phone(false,()=>{now+=3100})
  let current=app.start()
  try {
    await current.show()
    await current.press(action==='signup'?'welcome-new':'welcome-login')
    assert.ok(!current.controls.has('access-help'))
    await current.fill('email',email)
    if(action==='signup') {
      await current.fill('password','fixture password')
      await current.press('fill-consent')
    } else await current.press('Zaboravili ste lozinku?')
    await current.press('access-submit')
    assert.deepEqual(app.calls,[action])
    assert.ok(!current.controls.has('access-help'))
    assert.equal(current.select('resend').label,'Novi kod za 60 s')
    if(action==='signup') {
      await current.close()
      current=app.start()
      await current.show()
      assert.equal(current.select('resend').label,'Novi kod za 60 s')
    }
    for(const [elapsed,left] of [[45_000,15],[14_000,1],[1000,0]] as const) {
      now+=elapsed
      await act(async()=>context.mock.timers.tick(1000))
      assert.equal(current.select('resend').disabled,left>0)
      assert.equal(current.select('resend').label,left?`Novi kod za ${left} s`:'Pošaljite ponovo')
    }
    if(action==='recover') {
      await current.close()
      current=app.start()
      await current.show()
      assert.ok(current.controls.has('welcome-login'))
      assert.ok(!current.controls.has('access-code'))
    }
    assert.deepEqual(app.calls,[action])
  } finally {await current.close()}
})
