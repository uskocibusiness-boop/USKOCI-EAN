// Exercise the real interview buttons and the shared choice hook. Only the
// native controls, storage, navigation and draft transport are fixtures.
import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as models from '../../src/interview/models.ts'
import * as recovery from '../../src/interview/recovery.ts'
import { offerSearch } from '../../src/interview/map-disclosure.ts'
import * as choiceState from '../../src/privacy/ai-state.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
type Control={testID?:string;label?:string;disabled?:boolean;visible?:boolean;children?:React.ReactNode
  header?:React.ReactNode;footer?:React.ReactNode;onPress?():void;onText?(text:string):void
  checked?:boolean;onChange?(checked:boolean):void;requestVoice?():void;voiceAllowed?():boolean}
const nodes=new Map<string,Control>()
function capture(props:Control) {
  React.useLayoutEffect(()=>{
    const id=props.testID
    if (id) {nodes.set(id,props);return ()=>{nodes.delete(id)}}
  })
}
function View(props:Control) { capture(props);return props.children??null }
function Button(props:Control) { capture(props);return null }
function Screen(p:Control) {
  capture(p)
  return p.visible===false?null:h(React.Fragment,null,p.header,p.children,p.footer)
}
const noop=()=>null
function control(id:string) {
  const item=nodes.get(id)
  assert.ok(item,id)
  assert.ok(!item.disabled,id+' disabled')
  return item
}
const click=(id:string)=>act(async()=>{control(id).onPress!()})
function permissionText() {
  return React.Children.toArray(control('ai-permission').children).flatMap(child=>
    React.isValidElement<Control>(child) && typeof child.props.children==='string' ? [child.props.children] : []).join(' ')
}
function assistantNotice() {
  const copy=permissionText()
  assert.match(copy,/Google Gemini/)
  assert.match(copy,/(?:zadatka ili radnog profila|zadatak ili radni profil)/)
  assert.match(copy,/poruku.*priložene slike.*potrebne podatke iz nacrta.*vaših dozvola.*ceo dosadašnji tekst ovog razgovora/)
  return copy
}

