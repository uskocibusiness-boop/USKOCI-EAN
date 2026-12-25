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

test('profiles, tasks, reviews and messages reuse authorized portraits across navigation',async()=>{
  // Exercise the real Portrait, MediaPhoto, visibility boundary and media
  // client. Only the OS, transport and session are synthetic.
  const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty,removeEventListener:empty})
  const files=new Set<string>()
  const checks:string[]=[]
  const released=new Set<string>()
  let discarded=false, deny=false, native=0, broken=false
  const cached=()=>[...files].filter(f=>f.includes('/uskoci-portraits/'))
  const raw=()=>[...files].filter(f=>!cached().includes(f))
  const sent:string[]=[]
  const frames:string[]=[]
  let owner='first', current=avatar(1), focused='home', serial=0
  let notify!:(state:string)=>void, auth!:(event:string,session:unknown)=>void
  let hold:Promise<void>|undefined, fail=false
  const session=()=>({user:{id:owner},access_token:'fixture'})
  const app={currentState:'active',addEventListener:(_:string,fn:typeof notify)=>{notify=fn;return {remove:empty}}}
  const cache={uri:'file:///cache/'}
  class Directory {
    uri:string
    constructor(base:typeof cache,name:string){this.uri=base.uri+name+'/'}
    get exists(){return this.list().length>0}
    create(){}
    delete(){for(const f of this.list())f.delete()}
    list(){return cached().map(uri=>new File(uri))}
  }
  class File {
    uri:string
    constructor(path:string|typeof cache,name?:string) { this.uri=typeof path==='string'?path:path.uri+name }
    get exists(){return files.has(this.uri)}
    get size(){return this.exists?40:0}
    get name(){return this.uri.split('/').at(-1)}
    get modificationTime(){return [...files].indexOf(this.uri)}
    moveSync(other:File){this.delete();other.create();this.uri=other.uri}
    create(){files.add(this.uri)}
    write(){}
    delete(){files.delete(this.uri)}
  }
  const manipulator={manipulate:(uri:string,spec:{maxWidth:number;maxHeight:number})=>({
    release:empty,renderAsync:async()=>{
      assert.ok(files.has(uri))
      if (broken && cached().includes(uri)) { broken=false;throw Error('decode failed') }
      const id='ref-'+(++native)
      return {id,width:spec.maxWidth,height:spec.maxHeight,
        release(){released.add(id)},
        async saveAsync(){
          if(discarded)throw Error('DISK_FULL')
          const uri='file:///cache/temp-'+id+'.jpg';files.add(uri);return {uri}
        }}
    },
  })}
  const backing=React.createContext(false)
  const View=(p:{children?:React.ReactNode;accessibilityElementsHidden?:boolean;importantForAccessibility?:string})=>
    p.accessibilityElementsHidden && p.importantForAccessibility==='no-hide-descendants' ?
      h(backing.Provider,{value:true},p.children) : p.children??null
  const parts:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View,AppState:app,Platform:{OS:'android'},StyleSheet:{create:(v:unknown)=>v}},
    'expo-router':{useIsFocused:()=>React.useContext(screen)===focused},
    'expo-file-system':{File,Directory,Paths:{cache}},
    'expo-image-manipulator':{ImageManipulator:manipulator,SaveFormat:{JPEG:'jpeg'}},
    'expo-crypto':{randomUUID:()=>avatar(++serial),CryptoDigestAlgorithm:{SHA256:'sha256'},
      digestStringAsync:async(_:unknown,key:string)=>key.slice(-12).padStart(64,owner==='first'?'a':'b')},
    '@/data/session-identity':{sessionIdentity:()=>({sessionId:owner})},
    'expo-audio':{RecordingPresets:{HIGH_QUALITY:{}}},
    'expo/fetch':{fetch:async(_:string,req:{headers:Record<string,string>})=>{
      assert.equal(req.headers['x-media-op'],'download')
      sent.push(req.headers['x-media-id']!)
      await hold
      return {ok:!fail,status:403,headers:{get:()=> 'image/jpeg'},arrayBuffer:async()=>new Uint8Array([1]).buffer}
    }},
    'expo-image':{Image:(props:{source:{id:string};cachePolicy:string})=>{
      assert.equal(props.cachePolicy,'none')
      assert.ok(!released.has(props.source.id))
      frames.push(React.useContext(screen)+':'+props.source.id)
      return null
    }},
    '@/ui/avatar':{Avatar:()=>{frames.push(React.useContext(screen)+(React.useContext(backing)?':backing':':fallback'));return null}},
    '@/data/client':{build:{url:'https://local.invalid'},backend:()=>({auth:{
      getSession:async()=>({data:{session:session()}}),
      onAuthStateChange:(fn:typeof auth)=>{auth=fn;return {data:{subscription:{unsubscribe:empty}}}},
    }})},
    '@/auth/account':{useAccount:()=>({account:{userId:owner,profile:{id:owner,avatarId:current}},session:session()})},
    '@/i18n':{useT:()=>String},'@/ui/theme':{color:{}},
    '@/data/rpc':{Failure:Error,read:async(op:string,p:{mediaId:string})=>{
      assert.equal(op,'media.get');checks.push(p.mediaId)
      if(deny) throw Object.assign(new Error('UNAVAILABLE'),{code:'UNAVAILABLE'})
      return {id:p.mediaId,state:'ATTACHED',kind:'AVATAR'}
    }},'../../supabase/functions/media/format':{photoLimit:100},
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
  parts['./portrait']=load('media/portrait.ts')
  const visibility=load('media/visible-photos.ts') as typeof import('../../src/media/visible-photos.ts')
  parts['./visible-photos']=parts['@/media/visible-photos']=visibility
  parts['@/media']=load('media/controls.tsx')
  const { Portrait }=load('account/shared.tsx') as typeof import('../../src/account/shared.tsx')
  const activeSession=()=>{visibility.usePortraitSession(owner,current);return null}
  const show=async(page:string,views:Record<string,string|null>,deferred=false)=>{
    focused=page
    frames.length=0
    await act(async()=>root.render(h(React.Fragment,null,h(activeSession,{key:'session'}),
      ...Object.entries(views).map(([route,avatarId])=>h(screen.Provider,{value:route,key:route},
        h(Portrait,{name:'Primer',avatarId,deferred,size:route==='home'?38:56})))) ))
  }
  const state=async(next:string)=>act(async()=>{app.currentState=next;notify(next)})
  const via=(route:string)=>frames.filter(x=>x.startsWith(route+':'))
  try {
    const other=avatar(2)
    await show('home',{home:current})
    assert.equal(via('home').at(-1),'home:ref-1')
    await show('profile',{home:current,profile:current})
    assert.equal(via('profile')[0],'profile:ref-1')
    assert.ok(via('home').every(f=>f==='home:ref-1'),'outgoing route never flashes the initial')
    await show('reviews',{reviews:current})
    assert.equal(via('reviews')[0],'reviews:ref-1')
    await show('empty',{})
    await show('home',{home:current})
    assert.deepEqual(via('home'),via('home').map(()=>'home:ref-1'))
    assert.equal(via('home')[0],'home:ref-1')
    await show('list',{list:other},true)
    assert.deepEqual(sent,[current],'off-screen avatars do not start downloads')
    await show('list',{list:other})
    assert.equal(via('list').at(-1),'list:ref-2')
    assert.ok(!via('list').includes('list:fallback'))
    await show('task',{list:other,task:other})
    assert.equal(via('task')[0],'task:ref-2')
    await show('empty',{})
    for(const route of ['card','person','reviews','person','inbox','room','menu','inbox']) {
      await show(route,{[route]:other},route==='card')
      assert.equal(via(route)[0],route+':ref-2')
      assert.ok(via(route).every(f=>f.endsWith('ref-2')))
    }
    assert.equal(checks.length,0,'no extra round trip while navigating')
    assert.deepEqual(sent,[current,other])
    assert.equal(raw().length,0,'even a visible portrait has no raw temporary file')
    assert.equal(cached().length,2)
    await show('inbox',{inbox:null})
    assert.deepEqual(via('inbox'),['inbox:fallback'])
    await show('inbox',{inbox:other,home:current})
    await state('background')
    assert.deepEqual([...released].sort(),['ref-1','ref-2'])
    await state('active')
    assert.deepEqual(checks,[other],'hidden screens make no requests on return')
    assert.equal(sent.length,2,'only recheck access before reading the thumbnail')
    assert.equal(via('inbox').at(-1),'inbox:ref-3')
    await show('home',{home:current})
    assert.deepEqual(checks,[other,current])
    assert.equal(sent.length,2)
    current=avatar(3)
    await show('home',{home:current})
    assert.equal(sent.at(-1),current)
    assert.equal(via('home').at(-1),'home:ref-5')
    assert.ok(!via('home').some(f=>f.endsWith('ref-4')))
    assert.ok(released.has('ref-4'))
    await show('home',{home:null})
    assert.deepEqual(via('home'),['home:fallback'])
    await state('background')
    deny=true
    await show('person',{person:other})
    await state('active')
    assert.equal(via('person').at(-1),'person:fallback')
    assert.equal(sent.length,3,'permission denial never triggers a download')
    assert.ok(!cached().some(f=>f.endsWith('000000000002.jpg')))
    deny=false
    broken=true
    await show('home',{home:current})
    assert.equal(sent.length,4,'repair a damaged thumbnail once')
    assert.equal(sent.at(-1),current)
    await act(async()=>auth('SIGNED_OUT',null))
    assert.equal(files.size,0)
    owner='next'
    await act(async()=>auth('SIGNED_IN',session()))
    assert.equal(sent.length,4,'stale views cannot read for a different viewer')
    await show('home',{home:current})
    assert.equal(sent.length,5,'another login cannot reuse the previous cache')
    let finish!:()=>void
    hold=new Promise<void>(resolve=>{finish=resolve})
    await show('inbox',{inbox:other})
    await show('room',{room:other})
    assert.equal(sent.length,6,'reuse the transfer during a rapid change of route')
    await act(async()=>finish())
    assert.ok(via('room').at(-1)?.startsWith('room:ref-'))
    hold=new Promise<void>(resolve=>{finish=resolve})
    current=avatar(4)
    await show('home',{home:current})
    await act(async()=>auth('SIGNED_OUT',null))
    await act(async()=>finish())
    hold=undefined
    assert.equal(files.size,0,'ignore a late result after logout')
    fail=true
    await act(async()=>auth('SIGNED_IN',session()))
    assert.equal(via('home').at(-1),'home:fallback')
    fail=false
    discarded=true
    await show('menu',{menu:current})
    assert.ok(via('menu').at(-1)?.startsWith('menu:ref-'),'an unavailable disk does not prevent a display')
    assert.equal(files.size,0)
    const last=sent.length
    await show('home',{home:current})
    assert.equal(sent.length,last)
  } finally {
    await act(async()=>root.unmount())
    assert.equal(files.size,0)
  }
})
