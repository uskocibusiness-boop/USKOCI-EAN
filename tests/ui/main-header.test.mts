import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const empty=()=>null
type Props={
  children?: React.ReactNode; testID?:string; style?:unknown; visible?:boolean; onPress?:()=>void
  accessibilityLabel?:string; badge?:number; width?:number; target?:boolean; numberOfLines?:number; ellipsizeMode?:string
  size?:number; adjustsFontSizeToFit?:boolean; minimumFontScale?:number
}
function style(p:Props) { return Object.assign({},...[p.style].flat().filter(Boolean)) }

test('home puts the menu first, centers the original logo and keeps the bell independent',async()=>{
  const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty,removeEventListener:empty})
  const inputs=new Map<string,Props>()
  const pushed:string[]=[]
  let width=360,fontScale=1,left=0,right=0,unread=0,name='',active=true
  function capture(p:Props) {
    if (p.testID) inputs.set(p.testID,p)
    return p.children??null
  }
  const Logo=()=>null
  const Portrait=()=>null
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:capture,StyleSheet:{create:(s:unknown)=>s},Pressable:empty,ScrollView:capture,
      Modal:(p:Props)=>p.visible?p.children:null,useWindowDimensions:()=>({width,fontScale})},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({top:0,bottom:0,left,right})},
    'react-native-reanimated':{__esModule:true,default:{View:capture},useAnimatedStyle:empty,useReducedMotion:()=>true,
      useSharedValue:()=>({set:empty})},
    'expo-router':{router:{push:(path:string)=>pushed.push(path)},useIsFocused:()=>active},
    '@/account/shared':{Portrait},'@/ui/icons':{CaretRightIcon:empty},'@/i18n':{useT:()=>String},
    '@/auth/account':{useAccount:()=>({account:{profile:{name,avatarId:null}}})},
    '@/data/requests':{useRead:()=>({data:{unread}})},
    './theme':{color:{}},'./art':{Logo},'./page':{Rule:empty},
    './controls':{IconButton:capture,Touch:capture,Row:capture,Notice:empty,T:(p:Props)=>{capture(p);return null}},
  }
  const out={} as typeof import('../../src/ui/main-header.tsx')
  const code=ts.transpileModule(readFileSync(new URL('../../src/ui/main-header.tsx',import.meta.url),'utf8'),{
    fileName:'main-header.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  new Function('exports','require',code)(out,(name:string)=>modules[name]??{})
  const render=async(title?:string)=>{
    inputs.clear()
    await act(async()=>root.render(h(out.MainHeader,{title})))
  }
  const press=(key:string)=>act(async()=>{
    const button=inputs.get(key)
    assert.ok(button?.onPress,key)
    button.onPress()
  })
  try {
    for (const dimensions of [[280,1,0,0],[320,1,0,0],[320,1.65,0,0],[360,1,0,0],[390,1.15,0,0],[844,1,52,0],[1024,2,0,30]] as const) {
      ;[width,fontScale,left,right]=dimensions
      for (const pair of [['Iva Primer',0],['Aleksandar Primer',9],['Александра Пример',12],['ВладиславаВладислава Пример',109]] as const) {
        ;[name,unread]=pair
        await render()
        const header=inputs.get('home-header')!
        const bar=style(header)
        const [start,mark,end]=React.Children.toArray(header.children) as React.ReactElement<Props>[]
        assert.equal(bar.alignSelf,'center')
        assert.equal(bar.flexDirection,'row')
        assert.equal(style(start.props).flex,1)
        assert.equal(style(end.props).flex,1)
        assert.equal(style(start.props).minWidth,0)
        assert.equal(style(end.props).minWidth,0)
        assert.equal(style(start.props).paddingRight,style(end.props).paddingLeft)
        assert.equal(style(start.props).alignItems,'flex-start')
        assert.equal(style(end.props).alignItems,'flex-end')
        assert.equal((start.props.children as React.ReactElement<Props>).props.testID,'account-menu')
        assert.equal((end.props.children as React.ReactElement<Props>).props.testID,'alerts')
        assert.equal(mark.type,Logo)
        assert.equal(mark.props.target,true)
        const logo=mark.props.width!, half=(bar.width-logo)/2-bar.paddingHorizontal
        assert.ok(half-style(start.props).paddingRight>=48)
        assert.ok((width-bar.width)/2>=Math.max(left,right))
        assert.equal((width-bar.width)/2+bar.paddingHorizontal+half+logo/2,width/2)
        const menu=inputs.get('account-menu')!, label=inputs.get('account-name')!
        assert.ok(menu.accessibilityLabel?.endsWith(name))
        assert.equal(label.children,name.split(' ')[0])
        const [picture,below]=React.Children.toArray(menu.children) as React.ReactElement<Props>[]
        assert.equal(picture.type,Portrait)
        assert.equal(picture.props.size,42)
        assert.equal(below.props.testID,'account-name')
        assert.equal(style(menu).flexDirection,'column')
        assert.equal(style(menu).alignItems,'center')
        assert.equal(style(label).textAlign,'center')
        assert.equal(label.numberOfLines,fontScale>1.1?2:1)
        assert.equal(label.adjustsFontSizeToFit,true)
        assert.ok(label.minimumFontScale!>=.8)
        assert.equal(label.ellipsizeMode,'tail')
        assert.ok(style(menu).minHeight>=48 && style(menu).maxWidth==='100%')
        assert.ok(style(inputs.get('alerts')!).width>=48 && style(inputs.get('alerts')!).height>=48)
        assert.equal(inputs.get('alerts')?.badge,unread)
      }
    }
    await press('account-menu')
    assert.equal(style(inputs.get('profile-menu')!).transformOrigin,'left top')
    await press('profile-open')
    await press('alerts')
    assert.deepEqual(pushed,['/profil','/obavestenja'])
    await render('Poruke')
    assert.equal(inputs.has('home-header'),false)
    const previous=React.Children.toArray(inputs.get('account-menu')!.children)[0] as React.ReactElement<Props>
    assert.equal(previous.props.size,46)
    assert.equal(inputs.get('account-name')!.numberOfLines,1)
    await press('account-menu')
    assert.equal(style(inputs.get('profile-menu')!).transformOrigin,'right top')
    active=false
    await render('Poruke')
    assert.equal(inputs.has('profile-menu'),false)
  } finally { await act(async()=>root.unmount()) }
})
