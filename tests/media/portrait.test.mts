import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import { photoPool } from '../../src/media/photo-pool.ts'
import { inSession } from '../../src/media/session.ts'
import { isPrivateMediaCacheFile } from '../../src/media/cache-name.ts'

const require = createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const empty=()=>null
const avatar = (n:number)=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0')
const screen = React.createContext('')

test('own portrait follows the signed-in foreground, others follow their visible screen',async()=>{
  // Exercise the real Portrait, MediaPhoto, visibility boundary and media
  // client. Only the OS, transport and session are synthetic.
  const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty,removeEventListener:empty})
  const files=new Set<string>()
  const sent:string[]=[]
  const frames:string[]=[]
  let owner='first', current=avatar(1), focused='home', serial=0
  let notify!:(state:string)=>void, auth!:(event:string,session:unknown)=>void
  let hold:Promise<void>|undefined, fail=false
  const session=()=>({user:{id:owner},access_token:'fixture'})
  const app={currentState:'active',addEventListener:(_:string,fn:typeof notify)=>{notify=fn;return {remove:empty}}}
  const cache={uri:'file:///cache/'}
  class File {
    uri:string
    constructor(path:string|typeof cache,name?:string) { this.uri=typeof path==='string'?path:path.uri+name }
    get exists(){return files.has(this.uri)}
    create(){files.add(this.uri)}
    write(){}
    delete(){files.delete(this.uri)}
  }
  const backing=React.createContext(false)
  const View=(p:{children?:React.ReactNode;accessibilityElementsHidden?:boolean;importantForAccessibility?:string})=>
    p.accessibilityElementsHidden && p.importantForAccessibility==='no-hide-descendants' ?
      h(backing.Provider,{value:true},p.children) : p.children??null
  const parts:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View,AppState:app,Platform:{OS:'android'},StyleSheet:{create:(v:unknown)=>v}},
    'expo-router':{useIsFocused:()=>React.useContext(screen)===focused},
    'expo-file-system':{File,Paths:{cache}},'expo-crypto':{randomUUID:()=>avatar(++serial)},
    'expo-audio':{RecordingPresets:{HIGH_QUALITY:{}}},
    'expo/fetch':{fetch:async(_:string,req:{headers:Record<string,string>})=>{
      assert.equal(req.headers['x-media-op'],'download')
      sent.push(req.headers['x-media-id']!)
      await hold
      return {ok:!fail,status:403,headers:{get:()=> 'image/jpeg'},arrayBuffer:async()=>new Uint8Array([1]).buffer}
    }},
    'expo-image':{Image:(props:{source:{uri:string};cachePolicy:string})=>{
      assert.equal(props.cachePolicy,'none')
      frames.push(React.useContext(screen)+':'+props.source.uri)
      return null
    }},
    '@/ui/avatar':{Avatar:()=>{frames.push(React.useContext(screen)+(React.useContext(backing)?':backing':':fallback'));return null}},
    '@/data/client':{build:{url:'https://local.invalid'},backend:()=>({auth:{
      getSession:async()=>({data:{session:session()}}),
      onAuthStateChange:(fn:typeof auth)=>{auth=fn;return {data:{subscription:{unsubscribe:empty}}}},
    }})},
    '@/auth/account':{useAccount:()=>({account:{userId:owner,profile:{id:owner,avatarId:current}},session:session()})},
    '@/i18n':{useT:()=>String},'@/ui/theme':{color:{}},
    '@/data/rpc':{Failure:Error},'../../supabase/functions/media/format':{photoLimit:100},
    './session':{inSession},'./cache-name':{isPrivateMediaCacheFile},'./photo-pool':{photoPool},
  }
  function load(path:string) {
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+path,import.meta.url),'utf8'),{
      fileName:path,compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
    }).outputText
    const out={}
    new Function('exports','require',code)(out,(name:string)=>parts[name]??{})
    return out
  }
  parts['./client']=load('media/client.ts')
  parts['./visible-photos']=load('media/visible-photos.ts')
  parts['@/media']=load('media/controls.tsx')
  const { Portrait }=load('account/shared.tsx') as typeof import('../../src/account/shared.tsx')
  const show=async(page:string,views:Record<string,string|null>)=>{
    focused=page
    frames.length=0
    await act(async()=>root.render(h(React.Fragment,null,
      ...Object.entries(views).map(([route,avatarId])=>h(screen.Provider,{value:route,key:route},
        h(Portrait,{name:'Primer',avatarId,size:route==='home'?38:56})))) ))
  }
  const state=async(next:string)=>act(async()=>{app.currentState=next;notify(next)})
  const via=(route:string)=>frames.filter(x=>x.startsWith(route+':'))
  try {
    await show('home',{home:current})
    const original=Array.from(files)[0]!
    assert.ok(original)
    assert.deepEqual(sent,[current])
    await show('menu',{home:current,menu:current})
    assert.equal(sent.length,1,'a tab switch should not download the avatar again')
    assert.equal(via('menu')[0],'menu:'+original,'warm first paint, no initials')
    await show('home',{home:current,menu:current})
    assert.equal(sent.length,1)
    assert.deepEqual([...files],[original])
    await show('other',{home:current,other:avatar(2)})
    assert.equal(files.size,2)
    // A local URI can be ready a frame before the native image has decoded.
    assert.equal(via('other').at(-2),'other:backing','leave initials behind the photo without a second spoken label')
    assert.ok(via('other').at(-1)?.startsWith('other:file:'))
    await show('home',{home:current,other:avatar(2)})
    assert.deepEqual([...files],[original],'a third party portrait is removed immediately')
    await show('other',{home:current,other:avatar(2)})
    assert.deepEqual(sent,[current,avatar(2),avatar(2)])
    await state('background')
    assert.equal(files.size,0)
    await state('active')
    assert.equal(sent.length,4,'hidden tabs do not fetch on resume')
    await show('home',{home:current})
    assert.equal(sent.length,5)
    const old=[...files][0]!
    await show('menu',{home:current,menu:current})
    assert.equal(sent.length,5)
    current=avatar(3)
    await show('home',{home:current,menu:current})
    assert.equal(files.has(old),false)
    assert.ok(!frames.some(frame=>frame.endsWith(old)))
    assert.equal(sent.length,6,'a changed portrait refreshes once even across mounted screens')
    assert.equal(sent.at(-1),current)
    await show('home',{home:null})
    assert.equal(files.size,0)
    await show('home',{home:current})
    await act(async()=>auth('SIGNED_OUT',null))
    assert.equal(files.size,0)
    owner='next'
    await act(async()=>auth('SIGNED_IN',session()))
    assert.equal(files.size,1)
    assert.equal(sent.length,8)
    let finish!:()=>void
    hold=new Promise<void>(resolve=>{finish=resolve})
    current=avatar(4)
    await show('home',{home:current})
    await show('menu',{home:current,menu:current})
    assert.equal(sent.length,9,'an in-flight request survives rapid navigation')
    await act(async()=>auth('SIGNED_OUT',null))
    await act(async()=>{finish()})
    assert.equal(files.size,0,'a late response never populates the next session')
    fail=true
    await act(async()=>auth('SIGNED_IN',session()))
    assert.equal(files.size,0)
    assert.equal(via('menu').at(-1),'menu:fallback')
    fail=false
    await show('home',{home:current,menu:current})
    assert.equal(files.size,1,'a failed request can be tried again')
  } finally {
    await act(async()=>root.unmount())
    assert.equal(files.size,0)
  }
})
