import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as models from '../../src/messages/models.ts'
import * as refresh from '../../src/messages/refresh.ts'
import * as reply from '../../src/messages/reply.ts'
import * as support from '../../src/support/model.ts'
import * as logic from '../../src/account/logic.ts'

const require=createRequire(import.meta.url)
const noop=()=>null
type NodeProps={testID?:string;title?:string;end?:React.ReactNode;disabled?:boolean;loading?:boolean;children?:React.ReactNode;header?:React.ReactNode;footer?:React.ReactNode
  visible?:boolean;style?:object[];name?:string;avatarId?:string|null;size?:number;label?:string;selectable?:boolean
  value?:string;onChangeText?(s:string):void;accessibilityLabel?:string;detail?:string;mediaId?:string;onPress?():void;onLongPress?():void;onClose?():void}

// Real Room, useThread and bubbles. Supply the query snapshot directly and keep presence offline.
function mountRoom(width=320,fontScale=1.6,keyboardY?:number,compose=false,protect=false) {
  const viewport={width,height:568,fontScale}
  const insets={top:24,bottom:16,left:0,right:0}
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=require('react-dom/client').createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop})
  const mounted=new Set<NodeProps>()
  function widget(p:NodeProps) {
    React.useLayoutEffect(()=>{mounted.add(p);return ()=>{mounted.delete(p)}})
    return p.visible===false ? null : h(React.Fragment,null,p.header,p.end,React.Children.toArray(p.children).filter(React.isValidElement),p.footer)
  }
  const marker=(testID:string)=>()=>h(widget,{testID})
  const find=(id:string)=>[...mounted].filter(p=>p.testID===id)
  const text=(s:string)=>[...mounted].filter(p=>p.children===s)
  const t=(s:string)=>s
  const listener=()=>({remove:noop})
  const routes:string[]=[]
  let page:models.Thread
  const query:{isError?:boolean;error?:unknown;isFetching?:boolean;isFetchNextPageError?:boolean}={}
  const calls:{body:unknown;id:string}[]=[]
  let serial=0
  const actions:[string,Record<string,string>][]=[]
  const access={focused:true,enabled:true,reject:'',resets:0}
  const transport={send:async():Promise<{id:string;position:number}>=>{throw Object.assign(new Error(),{uncertain:true})}}
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'expo-router':{useIsFocused:()=>true,router:{push:(path:string)=>routes.push(path)}},
    'react-native':{View:widget,ScrollView:widget,StyleSheet:{create:(x:object)=>x},Platform:{OS:'android'},
      useWindowDimensions:()=>viewport,
      Keyboard:{metrics:()=>({screenY:keyboardY}),addListener:listener,dismiss:noop},
      AppState:{currentState:'active',addEventListener:listener},
      FlatList:({data,inverted,renderItem,ListFooterComponent}:import('react-native').FlatListProps<models.Post>)=>{
        assert.equal(inverted,true)
        assert.deepEqual(Array.from(data??[],item=>item.id),page.kind==='GROUP'||protect?page.posts.map(p=>p.id):['regular'])
        const separators={highlight:noop,unhighlight:noop,updateProps:noop}
        return h(React.Fragment,null,renderItem!({item:data![0],index:0,separators}),ListFooterComponent as React.ReactNode)
      }},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>insets},
    '@tanstack/react-query':{useQuery:()=>({}),useQueryClient:()=>({invalidateQueries:noop}),useInfiniteQuery:()=>({...query,data:{pages:[page]}})},
    '@/auth/account':{useAccount:()=>({account:{userId:page.owner?'owner':'worker'}})},
    '@/data/client':{backend:()=>({auth:{getSession:async()=>({error:true})}})},'expo-crypto':{randomUUID:()=>String(++serial)},
    '@/alerts/presence':{chatPresence:{enter:()=>noop,start:noop,showing:()=>false}},
    '@/ui/page':{Empty:marker('empty'),Screen:widget,Sheet:widget,Rule:noop,Loading:noop},'@/ui/controls':{IconButton:widget,Row:widget,T:widget,Touch:widget},
    '@/ui/art':{Art:marker('illustration')},'@/account/shared':{Portrait:widget,Retry:marker('retry')},'@/ui/loading':{ListLoading:marker('loading')},'@/ui/theme':{color:{}},
    '@/media':{VoicePlayer:widget,MediaPhoto:widget},
    '@/ui/icons':new Proxy({},{get:()=>noop}),'@/i18n':{useT:()=>t,useLocale:()=>({t,language:'sr-Latn'})},
    './models':models,'./reply':reply,'./refresh':refresh,'./composer':{Composer:marker('composer')},
  }
  function load(fileName:string) {
    const code=ts.transpileModule(readFileSync(new URL('../../src/messages/'+fileName,import.meta.url),'utf8'),{
      fileName,compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
    }).outputText
    const out:Record<string,unknown>={}
    new Function('exports','require',code)(out,(id:string)=>mocks[id]??{})
    return out
  }
  if (compose) {
    Object.assign(mocks['react-native']!,{TextInput:widget,ActivityIndicator:noop})
    Object.assign(mocks['@/account/shared']!,{useVisit:()=>()=>()=>true})
    Object.assign(mocks['@/ui/theme']!,{type:{body:{}}})
    Object.assign(mocks['@/ui/controls']!,{Notice:noop})
    Object.assign(mocks['@/media']!,{PhotoButton:({onReady}:{onReady:(id:string)=>void})=>
      h(widget,{testID:'pick-photo',onPress:()=>onReady('photo-local')}),VoiceRecorder:noop})
    mocks['./rpc']={Failure:Error,commit:async(op:string,body:Record<string,string>)=>{
      actions.push([op,body])
      if (op===access.reject) throw new Error('unavailable')
      return {id:body.userId??'receipt'}
    },commitMessage:(body:unknown,id:string)=>{
      calls.push({body,id})
      return transport.send()
    }}
    mocks['@/data/requests']=load('../data/requests.ts')
    mocks['@/data/rpc']={Failure:Error}
    mocks['@/jobs/problem']={issue:noop}
    mocks['./quote']=load('quote.tsx')
    mocks['./composer']=load('composer.tsx')
  }
  if (protect) {
    Object.assign(mocks['react-native']!,{Pressable:widget,Modal:widget,KeyboardAvoidingView:widget})
    Object.assign(mocks['@/ui/page']!,{Empty:widget})
    Object.assign(mocks['@/ui/controls']!,{Button:widget,LinkButton:widget,Check:widget,Field:widget,Notice:widget})
    Object.assign(mocks['@tanstack/react-query']!,{useQueryClient:()=>({invalidateQueries:noop,resetQueries:()=>{access.resets++}})})
    mocks['react-native-reanimated']={useReducedMotion:()=>true}
    mocks['@/data/errors']={explain:(_:unknown,e?:Error)=>e?.message}
    mocks['@/media/visible-photos']={resetPrivatePhotos:noop}
    mocks['./shared']={...mocks['@/account/shared']!,useContactChange:load('../account/shared.tsx').useContactChange}
    mocks['./person-dialog']=load('../account/person-dialog.tsx')
    mocks['@/support/access']={useAccessState:()=>access}
    mocks['./model']=mocks['@/support/model']=support
    mocks['./copy']=load('../support/copy.ts')
    mocks['@/support/editor']=load('../support/editor.tsx')
    mocks['@/account/block-dialog']=load('../account/block-dialog.tsx')
  }
  mocks['./bubble']=load('bubble.tsx')
  mocks['./use-thread']=load('use-thread.ts')
  const {Room}=load('room.tsx') as typeof import('../../src/messages/room.tsx')
  const note={text:'Mogu sutra.',at:'2026-12-22T12:00:00Z'}
  const {Sections}=load('../jobs/sections.tsx') as typeof import('../../src/jobs/sections.tsx')
  const navigation=(options?:()=>void)=>h(Sections,{current:'messages',sections:['overview','messages'],select:noop,options})
  const show=(next:models.Thread,id=next.id,embedded=false)=>act(async()=>{
    page=next
    root.render(h(Room,embedded?{id,navigation,groupId:page.taskId}:{id}))
  })
  const showProfile=(person:typeof author)=>act(async()=>{
    page=liveGroup
    Object.assign(mocks['expo-router']!,{useLocalSearchParams:()=>({id:person.id})})
    Object.assign(mocks['@/data/requests']!,{useRead:()=>({data:{person,ratings:[],work:null,completed:0}})})
    mocks['./logic.ts']=logic
    mocks['./shared.tsx']=mocks['./shared']
    mocks['./block-dialog']=mocks['@/account/block-dialog']
    const {PersonScreen}=load('../account/profile.tsx') as typeof import('../../src/account/profile.tsx')
    root.render(h(PersonScreen))
  })
  const close=async()=>{
    await act(async()=>root.unmount())
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT'])Reflect.deleteProperty(globalThis,key)
  }
  return {find,text,mounted,show,note,routes,close,viewport,insets,query,calls,transport,actions,access,showProfile}
}

