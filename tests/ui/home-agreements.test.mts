import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React,{act} from 'react'
import ts from 'typescript'
import type * as groups from '../../src/agreements/groups.ts'
import * as agreements from '../../src/agreements/models.ts'
import * as activity from '../../src/alerts/activity.ts'
import * as theme from '../../src/ui/theme.ts'
import * as layout from '../../src/ui/home-layout.ts'
import * as format from '../../src/jobs/format.ts'
import * as region from '../../src/region/index.ts'
import * as quantities from '../../src/i18n/quantities.ts'

const require=createRequire(import.meta.url)
const empty=()=>null
const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
doc.defaultView={document:doc,HTMLIFrameElement:class{}}
Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
const {createRoot}=require('react-dom/client')
const now='2026-12-25T08:15:00Z'
function group(id:string):groups.TaskAgreements {
  return {
    id,owner:true,taskId:id,updatedAt:now,
    task:{id,version:2,mine:true,title:'Engleski '+id,mode:'REMOTE',places:[],people:8,free:0,
      owner:{id:'owner',name:'Autor',avatarId:null,rating:null,reviews:0},market:'RS',
      amount:2_400_000,basis:'TOTAL',currency:'RSD',priceMode:'MY_PRICE',publishedAt:now,zone:'Europe/Belgrade',
      timeKind:'FLEXIBLE',startsAt:null,endsAt:null,durationMinutes:null,state:'OPEN',pending:0,closesAt:null,applied:null},
    ownerSummary:{count:7,covers:8,problem:true,waiting:true,actionUntil:'2027-01-01T00:00:00Z',reviewUntil:null,
      people:['A','B','C'].map(initial=>({initial,avatarId:id+initial}))},
  }
}

type Frame={children?:React.ReactNode;horizontal?:boolean;scrollEnabled?:boolean
  onLayout?:(e:{nativeEvent:{layout:{y:number;height:number}}})=>void
  onScroll?:(e:{nativeEvent:{contentOffset:{x:number;y:number}}})=>void}
type Label={children:string;accessibilityLabel?:string;numberOfLines?:number}
type Action={children:React.ReactNode;testID?:string;accessibilityLabel?:string;onPress:()=>void}

