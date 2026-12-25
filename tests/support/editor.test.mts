// Actual task menu, support editor, labels and report boundaries. All
// identifiers, fields, uploads, routes and command receipts stay in memory.
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as model from '../../src/support/model.ts'
import * as offer from '../../src/jobs/offer.ts'
import * as deadline from '../../src/jobs/deadline.ts'
import * as theme from '../../src/ui/theme.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const taskId='11111111-1111-4111-8111-111111111111',photo='22222222-2222-4222-8222-222222222222'
type Control={
  testID?:string; variant?:string; label?:string; title?:string; text?:string; kind?:string; value?:string; hint?:string; placeholder?:string
  disabled?:boolean; editable?:boolean; keyboard?:boolean; loading?:boolean; children?:React.ReactNode;footer?:React.ReactNode
  accessibilityRole?:string; accessibilityValue?:{text?:string}; accessibilityState?:{checked?:boolean;expanded?:boolean}
  pointerEvents?:string; keyboardShouldPersistTaps?:string; onLayout?(event:{nativeEvent:{layout:{height:number}}}):void
  onBusyChange?(busy:boolean):void; onReady?(id:string):void; onChangeText?(value:string):void; onFocus?():void
  onPress?():void; onClose?():void
}

test('a single support topic with an editable message and keyboard-aware send',async suite=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const active=new Set<Control>()
  function widget(p:Control) {
    React.useLayoutEffect(()=>{active.add(p);return ()=>{active.delete(p)}})
    return h(React.Fragment,null,...React.Children.toArray([p.children,p.footer]).filter(React.isValidElement))
  }
  const find=(id:string)=>[...active].find(p=>p.testID===id || p.label===id || p.kind===id)
  const get=(id:string)=>{const item=find(id);assert.ok(item,id);return item}
  const words=()=>[...active].map(p=>p.text??(typeof p.children==='string'?p.children:'')).join(' ')
  const press=(id:string)=>act(async()=>{
    const p=get(id)
    assert.ok(p.onPress && !p.disabled && !p.loading,id)
    p.onPress()
  })
  const radios=()=>[...active].filter(p=>p.accessibilityRole==='radio')
  const write=(text:string)=>act(async()=>get('support-text').onChangeText!(text))
  const topic=()=>get('support-topic').accessibilityValue?.text
  let route='',key=0,closed=0,keyboard=true,here=true
  const calls:[string,object][]=[],receipts:string[]=[],discarded:string[]=[]
  class Failure extends Error {uncertain=true}
  const command={
    pending:false,error:undefined as Error|undefined,
    clear:()=>{command.error=undefined},
    run:async(op:string,params:object)=>{calls.push([op,params]);return {id:'receipt'}},
  }
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:widget,StyleSheet:{create:(styles:object)=>styles},Keyboard:{dismiss:()=>{keyboard=false}}},
    'expo-router':{router:{push:(path:string)=>{route=path}}},
    '@/account/shared':{useVisit:()=>()=>()=>here},'@/i18n':{useT:()=>String,useLocale:()=>({t:String,language:'sr-Latn'})},
    '@/data/requests':{useCommand:()=>command},'@/data/rpc':{Failure},'@/data/errors':{explain:noop},
    '@/ui/icons':new Proxy({},{get:()=>noop}),'@/ui/theme':theme,'@/ui/page':{Sheet:widget,Rule:noop},
    '@/ui/controls':{T:widget,Row:widget,Check:widget,Touch:widget,Button:widget,IconButton:widget,Notice:widget,Field:widget,LinkButton:widget},
    '@/media':{PhotoButton:widget,MediaPhoto:widget,discardMedia:async(id:string)=>{discarded.push(id)}},
    './model':model,'./offer':offer,'./deadline.ts':deadline,'./card':{Fact:widget},'./problem':{issue:noop},
  }
  function load(file:string,expose='') {
    const source=readFileSync(new URL('../../src/'+file,import.meta.url),'utf8')
    const code=ts.transpileModule(source+'\n'+expose,{fileName:file,compilerOptions:{
      module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022}}).outputText
    const result={}
    new Function('exports','require',code)(result,(id:string)=>mocks[id]??{})
    return result
  }
  mocks['./copy']=load('support/copy.ts')
  const {Editor}=load('support/editor.tsx') as typeof import('../../src/support/editor.tsx')
  const {TaskOptions}=load('jobs/details.tsx','export {TaskOptions}') as {
    TaskOptions:React.ComponentType<{job:{mine:boolean;id:string};visible:boolean;close:()=>void;reload:()=>void}>
  }
  let props!:React.ComponentProps<typeof Editor>
  const render=()=>act(async()=>root.render(h(Editor,{key,...props})))
  const open=async(params:Record<string,string>)=>{
    const target=model.reportTarget(params)
    assert.ok(target)
    key++
    props={draft:{action:'create',target},blocked:false,onClose:()=>{closed++},onSent:id=>receipts.push(id)}
    await render()
  }
  try {
    await suite.test('owner actions stay separate from map and help, and require a fresh decision',async()=>{
      const task={id:taskId,mine:true,state:'OPEN',mode:'ON_SITE',free:1,people:1,version:3,
        title:'Montaža police',places:[{}],closesAt:null}
      let exits=0
      const menu=async(patch:object={},fresh=true)=>{
        if (fresh) key++
        await act(async()=>root.render(h(TaskOptions,{key,job:{...task,...patch},visible:true,
          close:()=>{exits++},reload:noop})))
      }
      await menu()
      assert.equal(get('task-options').title,'Opcije zadatka')
      assert.deepEqual([...active].filter(p=>p.onPress).map(p=>p.testID),['task-map','task-support','task-cancel'])
      await press('task-map')
      assert.equal(route,'/zadaci?selectedId='+taskId)
      await menu()
      await press('task-cancel')
      assert.equal(get('task-options').title,'Otkazujete zadatak?')
      assert.equal(get('task-confirm').label,'Otkažite zadatak')
      assert.equal(get('task-confirm').variant,'destructive')
      assert.equal(get('task-back').variant,'secondary')
      assert.ok(words().includes(task.title) && words().includes('Sve prijave se zatvaraju.'))
      await press('task-back')
      assert.ok(!find('task-confirm') && get('task-map'))
      await press('task-cancel')
      await menu({state:'CLOSED'},false)
      assert.ok(!find('task-confirm') && get('task-reopen') && !find('task-map'))
      await menu({people:2})
      assert.ok(get('task-close') && !find('task-cancel'))
      await press('task-close')
      assert.equal(get('task-options').title,'Zatvarate prijave?')
      assert.ok(words().includes('Postojeći dogovori ostaju otvoreni.'))
      await menu({state:'CLOSED'})
      await press('task-reopen')
      assert.equal(get('task-options').title,'Ponovo otvarate prijave?')
      assert.equal(get('task-confirm').variant,'primary')
      await menu({mine:false})
      assert.ok(get('task-map') && !find('task-cancel'))
      for (const patch of [{mode:'REMOTE'},{places:[]},{restricted:true},{closesAt:'2000-01-01T00:00:00Z'}]) {
        await menu(patch)
        assert.ok(!find('task-map') && get('task-support'))
      }
      assert.deepEqual(calls,[])
      await menu()
      await press('task-cancel')
      await press('task-confirm')
      assert.equal(exits,2)
      assert.deepEqual(calls.splice(0),[['tasks.cancel',{id:taskId,version:3,confirm:true}]])
      const returned={state:'CLOSED',free:3,people:3,agreementCount:2,version:6}
      await menu(returned)
      assert.deepEqual([...active].filter(p=>p.onPress).map(p=>p.testID),['task-reopen','task-support','task-cancel'])
      assert.equal(get('task-cancel').label,'Otkažite zadatak')
      await press('task-cancel')
      assert.equal(get('task-options').title,'Otkazujete zadatak?')
      assert.equal(get('task-confirm').label,'Otkažite zadatak')
      assert.equal(get('task-confirm').variant,'destructive')
      assert.ok(words().includes(task.title) && words().includes('ne možete poništiti'))
      await press('task-back')
      assert.ok(get('task-reopen') && get('task-cancel'))
      await press('task-cancel')
      await menu({...returned,version:7},false)
      assert.ok(!find('task-confirm') && get('task-cancel'))
      await press('task-cancel')
      await menu({...returned,version:7,free:1},false)
      assert.ok(!find('task-confirm') && get('task-reopen') && !find('task-cancel'))
      assert.deepEqual(calls,[])
      await menu(returned)
      await press('task-reopen')
      assert.equal(get('task-confirm').label,'Ponovo otvorite prijave')
      await press('task-confirm')
      assert.deepEqual(calls.splice(0),[['tasks.reopen',{id:taskId,version:6,confirm:true}]])
      await menu(returned)
      await press('task-cancel')
      await press('task-confirm')
      assert.deepEqual(calls.splice(0),[['tasks.cancel',{id:taskId,version:6,confirm:true}]])
    })
    await suite.test('the menu distinguishes the owner’s support request from a report on someone else’s task',async()=>{
      for (const mine of [true,false]) {
        await act(async()=>root.render(h(TaskOptions,{job:{id:taskId,mine},visible:true,close:noop,reload:noop})))
        assert.equal(get('task-support').label,mine?'Pomoć i podrška':'Prijavite nepravilnost')
        await press('task-support')
        assert.equal(route.split('?')[0],'/podrska')
        await open(Object.fromEntries(new URLSearchParams(route.split('?')[1])))
        assert.equal(get('support-editor').title,'Podrška · Zadatak')
        assert.equal(get('support-editor').keyboard,true)
        assert.equal(topic(),mine?'Pomoć oko usluge':'Prijava sadržaja')
        assert.equal(get('support-topic').accessibilityState?.expanded,false)
        assert.equal(radios().length,0)
        assert.ok(!words().includes('Kako možemo da pomognemo?'))
        assert.equal(words().includes('Prijavljena osoba'),!mine)
      }
    })
    await suite.test('changing the topic keeps the text, context and attachment without auto-submitting',async()=>{
      assert.match(get('support-text').hint!,/5 znakova.*lozinke i kodove/)
      await write(' 1234 ')
      assert.ok(get('support-send').disabled)
      await act(async()=>get('SUPPORT_PHOTO').onBusyChange!(true))
      assert.ok(get('support-topic').disabled)
      await act(async()=>{
        get('SUPPORT_PHOTO').onBusyChange!(false)
        get('SUPPORT_PHOTO').onReady!(photo)
      })
      assert.ok(get('support-send').disabled,'a photo does not replace the five characters')
      await write('  Poruka  ')
      await press('support-topic')
      assert.equal(keyboard,false)
      assert.equal(radios().length,5)
      assert.equal(radios().filter(p=>p.accessibilityState?.checked).length,1)
      assert.ok(get('support-topic-REPORT').accessibilityState?.checked)
      await press('support-topic-TECHNICAL')
      assert.equal(topic(),'Problem u aplikaciji')
      assert.equal(get('support-text').value,'  Poruka  ')
      assert.ok(!words().includes('Prijavljena osoba'))
      get('Uklonite fotografiju')
      assert.deepEqual(discarded,[])
      assert.equal(radios().length,0)
      await press('support-topic')
      await press('support-topic-SAFETY')
      assert.match(words(),/neposrednoj opasnosti/)
      await press('support-topic')
      await press('support-topic-PRIVACY')
      assert.match(words(),/ispravku ili uklanjanje/)
      await press('support-topic')
      await press('support-topic-REPORT')
      await press('support-topic')
      await act(async()=>{keyboard=true;get('support-text').onFocus!()})
      assert.equal(radios().length,0)
      assert.deepEqual(calls,[])
      await press('support-send')
      assert.ok(keyboard)
      assert.deepEqual(calls,[['support.create',{topic:'REPORT',taskId,text:'Poruka',mediaId:photo}]])
      assert.deepEqual(receipts,['receipt'])
    })
    await suite.test('a technical interruption opens a blank, unlinked editor awaiting an explicit report',async()=>{
      const requests=calls.length
      const params={topic:'TECHNICAL'}
      assert.deepEqual(model.reportTarget(params),{kind:null,fields:{},topic:'TECHNICAL'})
      await open(params)
      assert.equal(topic(),'Problem u aplikaciji')
      assert.equal(get('support-text').value,'')
      assert.ok(get('support-send').disabled && !find('Uklonite fotografiju'))
      assert.ok(!words().includes('600 znakova'))
      await write('Nema odgovora.')
      assert.equal(calls.length,requests,'opening and typing must not contact support')
    })
    await suite.test('general help, user, agreement and assistant reports keep the permitted choices only',async()=>{
      await open({})
      assert.equal(topic(),'Pomoć oko usluge')
      await press('support-topic')
      assert.equal(radios().length,4)
      assert.ok(!find('support-topic-REPORT'))
      await press('support-topic')
      assert.equal(radios().length,0)
      await open({personId:taskId})
      assert.equal(topic(),'Prijava korisnika')
      await open({agreementId:taskId})
      assert.equal(topic(),'Problem u dogovoru')
      await open({draftId:taskId,turnId:photo,segment:'afterMap'})
      assert.ok(!find('support-topic') && !find('SUPPORT_PHOTO'))
      assert.match(words(),/600 znakova/)
      await press('support-send')
      assert.deepEqual(calls.at(-1),['support.create',{topic:'SAFETY',draftId:taskId,turnId:photo,
        segment:'afterMap',text:'Prijavljujem neprimeren odgovor pomoćnika.'}])
      assert.deepEqual(discarded,[])
    })
    await suite.test('pending, offline, stale and uncertain responses cannot change a locked submission',async()=>{
      await open({reviewId:taskId,authorId:photo})
      await write('Ocena')
      for(const field of ['blocked','stale'] as const) {
        props[field]=true
        await render()
        assert.equal(get('support-send').disabled,true)
        props[field]=false
      }
      command.pending=true
      await render()
      get('support-editor').onClose!()
      assert.equal(closed,0)
      assert.ok(get('support-send').loading)
      command.pending=false
      command.error=new Failure()
      await render()
      assert.equal(get('support-send').label,'Pokušajte ponovo')
      assert.ok(get('support-topic').disabled && !get('support-text').editable && get('SUPPORT_PHOTO').disabled)
      await write('unexpected late edit')
      assert.equal(get('support-text').value,'Ocena')
      here=false
      await press('support-send')
      assert.deepEqual(calls.at(-1),['support.create',{topic:'REPORT',reviewId:taskId,authorId:photo,text:'Ocena'}])
      assert.equal(receipts.length,2,'a response from a prior visit cannot navigate')
    })
    await suite.test('the real support sheet keeps send reachable when a keyboard shrinks the available height',async()=>{
      command.clear()
      here=true
      keyboard=true
      Object.assign(mocks['react-native'] as object,{
        Modal:widget,Pressable:widget,ScrollView:widget,KeyboardAvoidingView:widget,
        useWindowDimensions:()=>({width:320,height:580,fontScale:1.6}),
      })
      Object.assign(mocks,{
        'react-native-gesture-handler':{GestureDetector:widget,GestureHandlerRootView:widget,usePanGesture:noop},
        'react-native-safe-area-context':{useSafeAreaInsets:()=>({top:20,bottom:10,left:0,right:0})},
        'react-native-reanimated':{__esModule:true,default:{View:widget},useReducedMotion:()=>true,useAnimatedStyle:noop,
          useSharedValue:(value:number)=>({get:()=>value,set:noop})},
        './controls':mocks['@/ui/controls'],'./theme':theme,
      })
      Object.assign(mocks['@/ui/page'] as object,load('ui/page.tsx'))
      await open({messageId:taskId})
      await write('Primer')
      const containsSend=(node:React.ReactNode):boolean=>React.Children.toArray(node).some(n=>
        React.isValidElement<Control>(n) && (n.props.testID==='support-send' || containsSend(n.props.children)))
      for (const height of [480,190,460,210]) {
        const viewport=[...active].find(p=>p.pointerEvents==='box-none')
        assert.ok(viewport?.onLayout)
        await act(async()=>viewport.onLayout!({nativeEvent:{layout:{height}}}))
        const scroll=[...active].find(p=>p.keyboardShouldPersistTaps==='handled')
        assert.ok(scroll)
        assert.equal(containsSend(scroll.children),height<300,'the footer scrolls only in a short viewport')
        assert.equal(get('support-text').value,'Primer')
        assert.ok(!get('support-send').disabled)
      }
      await press('support-send')
      assert.ok(keyboard)
      assert.deepEqual(calls.at(-1),['support.create',{topic:'REPORT',messageId:taskId,text:'Primer'}])
    })
  } finally {
    await act(async()=>root.unmount())
    for (const name of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,name)
  }
})