test('the private introduction survives the first post without becoming a post or unlocking a reply',async()=>{
  const {find,text,mounted,show,note,close}=mountRoom()
  try {
    for (const owner of [true,false]) {
      const partner={id:owner?'worker':'owner',name:'Primer',avatarId:null,rating:null,reviews:0}
      const thread:models.Thread={id:'room',applicationId:'room',taskId:'task',kind:'APPLICATION',title:'Primer',owner,partner,
        writable:owner,waitingForOwner:!owner,canOpenTask:true,agreementId:null,members:null,last:null,posts:[],
        readThrough:0,unread:0,otherReadThrough:0,applicationNote:note}
      await show(thread)
      const lines=find('thread-application-note')
      assert.equal(lines.length,1)
      assert.equal(Object.assign({},...lines[0].style!).justifyContent==='flex-end',!owner)
      assert.equal([...mounted].some(p=>p.name===partner.name && p.size===33),owner)
      assert.equal(find('empty').length,0)
      assert.equal(find('composer').length,Number(owner))
      assert.equal(text('Možete odgovoriti kada vam se javi osoba koja je objavila zadatak.').length,Number(!owner))
      assert.equal(text('Poruka uz prijavu').length,1)
      assert.equal(text(note.text).length,1)
      const body=text(note.text)[0]
      assert.ok(body.selectable && !body.onPress && !body.onLongPress)
      assert.ok(![...mounted].some(p=>p.accessibilityLabel==='Pročitano'||p.accessibilityLabel==='Poslato'))
      await act(async()=>find('thread-menu')[0].onPress!())
      assert.ok(![...mounted].some(p=>p.label==='Prijavite poruku'||p.testID==='message-reply'))
      await act(async()=>[...mounted].find(p=>p.onClose)!.onClose!())

      const first:models.Post={id:'regular',position:1,mine:owner,author:{...partner,id:'owner'},kind:'TEXT',
        text:'Hvala.',at:'2026-12-22T12:01:00Z',durationMs:null,mediaId:null}
      await show({...thread,writable:true,waitingForOwner:false,last:first,posts:[first]})
      assert.equal(text(note.text).length,1)
      assert.equal(text(first.text!).length,1)
      assert.ok(text(first.text!)[0].onPress && find('composer').length===1)
      await show({...thread,kind:'AGREEMENT',agreementId:'active',writable:true,waitingForOwner:false})
      assert.equal(text(note.text).length,1)
      for (const next of [{...thread,applicationNote:undefined},{...thread,restricted:true},{...thread,kind:'GROUP' as const}]) {
        await show(next)
        assert.equal(text(note.text).length,0)
        if (next.kind==='GROUP') {
          assert.equal(find('empty').length,0)
          assert.equal(find('illustration').length,0)
          assert.equal(text('Poruke ovde vide učesnici grupe. Lične podatke razmenite privatno.').length,1)
        } else assert.equal(find('empty').length,1)
      }
      await show(thread,'different-room')
      assert.equal(text(note.text).length,0)
    }
  } finally { await close() }
})

