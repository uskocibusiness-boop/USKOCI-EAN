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

test('a failed map releases a drag without picking, then restores the current pin or the browsing position',async t=>{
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
    onRegionWillChange(event:unknown):void;onRegionDidChange(event:unknown):void}
  let map!:MapProps, retry!:()=>void, center!:number[]
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:(p:ViewProps)=>{
      React.useLayoutEffect(()=>p.onLayout?.({nativeEvent:{layout:{width:300,height:190}}}),[])
      return p.children??null
    },StyleSheet:{create:(s:unknown)=>s},Text:noop,ActivityIndicator:noop,Image:noop},
    '@maplibre/maplibre-react-native':{
      Map:(p:MapProps)=>{map=p;return p.children},
      Camera:(p:{initialViewState:{center:number[]}})=>{center=p.initialViewState.center;return null},
    },
    '@react-native-community/netinfo':{useNetInfo:()=>({isConnected:true})},
    'react-native-reanimated':{useReducedMotion:()=>true},'@/i18n':{useLocale:()=>({t:String,language:'sr-Latn'})},
    '@/ui/art':{art:{}},'@/ui/theme':{color:{},type:{}},
    '@/ui/controls':{LinkButton:(p:{onPress:()=>void})=>{retry=p.onPress;return null}},
    './geometry.ts':geometry,'./style.ts':{styleJson:noop},'./pins.tsx':{Pins:noop},'./credits.tsx':{Credits:noop},
  }
  const source=ts.transpileModule(readFileSync(new URL('../../src/map/TaskMap.tsx',import.meta.url),'utf8'),{
    fileName:'TaskMap.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  const result={} as typeof import('../../src/map/TaskMap.tsx')
  new Function('exports','require',source)(result,(key:string)=>modules[key]??{})
  for (const mode of ['pick','browse'] as const) {
    const moving:boolean[]=[], picks:MapPoint[]=[]
    const initial={center:{latitude:44.8,longitude:20.4},zoom:14}
    const later={center:{latitude:45.2,longitude:19.9},zoom:16}
    const gesture={nativeEvent:{userInteraction:true,center:[20.45,44.82],zoom:15}}
    const show=(camera:MapCamera)=>run(()=>root.render(h(result.TaskMap,{mode,key:mode,initialCamera:camera,
      onMoving:value=>moving.push(value),onPick:point=>picks.push(point)})))
    await show(initial)
    await run(()=>map.onDidFinishLoadingMap())
    await run(()=>map.onRegionWillChange(gesture))
    await run(()=>map.onDidFailLoadingMap())
    assert.deepEqual(moving,[true,false])
    await run(()=>map.onRegionDidChange(gesture))
    await show(later)
    await run(()=>retry())
    const target=mode==='pick'?later:initial
    assert.ok(Math.abs(center[0]!-target.center.longitude)<1e-8)
    assert.ok(Math.abs(center[1]!-target.center.latitude)<1e-8)
    assert.deepEqual(picks,[])
    await run(()=>map.onDidFinishLoadingMap())
    await run(()=>{map.onRegionWillChange(gesture);map.onRegionDidChange(gesture)})
    assert.deepEqual(moving,[true,false,true,false])
    assert.equal(picks.length,mode==='pick'?1:0)
  }
})
