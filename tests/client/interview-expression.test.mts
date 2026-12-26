import * as voiceControls from '../../src/dictation/gesture.ts'
// Actual composer, face, waiting row and voice panel with an in-memory draft,
// synthetic mic states and a local clock. No native permissions or network.
import assert from 'node:assert/strict'
import test from 'node:test'
import {createRequire} from 'node:module'
import {readFileSync} from 'node:fs'
import React, {act,createElement as h} from 'react'
import ts from 'typescript'
import * as models from '../../src/interview/models.ts'
import * as recovery from '../../src/interview/recovery.ts'
import { readGeminiStream } from '../../supabase/functions/_shared/interview/gemini-stream.ts'
import { streamTurn } from '../../supabase/functions/_shared/interview/reply-stream.ts'
import { requestInterview } from '../../src/data/interview-stream.ts'
import { fixture } from '../interview/session-fixture.mts'

// Only the provider bytes and draft store are synthetic. Drive both wire
// formats and the controller in order, without timers or a native network.
async function streamCase(role:models.Role,mode:'ordinary'|'lost'|'map') {
  const app=fixture(),page=await app.open(role)
  const states:ReturnType<typeof page.snapshot>[]=[]
  const question='Који месец Вам одговара?'
  const tool=mode==='map'
  const final=tool?'Da li je označeno mesto ispravno?':question
  const value={intent:role==='NEED'?'REQUEST':'OFFER',status:'ASK',
    ...(role==='WORKER'?{profile:null}:{}),
    reply:tool?{action:'SEARCH',stops:[{city:'Niš',lookup:{phrase:'Tvrđava'}}],next:'time'}:question,
    ...(role==='NEED'?{task:null}:{})}
  const json=JSON.stringify(value), cut=tool?json.indexOf('Tvrđava'):json.indexOf('Вам')
  const frame=(text:string,stop=false)=>'data: '+JSON.stringify({candidates:[{
    content:{role:'model',parts:[{text}]},...(stop && {finishReason:'STOP'})}]})+'\n\n'
  app.io.send=async(packet,token,show)=>{
    const delivery=await requestInterview(async(_,init)=>{
      const outgoing=streamTurn({role},async emit=>{
        const sse=new Response(frame(json.slice(0,cut))+frame(json.slice(cut),true),
          {headers:{'Content-Type':'text/event-stream'}})
        await readGeminiStream(sse,init.signal,emit)
        const saved=app.success(packet)
        saved.draft!.turns[0]!.reply=final
        return Response.json(saved)
      },()=>Response.json({},{status:503}))
      if(mode!=='lost')return outgoing
      // Drop the receipt only. Recovery must find the same committed row.
      const body=outgoing.body!.pipeThrough(new TransformStream<Uint8Array,Uint8Array>({
        transform(bytes,sink){if(JSON.parse(new TextDecoder().decode(bytes)).type==='preview')sink.enqueue(bytes)},
      }))
      return new Response(body,{headers:outgoing.headers})
    },{url:'https://fixture.invalid',publishableKey:'fake'},packet,token,text=>{
      show(text)
      states.push(page.snapshot())
    })
    assert.equal(delivery.type,'result')
    return delivery.value as models.Outcome
  }
  try{
    await page.send('Моја допуна')
    const saved=page.snapshot()
    assert.deepEqual(states.map(s=>s.preview),tool?[]:['Који месец',question])
    assert.equal(app.sent.length,1)
    assert.deepEqual(app.statuses,mode==='lost'?[app.sent[0].requestId]:[])
    assert.equal(saved.preview,null)
    assert.equal(saved.draft?.turns.length,1)
    assert.equal(saved.draft?.turns[0].reply,final)
    return {states:[...states,saved],final}
  }finally{page.close()}
}


const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
type Props={testID?:string;visible?:boolean;accessibilityRole?:string;children?:React.ReactNode
  end?:React.ReactNode;header?:React.ReactNode;footer?:React.ReactNode;
  limit?:number;onPhotoError?(text?:string):void;onPress?():void;onBlur?():void
  style?:Record<string,number> | Record<string,number>[];placeholder?:string;accessibilityLabel?:string;disabled?:boolean
  onBodyLayout?(height:number):void;onFocus?():void;onScrollBeginDrag?():void;onLayout?():void;onContentSizeChange?():void
  onChangeText?(value:string):void;onAccessibilityAction?(event:{nativeEvent:{actionName:string}}):void}