const author={id:'sender',name:'Primer',avatarId:null,rating:null,reviews:0}
const voice:models.Post={id:'first',position:1,mine:false,author,kind:'MESSAGE_VOICE',text:null,
  mediaId:'sound-1',durationMs:5000,at:'2026-12-22T12:01:04Z'}
const group:models.Thread={id:'group',applicationId:null,taskId:'group',kind:'GROUP',title:'Selidba',owner:true,
  partner:null,writable:true,canOpenTask:true,agreementId:null,members:null,last:voice,posts:[voice],
  readThrough:1,unread:0,otherReadThrough:null}

const liveGroup:models.Thread={...group,members:['owner','worker','second'].map((id,i)=>({...author,id,owner:!i}))}

test('a group with posts stays visibly identified above a short keyboard viewport',async()=>{
  for(const [width,scale,y] of [[320,1,260],[360,2,330],[390,1,undefined]] as const) {
    const {find,text,mounted,show,close}=mountRoom(width,scale,y)
    try{
      await show(liveGroup)
      assert.equal(find('post-first').length,1)
      assert.equal(text('Poruke ovde vide učesnici grupe. Lične podatke razmenite privatno.').length,0)
      assert.equal(find('composer').length,1)
      assert.equal(text(y?'Grupa':'Zajednički razgovor').length,1)
      assert.equal(text(group.title).length,y?0:1)
      assert.ok([...mounted].some(p=>p.accessibilityLabel==='Selidba, Zajednički razgovor, Opcije razgovora'))
    } finally { await close() }
  }
})

