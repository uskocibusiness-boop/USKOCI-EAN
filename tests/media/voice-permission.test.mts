import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement } from 'react'
import ts from 'typescript'
import { waitForForeground } from '../../src/dictation/foreground.ts'
import { levelFromDB } from '../../src/dictation/level.ts'

// Use the real recorder component and foreground fence, with controlled OS
// answers. No device, audio file, settings window or network call is involved.
const require = createRequire(import.meta.url)
const {createRoot} = require('react-dom/client')
const code = (fileName:string) => ts.transpileModule(readFileSync(new URL('../../src/'+fileName,import.meta.url),'utf8'),{
  fileName,compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
}).outputText
const empty = () => null
type Permission = {granted:boolean;canAskAgain:boolean}
const denied = {granted:false,canAskAgain:true}
const blocked = {granted:false,canAskAgain:false}
const granted = {granted:true,canAskAgain:true}
type Handler = (value:string) => void

for (const os of ['android','ios']) test(os+' voice notes ask on tap, meter, stop to review, and discard interrupted recordings',async t=>{
  t.mock.timers.enable({apis:['setInterval','Date'],now:1_000_000})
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
  let path='',duration=1,metering:number|undefined=-160,recording=true,reduced=false
  let event!:(s:{isFinished:boolean;hasError:boolean;url?:string})=>void
  let upload=async()=>'fixture'
  const discarded:string[]=[],ready:[string,number][]=[],labels=new Map<string,string>()
  const recorder = {
    uri:'fixture',prepareToRecordAsync:async(s:{isMeteringEnabled?:boolean})=>{assert.equal(s.isMeteringEnabled,true)},
    record:()=>{starts++},stop:async()=>{stops++},
    getStatus:()=>({isRecording:recording,durationMillis:duration,metering}),
  }
  const modules:Record<string,unknown> = {
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{AppState:app,Platform:{OS:os},Linking:{openSettings:async()=>{settings++}},
      StyleSheet:{create:(styles:unknown)=>styles},View,ActivityIndicator:empty},
    'expo-router':{useFocusEffect:(fn:React.EffectCallback)=>React.useEffect(fn,[fn])},
    'expo-crypto':{randomUUID:()=> 'fixture'},
    'react-native-reanimated':{useReducedMotion:()=>reduced},
    'react-native-svg':{__esModule:true,default:View,Path:({d}:{d:string})=>{path=d;return null}},
    'expo-audio':{RecordingPresets:{HIGH_QUALITY:{}},useAudioRecorder:(_:unknown,cb:typeof event)=>{event=cb;return recorder},setAudioModeAsync:async()=>{},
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
    '@/dictation/foreground':{waitForForeground},'@/dictation/level':{levelFromDB},'@/i18n':{useT:()=>String},
    '@/ui/controls':{IconButton:Button,Button,LinkButton:Button,Touch:Button,Notice:empty,
      T:({testID,children}:{testID?:string;children:string})=>{if(testID)labels.set(testID,children);return null}},
    '@/ui/page':{Sheet:View,useBack:empty},
    '@/ui/icons':{},'@/ui/theme':{color:{}},'../../supabase/functions/media/format':{},
    './client':{mediaSession:async()=>({}),clearLocal:empty,uploadVoice:async()=>{
      uploads++
      return {id:await upload(),durationMs:duration===2150?1994:duration}
    },
      discardMedia:async(id:string)=>{discarded.push(id)}},
  }
  const exports = {} as typeof import('../../src/media/controls.tsx')
  modules['@/ui/recording']={}
  new Function('exports','require',code('ui/recording.tsx'))(modules['@/ui/recording'],(name:string)=>modules[name])
  new Function('exports','require',code('media/controls.tsx'))(exports,(name:string)=>modules[name])
  try {
    await act(async()=>root.render(createElement(exports.VoiceRecorder,{onReady:(id,duration)=>ready.push([id,duration])})))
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
    const staleStop=buttons.get('voice-stop')!,staleCancel=buttons.get('voice-cancel')!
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
    await act(async()=>{staleStop();staleCancel()})
    assert.equal(stops,1,'a previous recording cannot stop or cancel a new one')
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
        else state('background')
        release(late)
      })
      await act(async()=>state('active'))
      assert.ok(buttons.has('voice-record'))
      assert.equal(buttons.has('voice-settings'),false,'an interrupted dialog cannot show an offer later')
      assert.deepEqual([settings,starts,uploads],[1,2,0])
    }
    if (os==='android') {
      // The native permission activity may pause the app, then return
      // it to the foreground before resolving the permission promise.
      for (const answer of [denied,blocked,granted]) {
        let reply!:(value:Permission)=>void
        hold=new Promise(resolve=>{reply=resolve})
        await press('record')
        await act(async()=>{state('background');state('active');reply(answer)})
        assert.equal(buttons.has('voice-dismiss'),!answer.granted,'show the refusal in this room')
        assert.equal(buttons.has('voice-settings'),!answer.canAskAgain)
        assert.equal(buttons.has('voice-begin'),answer.granted)
        assert.deepEqual([starts,uploads],[2,0],'a real pause must never start the microphone by itself')
        if (!answer.granted) await press('dismiss')
        else {
          await press('cancel')
          assert.ok(buttons.has('voice-record'))
          assert.equal(buttons.has('voice-begin'),false)
        }
      }
      let reply!:(value:Permission)=>void
      hold=new Promise(resolve=>{reply=resolve})
      await press('record')
      await act(async()=>{state('background');auth('SIGNED_OUT');state('active');reply(granted)})
      assert.deepEqual([buttons.has('voice-begin'),buttons.has('voice-record'),starts],[false,true,2])
      hold=new Promise(resolve=>{reply=resolve})
      await press('record')
      await act(async()=>{state('background');state('active');reply(granted)})
      assert.ok(buttons.has('voice-begin'))
      await act(async()=>{state('background');state('active')})
      assert.deepEqual([buttons.has('voice-begin'),buttons.has('voice-record'),starts],[false,true,2])
      hold=new Promise(resolve=>{reply=resolve})
      await press('record')
      await act(async()=>{state('background');state('active');reply(granted)})
      get=async()=>granted
      await press('begin')
      assert.deepEqual([starts,uploads],[3,0])
      await press('cancel')
    }
    get=async()=>granted
    hold=undefined
    for (const [ms,db] of [[0,-14],[900,-160]] as const) {
      duration=ms
      metering=db
      await press('record')
      await press('stop')
      assert.equal(uploads,0,'digital silence and zero duration never upload')
      await press('dismiss')
    }
    duration=510
    metering=-10
    await press('record')
    const quiet=path
    duration=2150
    await act(async()=>t.mock.timers.tick(100))
    assert.equal(labels.get('voice-time'),'0:02 / 2:00')
    assert.notEqual(path,quiet)
    assert.deepEqual(ready,[])
    await press('stop')
    assert.deepEqual(ready,[['fixture',1994]],'preview follows encoded duration even across a second boundary')

    for (const interrupt of [()=>state('background'),()=>auth('SIGNED_OUT'),()=>{
      recording=false
      t.mock.timers.tick(650)
    },()=>event({isFinished:true,hasError:true})]) {
      await press('record')
      await act(async()=>{interrupt()})
      assert.equal(uploads,1,'an interrupted recording never uploads')
      assert.ok(buttons.has('voice-record'))
      recording=true
      await act(async()=>state('active'))
      if (buttons.has('voice-dismiss')) await press('dismiss')
    }
    await press('record')
    recording=false
    await press('stop')
    assert.equal(uploads,1,'a pause between two samples prevents upload')
    recording=true
    await press('dismiss')

    let complete!:(value:string)=>void
    upload=()=>new Promise(resolve=>{complete=resolve})
    for(const interrupt of [async()=>press('cancel'),async()=>act(async()=>state('background')),
      async()=>act(async()=>event({isFinished:true,hasError:true}))]) {
      await press('record')
      await press('stop')
      assert.equal(labels.get('voice-waiting'),'Pripremamo snimak…')
      await interrupt()
      await act(async()=>{complete('late')})
      await act(async()=>state('active'))
      assert.equal(ready.length,1)
      if (buttons.has('voice-dismiss')) await press('dismiss')
    }
    assert.deepEqual(discarded,['late','late','late'])

    reduced=true
    upload=async()=>'quiet'
    duration=420
    metering=-100
    await press('record')
    const still=path
    metering=-4
    await act(async()=>t.mock.timers.tick(120))
    assert.equal(path,still,'reduced motion keeps a steady waveform')
    await press('stop')
    assert.deepEqual(ready.at(-1),['quiet',420])
    metering=undefined
    duration=119750
    upload=async()=>'automatic'
    await press('record')
    await act(async()=>{
      t.mock.timers.setTime(Date.now()+119750)
      event({isFinished:true,hasError:false})
    })
    assert.deepEqual(ready.at(-1),['automatic',119750],'without a meter, a timed recording can still be reviewed')

    // The preview and the bubble share a player. Changing elapsed time
    // must not start a download, and leaving the room stops playback.
    const status={currentTime:0,duration:4,playing:false,didJustFinish:false}
    const player={get currentTime(){return status.currentTime},play:()=>{status.playing=true},
      pause:()=>{status.playing=false},replace:empty,seekTo:async(s:number)=>{status.currentTime=s}}
    let opened=0
    Object.assign(modules['expo-audio'] as object,{useAudioPlayer:()=>player,useAudioPlayerStatus:()=>status})
    Object.assign(modules['./client'] as object,{loadPrivateFile:async()=>{opened++;return 'fixture'}})
    let progress!:{now:number;text:string}
    Object.assign(modules['react-native'] as object,{
      View:(p:{testID?:string;accessibilityValue:typeof progress;children?:React.ReactNode})=>{
        if (p.testID==='voice-position') progress=p.accessibilityValue
        return p.children ?? null
      },
    })
    const refresh=async(ms=4000)=>act(async()=>root.render(createElement(exports.VoicePlayer,{mediaId:'fixture',durationMs:ms})))
    await refresh(350)
    assert.equal(progress.text,'0:00 / 0:01')
    await refresh()
    assert.deepEqual([progress.now,opened],[0,0])
    await press('play')
    status.currentTime=.349
    await refresh(350)
    assert.deepEqual([progress.now,progress.text,opened],[99,'0:00 / 0:01',1])
    status.currentTime=.35
    await refresh(350)
    assert.deepEqual([progress.now,progress.text,opened],[100,'0:01 / 0:01',1])
    status.currentTime=1.001
    await refresh(1001)
    assert.equal(progress.now,100)
    await refresh(2002)
    assert.equal(progress.now,50)
    status.currentTime=1
    await refresh()
    assert.deepEqual([progress.now,progress.text,opened],[25,'0:01 / 0:04',1])
    await press('play')
    await refresh()
    assert.deepEqual([progress.now,status.playing],[25,false])
    await press('play')
    status.currentTime=4.1
    await refresh()
    assert.deepEqual([progress.now,progress.text,opened],[100,'0:04 / 0:04',2])
    await act(async()=>state('background'))
    await refresh()
    assert.deepEqual([progress.now,status.playing,opened],[0,false,2])
  } finally {
    await act(async()=>root.unmount())
    for (const key of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,key)
  }
})
