import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as photoPages from '../../src/media/use-photo-pages.ts'
import * as photos from '../../src/media/photo-decisions.ts'
import * as worker from '../../src/account/worker.ts'
import type {WorkProfile} from '../../src/account/models.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
type Widget={
  accessibilityLabel?:string;end?:React.ReactNode;onClose?():void
  testID?:string;children?:React.ReactNode;footer?:React.ReactNode;visible?:boolean;disabled?:boolean
  label?:string;loading?:boolean;mediaId?:string;kind?:string;limit?:number
  onReady?(ids:string[]):void;onPress?():void;onBack?():void
  ref?:React.Ref<{scrollTo:()=>void}>
  onLayout?(e:{nativeEvent:{layout:{width:number}}}):void
  onAccessibilityAction?(e:{nativeEvent:{actionName:string}}):void
  accessibilityValue?:{now:number}
}
class Failure extends Error {
  code:string
  uncertain:boolean
  constructor(code:string,uncertain=false){super(code);this.code=code;this.uncertain=uncertain}
}
const work=(ids:string[],active=true):WorkProfile=>({
  userId:'owner',active,version:4,bio:null,services:[],areas:[],radiusKm:null,photoIds:ids,
})

// Mount the editor, the shared photo viewer, the actual review queue and
// idempotent command hook. Replace native widgets and the two transports.
test('work photos belong to an explicit selection and publication',async suite=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const controls=new Set<Widget>()
  function widget(p:Widget){
    React.useLayoutEffect(()=>{controls.add(p);return ()=>{controls.delete(p)}})
    React.useImperativeHandle(p.ref,()=>({scrollTo:noop}))
    return p.visible===false?null:h(React.Fragment,null,p.end,p.children,p.footer)
  }
  const get=(id:string)=>[...controls].find(p=>p.testID===id)
  const find=(id:string)=>{const item=get(id);assert.ok(item,id);return item}
  const fire=(fn:()=>void)=>act(async()=>{fn()})
  const press=(id:string)=>fire(()=>{const item=find(id);assert.ok(!item.disabled && !item.loading,id);item.onPress!()})
  let id=0,closed=0,network=false,lostReview=false
  let current=work(['old'])
  let publicView={person:{id:'owner'},work:{active:true,photoIds:['old']}}
  const discarded:string[]=[],refreshes:string[]=[]
  const sent:{op:string;body:unknown;request:string}[]=[]
  const checks:{op:string;mediaId?:string;confirm?:boolean;describe?:boolean;mediaIds?:string[]}[]=[]
  const cache={
    cancelQueries:noop,
    invalidateQueries:({queryKey}:{queryKey:string[]})=>refreshes.push(queryKey[0]!),
    setQueryData:([key]:string[],change:(data:unknown)=>unknown)=>{
      if(key==='work.profile') current=change(current) as WorkProfile
      else if(key==='work.person') publicView=change(publicView) as typeof publicView
      else assert.fail('unexpected cache change')
    },
  }
  const rpc={Failure,commit:async(op:string,body:{mediaIds:string[];version:number},request:string)=>{
    sent.push({op,body,request})
    if(network) throw new Failure('NETWORK',true)
    if(op==='work.resume' || op==='work.pause') return {id:'owner',version:body.version+1}
    return {id:'owner',photoIds:body.mediaIds,version:body.version}
  }}
  const result=(mediaId:string)=>({policy:'photo.1',mediaId,state:mediaId==='denied'?'BLOCK':'ALLOW',
    reason:mediaId==='denied'?'OTHER':'OK',retryAfter:null})
  const t=(text:string,values?:{n:number})=>text.replace('{n}',String(values?.n))
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    '@/media/use-photo-pages':photoPages,
    'react-native':{View:widget,Modal:widget,ScrollView:widget,StyleSheet:{create:(v:object)=>v},
      useWindowDimensions:()=>({width:320,height:568,fontScale:1.6}),
      AppState:{currentState:'active',addEventListener:()=>({remove:noop})}},
    'expo-router':{useIsFocused:()=>true},'react-native-reanimated':{useReducedMotion:()=>true},
    'expo-crypto':{randomUUID:()=>String(++id)},'@tanstack/react-query':{useQueryClient:()=>cache},
    './rpc':rpc,'@/data/rpc':rpc,'@/data/errors':{explain:noop},
    '@/data/edge':{invoke:async(route:string,body:typeof checks[number])=>{
      assert.equal(route,'photo-review')
      checks.push(body)
      if(lostReview) throw new Failure('NETWORK',true)
      return body.op==='statuses'?{items:body.mediaIds!.map(result)}:result(body.mediaId!)
    }},
    '@/i18n':{useT:()=>t,useLocale:()=>({language:'sr-Latn',t})},'@/ui/theme':{color:{}},
    '@/ui/controls':{T:noop,Button:widget,IconButton:widget,LinkButton:widget,Touch:widget,Notice:noop,Row:widget},
    '@/ui/icons':new Proxy({},{get:()=>noop}),'@/ui/page':{Screen:widget,Sheet:widget,Rule:noop},
    '@/ui/loading':{Reveal:widget},'@/ui/art':{Art:noop},'@/jobs/problem':{issue:noop},
    '@/auth/account':{useAccount:()=>({account:{userId:'owner',profile:{},preferences:{}}})},
    '@/interview/home-resume':{invalidateInterview:noop},
    './shared.tsx':{Section:widget,Group:widget,Portrait:noop,useVisit:noop},
    './service-capacity':{CapacityHelp:noop,CapacityDeclaration:noop,capacityConfirmed:()=>true},
    '@/media':{MediaPhoto:widget,PhotoButton:(p:Widget)=>h(widget,{...p,testID:p.testID??'picker'}),
      discardMedia:async (id:string)=>{discarded.push(id)}},
    '@/media/photo-notice':{PhotoNotice:noop,useRetryTime:()=>0},
    './photo-decisions':photos,'@/media/photo-decisions':photos,'./worker.ts':worker,
  }
  function load(name:string){
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+name,import.meta.url),'utf8'),{
      fileName:name,compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
    }).outputText
    const exports={}
    new Function('exports','require',code)(exports,(key:string)=>mocks[key]??{})
    return exports
  }
  mocks['@/data/requests']={...load('data/requests.ts'),useRead:(op:string)=>({
    data:op==='work.profile'?current:[],isFetching:false,isPending:false,
  })}
  mocks['@/media/use-photo-check']=load('media/use-photo-check.ts')
  mocks['@/jobs/photos']=load('jobs/photos.tsx')
  const gallery=load('account/work-photos.tsx') as typeof import('../../src/account/work-photos.tsx')
  mocks['./work-photos']=gallery
  const {WorkPhotoEditor}=gallery
  const {WorkScreen}=load('account/work.tsx') as typeof import('../../src/account/work.tsx')
  let initial=current
  const render=()=>fire(()=>root.render(h(WorkPhotoEditor,{initial,current,refreshing:false,
    refresh:async()=>current,onClose:()=>{closed++}})))
  async function start(profile=work(['old'])){
    await fire(()=>root.render(null))
    current=initial=profile
    publicView={person:{id:profile.userId},work:{active:profile.active,photoIds:profile.active?profile.photoIds!:[]}}
    sent.length=checks.length=discarded.length=refreshes.length=closed=0
    network=lostReview=false
    await render()
    await fire(()=>find('work-tiles').onLayout!({nativeEvent:{layout:{width:278}}}))
  }
  const pick=(...ids:string[])=>fire(()=>find('picker').onReady!(ids))
  try{
    await suite.test('the first plus opens the picker directly and dismissing discards just the new selection',async()=>{
      current=work([])
      await fire(()=>root.render(h(WorkScreen)))
      assert.equal(find('work-photos-edit').limit,6)
      assert.ok(!get('work-photos-editor'))
      await fire(()=>find('work-photos-edit').onReady!(['first','second']))
      assert.ok(get('work-photos-editor'))
      await fire(()=>find('work-tiles').onLayout!({nativeEvent:{layout:{width:360}}}))
      assert.equal(find('picker').limit,4)
      assert.ok(get('work-photo-1') && get('work-photos-check'))
      assert.ok(!get('work-photos-save'))
      assert.equal(checks.length,0)
      await press('work-photo-remove-0')
      await fire(()=>find('work-photos-editor').onClose!())
      assert.deepEqual(discarded,['first','second'])
      assert.equal(sent.length,0)
      assert.ok(!get('work-photos-editor'))
    })
    await suite.test('only fresh photos are reviewed, then a separate double tap commits both files once',async()=>{
      await start()
      assert.equal(find('picker').limit,5)
      assert.equal(find('picker').kind,'TASK_PHOTO')
      await pick('new')
      assert.equal(checks.length,0)
      assert.ok(!get('work-photos-save'))
      assert.ok(!get('job-photo-position'))
      await press('work-photo-1')
      assert.ok(get('job-photo-viewer'))
      await fire(()=>find('job-photo-viewer').onBack!())
      await press('work-photos-check')
      assert.deepEqual(checks.map(c=>[c.op,c.mediaId,c.confirm,c.describe]),[['review','new',true,false]])
      assert.equal(sent.length,0)
      assert.equal(find('work-photos-save').label,'Objavite radove')
      const save=find('work-photos-save').onPress!
      await fire(()=>{save();save()})
      assert.equal(closed,1)
      assert.equal(sent.length,1)
      assert.equal(sent[0]?.op,'work.photos')
      assert.deepEqual(sent[0]?.body,{version:4,previousIds:['old'],mediaIds:['old','new'],confirm:true})
      assert.deepEqual(current.photoIds,['old','new'])
      assert.equal(current.version,4)
      assert.deepEqual(publicView.work.photoIds,current.photoIds)
      assert.deepEqual(refreshes,['work.profile','work.person'])
      await fire(()=>root.render(null))
      assert.deepEqual(discarded,[])
    })
    await suite.test('removal is staged, cancelling discards only uploads that were never saved',async()=>{
      await start()
      assert.equal(find('work-photo-remove-0').accessibilityLabel,'Uklonite fotografiju, Fotografija 1')
      await press('work-photo-remove-0')
      await pick('b','c','d','e','f','g')
      assert.ok(!get('picker'))
      assert.ok(!get('work-photos-cancel'))
      await fire(()=>find('work-photos-editor').onClose!())
      assert.equal(closed,1)
      await fire(()=>root.render(null))
      assert.deepEqual(discarded,['b','c','d','e','f','g'])
      assert.deepEqual(current.photoIds,['old'])
      assert.deepEqual([sent,checks],[[],[]])
    })
    await suite.test('a denied photo prevents publication and removing it keeps the approved sibling',async()=>{
      await start()
      await pick('good','denied')
      await press('work-photos-check')
      assert.ok(!get('work-photos-save'))
      await press('work-photo-remove-2')
      assert.deepEqual(discarded,['denied'])
      await press('work-photos-save')
      assert.deepEqual(current.photoIds,['old','good'])
      assert.equal(checks.length,2)
    })
    await suite.test('a rejection marks the right tile after viewing another photo',async()=>{
      await start()
      await pick('denied','good')
      await press('work-photo-2')
      await fire(()=>find('job-photo-viewer').onBack!())
      await press('work-photos-check')
      assert.ok(get('work-photo-denied-1'))
      await press('work-photo-remove-1')
      assert.deepEqual(discarded,['denied'])
      await press('work-photos-save')
      assert.deepEqual(current.photoIds,['old','good'])
    })
    await suite.test('full screen removal follows the current photo, including after a resize',async()=>{
      await start()
      await pick('left','right')
      await press('work-photo-0')
      await press('choose-job-photo-2')
      await fire(()=>find('work-tiles').onLayout!({nativeEvent:{layout:{width:383}}}))
      assert.equal(find('work-photo-remove-full').accessibilityLabel,'Uklonite fotografiju, Fotografija 3')
      await press('work-photo-remove-full')
      assert.deepEqual(discarded,['right'])
      assert.ok(!get('job-photo-viewer'))
      assert.ok(get('work-photo-1') && !get('work-photo-2'))
    })
    await suite.test('interrupted review checks status, a lost publication retries the same receipt',async()=>{
      await start()
      await pick('new')
      lostReview=true
      await press('work-photos-check')
      lostReview=false
      await press('work-photos-status')
      assert.deepEqual(checks.map(c=>c.op),['review','statuses','statuses'])
      network=true
      await press('work-photos-save')
      assert.equal(closed,0)
      assert.deepEqual(current.photoIds,['old'])
      assert.equal(find('work-photo-remove-1').disabled,true)
      network=false
      await press('work-photos-save')
      assert.equal(closed,1)
      assert.equal(sent.length,2)
      assert.deepEqual(sent[0],sent[1])
      assert.deepEqual(discarded,[])
    })
    await suite.test('refresh after a concurrent replacement keeps new uploads and does not delete another device’s work',async()=>{
      await start()
      await pick('new')
      await press('work-photos-check')
      current=work(['other'])
      await render()
      assert.ok(!get('work-photos-save'))
      await press('work-photos-refresh')
      await press('work-photos-save')
      assert.deepEqual(sent[0]?.body,{version:4,previousIds:['other'],mediaIds:['other','new'],confirm:true})
      assert.deepEqual(discarded,[])
      assert.equal(checks.length,1)
    })
    await suite.test('a lost receipt can be verified by refresh without posting the photos again',async()=>{
      await start()
      await pick('new')
      await press('work-photos-check')
      network=true
      await press('work-photos-save')
      current=work(['old','new'])
      await press('work-photos-refresh')
      assert.equal(closed,1)
      assert.equal(sent.length,1)
      assert.deepEqual(publicView.work.photoIds,current.photoIds)
      assert.deepEqual(refreshes,['work.profile','work.person'])
      await fire(()=>root.render(null))
      assert.deepEqual(discarded,[])
    })
    await suite.test('a full gallery on another device does not silently evict a saved photo',async()=>{
      await start()
      await pick('a','b')
      await press('work-photos-check')
      network=true
      await press('work-photos-save')
      current=work(['1','2','3','4','5'])
      await render()
      await press('work-photos-refresh')
      assert.ok(!get('work-photos-save'))
      await press('work-photo-remove-1')
      await press('work-photos-refresh')
      network=false
      await press('work-photos-save')
      assert.deepEqual(current.photoIds,['1','2','3','4','5','b'])
      assert.deepEqual(discarded,[])
    })
    await suite.test('a filtered public preview drops removed items without restoring a hidden file or overwriting a newer list',async()=>{
      const stored=['visible','hidden']
      for (const shown of [['visible'],['other','visible'],['other']]) {
        await start(work(stored))
        publicView.work.photoIds=[...shown]
        await press('work-photo-remove-0')
        assert.equal(find('work-photos-save').label,'Sačuvajte izmene')
        await press('work-photo-remove-0')
        await press('work-photos-save')
        assert.deepEqual(current.photoIds,[])
        assert.deepEqual(publicView.work.photoIds,shown.filter(id=>id==='other'))
        assert.deepEqual(refreshes,['work.profile','work.person'])
      }
    })
    await suite.test('paused work can remove its last photo without sending an existing file to Gemini',async()=>{
      await start(work(['saved'],false))
      await press('work-photo-remove-0')
      assert.equal(find('work-photos-save').label,'Sačuvajte izmene')
      await press('work-photos-save')
      assert.deepEqual(current.photoIds,[])
      assert.deepEqual([discarded,checks],[[],[]])
      assert.equal(current.active,false)
      assert.deepEqual(publicView.work.photoIds,[])
    })
    await suite.test('resume confirms exactly the gallery shown to the owner, including an empty one',async()=>{
      const screen=()=>fire(()=>root.render(h(WorkScreen)))
      for(const photoIds of [undefined,['one','two']]) {
        await fire(()=>root.render(null))
        current={...work([],false),photoIds}
        sent.length=0
        await screen()
        await press('worker-toggle')
        await press('worker-confirm')
        assert.equal(sent[0]?.op,'work.resume')
        assert.deepEqual(sent[0]?.body,{version:4,confirmCapacity:true,previousIds:photoIds??[]})
        assert.equal(current.active,true)
        await screen()
        await press('worker-toggle')
        await press('worker-confirm')
        assert.equal(sent[1]?.op,'work.pause')
        assert.deepEqual(sent[1]?.body,{version:5})
        assert.equal(current.active,false)
        assert.deepEqual(current.photoIds,photoIds)
      }
      sent.length=0
      await screen()
      await press('worker-toggle')
      assert.ok(get('worker-confirm'))
      current={...current,photoIds:['replacement']}
      await screen()
      assert.ok(!get('worker-confirm'))
      assert.equal(sent.length,0)
    })
  } finally {
    await fire(()=>root.unmount())
  }
})