test('interview consent gates an actual send or replay, never status, history or draft edits',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  const frames=new Set<()=>void>()
  const nextFrame=()=>act(async()=>{for (const f of [...frames]) {frames.delete(f);f()}})
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true,
    requestAnimationFrame:(f:()=>void)=>{frames.add(f);return f},cancelAnimationFrame:(f:()=>void)=>frames.delete(f)})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const sent:unknown[][]=[],retries:boolean[]=[],routes:string[]=[]
  const cache={},memory=new Map<string,string>()
  let owner='a',focused=true,checks=0
  const maps:string[]=[]
  let choice='choose'
  let release:((saved:boolean)=>void)|undefined
  let slow=false
  const t=(text:string)=>text
  const session={
    text:'',progress:'idle',unreceived:false,busy:false,chatMediaIds:undefined as string[]|undefined,
    pending:undefined as undefined|{kind:'interview';packet:{requestId:string;text:string;locationAllowed:boolean}},
    issue:undefined as unknown,write:(text:string)=>{session.text=text},
    send:async (text:string,_:unknown,location:boolean)=>{sent.push([text,session.chatMediaIds,location])},
    retry:async (location=false)=>{retries.push(location)},checkAgain:async()=>{checks++},
  }
  const anim={duration:()=>anim,easing:()=>anim}
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View,ScrollView:View,TextInput:Button,StyleSheet:{create:(s:unknown)=>s},Keyboard:{dismiss:noop},
      useWindowDimensions:()=>({width:360,height:720}),AppState:{currentState:'active',addEventListener:()=>({remove:noop})}},
    'react-native-reanimated':{__esModule:true,default:{View},FadeIn:anim,Easing:{out:noop,bezier:noop},useReducedMotion:()=>true},
    'expo-router':{useIsFocused:()=>focused,useFocusEffect:noop,router:{push:(to:string)=>routes.push(to)}},
    '@tanstack/react-query':{useQueryClient:()=>cache},'@/auth/account':{useAccount:()=>({account:{userId:owner}})},
    '@/data/client':{vault:{getItem:async(k:string)=>memory.get(k)??null,setItem:async(k:string,v:string)=>memory.set(k,v),
      removeItem:async(k:string)=>memory.delete(k)}},
    '@/ui/theme':{type:{},color:{}},'@/ui/assistant':{Assistant:noop,AssistantFace:noop},
    '@/ui/page':{Screen,Sheet:Screen,Header:({end}:{end:React.ReactNode})=>end},
    '@/ui/controls':{IconButton:Button,Button,Check:Button,LinkButton:Button,Notice:noop,T:Button,Touch:Button,Row:noop},
    '@/ui/loading':{Reveal:View},'@/i18n':{useT:()=>t,useLocale:()=>({t,language:'sr-Latn'})},
    '@/jobs/problem':{issue:noop},'@/dictation':{Dictation:(p:Control & {leading?:React.ReactNode})=>h(View,{...p,testID:'voice'},p.leading)},
    './ai-state.ts':choiceState,'./session':{useDraftSession:()=>session},'./submit':{fault:noop},
    './point-flow':{inlinePointTurn:noop,visibleAfterMap:noop,shouldPresentPoint:noop},
    './map-disclosure':{offerSearch},'./models':models,'./draft-summary':{reviewStep:noop},'./recovery':recovery,
    './photos':{AddPhotos:noop,ChatPhotosComposer:noop,useDraftPhotos:()=>({
      pendingChatIds:session.chatMediaIds??[],reportChatError:noop})},
    './map-choice':{useMapChoice:()=>({state:choice,select:async(enabled:boolean)=>{
        if(slow && !await new Promise<boolean>(resolve=>{release=resolve})) return false
        choice=enabled?'assist':'manual';maps.push(choice)
        return true
      },get enabled(){return choice==='assist'}})},
  }
  function load(file:string) {
    const source=readFileSync(new URL('../../src/'+file,import.meta.url),'utf8')
    const compiled=ts.transpileModule(source,{fileName:file,compilerOptions:{
      module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022}}).outputText
    const output={}
    new Function('exports','require',compiled)(output,(key:string)=>modules[key]??{})
    return output
  }
  const privacy=load('privacy/ai.tsx') as typeof import('../../src/privacy/ai.tsx')
  modules['@/privacy/ai']=privacy
  const {Interview}=load('interview/chat.tsx') as typeof import('../../src/interview/chat.tsx')
  let access!:ReturnType<typeof privacy.useAiChoice>
  function Settings() { access=privacy.useAiChoice();return null }
  const render=(role:'NEED'|'WORKER'='NEED')=>act(async()=>root.render(h(React.Fragment,null,h(Settings),h(Interview,{role,key:role}))))
  const grant=async()=>{await click('ai-allow');await nextFrame()}
  const revoke=()=>act(async()=>{access.revoke('assistant')})
  try {
    await render()
    assert.ok(!nodes.has('ai-allow'))
    await click('interview-history')
    await click('about-ai')
    assert.deepEqual(routes,['/nacrti'])
    assert.ok(!nodes.has('ai-allow'))
    session.text='Ćao!'
    await render()
    await click('interview-send')
    assert.ok(nodes.has('ai-allow'))
    assert.equal(control('ai-allow').label,'Dozvolite i pošaljite')
    assert.match(assistantNotice(),/Vi potvrđujete objavu/)
    assert.doesNotMatch(permissionText(),/diktiranje|prenos zvuka/)
    assert.ok(!nodes.has('ai-optional'),'a greeting is not a decision about addresses')
    await click('ai-cancel')
    assert.deepEqual(maps,[])
    session.text='Proba'
    await render('WORKER')
    await click('interview-send')
    assert.ok(!nodes.has('ai-optional'),'a work profile never asks about a task pin')
    await click('ai-cancel')
    assert.equal(session.text,'Proba')
    assert.equal(sent.length,0)
    await click('interview-send')
    await grant()
    assert.deepEqual(sent,[['Proba',undefined,false]])
    await revoke()
    session.text=''
    session.chatMediaIds=['one']
    await render()
    await click('interview-send')
    assert.ok(!nodes.has('ai-optional'),'a photo alone does not ask about location')
    session.chatMediaIds=['other']
    await render()
    await grant()
    assert.equal(sent.length,1,'do not silently include a changed attachment')
    assert.deepEqual(maps,[])
    await revoke()
    await click('interview-send')
    await grant()
    assert.deepEqual(sent.at(-1),['',['other'],false])
    assert.deepEqual(maps,[],'photo approval is not a location choice')
    await revoke()
    session.chatMediaIds=undefined
    await render()
    await act(async()=>control('voice').requestVoice!())
    assert.ok(!nodes.has('ai-optional'),'opening the microphone does not offer map search')
    assert.equal(control('ai-allow').label,'Dozvolite')
    assert.match(assistantNotice(),/Dozvola važi za diktiranje i AI pomoćnika/)
    assert.match(permissionText(),/uživo prima i prepisuje vaš glas.*Otkazivanje prekida prenos zvuka/)
    assert.ok(!access.isAllowed('voice') && !access.isAllowed('assistant'))
    await grant()
    assert.ok(control('voice').voiceAllowed!())
    assert.equal(sent.length,2,'allowing voice starts no turn')
    await act(async()=>{access.revoke('voice')})
    assert.ok(!access.isAllowed('voice') && access.isAllowed('assistant'))
    await act(async()=>control('voice').requestVoice!())
    assert.match(permissionText(),/Google Gemini prima i prepisuje vaš glas/)
    assert.doesNotMatch(permissionText(),/AI pomoćnika|tekst ovog razgovora|deo razgovora/)
    await grant()
    assert.ok(control('voice').voiceAllowed!())
    await act(async()=>control('voice').onText!('Prepis'))
    await render()
    assert.equal(sent.length,2,'voice text is never sent automatically')
    assert.equal(session.text,'Prepis')
    await click('interview-send')
    assert.deepEqual(sent.at(-1),['Prepis',undefined,false])
    assert.ok(!nodes.has('interview-map-option'),'a voice greeting is sent without a second prompt')
    assert.deepEqual(maps,[])
    assert.ok(!nodes.has('ai-allow'),'one voice-first choice includes the follow-up message')
    await revoke()
    session.text='Bulevar oslobođenja 45, Novi Sad'
    choice='choose'
    await render()
    await click('interview-send')
    assert.ok(!nodes.has('interview-map-option'))
    const hint='Izbor možete promeniti u podešavanjima privatnosti.'
    const disclosure='LocationIQ dobija naziv mesta, adresu ili pin.'
    assert.equal(permissionText().split(hint).length-1,1)
    assert.doesNotMatch(permissionText(),/LocationIQ/)
    await act(async()=>control('ai-optional').onChange!(true))
    assert.equal(permissionText().split(hint).length-1,1,'one settings hint with the map selected')
    assert.equal(permissionText().split(disclosure).length-1,1)
    await click('ai-cancel')
    assert.deepEqual(maps,[],'cancel does not enable the search')
    await click('interview-send')
    assert.equal(control('ai-optional').checked,false)
    await act(async()=>control('ai-optional').onChange!(true))
    await grant()
    assert.equal(sent.length,4)
    assert.deepEqual(sent.at(-1),['Bulevar oslobođenja 45, Novi Sad',undefined,true])
    await render() // The fake map store has no subscription.
    assert.ok(!nodes.has('interview-map-option'),'the shared choice also hides the inline option')
    assert.deepEqual(maps,['assist'])
    choice='choose'
    session.text='Temerinska 40, Novi Sad'
    await render()
    assert.equal(control('interview-map-option').checked,false,'the check is opt-in before sending')
    assert.ok(!nodes.has('ai-allow'))
    await act(async()=>control('interview-map-option').onChange!(true))
    assert.equal(control('interview-map-option').checked,true)
    assert.equal(React.Children.toArray(control('interview-map-disclosure').children).join(''),disclosure+' '+hint)
    assert.equal(sent.length,4,'checking the inline option never submits')
    session.text='Temerinska 41, Novi Sad'
    await render()
    assert.equal(control('interview-map-option').checked,false,'another address cannot inherit a pending check')
    session.text='Temerinska 40, Novi Sad'
    await render()
    await click('interview-send')
    assert.deepEqual(maps,['assist','manual'])
    assert.deepEqual(sent.at(-1),['Temerinska 40, Novi Sad',undefined,false])
    await revoke()
    session.text=''
    session.pending={kind:'interview',packet:{requestId:'old',text:'address',locationAllowed:true}}
    session.issue={code:'INTERVIEW_UNKNOWN'}
    session.busy=true
    await render()
    await click('interview-retry')
    assert.deepEqual(retries,[false])
    assert.ok(!nodes.has('ai-allow'))
    session.unreceived=true
    await render()
    await click('interview-retry')
    await click('ai-cancel')
    assert.equal(retries.length,1)
    await click('interview-retry')
    await grant()
    assert.deepEqual(retries,[false,false],'replaying after opt-out stays manual without a second prompt')
    assert.deepEqual(maps,['assist','manual'])
    choice='assist'
    await render()
    await click('interview-retry')
    assert.deepEqual(retries,[false,false,true],'a valid choice can be re-used on a previously authorized packet')
    assert.equal(checks,0)
    await revoke()
    await click('interview-retry')
    await click('ai-allow')
    focused=false
    await render()
    await nextFrame()
    owner='b'
    focused=true
    await render()
    assert.ok(!nodes.has('interview-map-option') && !access.isAllowed('assistant'))
    assert.deepEqual(retries,[false,false,true])
    session.pending=undefined
    session.unreceived=false
    session.busy=false
    session.issue=undefined
    session.text='Lenke Dunđerski 8.'
    choice='choose'
    slow=true
    await render()
    await click('interview-send')
    await act(async()=>control('ai-optional').onChange!(true))
    await grant()
    assert.ok(release)
    assert.equal(sent.length,5,'nothing is sent before the location preference is saved')
    await act(async()=>release!(false))
    assert.equal(sent.length,5,'no unapproved transmission when storage fails')
    assert.equal(session.text,'Lenke Dunđerski 8.')
    await render()
    assert.equal(control('interview-map-option').checked,false)
    await act(async()=>control('interview-map-option').onChange!(true))
    await click('interview-send')
    session.text='Dopuna dok se čuva.'
    await render()
    await act(async()=>release!(true))
    assert.equal(sent.length,5,'a late permission cannot send the new text')
    assert.equal(session.text,'Dopuna dok se čuva.')
  } finally {
    await act(async()=>root.unmount())
    for (const key of ['window','document','IS_REACT_ACT_ENVIRONMENT','requestAnimationFrame','cancelAnimationFrame'])
      Reflect.deleteProperty(globalThis,key)
  }
})

test('a search choice belongs to a location turn or a protected address, never to the microphone',()=>{
  assert.equal(offerSearch('Ćao!'),false)
  assert.equal(offerSearch('Spremam časove preko interneta.'),false)
  assert.equal(offerSearch('Moj budžet je 5.000 dinara.'),false)
  assert.equal(offerSearch('Lenke Dunđerski 8'),true)
  assert.equal(offerSearch('Kod jezera',{missing:['address'],points:[]}),true)
  assert.equal(offerSearch('Kod pozorišta',undefined,{field:'places'}),true)
  assert.equal(offerSearch('',{missing:['pin'],points:[]}),false)
  assert.equal(offerSearch('U petak',{missing:['time'],points:[]}),false)
})
