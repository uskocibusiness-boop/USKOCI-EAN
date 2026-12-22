import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import React, { act, createElement as h } from 'react'
import { QueryClient } from '@tanstack/react-query'
import ts from 'typescript'
import * as choices from '../../src/privacy/ai-state.ts'
import * as model from '../../src/questions/model.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const interact=(handle:()=>void)=>act(()=>Promise.resolve(handle()))
const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
doc.defaultView={document:doc,HTMLIFrameElement:class{}}
Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
const code=(file:string)=>ts.transpileModule(readFileSync(new URL('../../src/'+file+'.tsx',import.meta.url),'utf8'),{
  fileName:file+'.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
}).outputText
const ui=code('privacy/ai'),editor=code('questions/editor'),privacy=code('account/privacy')
type Control={ testID?:string; label?:string; children?:React.ReactNode; footer?:React.ReactNode; visible?:boolean
  onPress?():void; onChangeText?(value:string):void; onClose?():void }

// Mount the actual editor and privacy settings with local substitutes for
// native widgets, storage and the one outgoing RPC. No external transport.
async function phone(answer=false) {
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const nodes=new Map<string,Control>(),storage=new Map<string,string>()
  const calls:model.Submission[]=[]
  const closed:boolean[]=[]
  const cache=new QueryClient({defaultOptions:{queries:{gcTime:Infinity}}})
  const listeners=new Set<(name:string)=>void>()
  const app={currentState:'active',addEventListener:(_:string,fn:(name:string)=>void)=>{
    listeners.add(fn)
    return {remove:()=>listeners.delete(fn)}
  }}
  const state={owner:'A',lost:false,delay:undefined as Promise<void>|undefined,fail:false,show:true}
  function widget(props:Control) {
    React.useLayoutEffect(()=>{
      const id=props.testID
      if (!id || props.visible===false) return
      nodes.set(id,props)
      return ()=>{nodes.delete(id)}
    })
    return null
  }
  const group=(p:Control)=>p.children
  function Sheet(p:Control) {
    widget(p)
    return p.visible===false ? null : h(React.Fragment,null,p.children,p.footer)
  }
  const id='88888888-8888-4888-8888-888888888888'
  let count=0
  const deps:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{AppState:app,Keyboard:{dismiss:noop},View:group,StyleSheet:{create:(style:unknown)=>style}},
    'expo-router':{useIsFocused:()=>true},'expo-crypto':{randomUUID:()=>String(++count)},'expo-constants':{},
    '@tanstack/react-query':{useQueryClient:()=>cache},
    '@/auth/account':{useAccount:()=>({account:{userId:state.owner,profile:{market:'RS'},markets:[]}})},
    '@/updates/play-notice':{PlayNotice:noop},
    '@/auth/consent':{Document:noop},'@/auth/document-preview':{previewMarket:noop},
    '@/data/client':{vault:{
      getItem:(key:string)=>Promise.resolve(storage.get(key)??null),
      setItem:async(key:string,value:string)=>{await state.delay;if(state.fail) throw Error('locked');storage.set(key,value)},
      removeItem:(key:string)=>Promise.resolve(storage.delete(key)),
    }},
    '@/data/edge':{invoke:(name:string,body:model.Submission)=>{
      assert.equal(name,'questions')
      calls.push(body)
      return state.lost ? Promise.reject(Error('uncertain')) : Promise.resolve({id})
    }},
    '@/data/rpc':{Failure:class extends Error {}},'@/jobs/problem':{issue:noop},'@/data/errors':{},
    '@/data/requests':{useRead:()=>({data:[]})},'@/i18n':{useLocale:()=>({t:String,language:'sr-Latn'}),useT:()=>String},
    '@/ui/controls':{T:widget,Notice:noop,Field:widget,Button:widget,LinkButton:widget,Touch:widget,Row:widget},
    '@/ui/page':{Sheet,Screen:group,Rule:noop},'@/ui/theme':{color:{}},'@/ui/icons':{},'@/ui/art':{},'@/ui/loading':{},
    '@/places':{},'@/region':{},'./shared.tsx':{Group:group,Section:group},'./model':model,'./ai-state.ts':choices,
  }
  function load(source:string) {
    const target:Record<string,React.ComponentType<Record<string,unknown>>>={}
    new Function('exports','require',source)(target,(name:string)=>{assert.ok(name in deps,name);return deps[name]})
    return target
  }
  deps['@/privacy/ai']=load(ui)
  deps['@/interview/map-choice']=load(code('interview/map-choice'))
  const {QuestionEditor}=load(editor)
  const {PrivacyScreen}=load(privacy)
  const job={id:'task',version:1,state:'OPEN',free:1,mine:answer}
  const question=answer ? {id,taskId:job.id,mine:false,canAnswer:true,text:'Ima li lifta?',answer:null} : undefined
  const render=()=>interact(()=>root.render(h(React.Fragment,null,h(PrivacyScreen,{}),
    h(QuestionEditor,{key:state.owner,job,question,version:job.version,visible:state.show,close:(ok?:boolean)=>closed.push(!!ok)}))))
  const node=(name:string)=>{const entry=nodes.get(name);assert.ok(entry,name);return entry}
  const click=(name:string)=>interact(()=>node(name).onPress?.())
  await render()
  const type=()=>interact(()=>node('public-text').onChangeText!(answer?'Da, ima.':'Ima li lifta?'))
  await type()
  return {state,calls,storage,nodes,closed,render,node,click,type,
    publish:()=>node('publish-public'),end:()=>interact(()=>root.unmount()),
    background:()=>interact(()=>{
      for(const value of ['background','active']) {
        app.currentState=value
        listeners.forEach(notify=>notify(value))
      }
    })}
}

test('question and answer disclose inline once, cancellation sends nothing, retries retain exactly the same packet',async()=>{
  for (const answer of [false,true]) {
    const f=await phone(answer)
    assert.equal(f.publish().label,'Dozvolite proveru i objavite')
    assert.ok(!f.nodes.has('ai-permission'))
    await interact(()=>f.node('public-editor').onClose!())
    assert.deepEqual(f.closed,[false])
    assert.equal(f.calls.length+f.storage.size,0)
    f.state.lost=true
    await interact(()=>{const send=f.publish().onPress!;send();send()})
    assert.equal(f.calls.length,1)
    assert.equal(f.publish().label,'Ponovite isti zahtev')
    assert.equal([...f.storage.values()][0],'["questions"]')
    const stale=f.publish().onPress!
    await f.click('open-ai-permissions')
    await f.click('ai-revoke-questions')
    assert.equal(f.storage.size,0)
    await interact(()=>stale())
    assert.equal(f.calls.length,1)
    assert.equal(f.publish().label,'Dozvolite proveru i ponovite zahtev')
    f.state.lost=false
    await f.click('publish-public')
    assert.equal(f.calls.length,2)
    assert.deepEqual(f.calls[0],f.calls[1])
    assert.deepEqual(f.closed,[false,true])
    await f.end()
  }
})

test('a failed choice, interrupted visit or account switch never submits a late public message',async()=>{
  for (const interruption of ['failure','background','switch','leave']) {
    const f=await phone()
    let done!:()=>void
    f.state.delay=new Promise(resolve=>{done=resolve})
    await f.click('publish-public')
    if (interruption==='failure') f.state.fail=true
    if (interruption==='background') await f.background()
    if (interruption==='switch') {f.state.owner='B';await f.render()}
    if (interruption==='leave') {f.state.show=false;await f.render()}
    await interact(done)
    assert.equal(f.calls.length,0)
    assert.equal(f.storage.size,0)
    await f.end()
  }
})
