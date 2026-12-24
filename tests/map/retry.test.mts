import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as geometry from '../../src/map/geometry.ts'
import type { MapCamera, MapPoint } from '../../src/map/types.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const run=(fn:()=>void)=>act(async()=>{fn()})

test('a slow map may finish, but a failed map requires a retry and restores the current pin or browsing position',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  t.after(async()=>{
    await run(()=>root.unmount())
    for (const key of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,key)
  })
  type ViewProps={children?:React.ReactNode;onLayout?(event:unknown):void}
  type MapProps=ViewProps & {onDidFinishLoadingMap():void;onDidFailLoadingMap():void;
    onRegionWillChange(event:unknown):void;onRegionDidChange(event:unknown):void;onPress(event:unknown):void
    pointerEvents:string;dragPan:boolean;touchZoom:boolean}
  let map!:MapProps, retry!:()=>void, center!:number[]
  let mounts=0
  const labels=new Set<React.ReactNode>()
  function label(p:ViewProps){
    React.useLayoutEffect(()=>{labels.add(p.children);return ()=>{labels.delete(p.children)}})
    return null
  }
  function locked(){
    assert.equal(map.pointerEvents,'none')
    assert.equal(map.dragPan,false)
    assert.equal(map.touchZoom,false)
  }
  const slow='Mapa se još učitava.',failed='Mapa trenutno nije dostupna.'
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:(p:ViewProps)=>{
      React.useLayoutEffect(()=>p.onLayout?.({nativeEvent:{layout:{width:300,height:190}}}),[])
      return p.children??null
    },StyleSheet:{create:(s:unknown)=>s},Text:label,ActivityIndicator:noop,Image:noop},
    '@maplibre/maplibre-react-native':{
      Map:(p:MapProps)=>{React.useLayoutEffect(()=>{mounts++},[]);map=p;return p.children},
      Camera:(p:{initialViewState:{center:number[]}})=>{center=p.initialViewState.center;return null},
    },
    '@react-native-community/netinfo':{useNetInfo:()=>({isConnected:true})},
    'react-native-reanimated':{useReducedMotion:()=>true},'@/i18n':{useLocale:()=>({t:String,language:'sr-Latn'})},
    '@/ui/art':{art:{}},'@/ui/theme':{color:{},type:{}},
    '@/ui/controls':{LinkButton:(p:{onPress:()=>void;label:string})=>{retry=p.onPress;return h(label,{children:p.label})}},
    './geometry.ts':geometry,'./style.ts':{styleJson:noop},'./pins.tsx':{Pins:noop},'./credits.tsx':{Credits:noop},
  }
  const source=ts.transpileModule(readFileSync(new URL('../../src/map/TaskMap.tsx',import.meta.url),'utf8'),{
    fileName:'TaskMap.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  const result={} as typeof import('../../src/map/TaskMap.tsx')
  new Function('exports','require',source)(result,(key:string)=>modules[key]??{})
  for (const mode of ['pick','browse'] as const) {
    const moving:boolean[]=[], picks:MapPoint[]=[], statuses:string[]=[]
    const initial={center:{latitude:44.8,longitude:20.4},zoom:14}
    const later={center:{latitude:45.2,longitude:19.9},zoom:16}
    const gesture={nativeEvent:{userInteraction:true,center:[20.45,44.82],zoom:15}}
    const show=(camera:MapCamera)=>run(()=>root.render(h(result.TaskMap,{mode,key:mode,initialCamera:camera,
      onStatus:value=>statuses.push(value),onMoving:value=>moving.push(value),onPick:point=>picks.push(point)})))
    await show(initial)
    const firstMount=mounts
    await run(()=>t.mock.timers.tick(14_999))
    assert.deepEqual([...labels],[])
    assert.deepEqual(statuses,['loading'])
    await run(()=>t.mock.timers.tick(1))
    assert.deepEqual([...labels],[slow,'Pokušajte ponovo'])
    assert.deepEqual(statuses,['loading','error'],'manual location entry remains available at the original deadline')
    locked()
    await run(()=>{map.onRegionWillChange(gesture);map.onPress({nativeEvent:{lngLat:[20.45,44.82]}})})
    assert.deepEqual([moving,picks],[[],[]])
    await run(()=>map.onDidFinishLoadingMap())
    assert.equal(mounts,firstMount)
    assert.deepEqual(statuses,['loading','error','ready'])
    assert.deepEqual([...labels],[])
    await run(()=>map.onRegionWillChange(gesture))
    await run(()=>map.onDidFailLoadingMap())
    assert.deepEqual(moving,[true,false])
    await run(()=>{map.onRegionDidChange(gesture);map.onDidFinishLoadingMap()})
    assert.deepEqual([...labels],[failed,'Pokušajte ponovo'])
    assert.equal(statuses.at(-1),'error')
    locked()
    await show(later)
    const previous=map
    await run(()=>retry())
    assert.equal(statuses.at(-1),'loading')
    await run(()=>previous.onDidFinishLoadingMap())
    locked()
    await run(()=>t.mock.timers.tick(15_000))
    assert.ok(labels.has(slow))
    await run(()=>{map.onDidFailLoadingMap();map.onDidFinishLoadingMap()})
    assert.deepEqual([...labels],[failed,'Pokušajte ponovo'])
    locked()
    await run(()=>retry())
    const target=mode==='pick'?later:initial
    assert.ok(Math.abs(center[0]!-target.center.longitude)<1e-8)
    assert.ok(Math.abs(center[1]!-target.center.latitude)<1e-8)
    assert.deepEqual(picks,[])
    await run(()=>{map.onDidFinishLoadingMap();t.mock.timers.tick(15_000)})
    assert.equal(statuses.at(-1),'ready')
    assert.deepEqual([...labels],[])
    await run(()=>{map.onRegionWillChange(gesture);map.onRegionDidChange(gesture)})
    assert.deepEqual(moving,[true,false,true,false])
    assert.equal(picks.length,mode==='pick'?1:0)
  }
})
