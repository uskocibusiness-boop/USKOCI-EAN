// Exercise the actual private composer with an in-memory recording token.
// No microphone, account, file or backend is used.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import { replyPayload } from '../../src/messages/reply.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const empty=()=>null

test('private recording stays reviewable, removable and local to the draft until a separate confirmation',async()=>{
  const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty,removeEventListener:empty})
  const controls=new Map<string,{label?:string;onPress():void}>()
  const calls:unknown[][]=[],discarded:string[]=[],sent:number[]=[]
  let recorder!:{onBusy(active:boolean):void;onReady(id:string,duration:number):void}
  let player:{mediaId:string;durationMs:number}|undefined
  function Button(p:{testID:string;label:string;onPress():void}) {
    React.useLayoutEffect(()=>{
      controls.set(p.testID,p)
      return ()=>{controls.delete(p.testID)}
    })
    return null
  }
  function Player(p:NonNullable<typeof player>) {
    React.useLayoutEffect(()=>{player=p;return ()=>{player=undefined}})
    return null
  }
  const View=({children}:{children?:React.ReactNode})=>children??null
  const command={pending:false,clear:empty,run:async(name:string,payload:unknown)=>{
    calls.push([name,payload])
    return {id:'fixture',position:3}
  }}
  const parts:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{Platform:{OS:'android'},Keyboard:{dismiss:empty},View,TextInput:empty,
      StyleSheet:{create:(s:unknown)=>s},AppState:{currentState:'active',addEventListener:()=>({remove:empty})}},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({bottom:0})},
    '@tanstack/react-query':{useQueryClient:()=>({invalidateQueries:empty})},
    '@/account/shared':{useVisit:()=>()=>()=>true},'@/auth/account':{useAccount:()=>({account:{userId:'fixture'}})},
    '@/i18n':{useLocale:()=>({t:String,language:'sr-Latn'})},'@/data/requests':{useCommand:()=>command},
    '@/data/rpc':{Failure:Error},'@/jobs/problem':{issue:empty},
    '@/ui/controls':{Button,IconButton:Button,Notice:empty},'@/ui/theme':{color:{},type:{}},
    '@/media':{PhotoButton:empty,VoiceRecorder:(p:typeof recorder)=>{recorder=p;return null},VoicePlayer:Player,
      discardMedia:async(id:string)=>{discarded.push(id)}},
    './reply':{replyPayload},
  }
  const source=readFileSync(new URL('../../src/messages/composer.tsx',import.meta.url),'utf8')
  const compiled=ts.transpileModule(source,{fileName:'composer.tsx',compilerOptions:{
    module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022}}).outputText
  const subject={} as typeof import('../../src/messages/composer.tsx')
  new Function('exports','require',compiled)(subject,(id:string)=>parts[id]??{})
  const render=(paused=false)=>act(async()=>root.render(h(subject.Composer,{paused,id:'thread',partner:null,
    input:{current:null},sent:n=>sent.push(n),clearReply:empty,ready:()=>{}})))
  const stage=async(id:string,duration:number)=>{
    await act(async()=>recorder.onBusy(true))
    assert.ok(!controls.has('message-send'))
    await act(async()=>{recorder.onReady(id,duration);recorder.onBusy(false)})
  }
  try {
    await render()
    for (const [id,ms] of [['',100],['silent',0],['invalid',NaN]] as const) {
      await stage(id,ms)
      assert.ok(!controls.has('message-send'))
    }
    await stage('first',850)
    assert.deepEqual(player,{mediaId:'first',durationMs:850})
    assert.equal(controls.get('message-send')?.label,'Pošaljite glasovnu poruku')
    await act(async()=>controls.get('remove-attachment')!.onPress())
    assert.deepEqual(discarded,['first'])
    assert.equal(player,undefined)
    await stage('second',3210)
    await render(true)
    assert.ok(!controls.has('message-send'))
    await render()
    assert.deepEqual(player,{mediaId:'second',durationMs:3210})
    assert.deepEqual(calls,[])
    await act(async()=>{
      const confirm=controls.get('message-send')!
      confirm.onPress()
      confirm.onPress()
    })
    assert.deepEqual(calls,[['messages.send',{id:'thread',kind:'MESSAGE_VOICE',mediaId:'second'}]])
    assert.deepEqual(sent,[3])
    assert.equal(player,undefined)
    assert.ok(!controls.has('message-send'))
  } finally {
    await act(async()=>root.unmount())
    for (const key of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,key)
  }
})