test('a photo and its room header fit the same safe column after resizing',async()=>{
  const {show,mounted,find,viewport,insets,close}=mountRoom(390,1)
  const post:models.Post={...voice,kind:'MESSAGE_PHOTO',mediaId:'photo',durationMs:null}
  const thread={...group,posts:[post],last:post,members:['Ana','Una','Luka'].map((name,i)=>({...author,name,id:String(i),owner:i===0}))}
  const photo=()=>[...mounted].find(p=>p.mediaId==='photo')!
  const style=(p:NodeProps)=>Object.assign({},...[p.style].flat())
  const title=()=>[...mounted].find(p=>p.accessibilityLabel==='Selidba, Zajednički razgovor, Opcije razgovora')!
  try{
    await show(thread)
    assert.equal(style(photo()).width,251)
    insets.left=40
    await show(thread)
    const inner=(390-2*40-24)*.84-8 // column, list padding, bubble limit and photo padding
    assert.ok(style(photo()).width<=inner,'the image must fit inside the bubble')
    assert.equal([...mounted].filter(p=>p.size===22).length,3)
    await act(async()=>title().onPress!())
    assert.equal([...mounted].some(p=>p.label==='Učesnici razgovora'||p.children==='Učesnici razgovora'),true)
    await act(async()=>[...mounted].find(p=>p.onClose)!.onClose!())
    insets.left=0
    viewport.width=1280
    await show(thread)
    const room=find('room')[0]!
    const header=(room.header as React.ReactElement<NodeProps>).props
    for(const node of [room,header]){
      assert.equal(style(node).maxWidth,750)
      assert.equal(style(node).alignSelf,'center')
    }
    assert.equal(style(photo()).width,275)
    assert.ok(title().onPress)
    viewport.width=390
    await show(thread)
    assert.equal(style(photo()).width,251)
  } finally {await close()}
})

