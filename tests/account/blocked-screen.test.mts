import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as region from '../../src/region/index.ts'
import { privacy } from '../../src/i18n/strings/privacy.ts'

const require=createRequire(import.meta.url)
const noop=()=>null
type Widget={testID?:string;label?:string;visible?:boolean;children?:React.ReactNode;onPress?():void|Promise<void>}

test('unblocking only removes the current user’s block, including when the other name is unavailable',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=require('react-dom/client').createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop})
  const mounted=new Set<Widget>()
  const action=(label:string)=>{const row=[...mounted].find(p=>(p.testID??p.label)===label);assert.ok(row?.onPress,label);return row.onPress()}
  function widget(p:Widget){
    React.useLayoutEffect(()=>{mounted.add(p);return ()=>{mounted.delete(p)}})
    return p.visible===false?null:h(React.Fragment,null,React.Children.toArray(p.children).filter(React.isValidElement))
  }
  const rows=['Primer',null].map((name,i)=>({name,id:'person-'+i,since:'2026-12-24T10:00:00Z'}))
  const calls:string[][]=[]
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:widget,StyleSheet:{create:(s:object)=>s}},'expo-router':{useIsFocused:()=>true},
    '@/ui/controls':{Row:widget,Button:widget,T:widget,Notice:noop},'@/ui/theme':{color:{}},
    '@/ui/page':{Screen:widget,Sheet:widget,Rule:noop},'@/region':region,
    '@/auth/account':{useAccount:()=>({account:{profile:{market:'RS'}}})},
    '@/i18n':{useLocale:()=>({language:'sr-Latn',t:String})},'@/data/errors':{explain:noop},
    '@/data/requests':{useRead:()=>({data:rows})},
    './shared.tsx':{Group:widget,useContactChange:()=>({save:async(...args:string[])=>{calls.push(args);return true}})},
  }
  const source=ts.transpileModule(readFileSync(new URL('../../src/account/privacy.tsx',import.meta.url),'utf8'),{
    fileName:'privacy.tsx',compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
  }).outputText
  const view={} as typeof import('../../src/account/privacy.tsx')
  new Function('exports','require',source)(view,(name:string)=>modules[name]??{})
  try{
    await act(async()=>root.render(h(view.BlockedScreen)))
    const message='Uklanjate blokadu koju ste postavili.'
    for(const row of rows){
      await act(async()=>{await action(row.name??'Korisnik')})
      assert.ok([...mounted].some(p=>p.children===message))
      await act(async()=>{await action('unblock-confirm')})
      assert.deepEqual(calls.at(-1),['account.unblock',row.id])
      assert.ok(![...mounted].some(p=>p.testID==='unblock-confirm'))
    }
    assert.equal(calls.length,2)
    assert.equal(privacy[message].en,'You are removing the block you set.')
  } finally {
    await act(async()=>root.unmount())
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT'])Reflect.deleteProperty(globalThis,key)
  }
})
