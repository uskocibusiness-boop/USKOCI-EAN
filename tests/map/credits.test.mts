import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import { visibleFrame } from '../../src/map/geometry.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
type Node={children?:React.ReactNode;testID?:string;style?:object[];visible?:boolean;
  onPress?():void;onClose?():void;pointerEvents?:string;accessibilityElementsHidden?:boolean;accessibilityRole?:string}

test('map credits stay down left under the sheet, then collapse to a readable information button',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  t.after(async()=>{
    await act(async()=>root.unmount())
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT'])Reflect.deleteProperty(globalThis,key)
  })
  let credit!:Node,sheet!:Node,label:React.ReactNode,links=0
  const mods:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'expo-router':{useIsFocused:()=>true},'@/i18n':{useT:()=>String},
    'react-native-reanimated':{__esModule:true,useReducedMotion:()=>true,default:{Text:(p:Node)=>{
      React.useLayoutEffect(()=>{label=p.children;return ()=>{label=null}})
      return null
    }}},
    'react-native':{StyleSheet:{create:(s:object)=>s},View:(p:Node)=>p.children,Text:noop,Pressable:(p:Node)=>{
      if(p.testID==='map-credits')credit=p
      if(p.accessibilityRole==='link')links++
      return p.children
    }},
    '@/places':{placeAttribution:{}},'@/places/anchor':{neighborhoodAttribution:{}},
    '@/ui/page':{Sheet:(p:Node)=>{sheet=p;return p.visible?p.children:null}},
    '@/ui/icons':{InfoIcon:noop},'@/ui/theme':{color:{},font:{},type:{}},
  }
  const output={} as typeof import('../../src/map/credits.tsx')
  const code=ts.transpileModule(readFileSync(new URL('../../src/map/credits.tsx',import.meta.url),'utf8'),{
    fileName:'credits.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  new Function('exports','require',code)(output,(key:string)=>mods[key])
  const show=(bottom:number,browsed=false,key='first')=>act(async()=>root.render(h(output.Credits,
    {key,browse:true,visible:visibleFrame({width:360,height:700},{top:120,bottom}),floor:85,browsed})))
  const layout=()=>Object.assign({},...credit.style??[])
  await show(85)
  assert.match(String(label),/OpenStreetMap.*OpenMapTiles/)
  const placement=layout()
  assert.equal(placement.left,9)
  assert.equal(placement.bottom,96)
  assert.ok(placement.minWidth>=44 && placement.minHeight>=44)
  await show(370)
  assert.equal(layout().bottom,placement.bottom)
  assert.equal(layout().opacity,0,'the disabled button must not peek out under an inset task card')
  assert.equal(credit.pointerEvents,'none')
  assert.equal(credit.accessibilityElementsHidden,true)
  await act(async()=>{t.mock.timers.tick(6000)})
  await show(85)
  assert.notEqual(layout().opacity,0)
  assert.equal(credit.pointerEvents,'auto')
  assert.equal(credit.accessibilityElementsHidden,false)
  await act(async()=>{t.mock.timers.tick(4999)})
  assert.ok(label)
  await act(async()=>{t.mock.timers.tick(300)})
  assert.equal(label,null)
  await act(async()=>credit.onPress!())
  assert.ok(sheet.visible && links>=3)
  await act(async()=>sheet.onClose!())
  assert.equal(sheet.visible,false)
  await show(85,false,'second')
  assert.ok(label)
  await show(85,true,'second')
  assert.equal(label,null)
})
