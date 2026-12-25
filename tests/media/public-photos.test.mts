import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act,createElement as h } from 'react'
import ts from 'typescript'
import * as photoPages from '../../src/media/use-photo-pages.ts'
import * as decisions from '../../src/media/photo-decisions.ts'
import { aiChoices } from '../../src/privacy/ai-state.ts'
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
const controls=code('media/controls.tsx')
const permissions=code('privacy/ai.tsx')

// Real React, gallery, picker button and shared choice hooks. Native APIs,
// storage and remote calls are replaced by controlled synthetic events.
async function fixture(granted=true,held?:string[]) {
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
  const cache={}
  let raw=granted?'["photos"]':null
  const vault={getItem:async()=>raw,setItem:async(_key:string,value:string)=>{raw=value},removeItem:async()=>{raw=null}}
  const frames=new Map<number,()=>void>()
  let frame=0
  Object.assign(globalThis,{
    requestAnimationFrame:(fn:()=>void)=>{frames.set(++frame,fn);return frame},
    cancelAnimationFrame:(id:number)=>frames.delete(id),
  })
  let settings!:ReturnType<typeof import('../../src/privacy/ai.tsx').useAiChoice>
  const choice={
    requests:0,picks:0,next:['picked'],chat:[] as string[],decisions:[] as boolean[],
    answer:async(allow:boolean)=>{
      const press=buttons.get(allow?'ai-allow':'ai-cancel')
      assert.ok(press)
      await act(async()=>press())
      await act(async()=>{for (const [id,fn] of frames) {frames.delete(id);fn()}})
    },
    revoke:()=>act(async()=>settings.revoke('photos')),
  }
  const server=new Map<string,Result>()
  const remote={
    delay:false,
    review:async(id:string)=>row(id),
    status:async(ids:string[])=>ids.map(id=>server.get(id)??row(id,'UNREVIEWED')),
  }
  const page=React.createContext('')
  const buttons=new Map<string,()=>void>()
  type Widget={testID?:string;children?:React.ReactNode;onLayout?:(event:unknown)=>void
    accessibilityElementsHidden?:boolean;importantForAccessibility?:string;accessibilityValue?:{now:number}
    onContentSizeChange?(width:number,height:number):void
    onMomentumScrollEnd?(e:{nativeEvent:{contentOffset:{x:number};layoutMeasurement:{width:number}}}):void
    onAccessibilityAction?(event:{nativeEvent:{actionName:string}}):void
    ref?:React.Ref<{scrollTo:(position:{x:number})=>void}>}
  const galleryViews=new Map<string,Widget>()
  let offset=0
  function View(p:Widget) {
    React.useImperativeHandle(p.ref,()=>({scrollTo:({x}:{x:number})=>{offset=x}}),[])
    React.useLayoutEffect(()=>{
      const key=p.testID
      if (!key?.startsWith('review-photo-') && key!=='review-photos') return
      galleryViews.set(key,p)
      return ()=>{galleryViews.delete(key)}
    })
    React.useLayoutEffect(()=>{
      if (p.testID==='review-photos') p.onLayout?.({nativeEvent:{layout:{width:320}}})
    },[])
    return p.testID?.startsWith('review-photo-') && /^review-photo-\d+$/.test(p.testID)
      ? h(page.Provider,{value:p.testID},p.children) : p.children??null
  }
  function LinkButton(p:{onPress:()=>void;testID?:string}) {
    const current=React.useContext(page)
    const id=p.testID && /^(ai-|chat-photos-)/.test(p.testID) ? p.testID : current
    React.useLayoutEffect(()=>{buttons.set(id,p.onPress);return ()=>{buttons.delete(id)}})
    return null
  }
  function Sheet(p:{title:string;footer:React.ReactNode;children:React.ReactNode}) {
    assert.equal(p.title,'Fotografije uz zadatak')
    React.useLayoutEffect(()=>{choice.requests++},[])
    return h(React.Fragment,null,p.children,p.footer)
  }
  function Touch(p:{testID?:string;onPress:()=>void;disabled?:boolean}) {
    React.useLayoutEffect(()=>{
      if (p.testID!=='media-pick-photo' || p.disabled) return
      buttons.set('picker',p.onPress)
      return ()=>{buttons.delete('picker')}
    })
    return null
  }
  let uuid=0
  const mods:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    '@/media/use-photo-pages':photoPages,
    'react-native':{AppState:app,ActivityIndicator:empty,Keyboard:{dismiss:empty},View,ScrollView:View,StyleSheet:{create:(s:unknown)=>s}},
    'expo-router':{useIsFocused:()=>true,useFocusEffect:(fn:()=>()=>void)=>React.useEffect(fn,[fn])},
    'expo-crypto':{randomUUID:()=>String(++uuid)},'expo-audio':{RecordingPresets:{HIGH_QUALITY:{}}},
    '@/data/client':{vault,backend:()=>({auth:{onAuthStateChange:()=>({data:{subscription:{unsubscribe:empty}}})}})},
    '@tanstack/react-query':{useQueryClient:()=>cache},'@/auth/account':{useAccount:()=>({account:{userId:'synthetic'}})},
    './ai-state.ts':{aiChoices},
    '../../supabase/functions/media/format':{},'@/ui/art':{Art:empty},
    './client':{pickPhotos:async(kind:string)=>{
      assert.equal(kind,'TASK_PHOTO')
      choice.picks++
      return {ids:choice.next,sizes:{}}
    }},
    '@/ui/controls':{Button:LinkButton,LinkButton,T:empty,Touch,Notice:empty},'@/ui/theme':{color:{}},
    '@/ui/icons':{CheckCircleIcon:empty,XIcon:empty},'@/ui/page':{Sheet},'@/i18n':{useT:()=>String},
    '@/media/photo-notice':{PhotoNotice:empty,useRetryTime:()=>0},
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
  const ai=load(permissions) as typeof import('../../src/privacy/ai.tsx')
  mods['@/privacy/ai']=ai
  mods['@/media']={MediaPhoto:empty,PhotoButton:(load(controls) as typeof import('../../src/media/controls.tsx')).PhotoButton}
  const {useDraftPhotos,ReviewPhotos,AddPhotos,ChatPhotosComposer}=load(gallery) as typeof import('../../src/interview/photos.tsx')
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
    settings=ai.useAiChoice()
    const draft={id:draftId,version:revision,stage:'READY',role:'NEED',turns:[{chatMediaIds:['private']}],...saved,
      photoStates:saved.mediaIds.map(id=>server.get(id)??row(id,'UNREVIEWED'))}
    const addChatPhotos=(ids:string[])=>{choice.chat.push(...ids);return true}
    photos=useDraftPhotos({draft,busy,mutate,addChatPhotos,chatMediaIds:held?undefined:['editor'],
      heldPhotos:held?{ids:held}:undefined,resolvePhotos:(keep:boolean)=>choice.decisions.push(keep)
    } as unknown as Parameters<typeof useDraftPhotos>[0],visible)
    return visible?h(ReviewPhotos,{photos}):held?h(ChatPhotosComposer,{photos}):h(AddPhotos,{photos,chat:true})
  }
  function render(){root.render(h(Host))}
  await act(async()=>render())
  return {
    remote,server,calls,writes,buttons,choice,get photos(){return photos},galleryViews,get offset(){return offset},
    pick:()=>act(async()=>{const press=buttons.get('picker');assert.ok(press);press()}),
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
      for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT','requestAnimationFrame','cancelAnimationFrame']) Reflect.deleteProperty(globalThis,key)
    },
  }
}

