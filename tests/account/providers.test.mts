import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import { providerOptions, type Connections } from '../../src/auth/providers.ts'
import { entryLayout } from '../../src/entry/layout.ts'
import { access } from '../../src/i18n/strings/access.ts'

test('lab previews do not enable a provider or show unconfigured options in stores',()=>{
  const config={google:false,apple:false}
  for (const target of ['staging','local'] as const) assert.deepEqual(providerOptions(target,config),['google','apple'])
  assert.deepEqual(config,{google:false,apple:false})
  for (const target of ['play','appstore'] as const){
    assert.deepEqual(providerOptions(target),[])
    assert.deepEqual(providerOptions(target,config),[])
    assert.deepEqual(providerOptions(target,{google:true}),['google'])
    assert.deepEqual(providerOptions(target,{apple:true}),['apple'])
    assert.deepEqual(providerOptions(target,{apple:true,google:true}),['google','apple'])
  }
})

type Control={
  children?:React.ReactNode; testID?:string; label?:string; source?:string; href?:string
  accessibilityLabel?:string; accessibilityState?:{busy?:boolean}; disabled?:boolean; onPress?:()=>void
  style?:object
}
const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const view=ts.transpileModule(readFileSync(new URL('../../src/auth/welcome.tsx',import.meta.url),'utf8'),{
  fileName:'welcome.tsx',compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
}).outputText

test('both entry screens show only configured sign-in icons, with translated labels and an optional divider',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const controls=new Set<Control>()
  function widget(p:Control){
    React.useLayoutEffect(()=>{controls.add(p);return ()=>{controls.delete(p)}})
    return React.Children.toArray(p.children).filter(React.isValidElement)
  }
  const find=(id:string)=>[...controls].find(p=>p.testID===id)
  const hasText=(value:string)=>[...controls].some(p=>p.children===value)
  const calls:string[]=[],states:boolean[]=[]
  const pending=Promise.withResolvers<void>()
  const onBusy=(busy:boolean)=>{states.push(busy);return true}
  async function render(signIn:Connections,screen:'welcome'|'login',small:boolean,disabled=false) {
    const t=(s:string,args?:{provider:string})=>{
      const row=access[s as keyof typeof access]
      return (small?row?.['sr-Cyrl']??s:s).replace('{provider}',args?.provider??'')
    }
    const modules:Record<string,unknown>={
      react:React,'react/jsx-runtime':require('react/jsx-runtime'),
      'react-native':{View:widget,ActivityIndicator:noop,StyleSheet:{create:(s:object)=>s},
        useWindowDimensions:()=>small?{width:274,height:578,fontScale:1.6}:{width:390,height:844,fontScale:1}},
      'react-native-reanimated':{__esModule:true,default:{View:widget},useReducedMotion:()=>true},
      'react-native-svg':{__esModule:true,default:widget,Defs:widget,Mask:widget,Image:widget,Rect:widget},
      'expo-image':{Image:widget},'@/data/client':{build:{target:small?'staging':'play',signIn}},
      '@/i18n':{useLocale:()=>({t})},'@/entry/layout':{entryLayout},'@/entry/intro':{useIntroReveal:noop},
      '@/ui/art':{Logo:noop,Art:noop},'@/ui/controls':{Button:widget,Touch:widget,T:widget},'@/ui/theme':{color:{paper:'#FFF'}},
      './providers':{providerOptions},'./provider-login':{providerLogin:(id:string)=>{calls.push(id);return pending.promise}},
    }
    const out={} as typeof import('../../src/auth/welcome.tsx')
    new Function('exports','require',view)(out,(key:string)=>key.endsWith('.png')?key:modules[key]??{})
    const group=h(out.ProviderButtons,{disabled,onBusy,helpOnFailure:false})
    await act(async()=>root.render(screen==='login'?group:h(out.Welcome,{signIn:noop,signUp:noop,disabled},group)))
  }
  try {
    for(const small of [true,false]) for(const screen of ['welcome','login'] as const) {
      for(const signIn of [{},{google:true},{apple:true},{google:true,apple:true}] as Connections[]) {
        await render(signIn,screen,small)
        const active=!!(signIn.google||signIn.apple)
        assert.equal(!!find('welcome-or'),active)
        assert.equal(hasText(small?'или':'ili'),active)
        assert.equal(!!find('welcome-login'),screen==='welcome')
        assert.equal(!!find('welcome-new'),screen==='welcome')
        for(const name of ['Google','Apple'] as const) {
          const provider=name==='Google'?'google':'apple'
          const button=find('welcome-'+provider)
          assert.equal(!!button,!!signIn[provider])
          assert.equal([...controls].some(p=>(p.source??p.href)?.endsWith('/'+provider+'.png')),!!button)
          if(!button)continue
          assert.equal(button.accessibilityLabel,(small?'Пријавите се путем налога ':'Prijavite se putem naloga ')+name)
          const style=Object.assign({},...[button.style].flat().filter(Boolean))
          assert.equal(style.width,small?48:56)
          assert.equal(style.height,style.width)
          assert.equal(style.backgroundColor,'#FFF')
          assert.equal(hasText(name),false)
        }
      }
    }
    await render({google:true},'welcome',true,true)
    await act(async()=>find('welcome-google')!.onPress!())
    assert.equal(calls.length,0)
    await render({google:true,apple:true},'login',true)
    const open=find('welcome-google')!.onPress!
    await act(async()=>{open();open()})
    assert.deepEqual(calls,['google'])
    assert.equal(find('welcome-google')?.accessibilityState?.busy,true)
    assert.equal(find('welcome-apple')?.disabled,true)
    await act(async()=>pending.resolve())
    assert.equal(find('welcome-apple')?.disabled,false)
    await act(async()=>find('welcome-apple')!.onPress!())
    assert.deepEqual(calls,['google','apple'])
    assert.deepEqual(states,[true,false,true,false])
  } finally {
    await act(async()=>root.unmount())
    for (const key of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,key)
  }
})
