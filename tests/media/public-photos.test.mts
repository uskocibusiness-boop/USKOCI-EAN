import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act,createElement as h } from 'react'
import ts from 'typescript'
import * as decisions from '../../src/media/photo-decisions.ts'
import type { DraftPhotos } from '../../src/interview/photos.tsx'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const empty=()=>null
type Result=decisions.PhotoResult
type Body={mediaIds:string[];publicMediaIds:string[]}
const row=(mediaId:string,state:Result['state']='ALLOW'):Result=>({mediaId,state,policy:'photo.1',
  reason:state==='ALLOW'?'OK':state==='BLOCK'?'CONTACT':null,retryAfter:null})
const code=(name:string)=>ts.transpileModule(readFileSync(new URL('../../src/'+name,import.meta.url),'utf8'),{
  fileName:name,compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
}).outputText
const hooks=code('media/use-photo-check.ts')
const gallery=code('interview/photos.tsx')

// Real React, both production hooks and the gallery. The picker, timers,
// storage and remote calls are replaced by controlled synthetic events.
async function fixture() {
  const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty,removeEventListener:empty})
  const events=new Set<(state:string)=>void>()
  const app={currentState:'active',addEventListener:(_name:string,fn:(state:string)=>void)=>{
    events.add(fn)
    return {remove:()=>events.delete(fn)}
  }}
  const calls:string[]=[]
  const writes:Array<Body & {id:string}>=[]
  const server=new Map<string,Result>()
  const remote={
    delay:false,
    review:async(id:string)=>row(id),
    status:async(ids:string[])=>ids.map(id=>server.get(id)??row(id,'UNREVIEWED')),
  }
  const page=React.createContext('')
  const buttons=new Map<string,()=>void>()
  function View(p:{testID?:string;children?:React.ReactNode;onLayout?:(event:unknown)=>void}) {
    React.useLayoutEffect(()=>{
      if (p.testID==='review-photos') p.onLayout?.({nativeEvent:{layout:{width:320}}})
    },[])
    return p.testID?.startsWith('review-photo-') && /^review-photo-\d+$/.test(p.testID)
      ? h(page.Provider,{value:p.testID},p.children) : p.children??null
  }
  function LinkButton(p:{onPress:()=>void}) {
    const id=React.useContext(page)
    React.useLayoutEffect(()=>{buttons.set(id,p.onPress);return ()=>{buttons.delete(id)}})
    return null
  }
  let uuid=0
  const mods:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{AppState:app,ActivityIndicator:empty,View,ScrollView:View,StyleSheet:{create:(s:unknown)=>s}},
    'expo-router':{useIsFocused:()=>true},'expo-crypto':{randomUUID:()=>String(++uuid)},
    '@/ui/controls':{LinkButton,T:empty,Touch:View,Notice:empty},'@/ui/theme':{color:{}},
    '@/ui/icons':{CheckCircleIcon:empty,XIcon:empty},'@/ui/page':{},'@/i18n':{useT:()=>String},
    '@/media':{MediaPhoto:empty,PhotoButton:empty},'@/media/photo-notice':{PhotoNotice:empty,useRetryTime:()=>0},
    '@/media/photo-decisions':decisions,'./photo-decisions':decisions,
    '@/data/edge':{invoke:async (route:string,data:{op:string;mediaId:string;mediaIds:string[];confirm:boolean;describe:boolean})=>{
      assert.equal(route,'photo-review')
      if(data.op==='statuses') {
        calls.push('status:'+data.mediaIds.join())
        return {items:await remote.status(data.mediaIds)}
      }
      assert.equal(data.op,'review')
      assert.equal(data.confirm,true)
      assert.equal(data.describe,false)
      calls.push(data.mediaId)
      const result=await remote.review(data.mediaId)
      if(result.mediaId===data.mediaId) server.set(data.mediaId,result)
      return result
    }},
  }
  const load=(source:string)=>{
    const out={}
    new Function('exports','require',source)(out,(id:string)=>mods[id])
    return out
  }
  mods['@/media/use-photo-check']=load(hooks)
  const {useDraftPhotos,ReviewPhotos}=load(gallery) as typeof import('../../src/interview/photos.tsx')
  let photos!:DraftPhotos,visible=true,busy=false,revision=1,draftId='A',saved:Body={mediaIds:[],publicMediaIds:[]}
  const mutate=(op:string,body:Body)=>{
    assert.equal(op,'drafts.photos')
    writes.push({id:draftId,...body})
    if (remote.delay) {busy=true;render();return}
    saved=body
    revision++
    render()
  }
  function Host() {
    const draft={id:draftId,version:revision,stage:'READY',role:'NEED',turns:[{chatMediaIds:['private']}],...saved,
      photoStates:saved.mediaIds.map(id=>server.get(id)??row(id,'UNREVIEWED'))}
    photos=useDraftPhotos({draft,busy,mutate,chatMediaIds:['editor']} as unknown as Parameters<typeof useDraftPhotos>[0],visible)
    return visible?h(ReviewPhotos,{photos}):null
  }
  function render(){root.render(h(Host))}
  await act(async()=>render())
  return {
    remote,server,calls,writes,buttons,get photos(){return photos},
    add:(ids:string[])=>act(async()=>photos.add(ids)),
    show:(value:boolean)=>act(async()=>{visible=value;render()}),
    open:(id:string,version:number,ids:string[])=>act(async()=>{
      draftId=id;revision=version;visible=true;busy=false;remote.delay=false;saved={mediaIds:ids,publicMediaIds:[]};render()
    }),
    resume:()=>act(async()=>{for(const state of ['background','active']){
      app.currentState=state
      for(const fn of events)fn(state)
    }}),
    close:async()=>{
      await act(async()=>root.unmount())
      assert.equal(events.size,0)
      for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,key)
    },
  }
}

