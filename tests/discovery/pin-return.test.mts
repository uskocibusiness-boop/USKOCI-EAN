import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as filters from '../../src/discovery/filters.ts'
import * as focus from '../../src/discovery/focus.ts'
import * as navigation from '../../src/discovery/navigation.ts'
import * as results from '../../src/discovery/results.ts'
import {visibleFrame} from '../../src/map/geometry.ts'
import type { MapCamera, TaskMapProps } from '../../src/map/types.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const run=(fn:()=>void)=>act(async()=>{fn()})

test('closing a map selection restores the first view except for a direct link or an intervening gesture',async t=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  t.after(async()=>{
    await run(()=>root.unmount())
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT'])Reflect.deleteProperty(globalThis,key)
  })

  const bounds={west:19,south:44,east:21,north:46}
  const initial={center:{longitude:20,latitude:45},zoom:15}
  const pins=['a','b'].map((id,i)=>({id,count:1,longitude:20+(i?1:-1)/1000,latitude:45}))
  const items=pins.map(p=>({...p,mode:'ON_SITE',places:[p]}))
  const first={pins,items,total:2,onSite:2}
  const requests=new Set<string>(),moves:MapCamera[]=[]
  let map!:TaskMapProps,dismiss!:()=>void,link:string|undefined,focused=true
  type Box={children?:React.ReactNode;testID?:string;style?:object[];onLayout?(event:unknown):void}
  type Card={job?:{id:string};dismiss():void;measure(height:number):void;height:number;pane:number}
  type List={pinCount:boolean;pane:number;hidden:boolean;level:number;setLevel(n:number):void;revision:number
    compact:boolean;measure(n:number):void;measureCard(n:number):void;stops:[number,number,number];extra:number}
  let showMap:(()=>void)|undefined
  let fontScale=1,toolbar=105,compactTools=false
  let size={width:360,height:710},bar=64,safe=12,mounts=0
  const preview={} as {SelectedCard:React.ComponentType<Card>}
  let card!:Card,list!:List
  const resize=async(width:number,height:number)=>{
    size={width,height};bar=95;safe=24
    await render()
  }
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{useWindowDimensions:()=>({...size,fontScale}),ScrollView:(p:Box)=>p.children,View:(p:Box)=>{
      const selected=p.testID==='map-selection'
      const height=selected?Math.min(200,Object.assign({},...p.style!).maxHeight):size.height
      React.useLayoutEffect(()=>p.onLayout?.({nativeEvent:{layout:{width:size.width,height}}}),[height,size.width])
      return p.children
    },StyleSheet:{create:(s:unknown)=>s}},
    'react-native-reanimated':{__esModule:true,default:{View:noop},useReducedMotion:noop,useAnimatedStyle:noop,
      useAnimatedReaction:noop,useSharedValue:noop,useDerivedValue:noop},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({bottom:safe})},
    'expo-router':{useIsFocused:()=>focused,useFocusEffect:noop,useLocalSearchParams:()=>({selectedId:link}),
      useNavigation:()=>({setParams:noop})},
    '@/ui/theme':{color:{}},'@/ui/page':{Screen:(p:Box)=>p.children},'@/ui/map-tabs':{useMapTabs:()=>({height:bar})},
    '@/auth/account':{useAccount:()=>({account:{profile:{market:'RS'}}})},'@/i18n':{useT:()=>String,useLocale:()=>({language:'sr-Latn',t:String})},
    '@/ui/loading':{Reveal:(p:Box)=>p.children},'@/jobs/card':{JobCard:noop},
    '@/map':{TaskMap:(p:TaskMapProps)=>{
      map=p
      React.useLayoutEffect(()=>{
        mounts++
        p.onStatus?.('ready')
        p.onCamera?.({...initial,bounds,frame:bounds},'initial')
      },[])
      React.useEffect(()=>{
        const cmd=p.command
        if(!cmd)return
        assert.ok('center' in cmd)
        const next={center:cmd.center,zoom:cmd.zoom}
        moves.push(next)
        p.onMoving?.(true,'command')
        p.onCommandHandled?.(cmd.key)
        p.onMoving?.(false)
        p.onCamera?.({...next,bounds,frame:bounds},'command')
      },[p.command])
      return null
    }},
    './navigation.ts':navigation,'./focus.ts':focus,'./results.ts':results,
    './camera.ts':{initialCamera:()=>initial},'./search-cache.ts':{matchesRoute:()=>true},
    './filters.ts':{...filters,fromRoute:({selectedId}:{selectedId?:string})=>({
      filters:{...filters.defaults,area:{kind:'bounds',bounds}},selectedId})},
    './queries.ts':{useResults:(f:filters.Filters)=>{
      requests.add(JSON.stringify(filters.searchBody(f)))
      return {first,items,pins,body:{},result:{}}
    },useSelected:()=>({})},
    './location.tsx':{useLocationRequest:()=>({busy:false})},'./list.tsx':{ResultsList:(p:List)=>{list=p;return null}},
    './peek.tsx':{RemoteSelection:noop,SelectedCard:(p:Card)=>{
      card=p;dismiss=p.dismiss
      return h(preview.SelectedCard,p)
    }},
    './toolbar.tsx':{Toolbar:(p:{compact:boolean;selected:boolean;showMap?:()=>void;measure(height:number):void})=>{
      showMap=p.showMap
      compactTools=p.compact
      const height=p.compact?56:p.selected?57:toolbar
      React.useLayoutEffect(()=>p.measure(height),[height])
      return null
    }},
  }
  const peek=ts.transpileModule(readFileSync(new URL('../../src/discovery/peek.tsx',import.meta.url),'utf8'),{
    fileName:'peek.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  new Function('exports','require',peek)(preview,(key:string)=>modules[key]??{})
  const source=ts.transpileModule(readFileSync(new URL('../../src/discovery/screen.tsx',import.meta.url),'utf8'),{
    fileName:'screen.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  const exported={} as typeof import('../../src/discovery/screen.tsx')
  new Function('exports','require',source)(exported,(key:string)=>modules[key]??{})
  const render=()=>run(()=>root.render(h(exported.DiscoveryScreen,{key:link??'map'})))
  await render()
  await t.test('a short card viewport skips the middle stop without changing the toolbar or map',async()=>{
    // 320 × 568 dp, 33 dp status bar, large text and a two-row toolbar.
    fontScale=1.6;toolbar=167;bar=107;safe=24;size={width:320,height:535}
    await render()
    await run(()=>{list.measure(56);list.measureCard(426)})
    assert.equal(list.stops[1]-56-5-list.extra,80)
    assert.equal(compactTools,false)
    assert.equal(list.compact,true)
    assert.equal(list.level,0)
    await run(()=>list.setLevel(1))
    assert.equal(list.level,2)
    assert.equal(map.interactive,false)
    assert.equal(list.pinCount,false)
    assert.ok(showMap)
    await run(()=>showMap!())
    assert.equal(showMap,undefined)
    assert.equal(map.interactive,true)
    fontScale=1;toolbar=105
    await resize(390,820)
    await run(()=>{list.measure(52);list.measureCard(258)})
    assert.equal(list.compact,false)
    await run(()=>list.setLevel(1))
    assert.equal(list.level,1)
    assert.equal(map.interactive,true)
    // A long title can leave the person row partly below the bar.
    await run(()=>list.measureCard(477))
    assert.equal(list.level,1)
    await run(()=>list.setLevel(0))
    assert.deepEqual([mounts,moves.length,requests.size],[1,0,1])
  })
  await run(()=>map.onSelect?.('a'))
  assert.equal(moves.length,1)
  // A landscape phone, a cutout, a low freeform window and an unfolded device.
  // Layout alone must not refetch the area, remount the map or issue another move.
  const revision=list.revision
  for (const [width,height] of [[640,296],[552,296],[640,216],[960,576],[960,696],[390,820]]) {
    await resize(width,height)
    const frame=visibleFrame({width:width-(card.pane||0),height},map.insets)
    assert.ok(frame && frame.height>=120,`missing map at ${width} × ${height}`)
    assert.equal(card.pane,list.pane)
    assert.equal(!!card.pane,width>=540)
    assert.equal(card.job?.id,'a')
    assert.equal(map.selectedId,'a')
    assert.equal(map.interactive,true)
    assert.equal(list.revision,revision)
    assert.equal(list.hidden,height!==696)
    await run(()=>map.onCamera?.({...initial,bounds,frame:bounds},'layout'))
    assert.deepEqual([mounts,moves.length,requests.size],[1,1,1])
  }
  // Equal-height cards still need one first measurement for each selection.
  await run(()=>map.onSelect?.('b'))
  focused=false;await render()
  focused=true;await render()
  assert.equal(map.selectedId,'b')
  assert.equal(moves.length,2)
  await run(()=>dismiss())
  assert.deepEqual(moves,[...pins.map(p=>({center:{longitude:p.longitude,latitude:p.latitude},zoom:15})),initial])
  assert.equal(map.selectedId,null)
  await run(()=>list.setLevel(2))
  assert.equal(map.interactive,false)
  for(const width of [360,390]) {
    await resize(width,820)
    assert.equal(list.level,2)
    assert.equal(list.pinCount,true)
    assert.equal(showMap,undefined)
  }
  await resize(960,576)
  assert.equal(list.pinCount,false)
  assert.equal(showMap,undefined)
  assert.equal(map.interactive,true)
  assert.equal(list.level,2)
  await resize(390,820)
  assert.equal(map.interactive,false)
  await run(()=>list.setLevel(0))

  await run(()=>map.onSelect?.('a'))
  await run(()=>map.onMoving?.(true,'gesture'))
  await run(()=>map.onMoving?.(false))
  await run(()=>map.onCamera?.({...initial,bounds,frame:bounds},'gesture'))
  await resize(640,296)
  assert.equal(map.selectedId,'a')
  assert.deepEqual([mounts,moves.length,requests.size],[1,4,1])
  await run(()=>map.onClear?.())
  assert.equal(moves.length,4)
  link='b'
  await render()
  assert.equal(map.selectedId,'b')
  await run(()=>dismiss())
  assert.equal(moves.length,5)
  assert.equal(requests.size,1)
})