test('held private photos use the existing composer without picking, reviewing, sending or publishing',async t=>{
  const app=await fixture(false,['unsent'])
  t.after(app.close)
  await app.show(false)
  assert.deepEqual(app.photos.held,['unsent'])
  assert.deepEqual(app.photos.pendingChatIds,[])
  const keep=app.buttons.get('chat-photos-keep')
  const drop=app.buttons.get('chat-photos-drop')
  assert.ok(keep && drop)
  assert.deepEqual(app.choice.decisions,[])
  await act(async()=>keep())
  await act(async()=>drop())
  await app.show(true)
  await act(async()=>keep())
  assert.deepEqual(app.choice.decisions,[true,false])
  assert.equal(app.choice.picks+app.choice.requests+app.calls.length+app.writes.length,0)
})
test('public photos ask before the picker, cancellation stops there and approval covers later additions',async t=>{
  const app=await fixture(false)
  t.after(app.close)
  await app.pick()
  assert.equal(app.choice.requests,1)
  assert.equal(app.choice.picks,0)
  await app.choice.answer(false)
  assert.equal(app.choice.picks,0)
  assert.deepEqual(app.calls,[])
  assert.deepEqual(app.writes,[])
  await app.pick()
  await app.choice.answer(true)
  assert.deepEqual(app.calls,['picked'])
  assert.deepEqual(app.photos.attached,['picked'])
  app.choice.next=['another']
  await app.pick()
  assert.equal(app.choice.requests,2)
  assert.equal(app.choice.picks,2)
  assert.deepEqual(app.calls,['picked','another'])
  assert.deepEqual(app.photos.attached,['picked','another'])
})

