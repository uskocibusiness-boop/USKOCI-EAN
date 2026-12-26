import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as models from '../../src/messages/models.ts'
import * as refresh from '../../src/messages/refresh.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
type Item={testID?:string; children?:React.ReactNode; header?:React.ReactNode; title?:string; art?:string; accessibilityLiveRegion?:string; weight?:string
  accessibilityLabel?:string; accessibilityState?:{selected:boolean}; accessibilityHint?:string; label?:string
  style?:{flexDirection?:string;flexWrap?:string;minWidth?:number;minHeight?:number}
  value?:string; placeholder?:string; maxLength?:number; onPress?():void; onChangeText?(value:string):void}
type Request={taskId?:string;unread:boolean;query?:string}

test('main and task conversations keep one search input and an independent, reversible unread filter',async()=>{
  const env={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  env.defaultView={document:env,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:env.defaultView,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:env,addEventListener:noop,removeEventListener:noop})
  const controls=new Map<string,Item>()
  let mounts=0,focuses=0
  const screen={width:320,fontScale:1.6}
  const insets={left:0,right:0}
  const page={isError:false,isFetching:false}
  let settled:string|undefined
  const input=React.forwardRef<{focus:()=>void},Item>((p,ref)=>{
    React.useImperativeHandle(ref,()=>({focus:()=>{focuses++}}))
    React.useLayoutEffect(()=>{mounts++},[])
    return h(view,p)
  })
  function view(p:Item) {
    const id=p.testID
    React.useLayoutEffect(()=>{
      if (!id) return
      assert.ok(!controls.has(id),'duplicate '+id)
      controls.set(id,p)
      return ()=>{controls.delete(id)}
    })
    return h(React.Fragment,null,p.header,p.children)
  }
  function flat(p:{data:models.Conversation[];renderItem:(row:{item:models.Conversation})=>React.ReactNode
    ListHeaderComponent?:React.ReactNode;ListEmptyComponent?:React.ReactNode}) {
    return h(React.Fragment,null,p.ListHeaderComponent,
      p.data.length?p.data.map(item=>h(React.Fragment,{key:item.id},p.renderItem({item}))):p.ListEmptyComponent)
  }
  const get=(id:string)=>{const item=controls.get(id);assert.ok(item,id);return item}
  const press=async(id:string)=>act(async()=>get(id).onPress!())
  const write=async(value:string)=>act(async()=>get('messages-search').onChangeText!(value))
  const unread:models.Conversation={id:'offer',taskId:'task',title:'Prevod',owner:true,writable:true,kind:'AGREEMENT',
    partner:null,applicationId:'offer',agreementId:'contract',last:null,unread:127,readThrough:0,
    canOpenTask:true,otherReadThrough:0}
  const read={...unread,id:'read',title:'Selidba',unread:0}
  const routes:string[]=[]
  let request:Request,items:models.Conversation[]=[unread,read]
  const usePages=(op:string,body:Request)=>{
    assert.equal(op,'messages.list')
    request=body
    return {...page,items:items.filter(row=>(!body.unread || row.unread>0) && row.title.includes(body.query??''))}
  }
  const ThreadCounts=React.createContext(new Map<string,number>())
  const t=(s:string)=>s
  const copy=(p:Item)=>h(view,{...p,children:null,title:String(p.children),
    testID:p.testID??(p.children==='Nepročitane'?'unread-label':undefined)})
  const controlsModule={T:copy,LinkButton:view,IconButton:(p:Item)=>h(view,{...p,testID:p.testID??p.label}),Touch:view,Row:view}
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:view,FlatList:flat,TextInput:input,StyleSheet:{create:(v:unknown)=>v},useWindowDimensions:()=>screen},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>insets},
    'expo-router':{useIsFocused:()=>true,router:{push:(url:string)=>routes.push(url)}},
    '@/alerts/use-activity':{ThreadCounts},'@/i18n':{useT:()=>t,useLocale:()=>({language:'sr-Latn',t})},
    '@/ui/icons':{EnvelopeSimpleIcon:(p:Item)=>h(view,{...p,testID:'envelope'}),XIcon:noop,MagnifyingGlassIcon:noop},
    '@/ui/theme':{color:{}},'./theme':{color:{},type:{body:{}}},
    '@/ui/page':{Screen:view,Empty:(p:Item)=>view({...p,testID:'empty'})},'@/account/shared':{Portrait:noop,Retry:()=>h(view,{testID:'retry'})},
    '@/ui/loading':{ListLoading:()=>h(view,{testID:'loading'})},
    '@/ui/controls':controlsModule,'./controls':controlsModule,
    '@/data/pages':{usePages,useTerm:(text:string)=>settled??text.trim()},'./models':models,'./refresh':refresh,
  }
  function load<T>(file:string) {
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+file,import.meta.url),'utf8'),{
      fileName:file,compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
    }).outputText
    const out={}
    new Function('exports','require',code)(out,(name:string)=>modules[name]??{})
    return out as T
  }
  modules['@/ui/search']=modules['./search']=load('ui/search.tsx')
  modules['@/ui/main-header']=load('ui/main-header.tsx')
  modules['./use-results']=load('messages/use-results.ts')
  const {Messages,Inbox}=load<typeof import('../../src/messages/inbox.tsx')>('messages/inbox.tsx')
  const render=async()=>act(async()=>root.render(h(ThreadCounts.Provider,
    {value:new Map(items.filter(it=>it.unread).map(it=>[it.id,it.unread]))},h(Messages))))
  try {
    await render()
    assert.ok(controls.has('messages-unread-mark'))
    assert.ok(!controls.has('all-conversations') && !controls.has('open-search'))
    assert.equal(get('messages-tools').style?.flexDirection,'row')
    assert.notEqual(get('messages-tools').style?.flexWrap,'wrap')
    assert.equal(get('unread-only').style?.minWidth,48)
    assert.equal(get('unread-only').style?.minHeight,48)
    assert.equal(get('messages-search').accessibilityLabel,'Ime ili zadatak')
    assert.equal(get('messages-search').placeholder,'Traži')
    assert.equal(get('messages-search').maxLength,100)
    assert.equal(get('envelope').weight,'regular')
    assert.equal(get('unread-only').accessibilityHint,'Prikažite samo nepročitane poruke')
    assert.match(get('thread-offer').accessibilityLabel!,/Nepročitane poruke 127/)
    await press('unread-only')
    assert.ok(get('unread-only').accessibilityState?.selected)
    assert.equal(get('envelope').weight,'bold')
    assert.ok(!controls.has('unread-label'))
    assert.equal(get('unread-only').accessibilityHint,'Uključite i pročitane razgovore')
    assert.ok(!controls.has('thread-read') && !controls.has('messages-unread-mark'))
    // Each layout keeps the same input, state, text and accessible filter.
    Object.assign(screen,{width:360,fontScale:1.15})
    await render()
    assert.ok(controls.has('unread-label') && !controls.has('envelope'))
    await write(' Selidba ')
    Object.assign(screen,{width:900,fontScale:2})
    await render()
    assert.ok(controls.has('unread-label') && !controls.has('envelope'))
    assert.equal(get('messages-search').placeholder,'Ime ili zadatak')
    Object.assign(screen,{width:540,fontScale:2})
    Object.assign(insets,{left:54,right:0})
    await render()
    assert.ok(controls.has('envelope') && !controls.has('unread-label'))
    assert.equal(get('unread-only').accessibilityLabel,'Nepročitane poruke')
    assert.ok(get('unread-only').accessibilityState?.selected)
    assert.equal(get('messages-search').value,' Selidba ')
    assert.equal(mounts,1)
    Object.assign(screen,{width:320,fontScale:2})
    insets.left=0
    await render()
    assert.deepEqual(request!,{query:'Selidba',unread:true,taskId:undefined})
    assert.equal(get('messages-no-match').title,'Nema nepročitanih poruka za ovu pretragu')
    assert.equal(get('messages-reset').label,'Uključite i pročitane razgovore')
    await press('messages-reset')
    assert.equal(get('messages-search').value,' Selidba ')
    assert.deepEqual(request!,{query:'Selidba',unread:false,taskId:undefined})
    await press('thread-read')
    assert.deepEqual(routes,['/razgovor/read'])
    await press('unread-only')
    await press('Obrišite pretragu')
    assert.equal(focuses,1)
    assert.equal(mounts,1)
    assert.deepEqual(request!,{query:undefined,unread:true,taskId:undefined})
    assert.ok(controls.has('thread-offer') && !controls.has('thread-read'))
    items=[read]
    await render()
    assert.equal(get('messages-no-match').title,'Nema nepročitanih poruka')
    assert.equal(get('messages-no-match').accessibilityLiveRegion,'polite')
    assert.equal(get('messages-reset').label,'Svi razgovori')
    assert.ok(!controls.has('empty'))
    await press('messages-reset')
    assert.ok(!controls.has('messages-unread-mark') && controls.has('thread-read'))
    await write('Prevod')
    assert.equal(get('messages-no-match').title,'Nema razgovora za ovaj izbor')
    assert.equal(get('messages-reset').label,'Svi razgovori')
    await press('messages-reset')
    assert.equal(get('messages-search').value,'')
    assert.ok(controls.has('thread-read'))
    assert.equal(mounts,1)
    // A filtered miss should never look like a new inbox, a pending request or an access failure.
    items=[]
    await render()
    assert.equal(get('empty').title,'Još nema poruka')
    assert.equal(get('empty').art,'chat')
    assert.ok(!controls.has('messages-reset'))
    settled=''
    await write('Zanati')
    assert.ok(controls.has('loading') && !controls.has('messages-no-match'))
    settled=undefined
    page.isFetching=true
    await render()
    assert.ok(controls.has('loading') && !controls.has('messages-reset'))
    page.isFetching=false
    page.isError=true
    await render()
    assert.ok(controls.has('retry') && !controls.has('messages-reset'))
    page.isError=false
    await render()
    await press('messages-reset')
    assert.equal(get('messages-search').value,'')
    items=[read]
    await act(async()=>root.render(h(ThreadCounts.Provider,{value:new Map([['other-task',7]])},
      h(Inbox,{taskId:'task',hasGroup:true}))))
    assert.ok(controls.has('task-group') && controls.has('messages-search') && !controls.has('open-search'))
    assert.ok(!controls.has('messages-unread-mark'))
    assert.equal(get('messages-search').accessibilityLabel,'Ime ili zadatak')
    assert.equal(get('messages-search').placeholder,'Traži')
    assert.equal(get('messages-search').maxLength,120)
    await press('unread-only')
    assert.deepEqual(request!,{query:undefined,unread:true,taskId:'task'})
    assert.ok(!controls.has('task-group') && get('unread-only').accessibilityState?.selected)
    await write('Selidba')
    await press('messages-reset')
    assert.deepEqual(request!,{query:'Selidba',unread:false,taskId:'task'})
    await press('Obrišite pretragu')
    assert.equal(focuses,2)
    assert.equal(mounts,2)
    assert.ok(controls.has('task-group'))
  } finally {
    await act(async()=>root.unmount())
    for(const key of ['window','IS_REACT_ACT_ENVIRONMENT'])Reflect.deleteProperty(globalThis,key)
  }
})