test('a failed status read preserves only approved siblings and keeps private chat media out',async t=>{
  const app=await fixture()
  t.after(app.close)
  app.remote.review=async id=>{
    if(id==='offline')throw Error('offline')
    return row(id,id==='blocked'?'BLOCK':'ALLOW')
  }
  app.remote.status=async()=>{throw Error('unavailable')}
  await app.add(['private'])
  await app.add(['editor'])
  assert.equal(app.writes.length,0)
  await app.add(['ok','blocked','offline'])
  assert.deepEqual(app.calls,['ok','blocked','offline','status:offline'])
  assert.deepEqual(app.photos.attached,['ok'])
  assert.deepEqual(app.photos.unresolved,['blocked','offline'])
  assert.equal(app.photos.checks.known.blocked?.result.state,'BLOCK')
  assert.equal(app.writes.length,2)
  assert.deepEqual(app.writes[0]?.publicMediaIds,[])
  assert.deepEqual(app.writes[1]?.publicMediaIds,['ok'])
  await act(async()=>app.photos.remove('blocked'))
  await app.add(['replacement'])
  assert.deepEqual(app.photos.ids,['ok','offline','replacement'])
  assert.deepEqual(app.photos.attached,['ok','replacement'])
  assert.deepEqual(app.calls,['ok','blocked','offline','status:offline','replacement'])
})

test('a retry belongs to the actual page during a swipe, with no old index or stale action',async t=>{
  const app=await fixture()
  t.after(app.close)
  await app.open('A',2,['one','two'])
  const first=app.buttons.get('review-photo-0')
  const second=app.buttons.get('review-photo-1')
  assert.ok(first && second)
  await act(async()=>second())
  assert.deepEqual(app.calls,['two'])
  assert.deepEqual(app.photos.attached,['two'])
  await act(async()=>app.photos.remove('one'))
  await act(async()=>first())
  assert.deepEqual(app.calls,['two'])
  assert.deepEqual(app.photos.ids,['two'])
})

