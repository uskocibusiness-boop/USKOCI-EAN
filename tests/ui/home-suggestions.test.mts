import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as deadline from '../../src/jobs/deadline.ts'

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
  function Touch({accessibilityLabel,children,onPress}:{accessibilityLabel:string;children:React.ReactNode;onPress:()=>void}) {
    if (React.isValidElement<{children:string}>(children)) {
      assert.equal(accessibilityLabel,children.props.children)
      links.set(accessibilityLabel,onPress)
    }
    return null
  }
  function Card({job}:{job:{id:string}}) {
    React.useEffect(()=>{cards.add(job.id);return ()=>{cards.delete(job.id)}},[job.id])
    return null
  }
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{AppState:{addEventListener:(_:string,cb:(s:string)=>void)=>{
      events.add(cb);return {remove:()=>events.delete(cb)}
    }},View:box,ScrollView:box,RefreshControl:noop,StyleSheet:{create:(a:unknown)=>a},useWindowDimensions:()=>({width:360,fontScale:1})},
    'expo-router':{useIsFocused:()=>focused,router:{push:(target:string)=>routes.push(target)}},'@/i18n':{useT:()=>(key:string)=>key},'./deadline.ts':deadline,
    '@/data/requests':{useRead:()=>({data:feed})},'@/account/shared':{},'@/account/logic':{},
    '@/ui/page':{Screen:box},'@/ui/art':{},'@/ui/icons':{},'@/ui/controls':{T:noop,Touch},
    '@/ui/main-header':{MainHeader:noop},'@/ui/theme':{color:{},lift:{}},'@/ui/home-layout':{homeLayout:()=>({})},
    '@/ui/loading':{Reveal:box},'@/entry/guide':{GuideInvitation:noop},'@/updates/play-notice':{PlayNotice:noop},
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
    await tick(2000)
    assert.deepEqual([...cards],['second','third','flexible','own'])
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
  } finally { await act(async()=>root.unmount()) }
})