test('a low split window keeps a multiline draft, the bottom inset and access to group options',async()=>{
  for(const keyboardY of [undefined,260]){
    const {show,find,mounted,viewport,close}=mountRoom(640,1,keyboardY,true)
    const input=()=>find('message-input')[0]!
    const draft='Jedan\nDva\nTri\nČetiri\nPet\nŠest'
    try{
      await show(liveGroup)
      await act(async()=>input().onChangeText!(draft))
      viewport.height=240
      await show(liveGroup)
      assert.equal(Object.assign({},...input().style!).maxHeight,58)
      const bar=[...mounted].map(p=>Object.assign({},...[p.style].flat())).find(s=>s.marginTop===-4)!
      assert.equal(bar.marginBottom,keyboardY?-16:0)
      assert.equal(input().value,draft)
      assert.equal(find('message-send').length,1)
      assert.ok([...mounted].some(p=>p.accessibilityLabel==='Selidba, Zajednički razgovor, Opcije razgovora' && p.onPress))
      Object.assign(viewport,{width:320,height:568,fontScale:2})
      await show(liveGroup)
      assert.equal(Object.assign({},...input().style!).maxHeight,keyboardY?58:128)
      assert.equal(input().value,draft)
    } finally {await close()}
  }
})

test('the compact private header keeps the partner menu separate from the authorized group',async()=>{
  const {show,find,mounted,viewport,insets,routes,close}=mountRoom(390,1)
  const thread:models.Thread={...group,id:'direct',applicationId:'direct',kind:'AGREEMENT',agreementId:'job',
    owner:false,partner:author,posts:[],last:null}
  const contact=()=>[...mounted].find(p=>p.accessibilityLabel==='Primer, Privatan razgovor, Opcije razgovora')!
  try{
    viewport.height=320
    insets.right=48
    await show(thread,thread.id,true)
    const groupButton=find('thread-group')[0]!
    const target=Object.assign({},...[groupButton.style].flat())
    assert.ok(target.minHeight>=48 && target.minWidth>=48)
    await act(async()=>contact().onPress!())
    await act(async()=>[...mounted].find(p=>p.label===author.name)!.onPress!())
    assert.deepEqual(routes,['/osoba/sender'])
    viewport.width=1280
    await show(thread,thread.id,true)
    await act(async()=>find('thread-group')[0].onPress!())
    assert.deepEqual(routes,['/osoba/sender','/razgovor/group'])
    await show({...thread,restricted:true},thread.id,true)
    assert.equal(find('thread-group').length,0)
    assert.equal(contact(),undefined)
  } finally {await close()}
})

test('when two 320 dp columns fit, keep the agreement tabs and a reply on screen with the draft',async()=>{
  const {show,find,mounted,viewport,insets,text,close}=mountRoom(640,1,undefined,true)
  const post:models.Post={...voice,id:'regular',kind:'TEXT',text:'Termin?',mediaId:null,durationMs:null}
  const thread:models.Thread={...group,id:'direct',applicationId:'direct',kind:'AGREEMENT',agreementId:'job',
    owner:false,partner:author,posts:[post],last:post}
  const frame=Object.getOwnPropertyDescriptor(globalThis,'requestAnimationFrame')
  const snap=()=>{
    const header=(find('room')[0]!.header as React.ReactElement<NodeProps>).props
    const bar=[...mounted].map(p=>Object.assign({},...[p.style].flat())).find(s=>s.marginTop===-4)!
    return [Object.assign({},...[header.style].flat()).flexDirection,bar?.flexDirection]
  }
  try{
    globalThis.requestAnimationFrame=()=>0
    viewport.height=240
    await show(thread,thread.id,true)
    await act(async()=>text('Termin?')[0].onPress!())
    await act(async()=>find('message-reply')[0].onPress!())
    await act(async()=>find('message-input')[0].onChangeText!('Može sutra.'))
    assert.deepEqual(snap(),['row','row'])
    assert.equal(find('detail-messages').length,1)
    assert.equal(find('reply-preview').length,1)
    Object.assign(viewport,{width:740,fontScale:2})
    insets.right=50
    await show(thread,thread.id,true)
    assert.deepEqual(snap(),['row','row'])
    insets.right=51
    await show(thread,thread.id,true)
    assert.deepEqual(snap(),[undefined,undefined])
    assert.equal(find('message-input')[0].value,'Može sutra.')
    assert.equal(find('reply-preview').length,1)
    await act(async()=>find('cancel-reply')[0].onPress!())
    assert.equal(find('reply-preview').length,0)
    assert.equal(find('message-input')[0].value,'Može sutra.')
  } finally {
    if(frame)Object.defineProperty(globalThis,'requestAnimationFrame',frame)
    else Reflect.deleteProperty(globalThis,'requestAnimationFrame')
    await close()
  }
})

