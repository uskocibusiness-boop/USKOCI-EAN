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
  type Box={children?:React.ReactNode;onLayout?(event:unknown):void}
  type Card={job?:{id:string};dismiss():void;measure(height:number):void}
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:(p:Box)=>{
      React.useLayoutEffect(()=>p.onLayout?.({nativeEvent:{layout:{width:360,height:710}}}),[])
      return p.children
    },StyleSheet:{create:(s:unknown)=>s}},
    'react-native-reanimated':{__esModule:true,default:{View:noop},useReducedMotion:noop,useAnimatedStyle:noop,
      useAnimatedReaction:noop,useSharedValue:noop,useDerivedValue:noop},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({bottom:12})},
    'expo-router':{useIsFocused:()=>focused,useFocusEffect:noop,useLocalSearchParams:()=>({selectedId:link}),
      useNavigation:()=>({setParams:noop})},
    '@/ui/theme':{color:{}},'@/ui/page':{Screen:(p:Box)=>p.children},'@/ui/map-tabs':{useMapTabs:()=>({height:64})},
    '@/auth/account':{useAccount:()=>({account:{profile:{market:'RS'}}})},'@/i18n':{useLocale:()=>({language:'sr-Latn',t:String})},
    '@/map':{TaskMap:(p:TaskMapProps)=>{
      map=p
      React.useLayoutEffect(()=>{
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
    './location.tsx':{useLocationRequest:()=>({busy:false})},'./list.tsx':{ResultsList:noop},
    './peek.tsx':{RemoteSelection:noop,SelectedCard:(p:Card)=>{
      dismiss=p.dismiss
      React.useLayoutEffect(()=>p.measure(200),[p.job?.id])
      return null
    }},
    './toolbar.tsx':{Toolbar:(p:{measure(height:number):void})=>{
      React.useLayoutEffect(()=>p.measure(96),[])
      return null
    }},
  }
  const source=ts.transpileModule(readFileSync(new URL('../../src/discovery/screen.tsx',import.meta.url),'utf8'),{
    fileName:'screen.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  const exported={} as typeof import('../../src/discovery/screen.tsx')
  new Function('exports','require',source)(exported,(key:string)=>modules[key]??{})
  const render=()=>run(()=>root.render(h(exported.DiscoveryScreen,{key:link??'map'})))
  await render()
  await run(()=>map.onSelect?.('a'))
  await run(()=>map.onSelect?.('b'))
  focused=false;await render()
  focused=true;await render()
  assert.equal(map.selectedId,'b')
  assert.equal(moves.length,2)
  await run(()=>dismiss())
  assert.deepEqual(moves,[...pins.map(p=>({center:{longitude:p.longitude,latitude:p.latitude},zoom:15})),initial])
  assert.equal(map.selectedId,null)

  await run(()=>map.onSelect?.('a'))
  await run(()=>map.onMoving?.(true,'gesture'))
  await run(()=>map.onClear?.())
  assert.equal(moves.length,4)
  link='b'
  await render()
  assert.equal(map.selectedId,'b')
  await run(()=>dismiss())
  assert.equal(moves.length,5)
  assert.equal(requests.size,1)
})
