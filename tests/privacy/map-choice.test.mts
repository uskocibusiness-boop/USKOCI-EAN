import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import type * as MapModule from '../../src/interview/map-choice.tsx'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const interact=(handle:()=>void)=>act(()=>Promise.resolve(handle()))
const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
doc.defaultView={document:doc,HTMLIFrameElement:class{}}
Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
const code=ts.transpileModule(readFileSync(new URL('../../src/interview/map-choice.tsx',import.meta.url),'utf8'),{
  fileName:'map-choice.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
}).outputText
type Control={ testID?:string; children?:React.ReactNode; visible?:boolean; onPress?():void; onClose?():void }
const key='map-search.v1.'
function gate(){
  let release!:()=>void
  const promise=new Promise<void>(resolve=>{release=resolve})
  return {promise,release}
}

// Actual hook and settings. A second, mounted conversation observes the
// choice even when its last checked value came from an earlier screen.
function phone() {
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const cache={}
  const nodes=new Map<string,Control>(),storage=new Map<string,string>()
  const reads:string[]=[],writes:string[]=[]
  const state={owner:'A',focused:true,work:false,settings:true,failRead:false,failWrite:false,
    read:undefined as Promise<void>|undefined,write:undefined as Promise<void>|undefined}
  function widget(p:Control) {
    React.useLayoutEffect(()=>{
      const id=p.testID
      if(!id || p.visible===false) return
      nodes.set(id,p)
      return ()=>{nodes.delete(id)}
    })
    return p.visible===false ? null : p.children
  }
  const deps:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:widget,StyleSheet:{create:(style:unknown)=>style}},
    'expo-router':{useIsFocused:()=>state.focused},
    '@tanstack/react-query':{useQueryClient:()=>cache},
    '@/auth/account':{useAccount:()=>({account:{userId:state.owner}})},
    '@/data/client':{vault:{
      getItem:async(k:string)=>{
        reads.push(k)
        const raw=storage.get(k)??null
        await state.read
        if(state.failRead) throw Error('locked')
        return raw
      },
      setItem:async(k:string,value:string)=>{
        writes.push(k)
        await state.write
        if(state.failWrite) throw Error('locked')
        storage.set(k,value)
      },
      removeItem:(k:string)=>state.failWrite ? Promise.reject(Error('locked')) : Promise.resolve(storage.delete(k)),
    }},
    '@/i18n':{useLocale:()=>({t:String})},
    '@/ui/controls':{T:noop,Button:widget,LinkButton:widget,Notice:noop,Row:widget},'@/ui/page':{Sheet:widget},
  }
  const target={} as typeof MapModule
  new Function('exports','require',code)(target,(name:string)=>{assert.ok(name in deps,name);return deps[name]})
  let current!:ReturnType<typeof MapModule.useMapChoice>
  function Conversation() {
    current=target.useMapChoice(state.work?'WORKER':'NEED')
    return null
  }
  const render=()=>interact(()=>root.render(h(React.Fragment,null,h(Conversation),state.settings && h(target.MapPrivacy))))
  const node=(id:string)=>{const button=nodes.get(id);assert.ok(button,id);return button}
  const click=(id:string)=>interact(()=>node(id).onPress!())
  const menu=(current?:'assist'|'manual',submitting?:boolean)=>interact(()=>root.render(h(target.MapChoiceButtons,
    {current,submitting,select:on=>writes.push(on?'assist':'manual')})))
  return {state,nodes,node,reads,writes,storage,render,click,menu,choice:()=>current,end:()=>interact(()=>root.unmount())}
}

test('an optional map choice keeps both sending paths and offers only the opposite setting on return',async()=>{
  const p=phone()
  const actions=()=>Array.from(p.nodes.keys()).sort()
  await p.menu()
  assert.deepEqual(actions(),['map-assist-enable','map-assist-manual'])
  await p.menu('assist')
  assert.deepEqual(actions(),['map-assist-disable'])
  await p.click('map-assist-disable')
  await p.menu('manual')
  assert.deepEqual(actions(),['map-assist-enable'])
  await p.menu('manual',true)
  assert.deepEqual(actions(),['map-assist-enable','map-assist-manual'])
  await p.click('map-assist-manual')
  await p.click('map-assist-enable')
  assert.deepEqual(p.writes,['manual','manual','assist'])
  await p.end()
})