test('leaving the prompt cancels the public action and the private chat picker needs no public choice',async t=>{
  const app=await fixture(false)
  t.after(app.close)
  await app.pick()
  assert.ok(app.buttons.has('ai-allow'))
  await app.show(false)
  assert.equal(app.buttons.has('ai-allow'),false)
  app.choice.next=['chat-only']
  await app.pick()
  assert.deepEqual(app.choice.chat,['chat-only'])
  await app.show(true)
  assert.equal(app.buttons.has('ai-allow'),false)
  assert.equal(app.choice.picks,1)
  assert.equal(app.choice.requests,1)
  assert.deepEqual(app.calls,[])
  assert.deepEqual(app.writes,[])
})

test('withdrawal halts queued reviews, allows old results and gates a fresh manual attempt',async t=>{
  const app=await fixture()
  t.after(app.close)
  const wait=Promise.withResolvers<void>()
  app.remote.review=async id=>{await wait.promise;return row(id)}
  app.choice.next=['started','also-started','queued']
  await app.pick()
  assert.deepEqual(app.calls,['started','also-started'])
  await app.choice.revoke()
  await act(async()=>wait.resolve())
  assert.deepEqual(app.calls,['started','also-started'])
  assert.deepEqual(app.photos.attached,[])
  assert.equal(app.photos.checks.known.queued?.result.state,'UNREVIEWED')
  await act(async()=>app.photos.retry('started'))
  assert.deepEqual(app.photos.attached,['started'])
  assert.equal(app.choice.requests,0)
  await act(async()=>app.photos.retry('queued'))
  await app.choice.answer(false)
  assert.deepEqual(app.calls,['started','also-started'])
  await act(async()=>app.photos.retry('queued'))
  await app.choice.answer(true)
  assert.deepEqual(app.calls,['started','also-started','queued'])
  assert.deepEqual(app.photos.attached,['started','queued'])
})

test('withdrawal while saving stops automatic analysis and still permits status-only recovery',async t=>{
  const app=await fixture()
  t.after(app.close)
  app.remote.delay=true
  await app.pick()
  await app.choice.revoke()
  await app.open('A',2,['picked'])
  assert.deepEqual(app.calls,[])
  assert.deepEqual(app.photos.attached,[])
  app.server.set('old',row('old','PENDING'))
  await app.open('B',2,['old'])
  assert.deepEqual(app.calls,['status:old'])
  app.server.set('old',row('old'))
  await act(async()=>app.photos.retry('old'))
  assert.deepEqual(app.calls,['status:old','status:old'])
  assert.deepEqual(app.photos.attached,['old'])
  assert.equal(app.choice.requests,0)
})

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

test('a screen reader reaches the visible gallery page only and can move without changing the draft',async t=>{
  const app=await fixture()
  t.after(app.close)
  await app.open('A',2,['one','two','three'])
  const pages=()=>app.galleryViews.get('review-photo-pages')!
  const move=(actionName:string)=>act(async()=>pages().onAccessibilityAction!({nativeEvent:{actionName}}))
  const check=(index:number)=>{
    assert.equal(app.offset,320*index)
    assert.equal(pages().accessibilityValue?.now,index+1)
    for (let i=0;i<3;i++) {
      const item=app.galleryViews.get('review-photo-'+i)!
      assert.equal(item.accessibilityElementsHidden,i!==index)
      assert.equal(item.importantForAccessibility,i===index?'auto':'no-hide-descendants')
    }
  }
  check(0)
  await move('decrement');check(0)
  await move('increment');check(1)
  await move('increment');check(2)
  await move('increment');check(2)
  await move('decrement');check(1)
  assert.deepEqual(app.writes,[])
  assert.deepEqual(app.calls,[])
})

test('the same draft photo survives a resized strip, old scroll events and reordering',async t=>{
  const app=await fixture()
  t.after(app.close)
  await app.open('A',2,['one','two','three'])
  const pages=()=>app.galleryViews.get('review-photo-pages')!
  const resize=(width:number)=>act(async()=>{
    app.galleryViews.get('review-photos')!.onLayout!({nativeEvent:{layout:{width}}})
  })
  const content=(width:number)=>act(async()=>{
    app.galleryViews.get('review-photo-strip')!.onContentSizeChange?.(width,300)
  })
  await act(async()=>pages().onAccessibilityAction!({nativeEvent:{actionName:'increment'}}))
  await resize(640)
  await content(1920)
  await resize(320)
  await content(960)
  await act(async()=>app.galleryViews.get('review-photo-strip')!.onMomentumScrollEnd!({
    nativeEvent:{contentOffset:{x:640},layoutMeasurement:{width:640}},
  }))
  assert.equal(pages().accessibilityValue?.now,2)
  assert.equal(app.offset,320)
  await resize(0)
  await resize(400)
  await content(1200)
  assert.equal(app.offset,400)
  await app.open('A',3,['three','one','two'])
  assert.equal(pages().accessibilityValue?.now,3)
  assert.equal(app.offset,800)
  assert.deepEqual(app.writes,[])
  assert.deepEqual(app.calls,[])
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
