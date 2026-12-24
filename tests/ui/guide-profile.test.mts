import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React from 'react'
import ts from 'typescript'
import { guide } from '../../src/i18n/strings/guide.ts'

const require=createRequire(import.meta.url)
const {renderToStaticMarkup}=require('react-dom/server')

test('the profile step names the profile control, without pointing to the bell in any language',()=>{
  const key='Na Početnoj dodirnite svoju sliku ili ime za prijave, raspored i radni profil.'
  for (const text of [key,...Object.values(guide[key])]) {
    assert.doesNotMatch(text,/levo|lijevo|лево|majtas|top left/iu)
  }
  const noop=()=>null
  const view=({children}:{children?:React.ReactNode})=>children
  const steps:{style:{width:number;height:number};onPress:()=>void}[]=[]
  let page=0
  const modules:Record<string,unknown>={
    react:{...React,useState:()=>[page,(n:number)=>{page=n}]},'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:view,StyleSheet:{create:(s:unknown)=>s},useWindowDimensions:()=>({width:320,height:568,fontScale:2})},
    'react-native-reanimated':{__esModule:true,default:{View:view},useReducedMotion:()=>true,useAnimatedStyle:noop,useSharedValue:noop},
    'react-native-gesture-handler':{GestureDetector:view,usePanGesture:noop},'expo-router':{useIsFocused:()=>true},
    '@/i18n':{useT:()=>String},'@/ui/theme':{color:{}},'@/ui/art':{Art:noop},
    '@/auth/account':{useAccount:()=>({account:{userId:'test'}})},
    '@/ui/page':{Sheet:({children,footer}:{children:React.ReactNode;footer:React.ReactNode})=>
      React.createElement(React.Fragment,null,children,footer)},
    '@/ui/controls':{T:view,Button:noop,Touch:(step:typeof steps[number])=>{steps.push(step);return null}},
  }
  const source=ts.transpileModule(readFileSync(new URL('../../src/entry/guide.tsx',import.meta.url),'utf8'),{
    fileName:'guide.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  const api={} as typeof import('../../src/entry/guide.tsx')
  new Function('exports','require',source)(api,(name:string)=>modules[name]??{})
  const show=()=>renderToStaticMarkup(React.createElement(api.SettingsGuide,{open:true,close:noop}))
  assert.ok(!show().includes(key))
  assert.equal(steps.length,4)
  assert.ok(steps.every(({style})=>style.width>=48&&style.height>=48))
  steps[3]!.onPress()
  assert.ok(show().includes(key))
})