test('group portraits follow current visible members only, even if old messages stay in history',async()=>{
  const {find,show,close,mounted}=mountRoom(390,1)
  const members=['Una','Ognjen','Ana','Danilo'].map((name,i)=>({
    name,id:'p'+i,owner:i===0,avatarId:i===2?null:'av'+i,reviews:0,rating:null,
  }))
  const portraits=()=>[...mounted].filter(p=>p.name && members.some(m=>m.name===p.name))
    .map(p=>[p.name,p.avatarId]).sort()
  try{
    await show({...group,members:[{...members[0],name:null,id:'removed',avatarId:'old'},...members]})
    assert.equal(find('group-portraits').length,1)
    assert.deepEqual(portraits(),[['Ana',null],['Ognjen','av1'],['Una','av0']])
    await show({...group,members:members.slice(2)})
    assert.deepEqual(portraits(),[['Ana',null],['Danilo','av3']])
    await show({...group,members:members.slice(2),restricted:true})
    assert.equal(find('group-portraits').length,0)
    assert.deepEqual(portraits(),[])
    await show(group)
    assert.equal(find('group-portraits').length,0)
    assert.deepEqual(portraits(),[])
  } finally {await close()}
})

test('the report picker distinguishes recordings and only reports the selected current message',async()=>{
  const {find,mounted,show,close,routes}=mountRoom()
  const newer={...voice,id:'second',position:2,at:'2026-12-22T12:01:24Z',mediaId:'sound-2',durationMs:65000}
  const own={...voice,id:'own',mine:true,position:3,mediaId:'own-sound'}
  const action=(label:string)=>[...mounted].find(p=>p.label===label)!
  try{
    await show({...group,posts:[own,newer,voice],last:own})
    await act(async()=>find('thread-menu')[0].onPress!())
    await act(async()=>action('Prijavite poruku').onPress!())
    const rows=[...mounted].filter(p=>p.label==='Glasovna poruka')
    assert.equal(rows.length,2)
    for(const [i,post] of [newer,voice].entries()){
      const detail=rows[i].detail!
      assert.ok(detail.includes('Primer') && detail.includes(models.postTime(post.at,'sr-Latn')))
      assert.ok(detail.includes(reply.voiceTime(post.durationMs)))
      assert.ok(detail.includes(i===0?':24':':04'))
    }
    assert.deepEqual(routes,[])
    await act(async()=>rows[1].onPress!())
    assert.ok([...mounted].some(p=>p.mediaId==='sound-1'))
    assert.deepEqual(routes,[])
    await act(async()=>action('Prijavite poruku').onPress!())
    assert.deepEqual(routes,['/podrska?messageId=first'])
    await act(async()=>find('thread-menu')[0].onPress!())
    await act(async()=>action('Prijavite poruku').onPress!())
    const second=[...mounted].find(p=>p.detail?.endsWith('1:05'))
    assert.ok(second?.onPress)
    await act(async()=>second.onPress!())
    await show(group)
    assert.ok([...mounted].some(p=>p.children==='Ovaj sadržaj više nije dostupan.'))
    assert.ok(![...mounted].some(p=>p.mediaId==='sound-2'||p.label==='Prijavite poruku'))
    assert.deepEqual(routes,['/podrska?messageId=first'])
  } finally { await close() }
})

