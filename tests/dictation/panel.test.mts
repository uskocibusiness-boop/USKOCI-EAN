// The real React component and Expo capture adapter run against synthetic
// native events. No permission dialog, server, actual microphone or account.
import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import ts from 'typescript'
import {createRequire} from 'node:module'
import React, {act,createElement as h} from 'react'

const require = createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const no=()=>null, clean=()=>({remove:no})
type Control = {testID?:string; label?:string; children?:React.ReactNode}
const controls=new Map()
function capture(p:Control){
 React.useLayoutEffect(()=>{const key=p.testID??p.label??(typeof p.children==='string'?p.children:undefined);if(key){controls.set(key,p);return ()=>{controls.delete(key)}}})
}
function View(p:Control){capture(p);return p.children??null}
function T(p:Control){capture(p);return null}
const code=(path:string)=>ts.transpileModule(fs.readFileSync(new URL('../../src/dictation/'+path,import.meta.url),'utf-8'),{
  fileName:path,compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022}
}).outputText
const panel=code('index.tsx'),microphone=code('capture.ts')

type Root = {render(element: React.ReactNode):void; unmount():void}
const firstAnswers=['existing','blocked','retry','granted','stale'] as const
async function exercise(root:Root,tick:(ms:number)=>void,os:string,target='staging',work=false,first?:typeof firstAnswers[number]){
 let authorize!:()=>void,settings=0,checks=0
 let grants=0,allowed=false,sessionReads=0,nativeSpeech=0,streams=0,uuid=0
 let stream!:Stream,socket!:Socket,authChange!:(event:string,user:null)=>void
 let modal=false,delay=false,wake!:()=>void,granted=false
 let delayedReset=false,reset!:()=>void
 type Listener=(value:string)=>void
 const callbacks=new Map<string,Set<Listener>>(),received:string[]=[],busy:boolean[]=[],calls:string[]=[]
 const levels:number[]=[];const intentions:boolean[]=[]
 let reduced=false
 let reader=(value:boolean)=>{void value}
 const state={currentState:'active',addEventListener:(name:string,callback:(value:string)=>void)=>{
  const listeners=callbacks.get(name)??new Set<Listener>()
  callbacks.set(name,listeners)
  listeners.add(callback)
  return {remove:()=>listeners.delete(callback)}
 }}
 function status(value:string){state.currentState=value;callbacks.get('change')?.forEach(cb=>cb(value))}
 class Stream{
  isStreaming=false
  released=false
  listeners:Record<string,(data:unknown)=>void>={}
  constructor(options:{encoding:string}){assert.equal(options.encoding,'int16');stream=this;streams++}
  addListener(key:string,fn:(data:unknown)=>void){this.listeners[key]=fn;return {remove:()=>delete this.listeners[key]}}
  async start(){if(delay)await new Promise<void>(resolve=>{wake=resolve});this.isStreaming=true}
  stop(){this.isStreaming=false}
  release(){this.released=true}
  buffer(){
   const rate=os==='ios'?44100:48000
   const data=new Int16Array(rate/5).fill(1200).buffer
   this.listeners.audioStreamBuffer?.({channels:1,sampleRate:rate,data})
   assert.equal(new Int16Array(data)[0],0)
  }
 }
 class Socket{
  readyState=1
  sent:(string|ArrayBuffer)[]=[]
  onmessage?:((event:{data:string})=>void)
  constructor(url:string,protocols:string[],options:{headers:Record<string,string>}){
   assert.equal(url,'wss://fixture.supabase.co/functions/v1/dictation')
   assert.deepEqual(protocols,[])
   assert.equal(options.headers['x-dictation-language'],'sr-Latn')
   assert.equal(options.headers.Authorization,'Bearer fixture')
   assert.equal(options.headers.apikey,'fixture')
   socket=this;calls.push(options.headers['x-dictation-request'])
  }
  send(frame:string|ArrayBuffer){this.sent.push(typeof frame==='string'?frame:frame.slice(0))}
  event(kind:string,text?:string){this.onmessage?.({data:JSON.stringify({kind,text})})}
  close(){this.readyState=3}
 }
 const mods:Record<string,unknown>={
  react:React,'react/jsx-runtime':require('react/jsx-runtime'),
  'react-native':{Linking:{openSettings:async()=>{settings++}},Platform:{OS:os,Version:target==='local'?34:26},AppState:state,View,ScrollView:View,ActivityIndicator:no,Keyboard:{dismiss:no},
    useWindowDimensions:()=>({height:720,width:360}),StyleSheet:{create:(s:unknown)=>s},AccessibilityInfo:{isScreenReaderEnabled:async()=>false,addEventListener:(_:string,cb:typeof reader)=>{reader=cb;return clean()}}},
  'react-native-reanimated':{__esModule:true,default:{View},withSequence:(a:number)=>a,withTiming:(a:number)=>a,withDelay:no,useAnimatedStyle:(fn:()=>unknown)=>fn(),useReducedMotion:()=>reduced,
   useSharedValue:(a:number)=>React.useMemo(()=>({get:()=>a,set:(value:number)=>{levels.push(value)}}),[])},
  'expo':{requireOptionalNativeModule:()=>{nativeSpeech++;return null}},
  'expo-audio':{AudioModule:{AudioStream:Stream},setAudioModeAsync:async({allowsRecording}:{allowsRecording:boolean})=>{
    if(delayedReset && !allowsRecording)await new Promise<void>(resolve=>{reset=resolve})
  },
    getRecordingPermissionsAsync:async()=>{checks++;return {granted,canAskAgain:first!=='existing'}},
    requestRecordingPermissionsAsync:async()=>{
      grants++
      if(first)status(os==='ios'?'inactive':'background')
      if(first==='stale')await new Promise<void>(resolve=>{wake=resolve})
      if(modal)status('inactive')
      granted=allowed
      return {granted,canAskAgain:first==='retry'}
    }},
  'expo-crypto':{randomUUID:()=>String(++uuid)},'expo-router':{useFocusEffect:(cb:React.EffectCallback)=>React.useEffect(cb,[cb])},
  '@/ui/icons':new Proxy({},{get:()=>no}),'@/ui/theme':{color:{}},'@/ui/page':{useBack:no},
  'react-native-svg':{__esModule:true,default:View,Path:View},
  '@/ui/controls':{Button:T,LinkButton:T,IconButton:T,Touch:View,T},'@/ui/assistant':{Assistant:no},
  '@/auth/account':{useAccount:()=>({account:{userId:'fixture'}})},'@/i18n':{useT:()=>String,useLocale:()=>({language:'sr-Latn',t:(s:string)=>s})},
  '@/data/client':{build:{target,url:'https://fixture.supabase.co',publishableKey:'fixture'},backend:()=>({auth:{
   onAuthStateChange:(cb:typeof authChange)=>{authChange=cb;return {data:{subscription:{unsubscribe:no}}}},
   getSession:async()=>{sessionReads++;return {data:{session:{user:{id:'fixture'},access_token:'fixture'}}}}
  }})},
 }
 const load=(source:string)=>{
  const result={}
  new Function('exports','require','WebSocket',source)(result,(id:string)=>mods[id]??require('../../src/dictation/'+id+'.ts'),Socket)
  return result
 }
 mods['@/ui/revealed-text']=load(code('../ui/revealed-text.ts'))
 mods['@/ui/recording']=load(code('../ui/recording.tsx'))
 mods['./capture']=load(microphone)
 const {Dictation}=load(panel) as typeof import('../../src/dictation/index.tsx')
 let voiceAllowed=false,requests=0,keyboards=0
 const turn={}
 const render=(key:string,turnKey=turn,canSend=true)=>act(async()=>root.render(h(Dictation,{work,turnKey,canSend,onKeyboard:()=>{keyboards++},conversationKey:key,voiceAllowed:()=>voiceAllowed,
   requestVoice:cb=>{requests++;authorize=cb},onText:(text,send)=>{intentions.push(send);received.push(text)},onBusy:v=>busy.push(v)})))
 const get=(id:string)=>{const p=controls.get('dictation-'+id);assert.ok(p,id+' missing '+[...controls.keys()]);return p}
 let at=0
 const point=(timestamp:number,down=false,y=320)=>({nativeEvent:{identifier:7,timestamp,pageX:150,pageY:y,touches:down?[{}]:[]}})
 const click=(id:string)=>act(async()=>{
   const target=get(id)
   if (target.onPress) return target.onPress()
   at+=500
   target.onResponderGrant(point(at,true))
   target.onResponderRelease(point(at+60))
 })
 const press=()=>click('begin')
 await render('one')
 assert.deepEqual([grants,sessionReads,streams,calls.length],[0,0,0,0])
 await press()
 if(first){
   assert.equal(requests,1)
   assert.equal(checks,0)
   voiceAllowed=true
   allowed=first==='granted'
   await render('one')
   await act(async()=>authorize())
   if(first==='stale'){
     await render('two')
     await act(async()=>wake())
   }
   await act(async()=>status('active'))
   const hint='Za diktiranje dozvolite pristup mikrofonu.',link='Otvorite podešavanja telefona'
   const blocked=first==='blocked' || first==='existing'
   assert.equal(controls.has(hint),blocked || first==='retry')
   assert.equal(controls.has(link),blocked)
   assert.equal(settings,0)
   assert.ok(!get('begin').disabled && controls.has('interview-keyboard'))
   if(blocked){
     await act(async()=>controls.get(link).onPress())
     assert.equal(settings,1)
     assert.ok(!controls.has(link) && !controls.has(hint))
   }
   assert.deepEqual([checks,grants],[1,first==='existing'?0:1])
   assert.deepEqual([nativeSpeech,sessionReads,streams,calls.length,busy.length,received.length],[0,0,0,0,0,0])
   await act(async()=>root.render(null))
   return
 }
 if(target==='local'){
   assert.equal(requests,0,'local recognition sends no voice to an external service')
   assert.deepEqual([nativeSpeech,grants,sessionReads,streams,calls.length],[1,0,0,0,0])
   get('begin');assert.ok(controls.has('interview-keyboard'))
   assert.equal(controls.has('dictation-cancel'),false)
 }else{
   assert.equal(requests,1)
   assert.deepEqual([grants,sessionReads,streams,calls.length,busy.length],[0,0,0,0,0])
   await render('one')
   await press()
   assert.equal(requests,2,'a dismissal needs a new explicit action')
   voiceAllowed=true
   await render('one')
   assert.equal(typeof get('begin').onResponderRelease,'function')
   assert.deepEqual([grants,sessionReads,streams,calls.length,busy.length],[0,0,0,0,0])
   await press()
   assert.deepEqual([nativeSpeech,grants,sessionReads,streams,calls.length],[0,1,0,0,0])
   assert.equal(controls.has('dictation-cancel'),false)
   get('begin');allowed=true
   delay=true
   modal=os==='ios'
   await press()
   if(modal){
     assert.equal(streams,0)
     await act(async()=>status('active'))
     modal=false
   }
   assert.deepEqual([sessionReads,streams,calls.length],[0,0,0],'grant never starts recording')
   get('begin')
   await press()
   get('waiting')
   assert.ok(!controls.has('dictation-stop'))
   await click('cancel')
   await act(async()=>wake())
   assert.equal(sessionReads,0)
   assert.equal(stream.isStreaming,false)
   assert.equal(stream.released,true)
   delay=false
   // A short empty take ends before the socket is ready. Typing and
   // dictating are both available while the transient hint is visible.
   await press()
   await click('stop')
   const idle=()=>{
     assert.equal(get('empty').children,'Govor nije prepoznat.')
     assert.ok(!get('begin').disabled)
     assert.equal(controls.has('dictation-cancel'),false)
     assert.equal(controls.has('dictation-panel'),false)
     assert.equal(busy.at(-1),false)
     assert.equal(stream.released,true)
     assert.deepEqual(received,[])
   }
   idle()
   await act(async()=>controls.get('interview-keyboard').onPress())
   assert.equal(keyboards,1)
   await act(async()=>tick(2499))
   idle()
   await act(async()=>tick(1))
   assert.equal(controls.has('dictation-empty'),false)
   // A new press may arrive after releasing the microphone but before
   // Expo has finished restoring the previous audio mode.
   for(const interrupt of [true,false]){
     delayedReset=true
     await press()
     await click('stop')
     delayedReset=false
     idle()
     const previous=streams
     await press()
     assert.equal(controls.has('dictation-empty'),false)
     assert.equal(streams,previous)
     if(interrupt)await act(async()=>status('background'))
     await act(async()=>reset())
     assert.equal(streams,previous+(interrupt?0:1))
     if(interrupt)await act(async()=>status('active'))
   }
   await act(async()=>{socket.event('ready');stream.buffer()})
   await click('stop')
   const done=socket.onmessage!
   await act(async()=>done({data:'{"kind":"error","code":"EMPTY"}'}))
   idle()
   await press()
   await act(async()=>{tick(2500);done({data:'{"kind":"final","text":"Late"}'})})
   assert.equal(controls.has('dictation-empty'),false)
   assert.equal(busy.at(-1),true)
   assert.deepEqual(received,[])
   await act(async()=>stream.buffer())
   assert.equal(socket.sent.length,0)
   const staleStop=get('stop').onResponderRelease,staleCancel=get('cancel').onPress
   await click('cancel')
   assert.equal(socket.sent.length,1)
   assert.equal(socket.sent[0],'cancel')
   assert.ok(stream.released)
   await press()
   await act(async()=>{staleStop(point(at-300));staleCancel()})
   assert.ok(stream.isStreaming,'the previous take cannot stop a fresh microphone')
   get('meter')
   assert.equal(get('stop').accessibilityLabel,'Pošaljite')
   assert.equal(get('review').label,'Izmenite tekst')
   assert.equal(get('cancel').label,'Otkažite snimanje')
   assert.equal(get('meter').importantForAccessibility,'no-hide-descendants')
   assert.equal(controls.has('dictation-trace'),false,'no level means no invented signal')
   const silence=levels.length
   assert.match(get('time').children,/^0:00 \/ /)
   await act(async()=>{stream.buffer();socket.event('ready');socket.event('preview','Prvi');socket.event('preview','Други')})
   assert.ok(levels.slice(silence).some(value=>value>0),'only measured PCM drives the level')
   assert.equal(get('preview').children,'Drugi')
   await act(async()=>tick(80))
   const firstBar=get('trace').d
   assert.ok(firstBar.startsWith('M157 '))
   assert.equal(get('time').maxFontSizeMultiplier,undefined)
   assert.match(firstBar,/^M[\d.]+ [\d.]+v[\d.]+$/)
   await act(async()=>tick(80))
   assert.equal(get('trace').d,firstBar.replace('M157 ','M152 '),'the last peak moves left without inventing the next one')
   await click('stop')
   get('waiting')
   assert.equal(get('begin').accessibilityLabel,'Pripremamo tekst…')
   assert.ok(!controls.has('dictation-trace') && !controls.has('dictation-time'))
   assert.ok(!controls.has('dictation-review'),'no dead edit target while waiting')
   get('cancel')
   assert.equal(controls.has('dictation-stop'),false)
   assert.equal(socket.sent.at(-1),'release')
   assert.equal(socket.sent.filter(v=>typeof v!=='string').reduce((sum,v)=>sum+v.byteLength,0),6400)
   await act(async()=>socket.event('final','Порука'))
   assert.deepEqual(received,['Poruka']);assert.deepEqual(intentions,[true])
   await press()
   await act(async()=>stream.buffer())
   await click('stop')
   assert.equal(socket.sent.length,0)
   await act(async()=>socket.event('ready'))
   assert.equal(socket.sent.at(-1),'release')
   await act(async()=>socket.event('final','Pustio'))
   assert.equal(received.at(-1),'Pustio')
   await press()
   await act(async()=>{socket.event('ready');stream.buffer();socket.event('preview','Provera')})
   await click('stop')
   await act(async()=>socket.event('final','Ispravka'))
   assert.equal(received.at(-1),'Ispravka')
   await press()
   await act(async()=>{socket.event('ready');stream.buffer();socket.event('preview','Delimicno');status('background')})
   assert.equal(socket.sent.at(-1),'cancel')
   await act(async()=>status('active'))
   assert.equal(received.length,3)
   await click('edit')
   assert.equal(received.at(-1),'Delimicno');assert.deepEqual(intentions,[true,true,true,false])
   if(os==='android'){
     await press()
     await act(async()=>{
       socket.event('ready')
       stream.buffer()
       socket.event('preview','Измена')
       callbacks.get('blur')?.forEach(cb=>cb('blur'))
       socket.event('final','Late')
     })
     assert.equal(state.currentState,'active')
     assert.equal(socket.sent.at(-1),'cancel')
     assert.equal(stream.isStreaming,false)
     assert.equal(get('preview').children,'Izmena')
     await click('cancel')
     assert.equal(received.length,4)
   }
   await press()
   await act(async()=>{socket.event('ready');stream.buffer()})
   await click('stop')
   const late=socket.onmessage!
   await act(async()=>{authChange('SIGNED_OUT',null);late({data:JSON.stringify({kind:'final',text:'Late'})})})
   assert.equal(received.length,4)
   await press()
   await act(async()=>{socket.event('ready');stream.buffer();socket.event('preview','Second')})
   await render('another')
   assert.equal(socket.sent.at(-1),'cancel')
   assert.equal(received.length,4)
   assert.equal(busy.at(-1),false)
   assert.equal(calls.length,new Set(calls).size)
   assert.equal(calls.length,sessionReads)
   assert.equal(grants,2,'only the initial denial and explicit grant prompt the system')
   assert.equal(requests,2,'a remembered decision does not ask on every recording')
   await press()
   await act(async()=>{socket.event('ready');stream.buffer()})
   const lateFinal=socket.onmessage!
   voiceAllowed=false
   await render('another')
   assert.equal(socket.sent.at(-1),'cancel')
   assert.equal(stream.isStreaming,false)
   await act(async()=>lateFinal({data:JSON.stringify({kind:'final',text:'Late'})}))
   assert.equal(received.length,4)
   const before=[grants,sessionReads,streams,calls.length]
   await press()
   assert.equal(requests,3,'revocation gates the next recording')
   assert.deepEqual([grants,sessionReads,streams,calls.length],before)
 }
 if(target!=='local'){
   assert.deepEqual(received,['Poruka','Pustio','Ispravka','Delimicno'])
   voiceAllowed=true
   await render('three')
   const down=async()=>{
     at+=1000
     await act(async()=>get('begin').onResponderGrant(point(at,true)))
     await act(async()=>{socket.event('ready');stream.buffer()})
   }
   await down()
   await act(async()=>get('stop').onResponderRelease(point(at+650)))
   assert.equal(socket.sent.at(-1),'release')
   const last=socket.onmessage!
   await act(async()=>{last({data:'{"kind":"final","text":"Dugo"}'});last({data:'{"kind":"final","text":"Duplikat"}'})})
   assert.equal(received.at(-1),'Dugo');assert.equal(intentions.at(-1),true)
   for(const action of ['move','terminate','blur','multitouch','changedTurn']){
     await down()
     const old=socket.onmessage!
     if(action==='move')await act(async()=>get('stop').onResponderMove(point(at+420,true,180)))
     if(action==='terminate')await act(async()=>get('stop').onResponderTerminate())
     if(action==='blur')await act(async()=>status('background'))
     if(action==='multitouch')await act(async()=>get('stop').onResponderStart({nativeEvent:{touches:[{},{}]}}))
     if(action==='changedTurn')await render('three',{})
     assert.equal(socket.sent.at(-1),'cancel',action)
     await act(async()=>{status('active');old({data:'{"kind":"final","text":"Zakasnelo"}'})})
     await render('three')
     assert.equal(received.length,5,action)
   }
   await down()
   await act(async()=>get('stop').onResponderRelease(point(at+500)))
   await render('three',turn,false)
   await act(async()=>socket.event('final','Provera'))
   assert.equal(intentions.at(-1),false,'latest restrictions still apply after release')
   await render('three')
   reduced=true
   await act(async()=>reader(true))
   const activate=(name:string)=>act(async()=>get(name).onAccessibilityAction({nativeEvent:{actionName:'activate'}}))
   await activate('begin')
   get('time')
   assert.equal(get('stop').accessibilityLabel,'Završite snimanje')
   assert.ok(!controls.has('dictation-meter'),'no waveform with reduced motion')
   await act(async()=>{socket.event('ready');stream.buffer()})
   await activate('stop')
   await act(async()=>socket.event('final','Ručni pregled'))
   assert.equal(received.at(-1),'Ručni pregled');assert.equal(intentions.at(-1),false)
   reduced=false
   await act(async()=>reader(false))
   // Switch activation may arrive without a running screen reader.
   await activate('begin')
   assert.equal(get('stop').accessibilityLabel,'Završite snimanje','accessible activation always offers review')
   await click('cancel')
   await render('three',turn,false)
   await down()
   await render('three',turn,true)
   assert.equal(get('stop').accessibilityLabel,'Završite snimanje','removing a restriction cannot upgrade a review')
   await click('cancel')
   await down()
   assert.equal(get('stop').accessibilityLabel,'Pošaljite')
   await act(async()=>{
     tick(80)
     for(let i=0;i<31;i++)tick(80)
   })
   assert.ok(get('trace').d.startsWith('M2 '),'oldest peak remains inside the 160 point window')
   await act(async()=>tick(80))
   assert.equal(controls.has('dictation-trace'),false,'retire the last peak even when the meter goes quiet')
   get('time');get('cancel')
   await act(async()=>get('review').onPress())
   await act(async()=>socket.event('final','Ručna izmena'))
   assert.equal(received.at(-1),'Ručna izmena');assert.equal(intentions.at(-1),false)
   await down()
   await act(async()=>{socket.event('preview','Samo deo');socket.event('error')})
   assert.equal(get('partial').accessible,false)
   assert.equal(get('partial').accessibilityLabel,undefined)
   assert.equal(get('edit').label,'Izmenite tekst')
   assert.ok(!controls.has('dictation-stop'))
   await act(async()=>get('partial').onResponderRelease(point(at+600)))
   assert.equal(received.at(-1),'Ručna izmena','a previous touch cannot choose edit after an interruption')
   await click('edit')
   assert.equal(received.at(-1),'Samo deo');assert.equal(intentions.at(-1),false)
   await press()
   await act(async()=>{socket.event('ready');stream.buffer();socket.event('error')})
   assert.equal(controls.has('dictation-cancel'),false)
   get('begin');assert.ok(controls.has('interview-keyboard'))
   assert.equal(busy.at(-1),false)
   assert.equal(intentions.filter(Boolean).length,4)
 }
 await act(async()=>root.render(null))
}
test('tap to dictate, metering, denial, silence, delayed ready, editable text, interruption and logout',async t=>{
 t.mock.timers.enable({apis:['setTimeout']})
 const tick=(ms:number)=>t.mock.timers.tick(ms)
 const doc={nodeType:9,addEventListener:no,removeEventListener:no,activeElement:null,body:null,defaultView:{}}
 doc.defaultView={document:doc,HTMLIFrameElement:class{}}
 Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
 const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:no,removeEventListener:no})
 try {
  await exercise(root,tick,'android')
  await exercise(root,tick,'ios','staging',true)
  await exercise(root,tick,'android','local')
  for(const os of ['ios','android'])for(const first of firstAnswers){
    await t.test(os+' microphone after voice consent: '+first,async()=>{
      await exercise(root,tick,os,os==='ios'?'appstore':'play',false,first)
    })
  }
 } finally {
  await act(async()=>root.unmount())
  for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,key)
 }
})
