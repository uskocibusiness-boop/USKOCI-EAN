import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React from 'react'
import ts from 'typescript'
import * as navigation from '../../src/discovery/navigation.ts'

const require=createRequire(import.meta.url)
const {renderToStaticMarkup}=require('react-dom/server')
const source=ts.transpileModule(readFileSync(new URL('../../src/discovery/list.tsx',import.meta.url),'utf8'),{
  fileName:'list.tsx',compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
}).outputText

test('the icon stays centered until the top or a tap and never appears on remote or lowered lists',()=>{
  type Box={children?:React.ReactNode;style?:Record<string,unknown>[]}
  type Button={children:React.ReactNode;testID:string;quiet:boolean;accessibilityLabel:string;
    style:{width:number;height:number};onPress():void}
  const commands:number[]=[]
  let button:Button|undefined
  const noop=()=>null
  const view=({children}:Box)=>children
  function overlay({style,children}:Box) {
    const frame=Object.assign({},...style??[])
    if(frame.display==='none')return null
    if(frame.display==='flex')assert.deepEqual(frame,{position:'absolute',left:'50%',marginLeft:-24,
      width:48,height:48,bottom:103,display:'flex'})
    return children
  }
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:view,StyleSheet:{create:(s:unknown)=>s}},
    'react-native-reanimated':{__esModule:true,default:{View:overlay,FlatList:noop},useAnimatedStyle:(fn:()=>unknown)=>fn(),
      useReducedMotion:()=>false,useAnimatedScrollHandler:noop},
    '@gorhom/bottom-sheet':{__esModule:true,default:noop,BottomSheetFlatList:noop},
    './gestures.ts':{ListMotion:{Provider:view}},'./navigation.ts':navigation,
    '@/ui/theme':{color:{}},'@/ui/icons':{MapTrifoldIcon:()=>'[map]'},
    '@/ui/controls':{Touch:(p:Button)=>{button=p;return p.children},T:view},
    '@/i18n':{useT:()=>String,useLocale:()=>({t:String})},'@/i18n/quantities':{countText:()=>''},
    '@/ui/loading':{Reveal:noop},
  }
  const exported={} as {ResultsList:React.ComponentType<Record<string,unknown>>}
  new Function('exports','require',source)(exported,(name:string)=>modules[name]??{})
  function render(offset:number,listOnly=false,level=2):Button|undefined {
    button=undefined
    const text=renderToStaticMarkup(React.createElement(exported.ResultsList,{
      results:{items:[{}],first:{total:1},result:{}},level,listOnly,active:true,stops:[50,300,680],rail:48,summary:52,safe:24,extra:73,
      layout:{get:()=>navigation.quickLayout(105,48,57,offset,listOnly,52)},setLevel:(next:number)=>commands.push(next),
    }))
    assert.equal(text,button?'[map]':'')
    return button
  }
  for (const offset of [0,.5,130,1500,1500,12,.5,0]) {
    assert.equal(!!render(offset),offset>0)
    assert.equal(render(offset,true),undefined)
    assert.equal(render(offset,false,1),undefined)
    assert.equal(render(offset,false,0),undefined)
  }
  const tap=render(1200)
  assert.ok(tap?.quiet)
  assert.equal(tap.testID,'results-map')
  assert.equal(tap.accessibilityLabel,'Prikažite mapu')
  assert.deepEqual([tap.style.width,tap.style.height],[48,48])
  assert.deepEqual(commands,[])
  tap.onPress()
  assert.deepEqual(commands,[0])
})
