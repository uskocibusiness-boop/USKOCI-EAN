import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React from 'react'
import ts from 'typescript'
import * as navigation from '../../src/discovery/navigation.ts'
import * as results from '../../src/discovery/results.ts'
import * as quantities from '../../src/i18n/quantities.ts'
import * as region from '../../src/region/index.ts'

const require=createRequire(import.meta.url)
const {renderToStaticMarkup}=require('react-dom/server')
const source=ts.transpileModule(readFileSync(new URL('../../src/discovery/list.tsx',import.meta.url),'utf8'),{
  fileName:'list.tsx',compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
}).outputText

test('the collapsed handle names the list even with zero results and one tap restores navigation',()=>{
  type Box={children?:React.ReactNode}
  type Handle=Box&{accessibilityLabel:string;accessibilityHint?:string;onPress:()=>void}
  let level=0
  const handles:Handle[]=[]
  const view=({children}:Box)=>children
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:view,StyleSheet:{create:(s:unknown)=>s}},'@/ui/theme':{color:{}},
    '@/ui/icons':{CaretUpIcon:()=>null},'@/ui/controls':{Touch:(p:Handle)=>{handles.push(p);return p.children},T:view},
    '@/i18n':{useLocale:()=>({t:String,language:'sr-Latn'})},'@/i18n/quantities':quantities,
    '@/region':region,'./results.ts':results,'./navigation.ts':navigation,
  }
  const exported={} as {Summary:React.ComponentType<Record<string,unknown>>}
  new Function('exports','require',source+'\nexports.Summary=Summary')(exported,(name:string)=>modules[name]??{})
  for (const total of [0,3,10000]) {
    const count=quantities.countText('task',total,'sr-Latn')
    const render=(listOnly=false)=>renderToStaticMarkup(React.createElement(exported.Summary,{
      results:{first:{total},result:{}},level,listOnly,setLevel:(next:number)=>{level=next},
    }))
    handles.length=0
    assert.equal(render(),'Lista · '+total.toLocaleString(region.localeTags['sr-Latn']))
    assert.equal(handles[0]!.accessibilityLabel,'Lista. '+count+'. Podignite listu do pola')
    assert.equal(handles[0]!.accessibilityHint,'Podignite listu da vratite donju navigaciju.')
    handles[0]!.onPress()
    assert.equal(level,1)
    assert.equal(render(),count)
    assert.equal(handles[1]!.accessibilityHint,undefined)
    handles[1]!.onPress()
    assert.equal(level,2)
    assert.equal(render(),count)
    handles[2]!.onPress()
    assert.equal(level,0)
    assert.equal(render(true),count)
    assert.equal(handles.length,3)
  }
  for (const isError of [false,true]) {
    const fallback=renderToStaticMarkup(React.createElement(exported.Summary,{
      results:{result:{isError}},level:0,listOnly:false,
    }))
    assert.equal(fallback,isError?'Zadaci':'Učitavanje')
  }
  handles.length=0
  const compact=(pane:number)=>renderToStaticMarkup(React.createElement(exported.Summary,{
    results:{first:{total:3},result:{}},level,compact:true,pane,setLevel:(next:number)=>{level=next},
  }))
  assert.equal(compact(320),quantities.countText('task',3,'sr-Latn'))
  assert.equal(handles.length,0)
  assert.equal(compact(0),'Lista · 3')
  assert.match(handles[0]!.accessibilityLabel,/Prikažite celu listu/)
  handles[0]!.onPress()
  assert.equal(level,2)
  compact(0)
  handles[1]!.onPress()
  assert.equal(level,0)
})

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

