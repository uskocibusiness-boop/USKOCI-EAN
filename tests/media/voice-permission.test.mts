import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement } from 'react'
import ts from 'typescript'
import { waitForForeground } from '../../src/dictation/foreground.ts'

// Use the real recorder component and foreground fence, with controlled OS
// answers. No device, audio file, settings window or network call is involved.
const require = createRequire(import.meta.url)
const {createRoot} = require('react-dom/client')
const code = ts.transpileModule(readFileSync(new URL('../../src/media/controls.tsx',import.meta.url),'utf8'),{
  fileName:'controls.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
}).outputText
const empty = () => null
type Permission = {granted:boolean;canAskAgain:boolean}
const denied = {granted:false,canAskAgain:true}
const blocked = {granted:false,canAskAgain:false}
const granted = {granted:true,canAskAgain:true}
type Handler = (value:string) => void

for (const os of ['android','ios']) test(os+' voice notes only ask when possible and never record on return from settings',async()=>{
  const doc = {nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root = createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty,removeEventListener:empty})
  const events = new Map<string,Set<Handler>>()
  const app = {currentState:'active',addEventListener:(name:string,listener:Handler)=>{
    const listeners = events.get(name) ?? new Set<Handler>()
    listeners.add(listener)
    events.set(name,listeners)
    return {remove:()=>listeners.delete(listener)}
  }}
  function state(next:string) {
    app.currentState=next
    events.get('change')?.forEach(fn=>fn(next))
  }
  const buttons = new Map<string,()=>void>()
  function Button(p:{testID:string; onPress:()=>void}) {
    React.useLayoutEffect(()=>{
      buttons.set(p.testID,p.onPress)
      return ()=>{buttons.delete(p.testID)}
    })
    return null
  }
  const press = (id:string) => act(async()=>{
    const action = buttons.get('voice-'+id)
    assert.ok(action,id)
    action()
  })
  const View = (p:{children?:React.ReactNode})=>p.children ?? null
  let permission:Permission=denied,answer:Permission=denied
  let get = async()=>permission
  let hold:Promise<Permission>|undefined
  let reads=0,requests=0,settings=0,starts=0,stops=0,uploads=0
  let auth!:Handler
  const recorder = {
    uri:'fixture',prepareToRecordAsync:async()=>{},record:()=>{starts++},
    stop:async()=>{stops++},getStatus:()=>({isRecording:true,durationMillis:1}),
  }
  const modules:Record<string,unknown> = {
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{AppState:app,Platform:{OS:os},Linking:{openSettings:async()=>{settings++}},
      StyleSheet:{create:(styles:unknown)=>styles},View,ActivityIndicator:empty},
    'expo-router':{useFocusEffect:(fn:React.EffectCallback)=>React.useEffect(fn,[fn])},
    'expo-crypto':{randomUUID:()=> 'fixture'},
    'expo-audio':{RecordingPresets:{HIGH_QUALITY:{}},useAudioRecorder:()=>recorder,setAudioModeAsync:async()=>{},
      getRecordingPermissionsAsync:async()=>{reads++;return get()},
      requestRecordingPermissionsAsync:async()=>{
        requests++
        if (hold) return hold
        if(os==='ios' && answer.granted) state('inactive')
        permission=answer
        return answer
      }},
    '@/data/client':{backend:()=>({auth:{onAuthStateChange:(cb:Handler)=>{
      auth=cb
      return {data:{subscription:{unsubscribe:empty}}}
    }}})},
    '@/dictation/foreground':{waitForForeground},'@/i18n':{useT:()=>String},
    '@/ui/controls':{IconButton:Button,Button,LinkButton:Button,Notice:empty,T:empty},'@/ui/page':{Sheet:View},
    '@/ui/icons':{},'@/ui/theme':{color:{}},'../../supabase/functions/media/format':{},
    './client':{mediaSession:async()=>({}),clearLocal:empty,uploadVoice:async()=>{uploads++}},
  }
  const exports = {} as typeof import('../../src/media/controls.tsx')
  new Function('exports','require',code)(exports,(name:string)=>modules[name])
  try {
    await act(async()=>root.render(createElement(exports.VoiceRecorder,{onReady:()=>assert.fail('unexpected upload')})))
    assert.deepEqual([reads,requests,settings,starts],[0,0,0,0])
    await press('record')
    assert.equal(buttons.has('voice-settings'),false,'temporary refusal does not open a settings prompt')
    answer=blocked
    await press('record')
    assert.deepEqual([requests,settings,starts],[2,0,0])
    await press('dismiss')
    assert.equal(buttons.has('voice-settings'),false)
    await press('record')
    assert.deepEqual([requests,settings,starts],[2,0,0],'permanent refusal never repeats the OS prompt')
    await press('settings')
    assert.equal(buttons.has('voice-settings'),false)
    await act(async()=>{state('background');permission=granted;state('active')})
    assert.deepEqual([reads,requests,settings,starts],[3,2,1,0])
    await press('record')
    assert.deepEqual([reads,requests,starts],[4,2,1],'a new press rechecks without asking again')
    await press('cancel')
    assert.deepEqual([stops,uploads],[1,0])

    await act(async()=>{state('background');permission=blocked;state('active')})
    await press('record')
    assert.equal(buttons.has('voice-settings'),true,'a later system revocation is respected')
    await press('dismiss')
    permission=denied
    answer=granted
    await press('record')
    if (os==='ios') {
      assert.equal(starts,1,'the iOS permission dialog has not closed')
      await act(async()=>state('active'))
    }
    assert.deepEqual([requests,starts],[3,2])
    await press('cancel')

    for (const interrupt of [()=>{state('background');state('active')},()=>auth('SIGNED_OUT')]) {
      let release!:(value:Permission)=>void
      get=()=>new Promise(resolve=>{release=resolve})
      await press('record')
      await act(async()=>{interrupt();release(denied)})
      assert.deepEqual([requests,settings,starts,stops,uploads],[3,1,2,2,0])
      assert.ok(buttons.has('voice-record'))
    }
    get=async()=>denied
    for (const late of [granted,blocked]) {
      let release!:(value:Permission)=>void
      hold=new Promise(resolve=>{release=resolve})
      await press('record')
      assert.ok(!buttons.has('voice-record'))
      await act(async()=>{
        if (os==='ios') { state('inactive');state('background') }
        else auth('SIGNED_OUT')
        release(late)
      })
      await act(async()=>state('active'))
      assert.ok(buttons.has('voice-record'))
      assert.equal(buttons.has('voice-settings'),false,'an interrupted dialog cannot show an offer later')
      assert.deepEqual([settings,starts,uploads],[1,2,0])
    }
  } finally {
    await act(async()=>root.unmount())
    for (const key of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,key)
  }
})
