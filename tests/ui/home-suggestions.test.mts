import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as deadline from '../../src/jobs/deadline.ts'
import * as layout from '../../src/ui/home-layout.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const box=(p:{children?:React.ReactNode})=>p.children??null
function load(file:string,mocks:Record<string,unknown>) {
  const source=readFileSync(new URL('../../src/'+file,import.meta.url),'utf8')
  const js=ts.transpileModule(source,{fileName:file,compilerOptions:{
    module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText
  const exports:Record<string,React.ComponentType>={}
  new Function('exports','require',js)(exports,(key:string)=>{assert.ok(key in mocks,key);return mocks[key]})
  return exports
}

test('Home retires only expired suggestions in the foreground, on wake and on tab return',async t=>{
  const now=Date.UTC(2026,10,1)
  t.mock.timers.enable({apis:['Date','setTimeout'],now})
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const events=new Set<(state:string)=>void>(),cards=new Set<string>()
  let focused=true
  const row=(id:string,ms?:number)=>({id,closesAt:ms===undefined?null:new Date(now+ms).toISOString()})
  const suggestions=[row('first',2000),row('second',4000),row('third',6000),row('flexible')]
  const feed={suggestions,tasks:[row('own',1000)],applications:[],agreements:[]}
  const links=new Map<string,()=>void>(),routes:string[]=[]
  let dimensions={width:360,fontScale:1}
  let translations:Record<string,string>={}
  type TextLabel={children:string;onLayout?:(e:{nativeEvent:{layout:{height:number}}})=>void}
  type Frame={children:React.ReactElement<TextLabel>;style:{minHeight:number}}
  const actions=new Map<string,{label:string;frame?:Frame;text:TextLabel;press:()=>void}>()
  function Touch({accessibilityLabel,children,onPress,testID}:{accessibilityLabel:string;children:React.ReactNode;onPress:()=>void;testID?:string}) {
    if(testID==='home-earn' || testID==='home-post') {
      const element=React.Children.toArray(children)[1] as React.ReactElement<Frame|TextLabel>
      const frame='style' in element.props && React.isValidElement(element.props.children) ? element.props as Frame : undefined
      const text=frame?.children.props ?? element.props as TextLabel
      actions.set(testID,{label:accessibilityLabel,frame,text,press:onPress})
    }
    if (React.isValidElement<{children:string}>(children)) {
      assert.equal(accessibilityLabel,children.props.children)
      links.set(accessibilityLabel,onPress)
    }
    return null
  }
  type Pull={refreshing:boolean;onRefresh:()=>void}
  type Shift={x:number;animated:boolean}
  type Move=(e:{nativeEvent:{contentOffset:{x:number;y:number};layoutMeasurement?:{width:number};contentSize?:{width:number}}})=>void
  type Layout={refreshControl?:React.ReactElement<Pull>;onLayout?:(e:{nativeEvent:{layout:{y:number;height:number;width?:number}}})=>void;
    ref?:React.Ref<{scrollTo:(change:Shift)=>void}>;snapToInterval?:number
    onScroll?:Move;onMomentumScrollEnd?:Move;horizontal?:boolean;children?:React.ReactNode}
  let list:Layout={},feedFrame:Layout={},taskFrame:Layout={},rowScroll:Layout={}
  const shifts:Shift[]=[]
  function ScrollView(p:Layout) {
    if(!p.horizontal)list=p
    else if(p.onScroll)rowScroll=p
    React.useImperativeHandle(p.ref,()=>({scrollTo:(change:Shift)=>{shifts.push(change)}}))
    return box(p)
  }
  const photos=new Set<string>()
  function Card({job,showApplicantPhotos}:{job:{id:string};showApplicantPhotos:boolean}) {
    React.useEffect(()=>{
      if(showApplicantPhotos)photos.add(job.id)
      return ()=>{photos.delete(job.id)}
    },[job.id,showApplicantPhotos])
    React.useEffect(()=>{cards.add(job.id);return ()=>{cards.delete(job.id)}},[job.id])
    return null
  }
  let offline=false
  let retry:(()=>void)|undefined
  let feedReads=0
  const activeReads:unknown[]=[]
  const bell=Promise.withResolvers<void>()
  const cache={refetchQueries:(filter:unknown)=>{activeReads.push(filter);return bell.promise}}
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{AppState:{addEventListener:(_:string,cb:(s:string)=>void)=>{
      events.add(cb);return {remove:()=>events.delete(cb)}
    }},View:(p:Layout)=>{if(p.onLayout)taskFrame=p;return box(p)},
      ScrollView,RefreshControl:noop,StyleSheet:{create:(a:unknown)=>a},useWindowDimensions:()=>dimensions},
    'expo-router':{useIsFocused:()=>focused,router:{push:(target:string)=>routes.push(target)}},'@/i18n':{useT:()=>(key:string)=>translations[key]??key},'./deadline.ts':deadline,
    '@tanstack/react-query':{useQueryClient:()=>cache},
    '@/data/requests':{useRead:()=>({data:feed,isError:offline,refetch:async()=>{feedReads++}})},
    '@/account/shared':{Retry:({reload}:{reload:()=>void})=>{retry=reload;return null}},'@/account/logic':{},
    '@/ui/page':{Screen:box},'@/ui/art':{},'@/ui/icons':{},'@/ui/controls':{T:noop,Touch},
    '@/ui/main-header':{MainHeader:noop},'@/ui/theme':{color:{},lift:{}},'@/ui/home-layout':layout,
    '@/ui/loading':{Reveal:(p:Layout)=>{feedFrame=p;return box(p)}},'@/entry/guide':{GuideInvitation:noop},'@/updates/play-notice':{PlayNotice:noop},
    '@/agreements/card':{},'@/jobs/card':{JobCard:Card},'@/jobs/application-card':{},
  }
  mocks['@/jobs/use-deadline']=load('jobs/use-deadline.ts',mocks)
  const Home=load('app/(tabs)/index.tsx',mocks).default!
  const draw=()=>act(async()=>root.render(h(Home)))
  const tick=async(ms:number)=>act(async()=>{t.mock.timers.tick(ms)})
  const state=async(s:string)=>act(async()=>{for(const cb of events)cb(s)})
  try {
    await draw()
    assert.deepEqual([...links.keys()],['Sve preporuke','Svi moji zadaci'])
    links.get('Sve preporuke')!()
    links.get('Svi moji zadaci')!()
    assert.deepEqual(routes,['/zadaci?forMe=1','/moji-zadaci'])
    assert.deepEqual([...cards],['first','second','third','flexible','own'])
    const step=layout.homeLayout(360,1,4).interval
    await act(async()=>rowScroll.onScroll?.({nativeEvent:{contentOffset:{x:2*step,y:0}}}))
    await tick(2000)
    assert.deepEqual([...cards],['second','third','flexible','own'])
    await t.test('the same suggestion stays first when the one before it expires',()=>{
      assert.deepEqual(shifts.splice(0),[{x:step,animated:false}])
    })
    assert.equal(events.size,1)
    await state('background')
    await tick(2001)
    await state('active')
    assert.deepEqual([...cards],['third','flexible','own'])
    focused=false
    await draw()
    assert.equal(events.size,0)
    await tick(2100)
    focused=true
    await draw()
    assert.deepEqual([...cards],['flexible','own'])
    assert.equal(events.size,0)
    assert.equal(feed.suggestions.length,4)
    await t.test('pulling Home refreshes the active bell too, even without a realtime event',async()=>{
      const control=()=>list.refreshControl!.props
      assert.deepEqual(activeReads,[])
      assert.equal(control().refreshing,false)
      await act(async()=>control().onRefresh())
      assert.equal(feedReads,1)
      assert.deepEqual(activeReads,[{queryKey:['alerts.unread',{navigation:true}],exact:true,type:'active'}])
      assert.equal(control().refreshing,true)
      await act(async()=>bell.reject(new Error('connection interrupted')))
      assert.equal(control().refreshing,false)
      assert.deepEqual([...cards],['flexible','own'])
    })
    await t.test('only settled, visible tasks can read applicant photos',async()=>{
      feed.tasks.push(row('next'),row('last'))
      await draw()
      const move=(region:Layout,x:number,y:number)=>act(async()=>region.onScroll!({nativeEvent:{contentOffset:{x,y}}}))
      const place=(region:Layout,y:number,height:number)=>region.onLayout!({nativeEvent:{layout:{y,height}}})
      await act(async()=>{place(list,0,600);place(feedFrame,250,1400);place(taskFrame,350,330)})
      await tick(400)
      assert.deepEqual([...photos],[])
      await move(list,0,300)
      await tick(150)
      assert.deepEqual([...photos],['own'])
      await move(rowScroll,300,0)
      await tick(100)
      assert.deepEqual([...photos],[])
      await move(rowScroll,600,0)
      await tick(149)
      assert.deepEqual([...photos],[])
      await tick(1)
      assert.deepEqual([...photos],['last'])
      await move(rowScroll,300,0)
      await tick(80)
      await move(rowScroll,600,0)
      await tick(149)
      assert.deepEqual([...photos],[])
      await tick(1)
      assert.deepEqual([...photos],['last'])
      focused=false
      await draw()
      assert.deepEqual([...photos],[])
      focused=true
      await draw()
      await tick(180)
      assert.deepEqual([...photos],['last'])
      await move(list,0,930)
      assert.deepEqual([...photos],[])
      await act(async()=>{place(taskFrame,390,330)})
      await tick(180)
      assert.deepEqual([...photos],['last'])
      const previous=feed.tasks.splice(0)
      await draw()
      await tick(180)
      feed.tasks.push(...previous)
      await draw()
      await tick(180)
      assert.deepEqual([...photos],['own'])
    })
    await t.test('stacked launch actions follow the taller label in either language and shrink again',async()=>{
      const pair=()=>[actions.get('home-post')!,actions.get('home-earn')!]
      const place=(heights:number[])=>act(async()=>pair().forEach(({text},i)=>
        text.onLayout!({nativeEvent:{layout:{height:heights[i]!}}})))
      const minima=()=>pair().map(action=>action.frame?.style.minHeight)
      assert.deepEqual(pair().map(action=>action.text.children),['Objavi\nzadatak','Uskoči\ni zaradi'])
      dimensions={width:320,fontScale:2}
      await draw()
      const visible=()=>pair().map(action=>action.text.children)
      assert.deepEqual(visible(),['Objavi\nzadatak','Uskoči\ni zaradi'])
      await place([74,37])
      assert.deepEqual(minima(),[74,74])
      translations={'Objavi zadatak':'Post a task','Uskoči i zaradi':'Help out and earn'}
      await draw()
      assert.deepEqual(visible(),['Post\na task','Help out\nand earn'])
      await place([37,111])
      assert.deepEqual(minima(),[111,111])
      for(const {text,label,press} of pair()) {
        assert.equal(text.children.replace('\n',' '),label)
        press()
      }
      assert.deepEqual(routes.slice(-2),['/nova','/zadaci'])
      for (const next of [{width:320,fontScale:1.5},{width:360,fontScale:2}]) {
        dimensions=next
        await draw()
        assert.deepEqual(visible(),['Post a task','Help out and earn'])
      }
      await place([37,37])
      assert.deepEqual(minima(),[37,37])
      dimensions={width:360,fontScale:1}
      translations={}
      await draw()
      assert.ok(pair().every(({text,frame})=>!frame&&!text.onLayout))
    })
    await t.test('the measured screen inside side insets governs the rail, actions and photos after changes',async()=>{
      dimensions={width:840,fontScale:1}
      await draw()
      const measure=(width:number)=>act(async()=>list.onLayout!({nativeEvent:{layout:{y:0,height:600,width}}}))
      const swipe=(x:number,width:number)=>act(async()=>rowScroll.onScroll!({
        nativeEvent:{contentOffset:{x,y:0},layoutMeasurement:{width}}}))
      const moved=(x:number)=>assert.deepEqual(shifts.splice(0),[{x,animated:false}])
      await measure(600)
      assert.equal(rowScroll.snapToInterval,527)
      await tick(150)
      assert.deepEqual([...photos],['own'])
      shifts.length=0
      await swipe(527,600)
      await tick(150)
      assert.deepEqual([...photos],['next'])
      assert.deepEqual(shifts,[])

      await measure(840)
      moved(347.5)
      await swipe(0,600) // delayed native event from the narrower layout
      await tick(149)
      assert.deepEqual([...photos],['next'])
      await tick(1)
      assert.deepEqual([...photos].sort(),['last','next'])
      feed.tasks.unshift(row('arrival'))
      await draw()
      moved(695)
      assert.deepEqual([...photos].sort(),['last','next'])
      await measure(1060)
      await draw()
      assert.deepEqual(shifts,[])
      feed.tasks.shift()
      await draw()
      moved(347.5)
      await measure(0)
      assert.equal(rowScroll.snapToInterval,347.5)
      await measure(320)
      dimensions={width:400,fontScale:1.2}
      await draw()
      assert.ok(actions.get('home-post')!.frame && actions.get('home-earn')!.frame)
      assert.deepEqual([...photos],['next'])
      await measure(400)
      assert.equal(actions.get('home-post')!.frame,undefined)

      const tail=layout.homeLayout(400,1.2,3)
      shifts.length=0
      await act(async()=>rowScroll.onMomentumScrollEnd!({nativeEvent:{
        contentOffset:{x:tail.maxOffset,y:0},layoutMeasurement:{width:400},contentSize:{width:400+tail.maxOffset}}}))
      await tick(150)
      assert.deepEqual([...photos],['last'])
      assert.deepEqual(shifts,[])
      await measure(840)
      moved(347.5)
      await swipe(347.5,720)
      await measure(400)
      moved(tail.maxOffset)
      assert.deepEqual([...photos],['last'])
      feed.tasks.push(row('after'))
      await draw()
      moved(2*tail.interval)
      await act(async()=>rowScroll.onScroll!({nativeEvent:{
        contentOffset:{x:0,y:0},layoutMeasurement:{width:400},contentSize:{width:400+tail.maxOffset}}}))
      await tick(150)
      assert.deepEqual([...photos],['last'])
      await swipe(0,400)
      await tick(150)
      assert.deepEqual([...photos],['own'])
      assert.deepEqual(shifts,[])
    })
    await t.test('retry after disconnection refreshes the bell and feed together',async()=>{
      offline=true
      await draw()
      assert.ok(retry)
      const before=feedReads
      const reads=activeReads.length
      await act(async()=>{retry!()})
      assert.equal(feedReads,before+1)
      assert.deepEqual(activeReads.slice(reads),[{queryKey:['alerts.unread',{navigation:true}],exact:true,type:'active'}])
      assert.equal(list.refreshControl!.props.refreshing,false)
    })
  } finally { await act(async()=>root.unmount()) }
})
