import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as query from '@tanstack/react-query'
import * as offer from '../../src/jobs/offer.ts'
import * as capacity from '../../src/jobs/apply-capacity.ts'
import * as deadline from '../../src/jobs/deadline.ts'

const require = createRequire(import.meta.url)
const {createRoot} = require('react-dom/client')
const noop = () => null
type Props = {
  testID?:string; label?:string; value?:string; disabled?:boolean; visible?:boolean
  children?:React.ReactNode; footer?:React.ReactNode; onPress?():void
}

for (const from of ['withdrawal','application']) test('svež zadatak posle povlačenja i prekida veze · '+from, async () => {
  const id='11111111-1111-4111-8111-111111111111'
  const key=['tasks.get',{id}] as const
  const task={id,title:'Primer',state:'OPEN',mode:'REMOTE',zone:'Europe/Belgrade',currency:'RSD',
    free:1,people:1,workActive:true,capacities:['PRIVATE'],capacityHint:'PRIVATE',priceMode:'OFFERS',closesAt:null}
  const old={...task,version:1,applied:'WITHDRAWN',applicationId:'old'}
  const current={...task,version:2,applied:null,applicationId:null}
  class Failure extends Error { code='NETWORK'; uncertain=true }
  const {QueryClient,QueryClientProvider,onlineManager}=query
  const client=new QueryClient({defaultOptions:{queries:{
    networkMode:'always', staleTime:30_000, gcTime:Infinity, refetchOnReconnect:true,
    retry:(n,e)=>n<1 && onlineManager.isOnline() && e instanceof Failure && e.uncertain,
  }}})
  const initialOnline=onlineManager.isOnline()
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const nodes=new Set<Props>()
  const appeared:string[]=[]
  function view(props:Props) {
    React.useLayoutEffect(()=>{
      if (props.visible===false) return
      nodes.add(props)
      if (props.label==='Moja prijava' || props.testID==='apply') appeared.push(props.label!)
      return ()=>{nodes.delete(props)}
    })
    return props.visible===false ? null : h(React.Fragment,null,
      ...React.Children.toArray([props.children,props.footer]).filter(React.isValidElement))
  }
  const get=(name:string)=>{
    const node=[...nodes].find(item=>item.testID===name)
    assert.ok(node,name)
    return node
  }
  const delayed=Promise.withResolvers<typeof old>()
  const interrupted=Promise.withResolvers<never>()
  const restored=Promise.withResolvers<typeof current>()
  const reads:AbortSignal[]=[]
  const writes:string[]=[]
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'@tanstack/react-query':query,
    'react-native':{View:view,StyleSheet:{create:(s:object)=>s},useWindowDimensions:()=>({width:360,fontScale:1})},
    'expo-router':{useIsFocused:()=>true,useLocalSearchParams:()=>({id,from})},
    './rpc':{Failure,read:(op:string,body:object,signal:AbortSignal)=>{
      assert.deepEqual([op,body],key)
      reads.push(signal)
      assert.ok(reads.length<=2)
      return reads.length===1?interrupted.promise:restored.promise
    },commit:(op:string)=>{writes.push(op)}},'expo-crypto':{randomUUID:()=>''},
    '@/auth/account':{useAccount:()=>({account:{userId:'worker'}})},
    '@/account/shared':{useVisit:()=>noop,Retry:()=>h(view,{testID:'network-retry'})},
    '@/alerts/use-activity':{useActivity:noop},
    '@/i18n':{useLocale:()=>({t:(s:string)=>s,language:'sr-Latn'})},'@/i18n/quantities':{timeAgo:noop},
    '@/ui/controls':{T:view,Field:view,Button:view,IconButton:noop,Notice:noop},'@/ui/theme':{color:{}},
    '@/ui/page':{Screen:view,Sheet:view,Rule:noop},'@/ui/loading':{Reveal:view,ListLoading:noop},
    './sections':{ownerTabs:['overview']},'./stops':{ownerStops:noop},'./card':{JobFacts:noop,PersonName:noop,Slots:noop},
    './description':{Description:noop},'@/questions':{PublicQuestions:noop},'./problem':{issue:noop},
    './deadline.ts':deadline,'./offer':offer,'./apply-capacity':capacity,'./capacity-choice':{ApplyDeclaration:noop,CapacityChoice:noop},
  }
  function load(file:string) {
    const source=readFileSync(new URL('../../src/'+file,import.meta.url),'utf8')
    const code=ts.transpileModule(source,{fileName:file,compilerOptions:{target:ts.ScriptTarget.ES2022,
      module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX}}).outputText
    const out:Record<string,React.ComponentType>={}
    new Function('exports','require',code)(out,(name:string)=>mocks[name]??{})
    return out
  }
  mocks['@/data/requests']=load('data/requests.ts')
  mocks['./use-deadline']=load('jobs/use-deadline.ts')
  mocks['./apply']=load('jobs/apply.tsx')
  mocks['@/jobs/details']=load('jobs/details.tsx')
  const Route=load('app/zadatak/[id].tsx').default!
  // Let Query's batched observer notifications reach React after each event.
  const flush=()=>act(async()=>{await new Promise<void>(resolve=>setTimeout(resolve,0))})
  try {
    onlineManager.setOnline(true)
    client.setQueryData(key,old)
    const original:AbortSignal[]=[]
    const pending=client.fetchQuery({queryKey:key,staleTime:0,queryFn:({signal})=>{
      original.push(signal)
      return delayed.promise
    }}).catch((error:unknown)=>error)
    assert.equal(original[0]?.aborted,false)
    await act(async()=>root.render(h(QueryClientProvider,{client},h(Route))))
    await flush()
    assert.equal(original[0]?.aborted,true)
    assert.equal(reads.length,1)
    assert.equal(appeared.length,0)
    await act(async()=>{
      onlineManager.setOnline(false)
      interrupted.reject(new Failure('NETWORK'))
    })
    await flush()
    assert.ok(get('network-retry'))
    assert.deepEqual(client.getQueryData(key),old)
    assert.equal(appeared.length,0)

    await act(async()=>{onlineManager.setOnline(true)})
    await flush()
    assert.equal(reads.length,2)
    assert.equal(reads[1]?.aborted,false)
    assert.equal(appeared.length,0)
    await act(async()=>{restored.resolve(current)})
    await flush()
    assert.equal(get('apply').label,'Pošaljite ponudu')

    // A transport may finish after cancellation. It cannot restore the old ID.
    // With prior data, the cancelled caller receives its pre-fetch snapshot.
    await act(async()=>{delayed.resolve({...old,version:3})})
    assert.deepEqual(await pending,old)
    await flush()
    assert.deepEqual(client.getQueryData(key),current)
    assert.ok(!appeared.includes('Moja prijava'))
    assert.equal([...nodes].some(p=>p.testID==='apply-form'),false)
    await act(async()=>get('apply').onPress!())
    assert.equal(get('apply-offer').value,'')
    assert.equal(get('apply-note').value,'')
    assert.equal(get('apply-send').disabled,true)
    assert.equal(reads.length,2)
    assert.deepEqual(writes,[])
  } finally {
    await act(async()=>root.unmount())
    client.clear()
    onlineManager.setOnline(initialOnline)
  }
})