test('the fixed column keeps server order, loads another page and suspends actions behind a short preview',()=>{
  type Box={children?:React.ReactNode}
  type Sheet=Box&{snapPoints:unknown[];index:number}
  type Rows={contentContainerStyle:{paddingTop:number;paddingBottom:number;minHeight?:number;paddingHorizontal:number}
    data:{id:string}[];keyExtractor:(item:{id:string})=>string;onEndReached():void;onScrollBeginDrag?():void}
  let rows!:Rows,sheet!:Sheet,loads=0,level=0
  type Frame={left:number;width:number|string;top:number;bottom:number}
  let frame:Frame|undefined
  const sheetRoot=(p:Sheet)=>{sheet=p;return p.children}
  const noop=()=>null,view=({children,style}:Box&{style?:Frame})=>{
    if(React.isValidElement(children)&&children.type===sheetRoot)frame=style
    return children
  }
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:view,StyleSheet:{create:(s:unknown)=>s}},
    'react-native-reanimated':{__esModule:true,default:{View:view},useAnimatedStyle:noop,useReducedMotion:()=>false,
      useAnimatedScrollHandler:noop},
    '@gorhom/bottom-sheet':{__esModule:true,default:sheetRoot,
      BottomSheetFlatList:(p:Rows)=>{rows=p;return null}},
    './gestures.ts':{ListMotion:{Provider:view}},'./navigation.ts':navigation,'./results.ts':results,
    '@/ui/theme':{color:{}},'@/ui/controls':{T:view,Touch:view},'@/ui/loading':{Reveal:view},
    '@/ui/icons':{CaretUpIcon:noop,MapTrifoldIcon:noop},'@/region':region,
    '@/i18n':{useT:()=>String,useLocale:()=>({t:String,language:'sr-Latn'})},'@/i18n/quantities':quantities,
  }
  const exported={} as {ResultsList:React.ComponentType<Record<string,unknown>>}
  new Function('exports','require',source)(exported,(name:string)=>modules[name]??{})
  const items=[{id:'b'},{id:'a'}]
  function render(hidden:boolean,active:boolean,pane=320,paneTop=56) {
    renderToStaticMarkup(React.createElement(exported.ResultsList,{
      results:{items,first:{total:3},result:{hasNextPage:true,fetchNextPage:()=>{loads++}}},
      pane,paneTop,compact:pane<360,stops:[52,140,216],rail:0,summary:48,safe:24,extra:71,
      level,hidden,active,setLevel:(next:number)=>{level=next},
    }))
    assert.equal(sheet.index,level)
    assert.equal(sheet.snapPoints.length,3)
    assert.equal(new Set(sheet.snapPoints).size,1)
    const point=sheet.snapPoints[sheet.index]
    assert.ok(typeof point==='string' && point.endsWith('%'))
    // Gorhom 5.2.14 ignores a zero position when the container height changes.
    // The same detent must work on mount, when resizing and beside a preview.
    for (const height of [216,582,291,581.714,1024,2400]) {
      const y=Math.max(0,height-Number.parseFloat(point)*height/100)
      assert.ok(y>0 && y*4<.5,'column must open within half a physical pixel of the top')
    }
    assert.deepEqual([frame?.left,frame?.width,frame?.top,frame?.bottom],[0,pane,paneTop,95])
    assert.equal(rows.contentContainerStyle.paddingTop,53)
    assert.equal(rows.contentContainerStyle.paddingBottom,23)
    assert.equal(rows.contentContainerStyle.paddingHorizontal,10)
    assert.deepEqual(rows.data.map(rows.keyExtractor),['b','a'])
    rows.onEndReached()
  }
  render(false,true,403,113)
  assert.equal(loads,1)
  rows.onScrollBeginDrag?.()
  assert.equal(level,2)
  render(true,true,403,404)
  render(false,false)
  assert.equal(loads,1)
  render(false,true)
  assert.equal(loads,2)

  // A fold may deliver the next index before the previous detents are replaced.
  for (const compact of [false,true,false]) {
    const previous=sheet
    renderToStaticMarkup(React.createElement(exported.ResultsList,{
      results:{items,first:{total:2},result:{}},pane:0,compact,stops:[52,140,216],
      rail:0,summary:48,safe:24,extra:71,level,active:true,
    }))
    assert.ok(sheet.index<previous.snapPoints.length)
    assert.ok(previous.index<sheet.snapPoints.length)
    assert.equal(sheet.index,2)
    assert.equal(sheet.snapPoints[sheet.index],216)
    assert.deepEqual([...new Set(sheet.snapPoints)],compact?[52,216]:[52,140,216])
  }

  // The top spacer must survive the sheet wrapper at every stop, including
  // the first lift. Gorhom 5.2 composes only the first two entries of arrays.
  for (const stop of [0,1,2,0,1]) {
    renderToStaticMarkup(React.createElement(exported.ResultsList,{
      results:{items,first:{total:2},result:{}},pane:0,compact:false,stops:[52,409,746],
      rail:48,summary:52,safe:24,extra:71,level:stop,active:false,
    }))
    // A pane mounted first must actively restore the whole phone width.
    assert.deepEqual([frame?.left,frame?.width,frame?.top,frame?.bottom],[0,'100%',0,24])
    const style=rows.contentContainerStyle
    assert.equal(style.paddingTop,105)
    assert.equal(style.paddingBottom,71+navigation.mapShortcutSpace.footer)
    assert.equal(style.minHeight,846)
    assert.equal(style.paddingHorizontal,18)
  }
})