test('a group network refresh hides the draft and reuses the request only after an explicit retry',async()=>{
  const {show,find,close,query,calls}=mountRoom(390,1,undefined,true)
  const input=()=>find('message-input')[0]!
  try{
    await show(liveGroup)
    await act(async()=>input().onChangeText!('Proba'))
    await act(async()=>find('message-send')[0]!.onPress!())
    assert.equal(calls.length,1)
    Object.assign(query,{isError:true,error:{code:'NETWORK'}})
    await show(liveGroup)
    assert.equal(find('message-input').length+find('message-send').length,0)
    query.isFetching=true
    await show(liveGroup)
    assert.equal(find('message-input').length+find('message-send').length,0)
    Object.assign(query,{isError:false,isFetching:false,error:null})
    await show({...liveGroup,members:[...liveGroup.members!].reverse()})
    assert.equal(input().value,'Proba')
    assert.equal(find('message-send')[0]!.label,'Pošaljite ponovo')
    assert.equal(calls.length,1)
    await act(async()=>find('message-send')[0]!.onPress!())
    assert.equal(calls.length,2)
    assert.deepEqual(calls[1],calls[0])
  } finally {await close()}
})

test('a group attachment returns only to the same writable membership and account',async()=>{
  const {show,find,close,query,mounted,calls}=mountRoom(390,1,undefined,true)
  const attached=()=>[...mounted].some(n=>n.mediaId==='photo-local')
  try{
    for (const variant of ['same','closed','removed','denied','other','account']) {
      await show(liveGroup)
      await act(async()=>find('pick-photo')[0]!.onPress!())
      assert.ok(attached())
      Object.assign(query,{isError:true,error:{code:'NETWORK'}})
      await show(liveGroup)
      assert.ok(!attached())
      if (variant==='denied') {
        query.error={code:'UNAVAILABLE'}
        await show(liveGroup)
      }
      Object.assign(query,{isError:false,error:null})
      const restored=variant==='closed'?{...liveGroup,writable:false}:
        variant==='removed'?{...liveGroup,members:liveGroup.members!.slice(1)}:
        variant==='other'?{...liveGroup,id:'other',taskId:'other'}:
        variant==='account'?{...liveGroup,owner:false}:liveGroup
      await show(restored)
      assert.equal(attached(),variant==='same',variant)
      if (variant==='closed'||variant==='removed') assert.equal(find('message-input').length,0)
      await show({...liveGroup,writable:false})
      await show(liveGroup)
      assert.ok(!attached())
    }
    assert.deepEqual(calls,[])
  } finally {await close()}
})

test('a late success must not erase text retyped while the previous send was in flight',async()=>{
  const {show,find,close,query,transport,calls}=mountRoom(390,1,undefined,true)
  const frame=Object.getOwnPropertyDescriptor(globalThis,'requestAnimationFrame')
  const input=()=>find('message-input')[0]!
  try{
    globalThis.requestAnimationFrame=()=>0
    for(const room of [{...group,kind:'AGREEMENT' as const,id:'direct',applicationId:'direct',
      agreementId:'deal',partner:author,posts:[],last:null},liveGroup]) {
      const sent=Promise.withResolvers<{id:string;position:number}>()
      transport.send=()=>sent.promise
      await show(room)
      await act(async()=>input().onChangeText!('Da'))
      await act(async()=>find('message-send')[0]!.onPress!())
      await act(async()=>input().onChangeText!(''))
      await act(async()=>input().onChangeText!('Da'))
      Object.assign(query,{isError:true,error:{code:'NETWORK'}})
      await show(room)
      await act(async()=>sent.resolve({id:'post',position:2}))
      Object.assign(query,{isError:false,error:null})
      await show(room)
      assert.equal(input().value,'Da',room.kind)
    }
    assert.equal(calls.length,2)
  } finally {
    if (frame) Object.defineProperty(globalThis,'requestAnimationFrame',frame)
    else Reflect.deleteProperty(globalThis,'requestAnimationFrame')
    await close()
  }
})

const reporter={...author,id:'11111111-1111-4111-8111-111111111111'}
const incoming:models.Post={...voice,id:'22222222-2222-4222-8222-222222222222',
  author:reporter,kind:'TEXT',text:'Poruka za proveru',durationMs:null,mediaId:null}
const withPost={...liveGroup,last:incoming,posts:[incoming]}

