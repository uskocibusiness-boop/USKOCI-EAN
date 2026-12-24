import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as models from '../../src/messages/models.ts'
import * as refresh from '../../src/messages/refresh.ts'
import * as reply from '../../src/messages/reply.ts'

const require=createRequire(import.meta.url)
const noop=()=>null
type NodeProps={testID?:string;children?:React.ReactNode;header?:React.ReactNode;footer?:React.ReactNode
  visible?:boolean;style?:object[];name?:string;size?:number;label?:string;selectable?:boolean
  accessibilityLabel?:string;onPress?():void;onLongPress?():void;onClose?():void}

// Real Room, useThread and bubbles. Supply the query snapshot directly and keep presence offline.
test('the private introduction survives the first post without becoming a post or unlocking a reply',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=require('react-dom/client').createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop})
  const mounted=new Set<NodeProps>()
  function widget(p:NodeProps) {
    React.useLayoutEffect(()=>{mounted.add(p);return ()=>{mounted.delete(p)}})
    return p.visible===false ? null : h(React.Fragment,null,p.header,React.Children.toArray(p.children).filter(React.isValidElement),p.footer)
  }
  const marker=(testID:string)=>()=>h(widget,{testID})
  const find=(id:string)=>[...mounted].filter(p=>p.testID===id)
  const text=(s:string)=>[...mounted].filter(p=>p.children===s)
  const t=(s:string)=>s
  const listener=()=>({remove:noop})
  let page:models.Thread
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'expo-router':{useIsFocused:()=>true},
    'react-native':{View:widget,ScrollView:widget,StyleSheet:{create:(x:object)=>x},Platform:{OS:'android'},
      useWindowDimensions:()=>({width:320,height:568,fontScale:1.6}),Keyboard:{metrics:noop,addListener:listener,dismiss:noop},
      AppState:{currentState:'active',addEventListener:listener},
      FlatList:({data,inverted,renderItem,ListFooterComponent}:import('react-native').FlatListProps<models.Post>)=>{
        assert.equal(inverted,true)
        assert.deepEqual(Array.from(data??[],item=>item.id),['regular'])
        const separators={highlight:noop,unhighlight:noop,updateProps:noop}
        return h(React.Fragment,null,renderItem!({item:data![0],index:0,separators}),ListFooterComponent as React.ReactNode)
      }},
    '@tanstack/react-query':{useQuery:()=>({}),useQueryClient:noop,useInfiniteQuery:()=>({data:{pages:[page]}})},
    '@/auth/account':{useAccount:()=>({account:{userId:page.owner?'owner':'worker'}})},
    '@/data/client':{backend:()=>({auth:{getSession:async()=>({error:true})}})},'expo-crypto':{randomUUID:()=>'fixture'},
    '@/alerts/presence':{chatPresence:{enter:()=>noop,start:noop,showing:()=>false}},
    '@/ui/page':{Empty:marker('empty'),Screen:widget,Sheet:widget,Rule:noop},'@/ui/controls':{IconButton:widget,Row:widget,T:widget,Touch:widget},
    '@/ui/art':{Art:noop},'@/account/shared':{Portrait:widget},'@/ui/theme':{color:{}},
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
  mocks['./bubble']=load('bubble.tsx')
  mocks['./use-thread']=load('use-thread.ts')
  const {Room}=load('room.tsx') as typeof import('../../src/messages/room.tsx')
  const note={text:'Mogu sutra.',at:'2026-12-22T12:00:00Z'}
  const show=(next:models.Thread,id=next.id)=>act(async()=>{page=next;root.render(h(Room,{id}))})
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
        assert.ok(!text(note.text).length && find('empty').length===1)
      }
      await show(thread,'different-room')
      assert.equal(text(note.text).length,0)
    }
  } finally { await act(async()=>root.unmount()) }
})
