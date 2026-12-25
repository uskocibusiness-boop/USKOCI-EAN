import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import { focusManager } from '@tanstack/react-query'
import * as activity from '../../src/alerts/activity.ts'
import * as theme from '../../src/ui/theme.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const empty=()=>null
type Props={
  danger?:boolean; variant?:string; disabled?:boolean; loading?:boolean; onClose?:()=>void; children?: React.ReactNode; testID?:string; style?:unknown; visible?:boolean; onPress?:()=>void
  accessibilityLabel?:string; color?:string; ink?:string; pointerEvents?:string; importantForAccessibility?:string; width?:number; target?:boolean; numberOfLines?:number; ellipsizeMode?:string
  size?:number; adjustsFontSizeToFit?:boolean; minimumFontScale?:number; maxFontSizeMultiplier?:number; avatarId?:string|null
  hint?:string; icon?:unknown; accessibilityRole?:string; accessibilityHint?:string; label?:string; text?:string; autoFocus?:boolean
}
function style(p:Props) { return Object.assign({},...[p.style].flat().filter(Boolean)) }

test('home centers the original logo between bell and profile, section headers mount neither',async context=>{
  const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty,removeEventListener:empty})
  const inputs=new Map<string,Props>()
  const pushed:string[]=[]
  let attempts=0,complete:((value?:unknown)=>void)|undefined,problem:string|undefined
  const notice=(p:Props)=>{problem=p.text;return null}
  const sheet=(p:Props)=>p.visible?capture(p):null
  let bellReads=0,accountReads=0,activeRead=false,hasCount=true,hasAvatar=true
  let width=360,fontScale=1,left=0,right=0,unread=0,name='',active=true
  let reduced=true,owner='a',error=false,fetching=false,stale=false
  const movements:{to:number;duration:number}[][]=[]
  let preference=()=>Promise.resolve(reduced)
  function capture(p:Props) {
    if (p.testID) inputs.set(p.testID,p)
    return p.children??null
  }
  const BellIcon=()=>null
  const Logo=()=>null
  const Portrait=()=>null
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    '@tanstack/react-query':{focusManager},'@/alerts/activity':activity,
    'react-native':{AccessibilityInfo:{isReduceMotionEnabled:()=>preference()},View:capture,StyleSheet:{create:(s:unknown)=>s},Pressable:empty,ScrollView:capture,
      Modal:(p:Props)=>p.visible?p.children:null,useWindowDimensions:()=>({width,fontScale})},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({top:0,bottom:0,left,right})},
    'react-native-reanimated':{__esModule:true,default:{View:capture},useAnimatedStyle:(fn:()=>unknown)=>fn(),useReducedMotion:()=>reduced,
      useSharedValue:(n:number)=>React.useMemo(()=>({get:()=>n,set:empty}),[]),
      Easing:{out:empty},withTiming:(to:number,{duration}:{duration:number})=>({to,duration}),
      withSequence:(...steps:{to:number;duration:number}[])=>movements.push(steps)},
    'expo-router':{router:{push:(path:string)=>pushed.push(path)},useIsFocused:()=>active},
    '@/account/shared':{Portrait},'@/ui/icons':{BellIcon,CaretRightIcon:empty},'@/i18n':{useT:()=>String},
    '@/auth/account':{useAccount:()=>{accountReads++;return {account:{userId:owner,profile:{name,avatarId:hasAvatar?'portrait':null}}}}},
    '@/data/requests':{useRead:(op:string,_args:unknown,enabled:boolean,staleTime:number)=>{
      assert.equal(op,'alerts.unread')
      assert.deepEqual(_args,{navigation:true})
      assert.equal(staleTime,60_000)
      activeRead=enabled
      bellReads++
      return {data:hasCount?{unread}:undefined,fetchStatus:fetching?'fetching':'idle',isSuccess:hasCount&&!error,isStale:stale}
    }},
    './theme':theme,'./art':{Logo},'./page':{Rule:empty},
    './controls':{IconButton:capture,Touch:capture,Row:(p:Props)=>capture({...p,testID:p.testID??p.label}),Notice:empty,T:(p:Props)=>{capture(p);return null}},
  }
  modules['@/data/client']={signOut:()=>{
    attempts++
    return new Promise<void>((resolve,reject)=>{complete=error=>error ? reject(error) : resolve()})
  }}
  modules['@/data/errors']={explain:(_t:unknown,e?:string)=>e}
  modules['@/ui/page']={Sheet:sheet}
  modules['@/ui/controls']={...modules['./controls'] as object,Button:capture,LinkButton:capture,Notice:notice}
  const account={}
  const signOutCode=ts.transpileModule(readFileSync(new URL('../../src/account/logout.tsx',import.meta.url),'utf8'),{
    fileName:'logout.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  new Function('exports','require',signOutCode)(account,(id:string)=>modules[id]??{})
  modules['@/account/logout']=account
  const out={} as typeof import('../../src/ui/main-header.tsx')
  const code=ts.transpileModule(readFileSync(new URL('../../src/ui/main-header.tsx',import.meta.url),'utf8'),{
    fileName:'main-header.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  new Function('exports','require',code)(out,(name:string)=>modules[name]??{})
  const render=async(title?:string,actions?:React.ReactNode)=>{
    inputs.clear()
    await act(async()=>root.render(h(out.MainHeader,{title,actions})))
  }
  const press=(key:string)=>act(async()=>{
    const button=inputs.get(key)
    assert.ok(button?.onPress,key)
    button.onPress()
  })
  const devices=[[240,1.8,0,0],[280,1,0,0],[320,1,0,0],[320,1.65,0,0],[320,2,0,0],[360,1,0,0],
    [390,1.15,0,0],[844,1,52,0],[1024,2,0,30]] as const
  try {
    for (const dimensions of devices) {
      ;[width,fontScale,left,right]=dimensions
      let expectedSlot:number|undefined
      for (const pair of [['Iva Primer',0],['Iva Primer',1],['Aleksandar Primer',9],['Александра Пример',12],['Iva Primer',99],['ВладиславаВладислава Пример',100]] as const) {
        ;[name,unread]=pair
        await render()
        const header=inputs.get('home-header')!
        const bar=style(header)
        const [start,mark,end]=React.Children.toArray(header.children) as React.ReactElement<Props>[]
        assert.equal(bar.alignSelf,'center')
        assert.equal(bar.flexDirection,'row')
        assert.equal(bar.justifyContent,'space-between')
        const first=style(start.props),last=style(end.props)
        const bell=inputs.get('alerts')!
        assert.equal((start.props.children as React.ReactElement<Props>).props.testID,'alerts')
        assert.equal(end.props.testID,'account-menu')
        assert.equal(first.width,last.width)
        expectedSlot??=first.width
        assert.equal(first.width,expectedSlot)
        assert.ok(style(bell).width>=48 && style(bell).height>=48 && style(bell).width<=first.width)
        assert.equal(first.justifyContent,'center')
        assert.ok(first.minHeight >= style(bell).height)
        assert.equal(style(bell).paddingTop ?? 0,0)
        const [icon]=React.Children.toArray(bell.children) as React.ReactElement<Props>[]
        assert.equal(icon?.props.color ?? bell.ink,'#000000')
        assert.equal(icon.type,BellIcon)
        const badgeText=unread>99?'99+':String(unread)
        assert.equal(bell.accessibilityLabel,unread?'Obaveštenja, Nepročitano '+badgeText:'Obaveštenja')
        assert.equal(inputs.has('alerts-count'),unread>0)
        if (unread) {
          const count=inputs.get('alerts-count')!
          const digits=(count.children as React.ReactElement<Props>).props
          assert.equal(digits.children,badgeText)
          assert.equal(digits.ink,theme.color.paper)
          assert.equal(digits.numberOfLines,1)
          assert.equal(count.pointerEvents,'none')
          assert.equal(count.importantForAccessibility,'no-hide-descendants')
          const box=style(count)
          assert.equal(box.backgroundColor,theme.color.destructive)
          assert.ok(box.bottom+box.height<=style(bell).height && box.right>=0)
          assert.ok(box.height>=style(digits).lineHeight*Math.min(fontScale,digits.maxFontSizeMultiplier!)+2*box.borderWidth)
        }
        assert.ok(activeRead)
        assert.equal(mark.type,Logo)
        assert.equal(mark.props.target,true)
        const logo=mark.props.width!,half=(bar.width-logo)/2-bar.paddingHorizontal
        assert.ok(logo>=60 && first.width+4<=half)
        assert.ok((width-bar.width)/2>=Math.max(left,right))
        const gap=half-first.width
        assert.equal((width-bar.width)/2+bar.paddingHorizontal+first.width+gap+logo/2,width/2)
        const menu=inputs.get('account-menu')!,label=inputs.get('account-name')!
        assert.ok(menu.accessibilityLabel?.endsWith(name))
        assert.equal(label.children,name.split(' ')[0])
        const [frame,below]=React.Children.toArray(menu.children) as React.ReactElement<Props>[]
        const picture=frame.props.children as React.ReactElement<Props>
        assert.equal(style(frame.props).borderColor,icon.props.color)
        assert.equal(style(frame.props).borderWidth,1)
        assert.equal(picture.type,Portrait)
        assert.equal(picture.props.avatarId,'portrait')
        assert.equal(picture.props.size,46)
        assert.equal(below.props.testID,'account-name')
        assert.ok(last.minHeight>=48 && last.width>=48)
        assert.equal(last.flexDirection,'column')
        assert.equal(last.alignItems,'center')
        assert.equal(style(label).textAlign,'center')
        assert.equal(label.numberOfLines,1)
        assert.equal(label.adjustsFontSizeToFit,true)
        assert.ok(label.minimumFontScale!>=.8)
        assert.equal(label.ellipsizeMode,'tail')
      }
    }
    await press('account-menu')
    assert.equal(style(inputs.get('profile-menu')!).transformOrigin,'right top')
    assert.equal(inputs.get('profile-open')!.accessibilityHint,name)
    assert.equal(inputs.get('logout')!.danger,true)
    await press('logout')
    assert.equal(attempts,0)
    assert.equal(inputs.get('logout-confirm')!.variant,'destructive')
    await press('logout-cancel')
    await render()
    assert.equal(inputs.has('logout-prompt'),false)
    assert.equal(attempts,0)
    await press('logout')
    await act(async()=>{
      inputs.get('logout-confirm')!.onPress!()
      inputs.get('logout-confirm')!.onPress!()
      inputs.get('logout-prompt')!.onClose!()
    })
    assert.equal(attempts,1)
    assert.equal(inputs.get('logout-confirm')!.loading,true)
    assert.equal(inputs.get('logout-cancel')!.disabled,true)
    await act(async()=>complete!('connection'))
    assert.equal(problem,'connection')
    assert.equal(inputs.get('logout-confirm')!.loading,false)
    await press('logout-confirm')
    assert.equal(attempts,2)
    await act(async()=>complete!())
    await render()
    assert.equal(inputs.has('logout-prompt'),false)
    assert.equal(problem,undefined)
    await press('profile-open')
    await press('alerts')
    await press('account-menu')
    await press('Radni profil')
    await press('account-menu')
    await press('menu-settings')
    assert.deepEqual(pushed,['/profil','/obavestenja','/radni-profil','/podesavanja'])
    await press('account-menu')
    active=false
    await render()
    assert.equal(inputs.has('profile-menu'),false)
    assert.equal(activeRead,false)
    active=true
    hasCount=hasAvatar=false
    await render()
    assert.equal(activeRead,true)
    assert.equal(inputs.has('alerts-count'),false)
    const frame=React.Children.toArray(inputs.get('account-menu')!.children)[0] as React.ReactElement<Props>
    assert.equal((frame.props.children as React.ReactElement<Props>).props.avatarId,null)
    await context.test('only a new confirmed count while home is visible lifts the badge once',async()=>{
      assert.equal(movements.length,0)
      reduced=false;hasCount=true;unread=4
      await render()
      await render()
      assert.equal(movements.length,0)
      unread=5;await render()
      assert.equal(movements.length,1)
      assert.deepEqual(movements[0].map(step=>step.to),[1,0])
      assert.ok(movements[0].reduce((sum,step)=>sum+step.duration,0)<320)
      await render()
      unread=0;await render()
      assert.equal(movements.length,1)
      unread=1;await render()
      assert.equal(movements.length,2)
      active=false;await render()
      active=true;fetching=true;await render()
      fetching=false;stale=true;await render()
      stale=false;unread=4;await render()
      await act(async()=>focusManager.setFocused(false))
      unread=5;await render()
      await act(async()=>focusManager.setFocused(true))
      await press('account-menu')
      unread=6;await render()
      await press('profile-open')
      owner='b';unread=10;await render()
      error=true;await render()
      error=false;unread=11;await render()
      hasCount=false;await render()
      hasCount=true;unread=14;await render()
      reduced=true;unread=15;await render()
      reduced=false;await render()
      assert.equal(movements.length,2)
      let resolve!:(reduced:boolean)=>void
      preference=()=>new Promise(done=>{resolve=done})
      unread=16;await render()
      active=false;await render()
      await act(async()=>resolve(false))
      active=true;await render()
      unread=17;await render()
      owner='c';unread=3;await render()
      await act(async()=>resolve(false))
      preference=()=>Promise.reject(new Error('preference unavailable'))
      unread=4;await render()
      assert.equal(movements.length,2)
      preference=()=>Promise.resolve(false)
      unread=5;await render()
      assert.equal(movements.length,3)
    })
    const before=[bellReads,accountReads]
    assert.ok(before.every(n=>n>0))
    for (const dimensions of devices) {
      ;[width,fontScale,left,right]=dimensions
      for (const title of ['Poruke','Поруке','Dogovori','Договори']) {
        const action=title==='Dogovori' || title==='Договори' ? h(capture,{testID:'calendar'}) : undefined
        await render(title,action)
        for (const id of ['home-header','account-menu','account-name','profile-menu','alerts']) assert.ok(!inputs.has(id))
        const section=inputs.get('section-header')!
        const children=React.Children.toArray(section.children) as React.ReactElement<Props>[]
        assert.equal(children.length,action?2:1)
        const heading=children[0].props
        assert.equal(heading.children,title)
        assert.equal(heading.accessibilityRole,'header')
        assert.equal(heading.numberOfLines,1)
        assert.equal(heading.adjustsFontSizeToFit,true)
        assert.equal(style(heading).minWidth,0)
        assert.equal(inputs.has('calendar'),!!action)
        assert.ok(!inputs.has('open-search'))
        assert.deepEqual([bellReads,accountReads],before)
      }
    }
  } finally { await act(async()=>root.unmount());focusManager.setFocused(undefined) }
})