const noop=()=>null
const removable=()=>({remove:noop})
const source=(file:string)=>ts.transpileModule(readFileSync(new URL('../../src/'+file,import.meta.url),'utf8'),{
  fileName:file,compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022}
}).outputText

test('both interview headings leave space for Serbian capitals at small and large Android font scales',()=>{
  const output={} as typeof import('../../src/ui/theme.ts')
  new Function('exports',source('ui/theme.ts'))(output)
  for (const key of ['display','title','section','card'] as const) {
    const {fontSize,lineHeight}=output.type[key]
    assert.ok(fontSize && lineHeight)
    for(const scale of [1,1.15,1.3,1.5,1.65,2]) for(const density of [1,1.5,2,2.625,2.75,3,3.5,4]) {
      // Uskoci Sans hhea, then RN CustomLineHeightSpan.chooseHeight.
      const size=Math.ceil(fontSize*scale*density)
      const ascent=Math.round(.881*size),descent=Math.round(.234*size)
      const baseline:number=ascent+Math.ceil((Math.ceil(lineHeight*scale*density)-ascent-descent)/2)
      for(const high of [1.025,1.065]) assert.ok(baseline>=Math.ceil(high*size),[key,scale,density].join('/'))
    }
  }
  assert.deepEqual(['body','detail','action','small','label','price'].map(
    key=>output.type[key as keyof typeof output.type].lineHeight),[23,21,22,18,18,25])
})