test('leaving unlocks chat, reopening reads only started IDs, late decisions never change the selection',async t=>{
  const app=await fixture()
  t.after(app.close)
  const waiting=Promise.withResolvers<void>()
  app.remote.review=async id=>{await waiting.promise;return row(id)}
  await app.add(['one','two','queued'])
  assert.equal(app.photos.busy,true)
  await app.show(false)
  assert.equal(app.photos.busy,false)
  app.server.set('two',row('two','BLOCK'))
  app.remote.status=async ids=>ids.map(id=>row(id))
  await app.show(true)
  assert.deepEqual(app.calls,['one','two','status:one'])
  assert.equal(app.photos.checks.known.one?.result.state,'ALLOW')
  assert.equal(app.photos.checks.known.two?.result.state,'BLOCK')
  await act(async()=>waiting.resolve())
  assert.equal(app.writes.length,1)
  assert.deepEqual(app.photos.attached,[])
  assert.deepEqual(app.calls,['one','two','status:one'])
})

test('slow results cannot unlock the next draft or overwrite a subsequent revision after returning',async t=>{
  const app=await fixture()
  t.after(app.close)
  const a=Promise.withResolvers<Result>(),b=Promise.withResolvers<Result>()
  app.remote.review=id=>id==='first'?a.promise:b.promise
  await app.add(['first'])
  await app.show(false)
  await app.open('B',1,[])
  await app.add(['second'])
  assert.equal(app.photos.busy,true)
  await act(async()=>a.resolve(row('first')))
  assert.equal(app.photos.busy,true)
  assert.deepEqual(app.photos.ids,['second'])
  await app.open('B',3,['replacement'])
  assert.equal(app.photos.busy,false)
  await act(async()=>b.resolve(row('second')))
  assert.deepEqual(app.photos.ids,['replacement'])
  assert.deepEqual(app.photos.attached,[])
  await app.open('A',4,['other'])
  assert.deepEqual(app.photos.unresolved,['other'])
  assert.deepEqual(app.writes.map(w=>[w.id,w.publicMediaIds]),[['A',[]],['B',[]]])
})

test('a brief interruption can check a batch once without resubmitting or assigning reordered results',async t=>{
  const app=await fixture()
  t.after(app.close)
  const wait=Promise.withResolvers<void>()
  app.remote.review=async id=>{await wait.promise;return row(id)}
  await app.add(['one','two'])
  app.remote.status=async ids=>ids.toReversed().map(id=>row(id))
  await app.resume()
  assert.deepEqual(app.calls,['one','two','status:one,two'])
  assert.equal(app.photos.checks.failure,true)
  assert.equal(app.photos.busy,false)
  await act(async()=>wait.resolve())
  assert.deepEqual(app.photos.attached,[])
  assert.deepEqual(app.photos.unresolved,['one','two'])
  assert.equal(app.writes.length,1)
})

test('after an uncertain write only the exact next revision in the same view can start the automatic review',async t=>{
  const app=await fixture()
  t.after(app.close)
  app.remote.delay=true
  await app.add(['late'])
  await app.open('A',3,['late'])
  assert.equal(app.calls.length,0)
  app.remote.delay=true
  await app.add(['second'])
  await app.open('A',4,['second','late'])
  assert.equal(app.calls.length,0)
  app.remote.delay=true
  await app.add(['closed'])
  await app.show(false)
  await app.open('A',5,['second','late','closed'])
  assert.equal(app.calls.length,0)
  app.remote.delay=true
  await app.add(['current'])
  await app.open('A',6,['second','late','closed','current'])
  assert.deepEqual(app.calls,['current'])
  assert.deepEqual(app.photos.attached,['current'])
})

test('a late picker cannot send a private image or release another upload after reopening',async t=>{
  const app=await fixture()
  t.after(app.close)
  const prior=app.photos
  await act(async()=>prior.uploading(true))
  await app.show(false)
  assert.equal(app.photos.busy,false)
  const chat=app.photos
  await app.show(true)
  const current=app.photos
  await act(async()=>{
    current.uploading(true)
    prior.add(['old'])
    prior.uploading(false)
    chat.add(['private'])
  })
  assert.equal(app.photos.busy,true)
  assert.equal(app.writes.length,0)
  assert.equal(app.calls.length,0)
  await act(async()=>current.uploading(false))
  assert.equal(app.photos.busy,false)
})