test('Home uses grouped agreements only when supplied, and loads only settled visible stacks',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty})
  const feed={agreements:[group('one')] as object[],tasks:[],suggestions:[],applications:[]}
  let focused=true,width=320,fontScale=2,request:unknown[]=[]
  let screen:Frame={},feedBox:Frame={},rail:Frame={},scroll:Frame={}
  const routes:string[]=[],photos=new Set<string>(),labels=new Set<Label>(),touches=new Map<string,()=>void>()
  const box=(p:Frame)=>p.children
  const text=()=>[...labels].map(p=>Array.isArray(p.children)?p.children.join(''):p.children)
  const translate=(s:string)=>s
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{StyleSheet:{create:(s:object)=>s},useWindowDimensions:()=>({width,fontScale}),RefreshControl:empty,
      View:(p:Frame)=>{if(p.onLayout)rail=p;return box(p)},
      ScrollView:(p:Frame)=>{if(p.horizontal)scroll=p;else screen=p;return box(p)}},
    'expo-router':{useIsFocused:()=>focused,router:{push:(path:string)=>routes.push(path)}},
    '@tanstack/react-query':{useQueryClient:empty},
    '@/data/requests':{useRead:(...args:unknown[])=>{request=args;return {data:feed}}},
    '@/ui/theme':theme,'@/ui/home-layout':layout,'@/ui/page':{Screen:box,Rule:empty},
    '@/ui/controls':{
      Touch:(p:Action)=>{
        const id=p.testID??p.accessibilityLabel!
        React.useLayoutEffect(()=>{touches.set(id,p.onPress);return ()=>{touches.delete(id)}})
        return p.children
      },
      T:(p:Label)=>{React.useLayoutEffect(()=>{labels.add(p);return ()=>{labels.delete(p)}});return null},
    },
    '@/ui/icons':{CaretRightIcon:empty,ArrowBendUpLeftIcon:empty,ListChecksIcon:empty,FlagIcon:empty,StarIcon:empty},'@/ui/art':{Art:empty},'@/ui/main-header':{MainHeader:empty},
    '@/ui/loading':{Reveal:(p:Frame)=>{feedBox=p;return box(p)}},
    '@/updates/play-notice':{PlayNotice:empty},'@/entry/guide':{GuideInvitation:empty},
    '@/account/shared':{Portrait:({avatarId,deferred}:{avatarId:string|null;deferred?:boolean})=>{
      const id=deferred?null:avatarId
      React.useLayoutEffect(()=>{if(id){photos.add(id);return ()=>{photos.delete(id)}}},[id])
      return null
    }},
    '@/alerts/use-activity':{ThreadCounts:React.createContext(new Map())},'@/alerts/activity':activity,
    '@/i18n':{useT:()=>translate,useLocale:()=>({t:translate,language:'sr-Latn'})},'@/i18n/quantities':quantities,
    '@/region':region,'./format':format,'@/jobs/format':format,'./models':agreements,
    '@/jobs/use-deadline':{useDeadline:()=>false,useOpenSuggestions:()=>[]},
  }
  function load(file:string) {
    const js=ts.transpileModule(readFileSync(new URL('../../src/'+file+'.tsx',import.meta.url),'utf8'),{
      fileName:file+'.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
    }).outputText
    const out:Record<string,React.ComponentType>={}
    new Function('exports','require',js)(out,(id:string)=>mocks[id]??{})
    return out
  }
  mocks['@/jobs/card']=load('jobs/card')
  mocks['@/agreements/card']=load('agreements/card')
  const Home=load('app/(tabs)/index').default!
  const draw=()=>act(async()=>root.render(React.createElement(Home)))
  const tick=async(ms:number)=>act(async()=>{t.mock.timers.tick(ms)})
  const place=(p:Frame,y:number,height:number)=>p.onLayout!({nativeEvent:{layout:{y,height}}})
  const move=(p:Frame,x:number,y:number)=>act(async()=>p.onScroll!({nativeEvent:{contentOffset:{x,y}}}))
  try {
    await draw()
    assert.deepEqual(request,['home.feed',{byTask:true},true,45_000])
    assert.equal(scroll.scrollEnabled,false)
    assert.equal(text().filter(s=>s==='Engleski one').length,1)
    assert.equal(text().filter(s=>s===region.formatMoney({minor:2_400_000,currency:'RSD'},'sr-Latn','code')).length,1)
    assert.ok(text().includes('Moj zadatak') && text().includes('8/8'))
    assert.ok([...labels].some(p=>p.accessibilityLabel==='Moj zadatak, Dogovori, 8 osoba'))
    const title=[...labels].find(p=>p.children==='Engleski one')!
    assert.equal(title.numberOfLines,undefined)
    assert.match(title.accessibilityLabel!,/Prijavljen problem, Proverite završetak, Odgovorite na predlog prekida/)
    touches.get('agreement-task-one')!()
    touches.get('Svi dogovori')!()
    assert.deepEqual(routes,['/zadatak/one?tab=agreements','/dogovori'])
    await act(async()=>{place(screen,0,600);place(feedBox,600,1500);place(rail,0,400)})
    await tick(300)
    assert.equal(photos.size,0)
    await move(screen,0,200)
    await tick(149)
    assert.equal(photos.size,0)
    await tick(1)
    assert.deepEqual([...photos],['oneA','oneB','oneC'])
    feed.agreements.push(group('two'),group('three'))
    await draw()
    assert.equal(scroll.scrollEnabled,true)
    const step=layout.homeLayout(width,fontScale,3).interval
    await move(scroll,step,0)
    await tick(80)
    await move(scroll,2*step,0)
    await tick(149)
    assert.equal(photos.size,0)
    await tick(1)
    assert.deepEqual([...photos],['threeA','threeB','threeC'])
    focused=false
    await draw()
    assert.equal(photos.size,0)
    width=700; fontScale=1; focused=true
    await draw()
    await move(scroll,0,0)
    await tick(150)
    assert.deepEqual([...photos].sort(),['oneA','oneB','oneC','twoA','twoB','twoC'])
    await move(screen,0,1000)
    assert.equal(photos.size,0)

    const task=group('legacy').task
    const single={id:'a',taskId:task.id,task,owner:true,person:task.owner,covers:1,state:'ACTIVE',
      amount:300_000,basis:'TOTAL',currency:'RSD',restricted:false}
    feed.agreements=[group('one'),single,{...single,id:'w',owner:false}]
    await draw()
    touches.get('agreement-task-one')!()
    touches.get('agreement-a')!()
    touches.get('agreement-w')!()
    assert.deepEqual(routes.slice(-3),['/zadatak/one?tab=agreements','/dogovor/a','/dogovor/w'])
    assert.equal(text().filter(s=>s==='8/8').length,3)
    assert.equal(text().filter(s=>s==='Moj zadatak').length,2)
    assert.equal(text().filter(s=>s==='Uskačem').length,1)
    assert.equal(text().filter(s=>s==='Autor').length,2)
    feed.agreements=[single,{...single,id:'b'}]
    await draw()
    assert.equal(touches.has('agreement-task-one'),false)
    assert.equal(text().filter(s=>s===region.formatMoney({minor:300_000,currency:'RSD'},'sr-Latn','code')).length,2)
    touches.get('agreement-a')!()
    touches.get('agreement-b')!()
    assert.deepEqual(routes.slice(-2),['/dogovor/a','/dogovor/b'])
    width=320; fontScale=2
    feed.agreements=[{...single,task:{...task,people:3,free:2,pending:9},amount:333333}]
    await draw()
    assert.ok(text().includes('Moj zadatak') && text().includes('1/3'))
    assert.ok(text().includes(region.formatMoney({minor:333333,currency:'RSD'},'sr-Latn','code')))
    touches.get('agreement-a')!()
    assert.equal(routes.at(-1),'/dogovor/a')
  } finally {await act(async()=>root.unmount())}
})