test('only an explicit report of the current post precedes a separately confirmed block',async()=>{
  const {show,find,text,mounted,close,actions,access}=mountRoom(360,1,undefined,true,true)
  const press=(id:string)=>act(async()=>{
    const p=find(id)[0]
    assert.ok(p?.onPress && !p.disabled && !p.loading,id)
    p.onPress()
  })
  try{
    await show(withPost)
    await act(async()=>text(incoming.text!)[0]!.onLongPress!())
    await press('message-block')
    assert.ok(find('block-confirm').length)
    await press('block-report')
    await act(async()=>find('support-text')[0]!.onChangeText!('Probna prijava'))
    assert.deepEqual(actions,[])
    access.reject='support.create'
    await press('support-send')
    assert.equal(find('support-text')[0]!.value,'Probna prijava')
    assert.equal(find('block-reported').length,0)
    assert.equal(access.resets,0)
    access.reject=''
    await press('support-send')
    const expected=['support.create',{topic:'REPORT',messageId:incoming.id,text:'Probna prijava'}]
    assert.deepEqual(actions,[expected,expected])
    assert.equal(find('block-reported').length,1)
    assert.equal(find('block-report').length,0)
    access.reject='account.block'
    await press('block-confirm')
    assert.equal(find('block-reported').length,1)
    assert.equal(access.resets,0)
    access.reject=''
    await press('block-confirm')
    assert.deepEqual(actions.slice(2),Array(2).fill(['account.block',{userId:reporter.id}]))
    assert.equal(access.resets,1)
    assert.ok([...mounted].some(p=>p.title==='Osoba je blokirana.'))
    assert.equal(text(incoming.text!).length+find('block-dialog').length,0)
  } finally {await close()}
})

test('a private message permits immediate blocking, cancellation and removal of a stale target',async()=>{
  const {show,find,text,close,actions,access}=mountRoom(360,1,undefined,true,true)
  const direct:models.Thread={...withPost,id:'direct',kind:'AGREEMENT',applicationId:'direct',agreementId:'deal',
    members:null,partner:reporter}
  const open=async()=>{
    await act(async()=>text(incoming.text!)[0]!.onPress!())
    await act(async()=>find('message-block')[0]!.onPress!())
  }
  try {
    await show(direct)
    await open()
    await act(async()=>find('block-dialog-back')[0]!.onPress!())
    assert.deepEqual(actions,[])
    await open()
    await act(async()=>find('block-report')[0]!.onPress!())
    assert.equal(find('support-text').length,1)
    await show({...direct,posts:[],last:null})
    assert.equal(find('support-text').length+find('block-report').length+find('block-confirm').length,0)
    assert.equal(text(incoming.text!).length,0)
    assert.deepEqual(actions,[])
    await show({...direct,id:'another',applicationId:'another'})
    await open()
    await act(async()=>find('block-confirm')[0]!.onPress!())
    assert.deepEqual(actions,[['account.block',{userId:reporter.id}]])
    assert.equal(access.resets,1)
  } finally {await close()}
})

test('profile reporting links only the visible person and cancelling a report never delays a direct block',async()=>{
  const {showProfile,find,mounted,close,actions,access}=mountRoom(360,1,undefined,true,true)
  const press=(id:string)=>act(async()=>{
    const control=find(id)[0]
    assert.ok(control?.onPress && !control.disabled && !control.loading,id)
    control.onPress()
  })
  try {
    await showProfile(reporter)
    await press('public-profile-actions')
    await press('block-open')
    await press('block-report')
    await act(async()=>find('support-text')[0]!.onChangeText!('Provera profila'))
    await press('support-send')
    assert.deepEqual(actions,[['support.create',{topic:'REPORT',personId:reporter.id,text:'Provera profila'}]])
    assert.equal(find('block-reported').length,1)
    await press('block-dialog-back')
    assert.equal(access.resets,0)
    await press('public-profile-actions')
    await press('block-open')
    await press('block-report')
    await act(async()=>find('support-editor')[0]!.onClose!())
    assert.equal(find('block-reported').length,0)
    await press('block-confirm')
    assert.equal(actions.length,2)
    assert.deepEqual(actions[1],['account.block',{userId:reporter.id}])
    assert.ok([...mounted].some(p=>p.title==='Osoba je blokirana.'))
  } finally {await close()}
})