test('the map setting is opt-in, reversible and separate from AI grants and confirmed pins',async()=>{
  const p=phone()
  const prior=[['uskoci.ai.v1.A','["assistant","photos"]'],['other-pin','preserved'],[key+'B','assist']] as const
  for(const [k,v] of prior) p.storage.set(k,v)
  await p.render()
  assert.equal(p.choice().state,'choose')
  await p.click('open-map-permission')
  assert.ok(p.nodes.has('map-privacy'))
  await interact(()=>p.node('map-permission').onClose!())
  assert.equal(p.writes.length,0)
  assert.equal(p.choice().enabled,false)
  await p.click('open-map-permission')
  await p.click('map-assist-enable')
  assert.equal(p.choice().enabled,true)
  assert.equal(p.storage.get(key+'A'),'assist')
  assert.ok(!p.nodes.has('map-permission'))
  const before=p.choice()
  await p.click('open-map-permission')
  const delayed=gate()
  p.state.write=delayed.promise
  await interact(()=>{const press=p.node('map-assist-disable').onPress!;press();press()})
  assert.equal(before.enabled,false)
  assert.equal(p.choice().enabled,false)
  await interact(delayed.release)
  assert.deepEqual(p.writes,[key+'A',key+'A'])
  assert.deepEqual([...p.storage],[...prior,[key+'A','manual']])
  await p.end()
})

test('no old permission, stale button or input can authorize another login or a returning conversation',async()=>{
  const p=phone()
  p.storage.set(key+'A','assist')
  await p.render()
  const first=p.choice()
  assert.ok(first.enabled)
  await p.click('open-map-permission')
  const staleButton=p.node('map-assist-disable').onPress!
  p.state.owner='B'
  await p.render()
  assert.ok(!p.nodes.has('map-permission'))
  assert.equal(first.enabled,false)
  assert.equal(p.choice().state,'choose')
  await interact(staleButton)
  assert.equal(await first.select(true),false)
  assert.deepEqual(p.writes,[])
  p.state.owner='A'
  await p.render()
  assert.ok(p.choice().enabled)
  p.state.focused=false
  await p.render()
  p.storage.set(key+'A','manual')
  const delayed=gate()
  p.state.read=delayed.promise
  p.state.focused=true
  await p.render()
  assert.equal(p.choice().state,'loading')
  assert.equal(p.choice().enabled,false)
  await interact(delayed.release)
  assert.equal(p.choice().state,'manual')
  await p.end()
})

test('a delayed read from a prior screen cannot undo an explicit revocation',async()=>{
  const p=phone()
  p.storage.set(key+'A','assist')
  p.state.settings=false
  await p.render()
  assert.ok(p.choice().enabled)
  const previous=gate()
  p.state.read=previous.promise
  p.state.settings=true
  await p.render()
  await interact(()=>{void p.choice().select(false)})
  assert.equal(p.choice().enabled,false)
  await interact(previous.release)
  assert.equal(p.choice().state,'manual')
  assert.equal(p.storage.get(key+'A'),'manual')
  await p.end()
})

test('the caller may continue its first send only after the write succeeds on the same visit',async()=>{
  for(const interruption of ['none','account','blur','write']) {
    const p=phone()
    p.state.settings=false
    await p.render()
    const before=p.choice()
    const delayed=gate()
    p.state.write=delayed.promise
    let saved!:Promise<boolean>
    await interact(()=>{saved=before.select(true)})
    assert.equal(before.enabled,false)
    assert.equal(await before.select(true),false)
    if(interruption==='account') p.state.owner='B'
    if(interruption==='blur') p.state.focused=false
    if(interruption==='write') p.state.failWrite=true
    await p.render()
    await interact(delayed.release)
    assert.equal(await saved,interruption==='none')
    assert.equal(before.enabled,interruption==='none')
    assert.equal(p.choice().enabled,interruption==='none')
    assert.deepEqual(p.writes,[key+'A'])
    await p.end()
  }
})

test('a locked vault and a failed withdrawal stay closed, and a retry may persist only the map choice',async()=>{
  const p=phone()
  p.storage.set(key+'A','assist')
  p.state.failRead=true
  await p.render()
  assert.equal(p.choice().enabled,false)
  p.state.failRead=false
  await interact(p.choice().retry)
  assert.ok(p.choice().enabled)
  p.state.failWrite=true
  await p.click('open-map-permission')
  await p.click('map-assist-disable')
  assert.equal(p.choice().failed,'manual')
  assert.equal(p.choice().enabled,false)
  p.state.focused=false
  await p.render()
  p.state.focused=true
  await p.render()
  assert.equal(p.choice().enabled,false)
  p.state.failWrite=false
  await p.click('open-map-permission')
  await p.click('map-assist-disable')
  assert.equal(p.storage.get(key+'A'),'manual')
  p.state.failWrite=true
  await p.click('open-map-permission')
  await p.click('map-assist-enable')
  assert.equal(p.choice().enabled,false)
  assert.equal(p.storage.get(key+'A'),'manual')
  await p.end()
})

test('a work profile never requests, reads or modifies the task map permission',async()=>{
  const p=phone()
  p.storage.set(key+'A','assist')
  p.state.settings=false
  p.state.work=true
  await p.render()
  assert.equal(p.choice().state,'manual')
  assert.equal(await p.choice().select(true),false)
  assert.equal(p.reads.length+p.writes.length,0)
  await p.end()
})
