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
import * as region from '../../src/region/index.ts'
import { chunkedStorage } from '../../src/data/secure-storage.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const email='person@example.invalid'
const callback='uskociapp://auth?code='+'a'.repeat(32)
type Control={testID?:string;label?:string;disabled?:boolean;children?:React.ReactNode
  onPress?():void;onChangeText?(value:string):void}

// Keep the real entry component, Auth SDK and secure storage adapter across a
// simulated process restart. No network or platform service handles the test.
function phone(google:boolean,onSignup:()=>void=noop) {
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
    if(action==='password') return Response.json({error_code:'email_not_confirmed'},{status:400})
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
    return Response.json({access_token:'test',refresh_token:'fixture',expires_in:3600,user:{id:'synthetic',email}})
  }
  function start(initial:string|null=null) {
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
        const id=p.testID??p.label
        if(!id)return
        controls.set(id,p)
        return ()=>{controls.delete(id)}
      })
      return null
    }
    const frame=(p:Control)=>h(React.Fragment,null,p.children)
    const transitions={duration:()=>transitions,withInitialValues:()=>transitions,easing:()=>transitions}
    const modules:Record<string,unknown>={
      react:React,'react/jsx-runtime':require('react/jsx-runtime'),
      'react-native':{View:frame,ScrollView:frame,StyleSheet:{create:(s:unknown)=>s},Keyboard:{dismiss:noop},
        useWindowDimensions:()=>({width:360,height:800,fontScale:1}),Platform:{OS:'android'},
        Linking:{getInitialURL:async()=>initial,addEventListener:()=>({remove:noop})}},
      'react-native-reanimated':{__esModule:true,default:{View:frame},FadeIn:transitions,Easing:{out:noop},useReducedMotion:()=>true},
      '@tanstack/react-query':{useQueryClient:noop,useQuery:()=>({data:[{id:'RS',termsVersion:'trial.1',privacyVersion:'trial.1'}]})},
      '@/data/client':{build:{target:'play',signIn:{google}},authStorageKey:'test.auth',backend:()=>backend,recoveryClient:()=>reset,vault},
      'expo-web-browser':{openAuthSessionAsync:()=>assert.fail('Unexpected provider login')},'@/data/rpc':{},
      '@/data/errors':{explain:(_:unknown,error?:Error)=>error?.message},'@/account/logic':{displayName:String},
      '@/i18n':{useLocale:()=>({language:'sr-Latn',t:(s:string,data?:{n:number})=>s.replace('{n}',String(data?.n))})},
      '@/entry/layout':{entryLayout:()=>({})},
      '@/ui/controls':{Button:capture,Field:capture,LinkButton:capture,Notice:noop,T:noop},
      '@/ui/page':{Screen:frame,useBack:noop},'@/ui/theme':{type:{}},'@/region':region,
      './consent':{emptyConsent:{},Consent:(p:{identityOnly?:boolean;onChange:(v:unknown)=>void})=>p.identityOnly?null:
        h(capture,{testID:'fill-consent',onPress:()=>p.onChange({name:'Primer',market:'RS',adult:true,agreed:true})})},
      './confirmation':confirmation,'./document-policy.ts':policy,'./document-policy':policy,
      './document-service':{useConsentDocuments:()=>({agreed:true}),verifyChoice:async()=>true},
      './recovery':recovery,
      './welcome':{Welcome:(p:{signIn:()=>void;signUp:()=>void})=>h(React.Fragment,null,
        h(capture,{testID:'login',onPress:p.signIn}),h(capture,{testID:'signup',onPress:p.signUp})),
        AccessHeader:noop,ProviderButtons:noop},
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
    modules['./provider-login']=load('provider-login.ts')
    const {Access}=load('access.tsx')
    const select=(id:string)=>{const p=controls.get(id);assert.ok(p,id);return p}
    return {
      show:()=>act(async()=>root.render(h(Access))),
      press:(id:string)=>act(async()=>{
        const p=select(id)
        assert.ok(!p.disabled)
        p.onPress!()
        if(id==='Pošaljite kod za potvrdu' || (id==='access-submit' && ['Napravi nalog','Pošaljite kod'].includes(p.label!)))
          await sent.promise
      }),
      fill:(id:string,value:string)=>act(async()=>select(id).onChangeText!(value)),
      close:async()=>{await act(async()=>root.unmount());await backend.auth.dispose();await reset.auth.dispose();cleanup()},select,controls,
      session:async()=>(await backend.auth.getSession()).data.session,
    }
  }
  return {calls,start}
}

for (const google of [false,true]) test(`mail requested at login survives a cold start (Google enabled: ${google})`,async context=>{
  let now=Date.now()
  context.mock.method(Date,'now',()=>now)
  const app=phone(google)
  let current=app.start()
  try {
    await current.show()
    await current.press('login')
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
    await current.press(action==='signup'?'signup':'login')
    await current.fill('email',email)
    if(action==='signup') {
      await current.fill('password','fixture password')
      await current.press('fill-consent')
    } else await current.press('Zaboravili ste lozinku?')
    await current.press('access-submit')
    assert.deepEqual(app.calls,[action])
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
      assert.ok(current.controls.has('login'))
      assert.ok(!current.controls.has('access-code'))
    }
    assert.deepEqual(app.calls,[action])
  } finally {await current.close()}
})
