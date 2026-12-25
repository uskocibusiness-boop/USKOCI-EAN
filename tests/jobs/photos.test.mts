import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as photoPages from '../../src/media/use-photo-pages.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
type Position={x:number;animated:boolean}
type Control={
  testID?:string;visible?:boolean;title?:string;mediaId?:string;label?:string;fit?:string;retryDownload?:boolean
  children?:React.ReactNode;footer?:React.ReactNode;ref?:React.Ref<{scrollTo:(position:Position)=>void}>
  horizontal?:boolean;pagingEnabled?:boolean;directionalLockEnabled?:boolean;animationType?:string
  accessibilityLabel?:string;accessibilityState?:{selected:boolean};accessibilityValue?:{now:number}
  onPress?():void;onBack?():void;onRequestClose?():void
  onLayout?(e:{nativeEvent:{layout:{width:number}}}):void
  onContentSizeChange?(width:number,height:number):void
  onScrollBeginDrag?():void
  onMomentumScrollEnd?(e:{nativeEvent:{contentOffset:{x:number};layoutMeasurement:{width:number}}}):void
  onAccessibilityAction?(e:{nativeEvent:{actionName:string}}):void
}

// Mount the task, its description and the real gallery. The platform supplies
// only dimensions, gesture events, synthetic photo IDs and a scroll handle.
test('job photos in the task and shared agreement description',async suite=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const mounted=new Set<Control>()
  const scroll=new Map<string,Position>()
  let opened=0
  function media(p:Control) {
    React.useLayoutEffect(()=>{opened++},[p.mediaId,p.retryDownload])
    return h(widget,p)
  }
  let native:{width:number;content:number;x:number;commands:number}|undefined
  function widget(p:Control) {
    React.useLayoutEffect(()=>{mounted.add(p);return ()=>{mounted.delete(p)}})
    React.useImperativeHandle(p.ref,()=>({scrollTo:position=>{
      scroll.set(p.testID??'picker',position)
      if (native && p.testID==='job-photo-viewer-pages') {
        // An Android scroll cannot go past the old content's right edge.
        native.x=Math.min(position.x,Math.max(0,native.content-native.width))
        native.commands++
      }
    }}))
    if (p.visible===false || typeof p.children==='string') return null
    return h(React.Fragment,null,p.children,p.footer)
  }
  const find=(id:string)=>[...mounted].find(p=>p.testID===id)
  function control(id:string) { const node=find(id);assert.ok(node,id);return node }
  const fire=(fn:()=>void)=>act(async()=>{fn()})
  const press=(id:string)=>fire(()=>control(id).onPress!())
  const layout=(id:string,width:number)=>fire(()=>control(id+'-viewport').onLayout!({nativeEvent:{layout:{width}}}))
  const swipe=(id:string,width:number,x:number)=>fire(()=>control(id+'-pages').onMomentumScrollEnd!({
    nativeEvent:{layoutMeasurement:{width},contentOffset:{x}},
  }))
  const adjust=(actionName:string)=>fire(()=>control('job-photo-position').onAccessibilityAction!({nativeEvent:{actionName}}))
  const order=()=>[...mounted].map(p=>p.testID??p.children)
  const frame='job-photo',viewer='job-photo-viewer'
  const current=()=>control('job-photo-position').accessibilityValue?.now
  const job={id:'job',title:'Zadatak',state:'OPEN',description:'Detalji',mediaIds:[] as string[],places:[]}
  let focused=true
  const dimensions={width:320,height:568,fontScale:1.65}
  const t=(text:string,vars?:{n:number})=>text.replace('{n}',String(vars?.n))
  const mocks:Record<string,unknown>={
    '@tanstack/react-query':{useQueryClient:noop},
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    '@/media/use-photo-pages':photoPages,
    'react-native':{View:widget,Modal:widget,ScrollView:widget,StyleSheet:{create:(s:object)=>s},useWindowDimensions:()=>dimensions},
    'react-native-reanimated':{useReducedMotion:()=>true},'expo-router':{useIsFocused:()=>focused},
    '@/auth/account':{useAccount:()=>({account:{userId:'viewer'}})},'@/data/requests':{useRead:()=>({data:job})},
    '@/alerts/use-activity':{useActivity:()=>({})},'@/media':{MediaPhoto:media},
    '@/ui/controls':{T:widget,Touch:widget,Button:widget},'@/ui/page':{Screen:widget,Rule:noop},
    '@/ui/theme':{color:{}},'@/ui/loading':{Reveal:widget},'@/ui/icons':new Proxy({},{get:()=>noop}),
    '@/i18n':{useLocale:()=>({t,language:'sr-Latn'})},'@/i18n/quantities':{timeAgo:noop},
    '@/questions':{PublicQuestions:noop},'./stops':{ownerStops:()=>null},'./use-deadline':{useDeadline:()=>false},
    './card':{JobFacts:()=>h(widget,{testID:'facts'}),PersonName:noop},'./sections':{ownerTabs:['overview']},
    './offer':{applyStatus:()=>'available'},'./apply':{Apply:()=>h(widget,{testID:'application'})},
  }
  function load(file:string) {
    const code=ts.transpileModule(readFileSync(new URL('../../src/jobs/'+file,import.meta.url),'utf8'),{
      fileName:file,compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
    }).outputText
    const out:Record<string,unknown>={}
    new Function('exports','require',code)(out,(name:string)=>mocks[name]??{})
    return out
  }
  mocks['./photos']=load('photos.tsx')
  const {Description}=load('description.tsx') as typeof import('../../src/jobs/description.tsx')
  mocks['./description']={Description}
  const {JobDetail}=load('details.tsx') as typeof import('../../src/jobs/details.tsx')
  const show=(ids:string[])=>fire(()=>{job.mediaIds=ids;root.render(h(JobDetail,{id:job.id}))})
  const agreement=(ids:string[])=>fire(()=>root.render(h(Description,{mediaIds:ids,description:'Detalji',places:[],exactPlaces:null})))
  try {
    await suite.test('no empty frame, single image above title, same application action',async()=>{
      await show([])
      assert.equal(find('job-photo-viewport'),undefined)
      assert.ok(order().includes('Detalji'))
      await show(['one'])
      assert.deepEqual(order().filter(key=>['Zadatak','job-photo-viewport','facts','Detalji'].includes(String(key))),
        ['job-photo-viewport','Zadatak','facts','Detalji'])
      assert.ok(!find('job-photo-pages')&&!find('job-photo-position'))
      await press('job-photo-0')
      assert.equal(control(viewer).title,'Fotografija')
      assert.ok(!find('choose-job-photo-0'))
      assert.ok([...mounted].some(p=>p.mediaId==='one' && p.fit==='contain' && p.retryDownload))
      await fire(()=>control(viewer).onBack!())
      await press('apply')
      control('application')
      await fire(()=>root.render(null))
    })
    await suite.test('inline and expanded paging share selection across insets, resizing and accessibility actions',async()=>{
      const ids=['a','b','c','d','e','f']
      await show(ids)
      await layout(frame,292)
      const list=control('job-photo-pages')
      assert.ok(list.horizontal && list.pagingEnabled && list.directionalLockEnabled)
      assert.deepEqual([...mounted].flatMap(p=>p.mediaId?[p.mediaId]:[]),['a','b'])
      assert.equal(current(),1)
      await adjust('decrement')
      assert.equal(current(),1)
      await swipe(frame,292,291.9)
      assert.equal(current(),2)
      await adjust('increment')
      assert.deepEqual(scroll.get('job-photo-pages'),{x:584,animated:false})
      await press('job-photo-2')
      assert.equal(control(viewer).title,'3 / 6')
      assert.ok([...mounted].some(p=>p.visible && p.animationType==='none'))
      await layout(viewer,320)
      assert.equal(scroll.get('job-photo-viewer-pages')?.x,640)
      assert.ok(control('job-photo-viewer-pages').pagingEnabled)
      await swipe(viewer,320,320)
      assert.equal(control(viewer).title,'2 / 6')
      assert.equal(control('choose-job-photo-1').accessibilityState?.selected,true)
      assert.ok([...mounted].some(p=>p.mediaId==='b' && p.retryDownload && p.fit==='contain'))
      await press('choose-job-photo-5')
      assert.equal(scroll.get('job-photo-viewer-pages')?.x,1600)
      await layout(viewer,568)
      await swipe(viewer,320,0)
      assert.equal(scroll.get('job-photo-viewer-pages')?.x,2840)
      await fire(()=>[...mounted].find(p=>p.onRequestClose)!.onRequestClose!())
      assert.ok(!find(viewer))
      assert.equal(current(),6)
      assert.equal(scroll.get('job-photo-pages')?.x,1460)
      await adjust('increment')
      assert.equal(current(),6)
      await swipe(frame,292,-3)
      assert.equal(current(),1)
    })
    await suite.test('the expanded last photo realigns after Android lays out the wider track',async()=>{
      await show(['blue','red'])
      await layout(frame,300)
      await press('job-photo-1')
      const pane={width:960,content:1920,x:0,commands:0}
      native=pane
      const pages=()=>control(viewer+'-pages')
      const resize=async(width:number)=>{
        pane.width=width
        await layout(viewer,width)
      }
      const content=(width:number,height=480)=>fire(()=>{
        pane.content=width
        pages().onContentSizeChange?.(width,height)
      })
      await resize(960)
      await content(1920)
      assert.equal(pane.x,960)
      const initialReaders=opened
      await resize(1080/1.75)
      await content(pane.width*2)
      assert.equal(pane.x,pane.width)
      await resize(960)
      await content(2*1080/1.75)
      await content(1920)
      assert.equal(pane.x,960,'the second image must fill the viewport after widening')
      assert.equal(current(),2)
      const commands=pane.commands
      await content(1920,300)
      assert.equal(pane.commands,commands,'a height-only change must not interrupt a swipe')
      await fire(()=>pages().onScrollBeginDrag?.())
      await resize(620)
      await content(1240)
      await resize(960)
      await content(1920)
      await swipe(viewer,960,0)
      assert.equal(current(),2,'a drag started before the resize must not replace the selected ID')
      assert.equal(pane.x,960)
      await resize(620)
      await content(1240)
      assert.equal(pane.x,620)
      await fire(()=>pages().onScrollBeginDrag?.())
      await swipe(viewer,620,0)
      assert.equal(current(),1)
      assert.equal(pane.x,0)
      await press('choose-job-photo-1')
      await resize(0)
      assert.ok(find(viewer+'-pages'),'transient zero width keeps mounted readers')
      await resize(960)
      await content(1920)
      assert.equal(pane.x,960)
      assert.equal(control('choose-job-photo-1').accessibilityState?.selected,true)
      assert.equal(opened,initialReaders,'resizing the same two images must not reopen readers')
      native=undefined
      await fire(()=>control(viewer).onBack!())
      await fire(()=>root.render(null))
    })
    await suite.test('the agreement keeps the selected ID on refresh and drops a removed image or a hidden viewer',async()=>{
      await agreement(['a','b','c'])
      assert.ok(order().indexOf('job-photo-viewport')<order().indexOf('Detalji'))
      await layout(frame,280)
      await press('job-photo-1')
      await agreement(['b','a','c'])
      assert.equal(control(viewer).title,'1 / 3')
      await agreement(['a','c'])
      assert.ok(!find(viewer) && ![...mounted].some(p=>p.mediaId==='b'))
      await press('job-photo-0')
      focused=false
      await agreement(['a','c'])
      focused=true
      await agreement(['a','c'])
      assert.equal(find(viewer),undefined)
      await agreement([])
      assert.ok(!find('job-photo-viewport') && order().includes('Detalji'))
    })
  } finally { await fire(()=>root.unmount()) }
})