test('only a real edit or live microphone looks down, send smiles then winks once and map questions stay friendly',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  let frames=0
  const queue=new Map<number,()=>void>()
  const platform={OS:'android'}
  const nextFrame=()=>{
    const tasks=[...queue.values()]
    queue.clear()
    tasks.forEach(task=>task())
  }
  const display={width:320,height:568,fontScale:1.6}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true,
    requestAnimationFrame:(task:()=>void)=>{queue.set(++frames,task);return frames},
    cancelAnimationFrame:(id:number)=>queue.delete(id)})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const nodes=new Set<Props>()
  function Text(p:Props) {
    React.useLayoutEffect(()=>{nodes.add(p);return ()=>{nodes.delete(p)}})
    return null
  }
  function View(p:Props) {
    React.useLayoutEffect(()=>{nodes.add(p);return ()=>{nodes.delete(p)}})
    return p.visible===false?null:h(React.Fragment,null,p.header,p.end,p.children,p.footer)
  }
  let focuses=0
  function Input({ref,...p}:Props & {ref?:React.Ref<{focus():void}>}) {
    React.useImperativeHandle(ref,()=>({focus(){focuses++}}),[])
    return h(View,p)
  }
  const get=(id:string)=>{const node=[...nodes].find(p=>p.testID===id); assert.ok(node,id); return node}
  const cameras=()=>[...nodes].filter(p=>p.testID==='media-pick-photo')
  const poses=()=>[...nodes].map(p=>p.testID).filter(id=>/^assistant-(normal|attention|wink|smile|task|work)$/.test(id??'')).sort()
  const ask=(...which:string[])=>assert.deepEqual(poses(),which.map(name=>'assistant-'+name).sort())
  const timers=new Map<()=>void,number>()
  let now=0
  const later=(cb:()=>void,ms:number)=>{timers.set(cb,now+ms);return cb}
  const advance=(ms:number)=>act(async()=>{
    now+=ms
    for(const [cb,at] of [...timers]) if(at<=now){timers.delete(cb);cb()}
  })
  const changes=new Set<(state:string)=>void>()
  let voice:{render(phase:string):void;close(text?:string):void}
  let reduced=false,question=false,mapState='manual'
  const draft={id:'chat',version:1,stage:'ASK',facts:{},turns:[{requestId:'before',state:'DONE',text:'X',reply:'Još nešto?'}]}
  const session={text:'',preview:'',progress:'idle',busy:false,chatMediaIds:[] as string[],draft:undefined as typeof draft|undefined,
    sentId:undefined as string|undefined,pending:undefined as undefined|{kind:string;packet:{requestId:string;text:string}},
    write:(text:string)=>{session.text=text},
    send:async(text:string)=>{session.pending={kind:'interview',packet:{requestId:'new',text}};session.sentId='new';session.busy=true}}
  const anim={duration:()=>anim,easing:()=>anim}
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View,ScrollView:View,TextInput:Input,ActivityIndicator:noop,StyleSheet:{create:(s:unknown)=>s},
      Keyboard:{dismiss:noop},Platform:platform,AccessibilityInfo:{addEventListener:removable,isScreenReaderEnabled:async()=>false},
      AppState:{currentState:'active',addEventListener:(type:string,fn:(state:string)=>void)=>{
        if(type==='change')changes.add(fn)
        return {remove:()=>changes.delete(fn)}
      }},useWindowDimensions:()=>display},
    'react-native-reanimated':{__esModule:true,default:{View,createAnimatedComponent:()=>noop},FadeIn:anim,
      Easing:{out:noop,bezier:noop},useReducedMotion:()=>reduced,useSharedValue:(n:number)=>React.useMemo(()=>({get:()=>n,set:noop}),[]),
      withRepeat:noop,withTiming:noop,cancelAnimation:noop,useAnimatedProps:noop,useAnimatedStyle:(fn:()=>unknown)=>fn()},
    'expo-router':{useIsFocused:()=>true,useFocusEffect:(cb:React.EffectCallback)=>React.useEffect(cb,[cb])},
    'expo-image':{Image:noop},'expo-crypto':{randomUUID:()=> 'sample'},'@/ui/page':{Screen:View,Sheet:noop,Header:View,useBack:noop},
    '@/ui/controls':{T:Text,IconButton:View,LinkButton:View,Button:View,Notice:({text}:{text?:string})=>text?h(Text,null,text):null,Touch:View},
    'react-native-svg':{__esModule:true,default:View,Path:noop},
    '@/ui/icons':new Proxy({},{get:()=>noop}),'@/ui/loading':{Reveal:View},
    '@/i18n':{useLocale:()=>({t:String,language:'sr-Latn'}),useT:()=>String},
    '@/privacy/ai':{useAiChoice:()=>({ready:true,isAllowed:()=>true,request:(_:string,run:()=>void)=>run()})},
    '@/data/client':{build:{target:'staging'},backend:()=>({auth:{onAuthStateChange:()=>({data:{subscription:{unsubscribe:noop}}})}})},
    '@/auth/account':{useAccount:()=>({account:{userId:'fixture'}})},'./network':{liveEndpoint:()=>true},
    './gesture':voiceControls,
    './live':{liveDictation:(ports:typeof voice)=>{voice=ports;return {begin:async()=>ports.render('permission'),cancel:noop}}},
    './session':{useDraftSession:()=>session},'./submit':{fault:noop},'@/jobs/problem':{issue:noop},
    './models':models,'./draft-summary':{reviewStep:noop},'./recovery':recovery,'./map-choice':{useMapChoice:()=>({state:mapState})},
    './point-flow':{inlinePointTurn:noop,shouldPresentPoint:noop,mapQuestionAt:()=>question?'Kada?':undefined,
      visibleAfterMap:()=>question?{turnId:'before'}:undefined},
    '@/media':{PhotoButton:(p:Props)=>h(View,{...p,testID:'media-pick-photo'}),MediaPhoto:noop},
    '@/media/use-photo-check':{usePhotoCheck:()=>({known:{}})},
    '@/media/photo-decisions':{chosenPhotos:()=>[],messagePhotoBudget:noop},
  }
  for(const [name,path] of Object.entries({'@/ui/revealed-text':'ui/revealed-text.ts','@/ui/theme':'ui/theme.ts','@/ui/assistant':'ui/assistant.tsx',
    './pending':'interview/pending.tsx','@/ui/recording':'ui/recording.tsx',
    '@/dictation':'dictation/index.tsx','./photos':'interview/photos.tsx','./chat':'interview/chat.tsx'})){
    const result={}
    new Function('exports','require','setTimeout','clearTimeout',source(path))(result,(key:string)=>modules[key]??{},later,
      (cb:()=>void)=>timers.delete(cb))
    modules[name]=result
  }
  const {Interview}=modules['./chat'] as typeof import('../../src/interview/chat.tsx')
  let role:'NEED'|'WORKER'='NEED'
  const render=(run?:()=>void)=>act(async()=>{run?.();root.render(h(Interview,{role,key:role}))})
  const edit=async(text:string)=>{
    if (![...nodes].some(p=>p.testID==='interview-input')) await render(()=>get('interview-keyboard').onPress!())
    return render(()=>get('interview-input').onChangeText!(text))
  }
  try{
    for (role of ['NEED','WORKER'] as const) {
      await render()
      ask(role==='NEED'?'task':'work')
      const thread=()=>[...nodes].find(n=>n.onScrollBeginDrag)!
      const size=(id:string)=>Object.assign({},...[get(id).style].flat())
      const layout=(height:number)=>render(()=>get('interview').onBodyLayout!(height))
      const hero=role==='NEED'?'assistant-task':'assistant-work'
      // Empty greetings start at the top. The large Android keyboard leaves
      // 170 dp below the header, including the entire fixed composer.
      await layout(454)
      const before=frames
      thread().onLayout!()
      assert.equal(frames,before)
      assert.ok(size(hero).height>0 && size(hero).height<100)
      Object.assign(display,{width:411,height:923,fontScale:1})
      await layout(809)
      assert.equal(size(hero).height,240)
      Object.assign(display,{width:320,height:568,fontScale:1.6})
      await layout(454)
      get('dictation-begin');get('interview-keyboard')
      assert.ok(![...nodes].some(p=>p.testID==='interview-input'))
      const initialFocus=focuses
      await render(()=>get('interview-keyboard').onPress!())
      get('interview-input');ask('normal')
      assert.equal(focuses,initialFocus,'wait for the new native editor')
      await render(()=>get('interview-input').onLayout!())
      assert.equal(focuses,initialFocus,'Android waits one frame after the field appears')
      await render(()=>get('interview-input').onLayout!())
      await render(nextFrame)
      assert.equal(focuses,initialFocus+1,'one deliberate tap issues a single focus')
      await layout(170)
      await render(()=>get('interview-input').onLayout!())
      await render(nextFrame)
      assert.equal(focuses,initialFocus+1,'keyboard resize must not refocus')
      assert.equal(size('interview-input').maxHeight,47)
      assert.equal(get('interview-input').placeholder,'Poruka')
      assert.equal(get('interview-input').accessibilityLabel,role==='NEED'?'Opišite zadatak':'Opišite čime se bavite')
      assert.ok(size('assistant-normal').height<=40)
      if(role==='NEED') {
        await render(()=>{session.chatMediaIds=['pending'];mapState='loading'})
        get('chat-remove-pending-0')
        assert.equal(cameras().length,1,'only one picker next to the keyboard')
        assert.equal(get('interview-send').disabled,true)
        assert.equal(typeof thread().onContentSizeChange,'function')
        await render(()=>{mapState='manual'})
        assert.equal(get('interview-send').disabled,false)
        await render(()=>{session.chatMediaIds=[]})
      }
      await layout(454)
      assert.equal(size('interview-input').maxHeight,144)
      await render(()=>get('interview-voice-mode').onPress!())
      get('dictation-begin');ask(role==='NEED'?'task':'work')
      assert.ok([...nodes].some(n=>n.accessibilityRole==='header' && n.children===(role==='NEED'?'Šta vam treba?':'Čime se bavite?')))
      if(role==='NEED') {
        // In voice mode the send arrow replaces the camera. Keep adding
        // from the private strip without requiring the keyboard.
        for(const n of [1,5,6]){
          session.chatMediaIds=Array.from({length:n},(_,i)=>'photo'+i)
          await render();ask('normal');get('interview-send');get('dictation-begin')
          assert.equal(cameras().length,n===6?0:1)
          if(n<6)assert.equal(get('media-pick-photo').limit,6-n)
        }
        await render(()=>Object.assign(session,{chatMediaIds:['photo'],busy:true}))
        assert.ok(get('media-pick-photo').disabled)
        await render(()=>Object.assign(session,{busy:false,heldPhotos:{ids:['photo']}}))
        get('chat-photos-keep');assert.equal(cameras().length,0)
        await render(()=>Object.assign(session,{heldPhotos:undefined,chatMediaIds:[]}))
      }else assert.equal(cameras().length,0)
      await render(()=>get('interview-keyboard').onPress!())
      await render(()=>changes.forEach(f=>f('background')))
      await render(()=>get('interview-input').onLayout!())
      await render(()=>changes.forEach(f=>f('active')))
      await render(nextFrame)
      assert.equal(focuses,initialFocus+1,'leaving before layout cancels the request')
      for(const action of ['background','voice','tap']){
        await render(()=>get('interview-voice-mode').onPress!())
        await render(()=>get('interview-keyboard').onPress!())
        await render(()=>get('interview-input').onLayout!())
        if(action==='background'){
          await render(()=>changes.forEach(f=>f('background')))
          await render(()=>changes.forEach(f=>f('active')))
        }else if(action==='voice'){
          await render(()=>get('interview-voice-mode').onPress!())
          await render(()=>get('interview-keyboard').onPress!())
        }else await render(()=>get('interview-input').onFocus!())
        await render(nextFrame)
        assert.equal(focuses,initialFocus+1,'no deferred focus after '+action)
      }
      await render(()=>get('interview-voice-mode').onPress!())
      platform.OS='ios'
      await render(()=>get('interview-keyboard').onPress!())
      await render(()=>get('interview-input').onLayout!())
      assert.equal(focuses,initialFocus+2,'iOS keeps direct focus on layout')
      await render(nextFrame)
      assert.equal(focuses,initialFocus+2)
      platform.OS='android'
      await render(()=>get('interview-voice-mode').onPress!())
      session.text='Sačuvano'
      await render();ask('normal')
      await render(()=>get('interview-input').onLayout!())
      await render(nextFrame)
      assert.equal(focuses,initialFocus+2,'restoring text does not open the keyboard')
      await edit('Pišem');ask('attention')
      await advance(1100);await edit('Pišem još');await advance(600);ask('attention')
      await advance(900);ask('normal');get('interview-send')
      await edit('Nastavak');ask('attention')
      await render(()=>get('interview-input').onBlur!());ask('normal')
      await edit('Još nešto');await render(()=>changes.forEach(f=>f('background')));ask('normal')
      await edit('');ask(role==='NEED'?'task':'work')
      const mic=get('dictation-begin') as unknown as {onAccessibilityAction(e:{nativeEvent:{actionName:string}}):void}
      await render(()=>mic.onAccessibilityAction({nativeEvent:{actionName:'activate'}}));ask('normal')
      get('dictation-waiting')
      await render(()=>voice.render('capture'));ask('attention')
      get('dictation-time');get('dictation-stop');get('dictation-cancel')
      await render(()=>voice.render('waiting'));ask('normal')
      get('dictation-waiting')
      await render(()=>voice.render('confirmed'));ask('normal')
      await render(()=>voice.close('Prepis'));ask('normal')
      assert.equal(session.text,'Prepis')
      assert.equal(session.sentId,undefined)
      await edit('Novi tekst');ask('attention')
      await render(()=>get('interview-send').onPress!());ask('smile')
      await advance(480);ask('wink')
      await render();await advance(280);ask('normal')
      await advance(5000);ask('normal')
      const visible=(text:string)=>[...nodes].some(p=>p.children===text)
      await render(()=>{session.preview='Koliko Vam'})
      get('interview-preview')
      assert.ok(visible('Koliko Vam'))
      await render(()=>{session.preview='Koliko Vam je'})
      assert.ok(visible('Koliko Vam je'))
      await render(()=>{session.preview='Koliko Vam je potrebno?'})
      assert.ok(visible('Koliko Vam je potrebno?'))
      // Each packet is already a complete, checked prefix, even if the
      // server only had one packet to deliver before the receipt.
      const next='Желите ли да промените и време за час?'
      await render(()=>{session.preview=next})
      assert.ok(visible(next))
      assert.ok(!visible('Koliko Vam je potrebno?'))
      ask('normal')
      // Never replay a queued prefix after a transport interruption.
      await render(()=>{Object.assign(session,{recovery:'network'})})
      get('interview-receipt')
      await advance(250)
      assert.ok(!visible(next))
      await render(()=>{Object.assign(session,{recovery:undefined})})
      await advance(900);ask('normal')
      const final='Da li Vam odgovara isti termin?'
      const turn={...session.pending!.packet,state:'DONE',reply:final}
      await render(()=>{session.draft={...draft,turns:[turn]}})
      // A receipt cannot replay the smile of a preview that has settled.
      ask('normal')
      const count=(text:string)=>[...nodes].filter(p=>p.children===text).length
      assert.equal(count(final),1)
      assert.equal(count(next),0)
      assert.equal(count(turn.text),1)
      assert.ok(![...nodes].some(p=>p.testID==='interview-preview'))
      session.preview=''
      session.pending=undefined;session.busy=false;session.text='';session.sentId=undefined
      await render();await advance(1200)
      assert.equal(count(final),1)
      assert.equal(count(next),0)
      session.draft=undefined
    }
    role='NEED'
    const photo={requestId:'lost-photo',state:'FAILED',text:'',reply:null}
    Object.assign(session,{draft:{...draft,role,turns:[...draft.turns,photo]},chatMediaIds:['photo'],
      restoredRequestId:photo.requestId})
    await render()
    get('interview-restored');get('interview-send')
    assert.ok(![...nodes].some(p=>String(p.children).includes('Bez odgovora')))
    // After removal the original attempt still belongs to this history.
    Object.assign(session,{chatMediaIds:[],restoredRequestId:undefined})
    await render()
    assert.ok([...nodes].some(p=>p.children==='Fotografija · Bez odgovora'))
    assert.ok(![...nodes].some(p=>p.testID==='interview-restored' || p.testID==='interview-send'))
    session.draft=draft
    Object.assign(session,{askingMap:'before',progress:'saving',busy:true})
    await render();ask('normal','normal')
    assert.ok(![...nodes].some(p=>p.testID==='after-map' || p.children==='Kada?'))
    Object.assign(session,{askingMap:undefined,progress:'idle',busy:false,mapNoReply:'before',
      draft:{...draft,facts:{mapNext:{turnId:'before',topic:'time'}}}})
    await render()
    ask('normal')
    assert.equal(get('map-no-reply').children,'Izbor na mapi je sačuvan. Odgovor nije stigao. Nastavite porukom.')
    assert.ok(![...nodes].some(p=>p.testID==='after-map'))
    question=true
    await render()
    assert.ok(![...nodes].some(p=>p.testID==='map-no-reply'))
    Object.assign(session,{mapNoReply:undefined,draft})
    await render();get('after-map');ask('normal','normal')
    assert.equal([...nodes].filter(p=>p.children==='Kada?').length,1)
    await edit('Odgovor');ask('attention','normal')
    question=false
    await edit('Dopuna');ask('attention')
    await edit('');session.draft=undefined
    reduced=true
    await edit('Bez animacije');await render(()=>get('interview-send').onPress!());ask('normal')
    await advance(490);ask('normal')
    await advance(400);ask('normal')
    await render(()=>{session.preview='Odmah ceo odgovor.'})
    assert.ok([...nodes].some(p=>p.children==='Odmah ceo odgovor.'))
    reduced=false
    for(role of ['NEED','WORKER'] as const) for(const mode of ['ordinary','lost','map'] as const) {
      if(role==='WORKER' && mode==='map')continue
      const {states,final}=await streamCase(role,mode)
      for(const state of states) {
        await render(()=>Object.assign(session,{draft:undefined,pending:undefined},state,
          {chatMediaIds:[],busy:state.progress!=='idle'}))
        const count=(text:string)=>[...nodes].filter(p=>p.children===text).length
        assert.equal(count('Моја допуна'),1)
        assert.equal(count(state.preview??final),1)
        assert.equal([...nodes].some(p=>p.testID==='interview-preview'),state.preview!==null)
      }
    }

    // An upload error belongs to the original conversation, even if
    // archiving fails once before a successful switch to a blank draft.
    role='NEED'
    const app=fixture(),page=await app.open(role)
    try{
      assert.ok(page.write('Tekst'))
      Object.assign(modules['./session'] as object,{useDraftSession:()=>({...page.snapshot(),write:page.write,mutate:page.mutate,
        newConversation:()=>page.newConversation(),busy:false})})
      const warning='Greška fotografije'
      const warned=()=>[...nodes].some(p=>p.children===warning)
      const nextChat=()=>act(async()=>{
        await get('interview-new-chat').onPress!()
        root.render(h(Interview,{role,key:role}))
      })
      await render()
      await render(()=>get('media-pick-photo').onPhotoError!(warning))
      assert.ok(warned())
      app.lockWrites(true)
      await nextChat()
      assert.equal(page.snapshot().text,'Tekst')
      assert.ok(warned())
      app.lockWrites(false)
      await nextChat()
      ask('task')
      assert.equal(page.snapshot().text,'')
      assert.ok(!warned())
      assert.equal(app.sent.length,0)
    }finally{page.close()}
  }finally{
    await act(async()=>root.unmount())
    assert.equal(timers.size,0)
  }
})
