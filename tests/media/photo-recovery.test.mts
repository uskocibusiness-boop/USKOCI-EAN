import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React, {act, createElement as h} from 'react'
import ts from 'typescript'
import {photoPool} from '../../src/media/photo-pool.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
type View = {name:string; id?:string; owner?:string; hidden?:boolean; old?:boolean}
const view=React.createContext<View>({name:''})

test('a thumbnail joins one later successful transfer only within the same visible session',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const frames=new Map<string,string>(),files=new Set<string>()
  let reads=0, leases=0, fail=true, hold:Promise<void>|undefined
  let notify!:(state:string)=>void,auth!:(event:string,session:unknown)=>void
  const app={currentState:'active',addEventListener:(_:string,fn:typeof notify)=>{notify=fn;return {remove:noop}}}
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{AppState:app,StyleSheet:{create:Object,flatten:Object},View:noop,ActivityIndicator:noop},
    'expo-audio':{RecordingPresets:{HIGH_QUALITY:{}}},'expo-router':{useIsFocused:()=>!React.useContext(view).hidden},
    'expo-image':{Image:({source,cachePolicy}:{source:{uri:string};cachePolicy:string})=>{
      const {name}=React.useContext(view)
      assert.equal(cachePolicy,'none')
      React.useLayoutEffect(()=>{
        frames.set(name,source.uri)
        return ()=>{frames.delete(name)}
      },[source.uri,name])
      return null
    }},
    '@/i18n':{useT:()=>String},'@/ui/theme':{color:{}},'@/ui/controls':{T:noop},
    '@/data/client':{backend:()=>({auth:{onAuthStateChange:(cb:typeof auth)=>{
      auth=cb
      return {data:{subscription:{unsubscribe:noop}}}
    }}})},
    './portrait':{loadPortrait:()=> (modules['./client'] as {loadPrivateFile:()=>Promise<string>}).loadPrivateFile(),clearPortraitFiles:noop},
    './photo-pool':{photoPool},'./client':{
      loadPrivateFile:async()=>{
        const uri='temporary-'+(++reads)
        if(fail)throw Error('503')
        await hold
        files.add(uri)
        return uri
      },
      clearLocal:(uri:string)=>{assert.ok(files.delete(uri))},
    },
  }
  function load(file:string){
    const code=ts.transpileModule(readFileSync(new URL('../../src/media/'+file,import.meta.url),'utf8'),{
      fileName:file,compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
    }).outputText
    const out={}
    new Function('exports','require',code)(out,(key:string)=>modules[key]??{})
    return out
  }
  const visibility=load('visible-photos.ts') as typeof import('../../src/media/visible-photos.ts')
  const pool=visibility.visiblePhotos
  modules['./visible-photos']={
    visiblePhotos:{...pool,open:(id:string,owner?:string)=>{leases++;return pool.open(id,owner)}},
    usePhotoVisibility:()=>{
      const state=visibility.usePhotoVisibility()
      // Keep one stale consumer mounted to isolate the revision guard.
      return React.useContext(view).old ? {...state,revision:state.revision-1} : state
    },
  }
  const {MediaPhoto}=load('controls.tsx') as typeof import('../../src/media/controls.tsx')
  const show=(items:View[])=>act(async()=>root.render(h(React.Fragment,null,...items.map(v=>
    h(view.Provider,{value:v,key:v.name},h(MediaPhoto,{mediaId:v.id??'same',label:v.name,portraitViewer:v.owner}))))))
  const state=(next:string)=>act(async()=>{app.currentState=next;notify(next)})
  const tiles:View[]=[{name:'tile'},{name:'editor'},{name:'previous',old:true},
    {name:'other account',owner:'different'},{name:'different photo',id:'other'}]
  const open=[...tiles,{name:'full'},{name:'strip'}]
  try {
    await show(tiles)
    assert.deepEqual([reads,leases,files.size,frames.size],[3,5,0,0])
    await show(open)
    await show(tiles)
    assert.deepEqual([reads,leases,files.size],[4,7,0],'another failure cannot trigger a retry loop')
    fail=false
    await show(open)
    assert.deepEqual([...frames.keys()].sort(),['editor','full','strip','tile'])
    assert.deepEqual([reads,leases,files.size],[5,11,1])
    assert.equal(new Set(frames.values()).size,1)
    await show(tiles)
    assert.deepEqual([...frames.keys()].sort(),['editor','tile'])
    await show(open)
    assert.deepEqual([reads,leases,files.size],[5,13,1],'reopening shares the recovered file')
    await show([])
    assert.equal(files.size,0)

    // A delayed success cannot repair a view in another login or while hidden.
    const single=[tiles[0]!], pair=[...single,{name:'full'}]
    fail=true
    await show(single)
    fail=false
    let release!:()=>void
    hold=new Promise<void>(resolve=>{release=resolve})
    await show(pair)
    await act(async()=>auth('SIGNED_OUT',null))
    assert.equal(frames.size,0)
    hold=undefined
    await act(async()=>auth('SIGNED_IN',{user:{id:'next'}}))
    assert.equal(reads,8)
    const fresh=frames.get('tile')
    assert.ok(fresh)
    await act(async()=>release())
    assert.deepEqual([...files],[fresh])
    assert.deepEqual([...frames.values()],[fresh,fresh])
    await state('background')
    assert.equal(files.size+frames.size,0)
    await show([...pair,{name:'hidden',id:'different',hidden:true}])
    assert.equal(reads,8)
    await state('active')
    assert.equal(reads,9)
    assert.notEqual(frames.get('tile'),fresh)
    assert.equal(frames.size,2)
    await show([])
    assert.equal(files.size,0)
  } finally {
    await act(async()=>{root.unmount()})
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT'])Reflect.deleteProperty(globalThis,key)
  }
})
