import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import { setTimeout as settle } from 'node:timers/promises'
import React, { act,createElement as h } from 'react'
import ts from 'typescript'
import * as query from '@tanstack/react-query'
import * as counters from '../../src/alerts/activity.ts'
import * as agreements from '../../src/agreements/models.ts'
import * as deadlines from '../../src/jobs/deadline.ts'
import * as format from '../../src/jobs/format.ts'
import * as theme from '../../src/ui/theme.ts'
import * as capacity from '../../src/account/capacity.ts'
import * as layout from '../../src/ui/nav-layout.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const empty=()=>null
type Props={
  children?:React.ReactNode;testID?:string;badge?:number;visible?:boolean;accessibilityRole?:string
  accessibilityLabel?:string;accessibilityState?:{selected?:boolean};onPress?:()=>void
  pointerEvents?:string;accessibilityElementsHidden?:boolean;importantForAccessibility?:string
  entering?:unknown;style?:unknown;numberOfLines?:number;maxFontSizeMultiplier?:number
}
function style(p:Props) { return Object.assign({},...[p.style].flat().filter(Boolean)) }

// Use the actual tab provider, header, activity hook, agreement cards and
// React Query cache. Only the device primitives, routes and RPC are fixtures.
test('the four tabs, bell and conversation cards share one read but count different activity',async context=>{
  const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty,removeEventListener:empty})
  const client=new query.QueryClient({defaultOptions:{queries:{retry:false,gcTime:Infinity}}})
  const key=['alerts.unread',{navigation:true}]
  const threads=[
    {threadId:'a',taskId:'job',count:4},{threadId:'b',taskId:'job',count:1},
    {threadId:'job',taskId:'job',count:2},{threadId:'job',taskId:'job',count:2},
  ]
  const decisions=[{agreementId:'a',until:new Date(Date.now()+60_000).toISOString()},
    {agreementId:'b',until:new Date(Date.now()-1_000).toISOString()}]
  const data={unread:22,threads,decisions}
  const inputs=new Map<string,Props>()
  const routes=['index','zadaci','dogovori','poruke'].map(name=>({name,key:name}))
  let index=0,width=240,fontScale=2,cyrl=true,hidden=0,reads=0,clocks=0
  let change:((active:boolean)=>void)|undefined,initial!:(active:boolean)=>void
  const preference=new Promise<boolean>(resolve=>{initial=resolve})
  const pushes:string[]=[]
  const order:string[]=[]
  let preventChange=false
  const capture=(p:Props)=>{if(p.testID)inputs.set(p.testID,p);return p.children??null}
  let title=''
  const text=(p:Props)=>{
    if(p.testID)inputs.set(p.testID,p)
    if(p.accessibilityLabel?.startsWith('Proba, '))title=p.accessibilityLabel
    return null
  }
  const t=(label:string)=>cyrl&&label==='Poruke'?'Поруке':label
  const ui={Touch:capture,T:text,IconButton:text,Notice:empty,Row:empty}
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'@tanstack/react-query':query,
    'react-native':{
      Keyboard:{dismiss:()=>{order.push('blur')}},
      View:capture,Pressable:empty,ScrollView:empty,Modal:empty,StyleSheet:{create:(obj:unknown)=>obj},
      useWindowDimensions:()=>({width,fontScale}),
      AppState:{addEventListener:()=>{clocks++;return {remove(){clocks--}}}},
      AccessibilityInfo:{isReduceMotionEnabled:()=>preference,addEventListener:(type:string,fn:typeof change)=>{
        assert.equal(type,'reduceMotionChanged');change=fn;return {remove(){change=undefined}}
      }},
    },
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({left:0,right:0,top:0,bottom:0})},
    'react-native-reanimated':{__esModule:true,default:{View:capture},useReducedMotion:()=>false,
      FadeIn:{duration:()=>({easing:()=>({})})},Easing:{out:empty},useSharedValue:()=>({get:()=>0,set:empty}),
      useAnimatedStyle:(fn:()=>unknown)=>fn(),useAnimatedReaction:(read:()=>boolean,apply:(v:boolean)=>void)=>{
        const value=read()
        React.useEffect(()=>apply(value),[value])
      }},
    'react-native-worklets':{scheduleOnRN:(fn:(v:boolean)=>void,v:boolean)=>fn(v)},
    '@/ui/map-tabs':{MapTabsProvider:capture,useMapTabs:()=>({height:70,hidden:{get:()=>hidden}})},
    '@/ui/nav-layout':layout,'@/ui/nav-icon':{NavIcon:empty},'@/ui/controls':ui,'./controls':ui,
    '@/ui/theme':theme,'./theme':theme,'@/ui/page':{Rule:empty},'./art':{Logo:empty},
    '@/i18n':{useLocale:()=>({language:cyrl?'sr-Cyrl':'sr-Latn',t}),useT:()=>t},
    '@/auth/account':{useAccount:()=>({account:{profile:{name:'Test'}}})},'@/account/shared':{Portrait:empty},
    '@/ui/icons':{ChatCircleIcon:empty,ArrowBendUpLeftIcon:empty},'@/ui/home-layout':{cardTitleLayout:empty},
    '@/jobs/card':{JobFacts:empty,PriceLine:empty,Tag:empty},'@/jobs/format':format,'@/account/service-capacity':capacity,
    './models':agreements,'./deadline.ts':deadlines,'@/jobs/deadline':deadlines,
    './activity':counters,'@/alerts/activity':counters,
    './rpc':{Failure:class Failure extends Error {},read:async(op:string,body:unknown)=>{reads++;assert.deepEqual([op,body],key);return data}},
  }
  function load(source:string){
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+source,import.meta.url),'utf8'),{
      fileName:source,compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
    }).outputText
    const out:Record<string,React.ComponentType<any>>={}
    new Function('exports','require',code)(out,(id:string)=>modules[id]??{})
    return out
  }
  modules['@/data/requests']=load('data/requests.ts')
  modules['@/jobs/use-deadline']=load('jobs/use-deadline.ts')
  modules['@/alerts/use-activity']=load('alerts/use-activity.ts')
  const Tabs=Object.assign(({tabBar}:{tabBar:(props:unknown)=>React.ReactNode})=>h(React.Fragment,null,
    tabBar({state:{index,routes},emitter:{emit:()=>({defaultPrevented:preventChange})},
      navigateToTab:(name:string)=>{order.push(name);pushes.push(name)}}),
    h(Header),...['a','b','hidden'].map(id=>h(Card,{key:id,item:{id,owner:id==='a',applicationId:id==='hidden'?'a':id,
      taskId:'job',state:'ACTIVE',restricted:id==='hidden',task:{people:1,title:'Posao'}}}))),{Screen:empty})
  modules['expo-router']={Tabs,useIsFocused:()=>true}
  const Header=load('ui/main-header.tsx').MainHeader!
  const Card=load('agreements/card.tsx').AgreementCard!
  const Main=load('app/(tabs)/_layout.tsx').default!
  const render=async(next?:counters.Activity)=>{
    inputs.clear()
    await act(async()=>{
      if(next)client.setQueryData(key,next)
      root.render(h(query.QueryClientProvider,{client},h(Main)))
    })
    await act(async()=>{await settle(2)})
  }
  const children=(p:Props)=>React.Children.toArray(p.children) as React.ReactElement<Props>[]
  const badge=(id:string)=>children(inputs.get(id)!).at(-1)?.props.children
  try {
    await render()
    assert.equal(reads,1)
    assert.equal(client.getQueryCache().find({queryKey:key})?.getObserversCount(),2)
    assert.equal(clocks,1)
    assert.equal(inputs.get('alerts')?.badge,22)
    assert.equal(badge('activity-poruke'),'7')
    assert.equal(badge('activity-dogovori'),'1')
    assert.equal(badge('unread-a'),'4')
    assert.equal(badge('unread-b'),'1')
    assert.ok(!inputs.has('unread-hidden'))
    assert.ok(inputs.get('activity-poruke')?.entering)
    await act(async()=>{change!(true);initial(false)})
    assert.equal(inputs.get('activity-poruke')?.entering,undefined)
    await render({...data,unread:0})
    assert.equal(inputs.get('alerts')?.badge,0)
    assert.equal(badge('activity-poruke'),'7')
    await render({...data,threads:threads.slice(1),decisions:[]})
    assert.equal(clocks,0)
    assert.equal(badge('activity-poruke'),'3')
    assert.ok(!inputs.has('unread-a')&&!inputs.has('activity-dogovori'))
    for (const size of [240,264,320,375,600]) {
      width=size
      for(const c of [true,false]){
        cyrl=c
        index=(index+1)%routes.length
        await render({unread:0,threads:[{threadId:'job',taskId:'job',count:100}]})
        const mark=inputs.get('activity-poruke')!
        assert.equal(mark.pointerEvents,'none')
        assert.equal(mark.importantForAccessibility,'no-hide-descendants')
        assert.equal(badge('activity-poruke'),size<265?undefined:'99+')
        assert.match(inputs.get('tab-poruke')!.accessibilityLabel!,/99\+/)
        assert.equal(mark.entering,undefined)
        for (const [n,{name}] of routes.entries()){
          const tab=inputs.get('tab-'+name)!
          assert.equal(tab.accessibilityRole,'tab')
          assert.equal(tab.accessibilityState?.selected,n===index)
          assert.ok(style(tab).flexGrow>=48)
          assert.equal(style(children(tab)[1]!.props).fontSize,size<265&&c?12:13)
        }
      }
    }
    hidden=1;index=1
    await render({unread:80})
    assert.ok(!inputs.has('activity-poruke'))
    assert.equal(inputs.get('navigation')?.pointerEvents,'none')
    assert.equal(inputs.get('navigation')?.accessibilityElementsHidden,true)
    index=2
    await render()
    assert.equal(inputs.get('navigation')?.pointerEvents,'auto')
    inputs.get('tab-dogovori')?.onPress?.()
    preventChange=true
    inputs.get('tab-poruke')?.onPress?.()
    preventChange=false
    assert.deepEqual(order,[])
    inputs.get('tab-poruke')?.onPress?.()
    assert.deepEqual(pushes,['poruke'])
    assert.deepEqual(order,['blur','poruke'],'release the field before Android detaches the previous tab')
    assert.equal(reads,1)
    await context.test('visible decision cards retire their cue exactly at the deadline without another read',async c=>{
      const now=Date.UTC(2027,1,5,8)
      c.mock.timers.enable({apis:['setTimeout','Date'],now})
      for (const pending of [true,false]) {
        const until=new Date(Date.now()+5000).toISOString()
        const item={id:'decision',owner:true,applicationId:'app',task:{people:1,title:'Proba'},...(pending ?
          {state:'CANCEL_PENDING',cancelByMe:false,cancelUntil:until}:{state:'DONE',mayReview:true,reviewUntil:until})}
        await act(async()=>root.render(h(Card,{item})))
        assert.equal(clocks,1)
        await act(async()=>{c.mock.timers.tick(4999)})
        assert.equal(title,pending?'Proba, Odgovorite na predlog prekida':'Proba, Ocenite saradnju')
        await act(async()=>{c.mock.timers.tick(1)})
        assert.equal(title,pending?'Proba, Predlog istekao':'Proba, Završeno')
        assert.equal(clocks,0)
      }
      assert.equal(reads,1)
    })
  } finally {
    await act(async()=>root.unmount())
    client.clear()
    assert.equal(change,undefined)
    assert.equal(clocks,0)
  }
})
