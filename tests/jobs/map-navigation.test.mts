import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import React,{ act, createElement as h } from 'react'
import ts from 'typescript'
import { validPoint } from '../../src/map/geometry.ts'
import * as stops from '../../src/jobs/stops.ts'
import type { ExactJobPlace } from '../../src/jobs/models.ts'
import type { TaskMapProps } from '../../src/map/types.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const first:ExactJobPlace={placeId:'a',name:'Grad',latitude:45.262349,longitude:19.801694,
  privateLabel:'Prva ulica 26',note:'Uputstvo za ulaz',area:'Oblast',city:'Grad'}
const second:ExactJobPlace={...first,placeId:'b',latitude:45.270246,longitude:19.839891,privateLabel:'Druga ulica 3'}

test('Google Maps links contain just one destination and never directions to an approximate point',()=>{
  const exact=stops.googleMapsUrl(first,true)
  assert.equal(exact,'https://www.google.com/maps/dir/?api=1&destination=45.262349%2C19.801694&dir_action=navigate')
  assert.equal(stops.googleMapsUrl(first,false),'https://www.google.com/maps/search/?api=1&query=45.262%2C19.802')
  for(const point of [{...first,latitude:NaN},{...first,latitude:90},{...second,longitude:181},{...second,longitude:-Infinity}]) {
    assert.equal(stops.googleMapsUrl(point,true),null)
    assert.equal(stops.googleMapsUrl(point,false),null)
  }
})

type Control={testID?:string;visible?:boolean;children?:React.ReactNode;end?:React.ReactNode
  accessibilityLabel?:string;disabled?:boolean;onPress?:()=>void;onRequestClose?:()=>void;onBack?:()=>void
  text?:string;command?:TaskMapProps['command'];markers?:TaskMapProps['markers'];onSelect?:TaskMapProps['onSelect']}
test('the full published map keeps stop names and navigates only after an explicit tap on the current address',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const nodes=new Map<string,Control>()
  const notices=new Set<string>()
  function View(p:Control) {
    React.useLayoutEffect(()=>{
      const id=p.testID
      if (id) { nodes.set(id,p);return ()=>{nodes.delete(id)} }
    })
    return p.visible===false ? null : h(React.Fragment,null,p.end,p.children)
  }
  function Notice(p:Control) {
    React.useLayoutEffect(()=>{if(p.text){notices.add(p.text);return ()=>{notices.delete(p.text!)}}})
    return null
  }
  const calls:string[]=[]
  let focused=true,fail=false
  let waiting:Promise<void>|undefined
  const AppState={currentState:'active'}
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{Modal:View,View,ScrollView:View,StyleSheet:{create:(s:unknown)=>s},AppState,
      Linking:{openURL:async(url:string)=>{calls.push(url);if(fail) throw Error('offline');await waiting}}},
    'react-native-reanimated':{useReducedMotion:()=>true},'expo-router':{useIsFocused:()=>focused},
    '@/ui/page':{Screen:View},'@/ui/controls':{IconButton:View,T:noop,Notice,Touch:View},
    '@/ui/icons':new Proxy({},{get:()=>noop}),'@/ui/art':{Art:noop},'@/ui/theme':{color:{}},
    '@/i18n':{useLocale:()=>({t:String,language:'sr-Latn'})},'@/region':{},'./stops':stops,
    '@/map':{TaskMap:View},'@/map/geometry':{validPoint},'./photos':{JobPhotos:noop}
  }
  const code=ts.transpileModule(readFileSync(new URL('../../src/jobs/description.tsx',import.meta.url),'utf8'),{
    fileName:'description.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  const target={} as typeof import('../../src/jobs/description.tsx')
  new Function('exports','require',code)(target,(key:string)=>{assert.ok(key in mocks,key);return mocks[key]})
  const places=[first,second]
  const show=(exactPlaces:ExactJobPlace[]|null,checkingPlaces=false)=>act(async()=>{
    root.render(h(target.Description,{description:'Probni zadatak',places,exactPlaces,checkingPlaces}))
  })
  const get=(id:string)=>{const node=nodes.get('location-'+id);assert.ok(node,id);return node}
  const press=(id:string)=>act(async()=>{const ctl=get(id);assert.ok(!ctl.disabled);ctl.onPress!()})
  try {
    await show(places)
    assert.ok(get('preview'))
    await press('open')
    assert.ok(!nodes.has('location-preview'))
    assert.equal(get('map').markers?.length,2)
    assert.deepEqual(get('map').markers?.map(m=>m.role),['start','end'])
    assert.ok(get('map').command && 'fit' in get('map').command!)
    assert.match(get('google-0').accessibilityLabel!,/Navigacija.*1\. Prva ulica 26/)
    assert.match(get('google-1').accessibilityLabel!,/2\. Druga ulica 3/)
    assert.doesNotMatch(JSON.stringify(get('map').markers),/ulaz|ulica|Grad/)
    assert.ok(!get('google-0').accessibilityLabel!.includes('Uputstvo'))
    await press('center-1')
    const command=get('map').command!
    assert.ok('center' in command && command.center.latitude===second.latitude)
    await act(async()=>{get('map').onSelect!('0')})
    const next=get('map').command!
    assert.ok('center' in next && next.center.latitude===first.latitude)
    await press('all')
    assert.ok('fit' in get('map').command!)
    assert.equal(calls.length,0,'centering and preview never leave the app')
    fail=true
    await press('google-0')
    assert.equal(notices.size,1)
    fail=false
    let finish!:()=>void
    waiting=new Promise<void>(resolve=>{finish=resolve})
    const button=get('google-1')
    await act(async()=>{button.onPress!();button.onPress!()})
    assert.equal(calls.length,2)
    assert.equal(calls[1],stops.googleMapsUrl(second,true))
    assert.ok(get('google-0').disabled)
    await act(async()=>{finish()})
    assert.equal(notices.size,0)
    assert.ok(!get('google-0').disabled)
    AppState.currentState='background'
    await press('google-0')
    assert.equal(calls.length,2)
    AppState.currentState='active'
    await show(null,true)
    assert.ok(!nodes.has('location-map'))
    await act(async()=>{button.onPress!()})
    assert.equal(calls.length,2,'a stale exact button cannot export coordinates during a refresh')
    await show(null)
    await press('open')
    assert.doesNotMatch(get('google-0').accessibilityLabel!,/Prva|ulaz|Navigacija/)
    await press('google-0')
    assert.equal(calls[2],stops.googleMapsUrl(first,false))
    await act(async()=>{get('full').onBack!()})
    assert.ok(get('preview'))
    const single=[first]
    await show(single)
    await press('open')
    assert.ok(!nodes.has('location-google-1') && !nodes.has('location-all'))
    assert.equal(get('map').markers?.[0]?.role,undefined)
    const stale=get('google-0').onPress!
    focused=false
    await show(single)
    assert.ok(!nodes.has('location-map'))
    await act(async()=>{stale()})
    focused=true
    await show(single)
    assert.ok(!nodes.has('location-map'))
    assert.equal(calls.length,3)
  } finally {
    await act(async()=>root.unmount())
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,key)
  }
})
