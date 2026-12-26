import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as recovery from '../../src/interview/recovery.ts'
import * as geo from '../../src/interview/geo.ts'
import * as points from '../../src/interview/point-flow.ts'
import * as suggestions from '../../src/interview/map-suggestions.ts'
import {offerSearch} from '../../src/interview/map-disclosure.ts'
import * as routes from '../../src/interview/route-memory.ts'
import * as summaryModule from '../../src/interview/draft-summary.ts'
import * as models from '../../src/interview/models.ts'
import type { Confirmed, Draft } from '../../src/interview/models.ts'
import type { WorkProfile } from '../../src/account/models.ts'
import {createEntries} from '../../src/interview/entries.ts'
import {fault} from '../../src/interview/submit.ts'
import {fixture} from '../interview/session-fixture.mts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
type Widget={testID?:string;visible?:boolean;interactive?:boolean;disabled?:boolean;value?:string;selectable?:boolean
  label?:string;accessibilityLabel?:string;trailing?:React.ReactElement;end?:React.ReactNode;numberOfLines?:number
  children?:React.ReactNode;header?:React.ReactNode;footer?:React.ReactNode;onPress?():void
  initialCamera?:{center:{latitude:number;longitude:number};zoom:number};pinRole?:'start'|'end';onChangeText?(text:string):void
  onPinTouch?(pressed:boolean):void;onMoving?(busy:boolean):void;onPick?(point:{latitude:number;longitude:number}):void}
const noop=()=>null
const actOn=(handle:()=>void)=>act(()=>Promise.resolve(handle()))

test('a question about places offers a choice before a named landmark, without guessing from the name',()=>{
  const text='Kod Promenade u Novom Sadu'
  assert.equal(offerSearch(text,{missing:['places'],points:[]}),true)
  assert.equal(offerSearch(text,{missing:['service'],points:[]}),false)
  assert.equal(offerSearch(text),false)
  assert.equal(offerSearch('',{missing:['places'],points:[]}),false)
})

test('inline maps preserve pending input and only offer a saved route for review',async t=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true,
    requestAnimationFrame:()=>1,cancelAnimationFrame:noop})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const widgets=new Map<string,Widget>()
  const texts=new Set<Widget>()
  const occurrences=(text:string)=>[...texts].filter(w=>w.children===text).length
  function Text(props:Widget) {
    React.useLayoutEffect(()=>{texts.add(props);return ()=>{texts.delete(props)}})
    return h(Control,props)
  }
  function Control(props:Widget) {
    React.useLayoutEffect(()=>{
      const key=props.testID ?? props.accessibilityLabel ?? props.label
      if(!key) return
      widgets.set(key,props)
      return ()=>{widgets.delete(key)}
    })
    return null
  }
  const display={width:360,height:720,fontScale:1}
  let closeEditor:(()=>void)|undefined
  let readingPreference=false
  let fixedReviewActions=false
  let reviewHeader:{title?:string;back?:()=>void;end?:React.ReactNode}={}
  function Screen(p:Widget & {title?:string;keyboard?:boolean;onBack?:()=>void}) {
    if(p.testID==='point-editor') closeEditor=p.onBack
    if(p.testID==='draft-review') {
      fixedReviewActions=!!p.footer
      reviewHeader={title:p.title,back:p.onBack,end:p.end}
    }
    if(p.visible && p.title==='Kako da vas nađu?') assert.equal(p.keyboard,true)
    return p.visible===false?null:h(React.Fragment,null,p.header,p.end,p.children,p.footer)
  }
  type Position={nativeEvent:{contentSize:{height:number};layoutMeasurement:{height:number};contentOffset:{y:number}}}
  type Thread=Widget & {ref?:React.Ref<{scrollToEnd:()=>void}>;onContentSizeChange?(w:number,h:number):void
    onScrollBeginDrag?():void;onScrollEndDrag?(e:Position):void
    onMomentumScrollBegin?(e:Position):void;onMomentumScrollEnd?(e:Position):void}
  let thread:Thread|undefined,scrolls=0
  function ScrollView(props:Thread) {
    React.useImperativeHandle(props.ref,()=>({scrollToEnd:()=>{scrolls++}}),[])
    if (props.onScrollBeginDrag) thread=props
    return h(Screen,props)
  }
  const find=(key:string)=>{const control=widgets.get(key);assert.ok(control,key);return control}
  const press=(key:string)=>actOn(()=>{const c=find(key);assert.ok(!c.disabled,key);c.onPress!()})
  const vault=new Map<string,string>()
  const journal=createEntries({getItem:k=>Promise.resolve(vault.get(k)??null),
    setItem:(k,value)=>{vault.set(k,value);return Promise.resolve()},
    removeItem:k=>{vault.delete(k);return Promise.resolve()}})
  const backListeners=new Set<()=>boolean>()
  const destinations:string[]=[]
  const writes:unknown[][]=[]
  const lookups:unknown[]=[]
  let mapEnabled=false
  let searchResult:unknown
  const reading={placeId:'gn:3194360',city:'Novi Sad',area:'Futog',resolutionId:'proof',
    latitude:45.24,longitude:19.71,label:'Probni objekat'}
  let reverse:(()=>Promise<typeof reading>)|undefined
  const session={
    heldPhotos:undefined as {ids:string[]}|undefined,
    text:'',chatMediaIds:[] as string[],busy:false,progress:'idle',loadFailed:false,issue:undefined as {code:string}|undefined,
    draft:{id:'demo',market:'RS',role:'NEED',stage:'ASK',version:1,points:[],pointHints:[],missing:['pin'],
      facts:{services:[{id:'test',modes:['ON_SITE']}],locations:['Novi Sad','Novi Sad']},
      turns:[{requestId:'turn',state:'DONE',text:'Novi Sad',reply:'Odredite mesta.'}]},
    send:()=>{throw Error('unexpected send')},mutate:(...args:unknown[])=>writes.push(args),
    write:(next:string|((previous:string)=>string),restoredRequestId?:string)=>{
      session.text=typeof next==='function'?next(session.text):next
      Object.assign(session,{restoredRequestId})
      return true
    },
    correct:noop,
    dismiss:()=>{session.issue=undefined},
  }
  const anim={duration:()=>anim,easing:()=>anim}
  const savedWork:{data?:WorkProfile|null;isFetching:boolean;refetch:()=>void}={isFetching:false,refetch:noop}
  let compareProfile=false
  let voiceBusy:(active:boolean)=>void=noop
  const nativeMap={TaskMap:Control,readDeviceLocation:async(_purpose:string):Promise<unknown>=>assert.fail('unexpected GPS')}
  const Linking={openSettings:async():Promise<void>=>assert.fail('unexpected settings')}
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{Linking,View:Screen,ScrollView,Modal:Screen,TextInput:Control,ActivityIndicator:noop,Keyboard:{dismiss:noop},
      BackHandler:{addEventListener:(event:string,fn:()=>boolean)=>{
        assert.equal(event,'hardwareBackPress')
        backListeners.add(fn)
        return {remove:()=>{backListeners.delete(fn)}}
      }},
      AppState:{currentState:'active',addEventListener:()=>({remove:noop})},
      StyleSheet:{create:(s:unknown)=>s},useWindowDimensions:()=>display},
    'expo-router':{useIsFocused:()=>true,useFocusEffect:(callback:()=>void|(()=>void))=>React.useEffect(callback,[callback]),
      router:{dismissTo:(url:string)=>destinations.push(url),push:(url:string)=>destinations.push(url)}},
    'react-native-reanimated':{__esModule:true,default:{View:Screen},FadeIn:anim,FadeInDown:anim,Easing:{out:noop,bezier:noop},useReducedMotion:()=>true},
    '@/auth/account':{useAccount:()=>({account:{userId:'local'}})},'@/map':nativeMap,
    '@/ui/theme':{type:{},color:{}},'@/ui/assistant':{Assistant:noop,AssistantFace:noop},'@/ui/art':{Art:noop},
    '@/ui/page':{Screen,Sheet:Screen,Header:({end}:{end:React.ReactNode})=>end,Rule:noop},'@/ui/controls':{IconButton:Control,Button:Control,Field:Control,
      LinkButton:Control,Touch:Control,Row:Control,T:Text,
      Check:(p:Widget & {checked:boolean;onChange:(checked:boolean)=>void})=>h(Control,{...p,onPress:()=>p.onChange(!p.checked)}),
      Notice:({text}:{text?:string})=>text?h(Control,{testID:'notice',value:text}):null},
    '@/dictation':{Dictation:({leading,onBusy}:{leading?:React.ReactNode;onBusy:typeof voiceBusy})=>{
      voiceBusy=onBusy
      return leading??null
    }},
    '@/ui/loading':{Reveal:Screen},'@/i18n':{useLocale:()=>({t:String,language:'sr-Latn'})},
    '@/privacy/ai':{useAiChoice:()=>({ready:true,isAllowed:()=>true,serviceApproval:noop})},'@/jobs/problem':{issue:noop},
    '@/data/requests':{useRead:(op:string,_body:object,enabled:boolean)=>{
      assert.equal(op,'work.profile');compareProfile=enabled;return savedWork
    }},
    '@/jobs/photos':{JobPhotos:({ids}:{ids:string[]})=>h(Control,{testID:'resume-samples',value:ids.join(',')})},
    './work-comparison':require('../../src/interview/work-comparison.ts'),
    '@/places/names':require('../../src/places/names.ts'),
    './geo':geo,'./point-flow':points,'./map-suggestions':suggestions,'./route-memory':routes,
    './journal':{interviewJournal:journal.scope},'./session':{useDraftSession:()=>session},'./submit':{fault},
    './map-choice':{useMapChoice:()=>({state:readingPreference?'loading':mapEnabled?'assist':'manual',enabled:mapEnabled && !readingPreference})},'./pending':{AnswerFace:noop,PendingAnswer:noop},
    '@/data/edge':{invoke:async(route:string,body:{mode:string})=>{
      lookups.push([route,body])
      if(body.mode==='REVERSE' && reverse)return reverse()
      return body.mode==='REVERSE'?reading:searchResult??{candidates:[reading],verified:reading}
    }},
    './draft-summary':summaryModule,'./models':models,'./recovery':recovery,
    '@/places/territories':require('../../src/places/territories.ts'),
    './photos':{AddPhotos:noop,ChatPhotosComposer:()=>session.heldPhotos?h(Control,{testID:'held'}):null,ReviewPhotos:noop,PrivateChatPhoto:noop,
      useDraftPhotos:(current:typeof session)=>({pendingChatIds:current.chatMediaIds,busy:current.busy,unresolved:[],reportChatError:noop})},
    '@/account/service-capacity':{...require('../../src/account/capacity.ts'),CapacityDeclaration:noop,CapacityHelp:noop},
    '@/ui/icons':{CheckCircleIcon:noop,ArrowRightIcon:Control,PencilSimpleIcon:noop,CaretDownIcon:noop,CaretUpIcon:noop},
    '@/jobs/card':{PriceLine:noop},'@/jobs/format':require('../../src/jobs/format.ts'),
    '@/jobs/stops':require('../../src/jobs/stops.ts'),'@/places':require('../../src/places/index.ts'),
    '@/region':require('../../src/region/index.ts'),'@/i18n/quantities':require('../../src/i18n/quantities.ts'),
  }
  for(const file of ['use-route-memory.ts','geo-lookup.tsx','point-editor.tsx','conversation-map.tsx','inline-point.tsx','draft-card.tsx','work-changes.tsx','review.tsx','chat.tsx']){
    const code=ts.transpileModule(readFileSync(new URL('../../src/interview/'+file,import.meta.url),'utf8'),{
      fileName:file,compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
    }).outputText
    const exports={}
    new Function('exports','require',code)(exports,(key:string)=>modules[key]??{})
    modules['./'+file.split('.')[0]]=exports
  }
  const {Interview}=modules['./chat'] as typeof import('../../src/interview/chat.tsx')
  try {
    const position=(y:number,height=1460)=>({nativeEvent:{contentSize:{height},layoutMeasurement:{height:460},contentOffset:{y}}})
    function captureFrames(ctx:typeof t) {
      const frames=new Map<number,FrameRequestCallback>()
      let next=0
      ctx.mock.method(globalThis,'requestAnimationFrame',(cb:FrameRequestCallback)=>{frames.set(++next,cb);return next})
      ctx.mock.method(globalThis,'cancelAnimationFrame',(id:number)=>{frames.delete(id)})
      return ()=>{const batch=[...frames.values()];frames.clear();for (const cb of batch) cb(16)}
    }
    for(const role of ['NEED','WORKER'] as const)await t.test(role+' a growing preview respects a fling toward history',async t=>{
      const flush=captureFrames(t)
      const packet={draftId:session.draft.id,requestId:'next',version:session.draft.version,role,text:'Pitanje'}
      const ui=modules['./session'] as {useDraftSession:()=>object}
      t.mock.method(ui,'useDraftSession',()=>({...session,draft:{...session.draft,role},busy:true,progress:'sending',
        pending:{kind:'interview',packet},sentId:packet.requestId,preview:'Odgovor'}))
      let grow:((animated:boolean)=>void)|undefined
      type Preview={preview?:string;onGrow?:(animated:boolean)=>void}
      const pending=modules['./pending'] as {PendingAnswer:(p:Preview)=>null}
      t.mock.method(pending,'PendingAnswer',(p:Preview)=>{if (p.preview) grow=p.onGrow;return null})
      await actOn(()=>root.render(h(Interview,{role,key:'stream-'+role})))
      flush()
      const current=thread
      assert.ok(current && grow)
      const start=(y:number)=>{
        current.onScrollBeginDrag!()
        current.onScrollEndDrag!(position(y))
        current.onMomentumScrollBegin?.(position(y))
      }
      const before=scrolls
      start(978)
      grow(false);flush()
      assert.equal(scrolls,before,'a finger can lift near the end before the fling reaches history')
      current.onMomentumScrollEnd!(position(120,1484))
      grow(false);flush()
      assert.equal(scrolls,before)
      start(978)
      current.onMomentumScrollEnd!(position(978))
      grow(false);flush()
      assert.equal(scrolls,before,'a line away from the bottom is still history')
      start(1000)
      grow(false);flush()
      assert.equal(scrolls,before,'even a fling that begins at the very end must settle first')
      current.onMomentumScrollEnd!(position(978,1484))
      grow(false);flush()
      assert.equal(scrolls,before,'growth must not undo an actual movement away')
      start(1000)
      grow(false);flush()
      current.onMomentumScrollEnd!(position(1000,1484))
      flush()
      assert.equal(scrolls,before+1,'catch up when only the content grew')
      current.onMomentumScrollBegin?.(position(500))
      current.onMomentumScrollEnd!(position(510))
      grow(false);flush()
      assert.equal(scrolls,before+2,'an automatic scroll does not opt out')
    })
    await t.test('a late question follows an earlier accepted map only while reading the end',async t=>{
      const flush=captureFrames(t)
      const ui=modules['./session'] as {useDraftSession:()=>object}
      const draft:Draft={id:'late-map',role:'NEED',market:'RS',stage:'ASK',version:3,updatedAt:'',baseProfileVersion:null,
        points:[{...reading,confirmed:true}],pointHints:[],resultId:null,mediaIds:[],missing:['time'],
        turns:[{requestId:'a',text:reading.label,state:'DONE',reply:'',mapAck:true,placesChanged:true,at:''},
          {requestId:'b',text:'Pitanje',reply:'Objašnjenje',state:'DONE',at:''}],
        facts:{services:[{id:'service',label:'Primer',modes:['ON_SITE']}],locations:[reading.city],
          showPointsAt:'a',mapNext:{turnId:'b',topic:'time'}}}
      const afterMap={turnId:'b',reply:'Kada Vam odgovara?'}
      let waiting=true
      t.mock.method(ui,'useDraftSession',()=>({...session,online:true,mapRead:waiting?{turnId:'b'}:undefined,
        draft:waiting?draft:{...draft,facts:{...draft.facts,mapNext:undefined,afterMap}}}))
      const show=()=>actOn(()=>root.render(h(Interview,{role:'NEED',key:draft.id})))
      await show()
      flush()
      const before=scrolls
      waiting=false
      await show()
      const current=thread
      assert.ok(current)
      assert.equal(occurrences(afterMap.reply),1)
      current.onContentSizeChange?.(360,1484)
      flush()
      assert.equal(scrolls,before+1,'a status read may add a question without advancing the revision')
      current.onScrollBeginDrag!()
      current.onScrollEndDrag!(position(978))
      current.onMomentumScrollBegin?.(position(978))
      current.onMomentumScrollEnd!(position(978))
      await show()
      thread?.onContentSizeChange?.(360,1508)
      flush()
      assert.equal(scrolls,before+1,'re-reading the receipt does not pull the reader back')
    })
    for(const role of ['NEED','WORKER'] as const)await t.test(role+' location failures keep manual control',async t=>{
      const {PointEditor}=modules['./point-editor'] as typeof import('../../src/interview/point-editor.tsx')
      const draft:Draft={id:'gps',market:'RS',role,stage:'ASK',version:1,updatedAt:'',baseProfileVersion:null,
        points:[],pointHints:[],resultId:null,mediaIds:[],missing:['pin'],turns:[],
        facts:{services:[{id:'test',label:'Primer',modes:['ON_SITE']}],locations:['Novi Sad'],areas:['Novi Sad']}}
      const initial=geo.startingPin('Novi Sad','RS',role==='WORKER',null)!
      const open=(version:number)=>actOn(()=>root.render(h(PointEditor,{draft:{...draft,version},index:0,previous:null,
        assist:false,initial,onSave:()=>assert.fail('automatic save'),onClose:()=>assert.fail('automatic close')})))
      const gps='Koristite moju lokaciju',link='Otvorite podešavanja telefona'
      let result:unknown,settings=0
      const read=t.mock.method(nativeMap,'readDeviceLocation',async(purpose:string)=>{
        assert.equal(purpose,role==='NEED'?'pin':'nearby')
        return result
      })
      t.mock.method(Linking,'openSettings',async()=>{if(++settings===1)throw Error('unavailable')})
      await open(1)
      assert.equal(read.mock.callCount(),0)
      for(const [status,message] of [['disabled','Lokacija je isključena na telefonu.'],['unavailable','Lokacija nije dostupna.'],
        ['denied','Dozvola za lokaciju nije data. Možete ručno izabrati mesto.']]){
        result={status}
        await press(gps)
        assert.equal(find('notice').value,message)
        assert.equal(widgets.has(link),status==='denied')
        assert.deepEqual(find('map-pick').initialCamera?.center,initial.pin)
      }
      await press(link)
      assert.ok(widgets.has('notice') && widgets.has(link))
      await press(link)
      assert.ok(!widgets.has('notice') && !widgets.has(link))
      assert.deepEqual([settings,read.mock.callCount()],[2,3])
      await press(gps)
      const point={latitude:reading.latitude,longitude:reading.longitude}
      await actOn(()=>find('map-pick').onPick!(point))
      assert.ok(!widgets.has('notice') && !widgets.has(link))
      assert.deepEqual(find('map-pick').initialCamera?.center,point)
      let finish!:()=>void
      result=new Promise(resolve=>{finish=()=>resolve({status:'denied'})})
      await press(gps)
      assert.equal(find('confirm-pin').disabled,true)
      await open(2)
      await actOn(finish)
      assert.ok(!widgets.has('notice') && !widgets.has(link))
      result={status:'ok',point,reduced:true,accuracy:null}
      await press(gps)
      assert.deepEqual(find('map-pick').initialCamera,{center:point,zoom:12})
      assert.equal(find('confirm-pin').disabled,true)
      await actOn(()=>root.render(null))
    })
    await t.test('the direct new conversation action stays distinct from history and locks during work',async()=>{
      const show=()=>actOn(()=>root.render(h(Interview,{role:'NEED',key:'new-chat'})))
      let starts=0
      await show()
      assert.ok(find('interview-new-chat').disabled)
      assert.ok(!widgets.has('draft-menu'))
      Object.assign(session,{newConversation:async()=>{starts++;return true}})
      await show()
      assert.equal(find('interview-new-chat').label,'Novi razgovor')
      await press('interview-new-chat')
      assert.equal(starts,1)
      assert.deepEqual(destinations,[])
      assert.deepEqual(writes,[])
      Object.assign(display,{width:320,fontScale:1.6})
      session.busy=true
      await show()
      assert.equal(find('interview-new-chat').label,'Novi razgovor')
      assert.ok(find('interview-new-chat').disabled && find('interview-history').disabled)
      await actOn(()=>find('interview-new-chat').onPress!())
      assert.equal(starts,1)
      Object.assign(display,{width:360,fontScale:1})
      Object.assign(session,{busy:false,newConversation:undefined})
      await actOn(()=>root.render(null))
    })
    await t.test('a newer revision first shows held private photos, before typing, sending or choosing another pin',async()=>{
      session.heldPhotos={ids:['private']}
      session.text='Tekst uz ranije izabranu fotografiju'
      const show=()=>actOn(()=>root.render(h(Interview,{role:'NEED',key:'held'})))
      await show()
      assert.ok(widgets.has('held'))
      assert.ok(!widgets.has('interview-send') && !widgets.has('interview-input'))
      assert.equal(find('inline-point-0').disabled,true)
      session.heldPhotos=undefined
      await show()
      assert.ok(!widgets.has('held') && widgets.has('interview-send'))
      assert.equal(find('interview-input').value,session.text)
      assert.equal(find('inline-point-0').disabled,false)
      assert.equal(writes.length,0)
    })
    for(const kind of ['caption','photo','both']) {
      session.draft.id=kind
      session.text=kind==='photo'?'':'Prevoz danas'
      session.chatMediaIds=kind==='caption'?[]:['private-photo']
      writes.length=0
      await actOn(()=>root.render(h(Interview,{role:'NEED',key:kind})))
      assert.ok(!widgets.has('map-inline'))
      await press('inline-point-0')
      for(const longitude of [19.82,19.85]) {
        const map=find('map-inline')
        assert.equal(map.interactive,true)
        assert.equal(find('confirm-inline-pin').disabled,true)
        assert.equal(writes.length,0)
        await actOn(()=>map.onPick!({latitude:45.26,longitude}))
        await press('confirm-inline-pin')
      }
      assert.equal(writes.length,1)
      assert.equal(writes[0]![0],'drafts.points')
      assert.equal(writes[0]![3],session.draft)
      const payload=writes[0]![1] as {points:{longitude:number}[]}
      assert.deepEqual(Object.keys(payload),['points'])
      assert.deepEqual(payload.points.map(p=>p.longitude),[19.82,19.85])
      if (kind==='photo') assert.ok(!widgets.has('interview-input'))
      else assert.equal(find('interview-input').value,session.text)
      assert.ok(widgets.has('interview-send'))
    }
    session.issue={code:'INTERVIEW_POINT_STORAGE'}
    await actOn(()=>root.render(h(Interview,{role:'NEED',key:'both'})))
    assert.equal(find('notice').value,'Mesto nije sačuvano. Potvrdite ga ponovo.')
    assert.equal(find('interview-input').value,session.text)
    session.loadFailed=true
    session.issue={code:'STALE'}
    await actOn(()=>root.render(h(Interview,{role:'NEED',key:'both'})))
    assert.equal(find('notice').value,'Nacrt je izmenjen. Kopirajte poruku pre osvežavanja.')
    assert.equal(find('stale-map-input').children,session.text)
    assert.equal(find('stale-map-input').selectable,true)
    assert.ok(!widgets.has('interview-send') && !widgets.has('interview-input'))

    await t.test('a rejected move keeps the map, cancel restores the saved stop, and a newer revision wins',async t=>{
      const prior:Confirmed={placeId:'gn:3194360',latitude:45.26,longitude:19.83,confirmed:true,privateLabel:'Prvo mesto'}
      const draft:Draft={id:'moved',market:'RS',role:'NEED',stage:'READY',version:3,points:[prior],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,missing:[],
        facts:{title:'Ilustracije',description:'Tri ilustracije',schedule:{kind:'FLEXIBLE'},people:1,priceMode:'OFFERS',
          services:[{id:'drawing',label:'Ilustracija',modes:['ON_SITE']}],locations:['Novi Sad']},
        turns:[{requestId:'first',state:'DONE',text:'Novi Sad',reply:'Potvrdite mesto.',at:'',placesChanged:true}]}
      const show=()=>actOn(()=>root.render(h(Interview,{role:'NEED',key:'moved'})))
      Object.assign(session,{draft,loadFailed:false,issue:undefined,text:'',chatMediaIds:[]})
      writes.length=0
      await show()
      assert.ok(widgets.has('review-draft'))
      await t.test('a late card layout stays above the composer unless the reader scrolled away',()=>{
        const current=thread
        assert.ok(current)
        const measure=(y:number)=>({nativeEvent:{contentSize:{height:1050},layoutMeasurement:{height:640},contentOffset:{y}}})
        const frames=new Map<number,FrameRequestCallback>()
        let next=0
        const raf=globalThis.requestAnimationFrame, cancel=globalThis.cancelAnimationFrame
        globalThis.requestAnimationFrame=cb=>{frames.set(++next,cb);return next}
        globalThis.cancelAnimationFrame=id=>{if (id!=null) frames.delete(id)}
        const flush=()=>{for(const cb of frames.values())cb(16);frames.clear()}
        try {
          scrolls=0
          current.onMomentumScrollEnd!(measure(290)) // previous automatic scroll finished at the old height
          current.onContentSizeChange?.(360,1050)
          flush()
          assert.equal(scrolls,1)
          current.onContentSizeChange?.(360,1055)
          current.onScrollBeginDrag!()
          current.onScrollEndDrag!(measure(40))
          current.onMomentumScrollEnd!(measure(0))
          current.onContentSizeChange?.(360,1080)
          flush()
          assert.equal(scrolls,1)
          current.onScrollBeginDrag!()
          current.onScrollEndDrag!(measure(410))
          current.onContentSizeChange?.(360,1120)
          flush()
          assert.equal(scrolls,2)
        } finally {globalThis.requestAnimationFrame=raf;globalThis.cancelAnimationFrame=cancel}
      })
      for(const code of ['INVALID_LOCATION','INTERVIEW_STORAGE']){
        await press('inline-point-0')
        await actOn(()=>find('map-inline').onPick!({latitude:45.26,longitude:19.85}))
        await press('confirm-inline-pin')
        session.issue={code}
        await show()
        assert.ok(widgets.has('map-inline') && !widgets.has('review-draft'))
        await press('inline-collapse')
        assert.ok(widgets.has('review-draft'))
        assert.match(find('inline-point-0').accessibilityLabel!,/Prvo mesto/)
        assert.equal(session.issue,undefined)
      }
      assert.equal(writes.length,2)
      const turn={...draft.turns[0]!,requestId:'second',text:'Drugo mesto u istom gradu.'}
      Object.assign(session,{sentId:turn.requestId,draft:{...draft,version:4,points:[],pointHints:[null],
        facts:{...draft.facts,locationChange:{turnId:turn.requestId,stops:[1]}},turns:[...draft.turns,turn]}})
      await show()
      assert.ok(find('confirm-inline-pin').disabled && !widgets.has('review-draft'))
      await actOn(()=>find('map-inline').onPick!({latitude:45.26,longitude:19.86}))
      await press('confirm-inline-pin')
      assert.ok(!widgets.has('review-draft'))
      const saved={...draft,version:5,turns:[...draft.turns,turn],
        points:[{...prior,privateLabel:'Drugo mesto',longitude:19.86}]}
      Object.assign(session,{draft:saved})
      await show()
      await press('review-draft')
      assert.equal(find('stop-0').label,'Drugo mesto')
      await press('stop-0')
      await actOn(()=>find('map-pick').onPick!({latitude:45.26,longitude:19.87}))
      await press('confirm-pin')
      assert.equal(find('accept-draft').label,'Potvrdite mesto')
      assert.equal(find('stop-0').trailing?.type,Control)
      Object.assign(session,{draft:{...saved,version:6,points:[{...prior,privateLabel:'Treće mesto',longitude:19.88}]}})
      await show()
      assert.equal(find('stop-0').label,'Treće mesto')
      assert.equal(find('stop-0').trailing?.type,noop)
      assert.equal(find('accept-draft').label,'Objavi zadatak')
      assert.deepEqual(writes.map(w=>w[0]),Array(4).fill('drafts.points'))
    })
    await t.test('opening and expanding a settlement is local, only an explicit lookup or a moved pin invokes geo',async t=>{
      t.mock.timers.enable({apis:['setTimeout']})
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      const draft:Draft={id:'town',market:'RS',role:'NEED',stage:'ASK',version:1,points:[],pointHints:[],
        missing:['pin'],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,turns:[],
        facts:{services:[{id:'test',label:'Primer',modes:['ON_SITE']}],locations:['Futog']}}
      const saved:Confirmed[][]=[]
      const show=(key:string,assist=true,current=draft)=>actOn(()=>root.render(h(InlinePoint,{key,draft:current,active:true,
        assist,onPan:noop,onSave:p=>saved.push(p)})))
      const view=geo.startingPin('Futog','RS',false,null)!
      assert.ok(view.settlement)
      const credit='Search by LocationIQ.com'
      const moved={latitude:reading.latitude,longitude:reading.longitude}
      const settle=()=>actOn(()=>{t.mock.timers.tick(1000)})
      assert.deepEqual(lookups,[])
      await show('manual',false)
      await press('inline-point-0')
      await actOn(()=>find('map-inline').onPick!(moved))
      await settle()
      assert.ok(!widgets.has(credit))
      await show('assisted')
      await press('inline-point-0')
      await settle()
      assert.deepEqual(find('map-inline').initialCamera,{center:view.pin,zoom:view.zoom})
      assert.ok(find('confirm-inline-pin').disabled && !widgets.has(credit))
      await press('inline-expand')
      await settle()
      assert.deepEqual(find('map-pick').initialCamera,{center:view.pin,zoom:view.zoom})
      assert.ok(find('confirm-pin').disabled && !widgets.has(credit))
      await press('edit-place')
      await actOn(()=>find('find-place').onChangeText!(reading.label))
      await settle()
      assert.deepEqual(lookups,[])
      await press('search-address')
      assert.deepEqual(lookups,[['geo',{mode:'SEARCH',confirm:true,inline:true,text:reading.label}]])
      assert.ok(widgets.has(credit))
      await press('confirm-pin')
      assert.equal(saved[0]?.[0]?.resolutionId,reading.resolutionId)
      await show('moved')
      await press('inline-point-0')
      await actOn(()=>find('map-inline').onPick!(moved))
      await settle()
      assert.equal(lookups.length,2)
      assert.deepEqual(lookups[1],['geo',{mode:'REVERSE',confirm:true,inline:true,...moved}])
      assert.ok(widgets.has(credit))
      assert.equal(saved.length,1)
      await press('confirm-inline-pin')
      assert.equal(saved[1]?.[0]?.resolutionId,reading.resolutionId)
      const mapRequest={turnId:'address',queries:[reading.label],suggestions:[{...reading,privateLabel:reading.label}]}
      await show('suggested',true,{...draft,facts:{...draft.facts,mapRequest}})
      await press('inline-point-0')
      await settle()
      assert.equal(find('map-address').children,reading.label)
      assert.ok(widgets.has(credit) && !find('confirm-inline-pin').disabled)
      assert.equal(lookups.length,2,'opening a verified suggestion never repeats the address search')
      assert.equal(saved.length,2,'only a deliberate confirmation saves a location')
    })
    await t.test('a verified departure opens first and a destination without a number needs its own deliberate pin',async t=>{
      t.mock.timers.enable({apis:['setTimeout']})
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      const departure={...reading,latitude:45.26,longitude:19.82,area:null,resolutionId:'departure',privateLabel:'Probna 12'}
      const destination={latitude:reading.latitude,longitude:reading.longitude}
      const step=()=>React.Children.toArray(find('map-stop').children).join('')
      const confirm=()=>find('confirm-inline-pin')
      for (const issue of [null,'missing','several'] as const) {
        const from=lookups.length
        const saved:Confirmed[][]=[]
        const draft:Draft={id:'two-stops-'+issue,market:'RS',role:'NEED',stage:'ASK',version:3,points:[],pointHints:[],
          missing:['address'],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,turns:[],
          facts:{intent:'REQUEST',services:[{id:'test',label:'Prevoz robe',modes:['ON_SITE']}],locations:['Novi Sad','Novi Sad'],
            mapNext:{turnId:'route',topic:'time'},...(issue===null && {awaitingAddress:true}),
            mapRequest:{turnId:'route',queries:['Probna 12, Novi Sad',issue && 'Druga, Novi Sad'],suggestions:[departure,issue]}}}
        const show=(suggestMap=true)=>actOn(()=>root.render(h(InlinePoint,{key:draft.id,draft,active:true,assist:true,
          suggestMap,onPan:noop,onSave:points=>saved.push(points)})))
        await show()
        if (issue==='several') {
          assert.ok(!widgets.has('map-inline') && !widgets.has('find-place'))
          await press('inline-point-0')
        }
        assert.equal(find('map-inline').pinRole,'start')
        assert.equal(step(),'Polazište · 1/2')
        assert.deepEqual(find('map-inline').initialCamera?.center,{latitude:departure.latitude,longitude:departure.longitude})
        assert.equal(find('map-address').children,departure.privateLabel)
        assert.equal(confirm().label,'Potvrdite i nastavite')
        if (issue===null) {
          await press('inline-collapse')
          assert.ok(!widgets.has('map-inline'),'a standing offer cannot undo a deliberate close')
          await show(false)
          await show()
          assert.ok(!widgets.has('map-inline') && widgets.has('inline-point-0'))
          await press('inline-point-0')
          assert.equal(find('map-address').children,departure.privateLabel)
        }
        await press('confirm-inline-pin')
        assert.equal(saved.length,0)
        assert.ok(!widgets.has('map-inline') && widgets.has('inline-point-1'))
        assert.equal(lookups.length,from)
        await press('inline-point-1')
        assert.equal(step(),'Odredište · 2/2')
        assert.equal(find('map-inline').pinRole,'end')
        assert.notEqual(find('map-address').children,departure.privateLabel)
        assert.equal(confirm().label,'Potvrdite mesto')
        assert.equal(confirm().disabled,true)
        await actOn(()=>confirm().onPress!())
        await press('inline-collapse')
        await show()
        assert.ok(!widgets.has('map-inline') && widgets.has('inline-point-0') && widgets.has('inline-point-1'))
        await press('inline-point-1')
        assert.equal(step(),'Odredište · 2/2')
        assert.equal(confirm().disabled,true)
        assert.equal(lookups.length,from)
        await actOn(()=>find('map-inline').onPick!(destination))
        assert.equal(confirm().disabled,true)
        await actOn(()=>{t.mock.timers.tick(500)})
        assert.deepEqual(lookups.slice(from),[['geo',{mode:'REVERSE',confirm:true,inline:true,...destination}]])
        assert.equal(saved.length,0)
        assert.equal(confirm().disabled,false)
        const accept=confirm().onPress!
        await actOn(()=>{accept();accept()})
        assert.deepEqual(saved.map(route=>route.map(p=>[p.confirmed,p.resolutionId,p.latitude,p.longitude])),[[
          [true,departure.resolutionId,departure.latitude,departure.longitude],
          [true,reading.resolutionId,destination.latitude,destination.longitude],
        ]])
        assert.ok(!widgets.has('map-inline'))
      }
    })
    await t.test('a confirmed local stop displays its verified street on return without storing or sending it',async()=>{
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      const a={...reading,area:null,privateLabel:'Probna 12',resolutionId:'return-a'}
      const b={...a,longitude:19.87,privateLabel:'Druga probna 15',resolutionId:'return-b'}
      const saved:Confirmed[][]=[]
      const from=lookups.length
      const draft:Draft={id:'verified-return',market:'RS',role:'NEED',stage:'ASK',version:3,points:[],pointHints:[],
        missing:['pin'],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,turns:[],
        facts:{services:[{id:'test',label:'Prevoz',modes:['ON_SITE']}],locations:['Novi Sad','Novi Sad'],
          mapNext:{turnId:'route',topic:'time'},mapRequest:{turnId:'route',queries:['Upit A','Upit B'],suggestions:[a,b]}}}
      const show=(key:string,assist=true)=>actOn(()=>root.render(h(InlinePoint,{key,draft,active:true,assist,
        suggestMap:true,onPan:noop,onSave:items=>saved.push(items)})))
      const label=()=>find('map-address').children
      await show('first-visit')
      assert.equal(label(),a.privateLabel)
      await press('confirm-inline-pin')
      assert.equal(label(),b.privateLabel)
      assert.equal(saved.length,0)
      assert.doesNotMatch([...vault.values()].join(''),/Probna 12|Druga probna 15|Upit A|Upit B/)
      await press('inline-point-0')
      assert.equal(label(),a.privateLabel)
      await press('inline-expand')
      assert.ok(closeEditor)
      await actOn(closeEditor)
      assert.equal(label(),a.privateLabel)
      await show('first-visit',false)
      assert.equal(label(),a.city)
      await show('return')
      assert.equal(label(),b.privateLabel)
      await press('inline-point-0')
      assert.equal(label(),a.privateLabel)
      assert.deepEqual(find('map-inline').initialCamera?.center,{latitude:a.latitude,longitude:a.longitude})
      await press('confirm-inline-pin')
      assert.equal(label(),b.privateLabel)
      await press('confirm-inline-pin')
      assert.equal(saved.length,1)
      assert.deepEqual(saved[0],[a,b].map(({placeId,latitude,longitude,city,area,resolutionId})=>({
        placeId,latitude,longitude,confirmed:true,city,area,resolutionId,
      })))
      assert.equal(lookups.length,from)
    })
    await t.test('a local label follows only the live proof at its index and never replaces a manual choice',async t=>{
      t.mock.timers.enable({apis:['setTimeout']})
      const {ConversationMap}=modules['./conversation-map'] as typeof import('../../src/interview/conversation-map.tsx')
      const from=lookups.length
      const {placeId,city,latitude,longitude}=reading
      const point:Confirmed={placeId,city,latitude,longitude,area:null,resolutionId:'kept',confirmed:true,note:'Ulaz'}
      const hit={placeId,city,latitude,longitude,area:null,resolutionId:'kept',privateLabel:'Probna 19'}
      const other={...hit,longitude:longitude+0.01,resolutionId:'changed',privateLabel:'Nova probna 24'}
      type Request=NonNullable<Draft['facts']['mapRequest']>
      type Hit=NonNullable<Request['suggestions']>[number]
      const draw=(key:string,first:Hit,previous=point,expiresAt?:number,allowSearch=true)=>{
        const draft:Draft={id:'proof-only',market:'RS',role:'NEED',stage:'ASK',version:2,points:[],pointHints:[],
          missing:['pin'],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,turns:[],
          facts:{services:[{id:'test',label:'Primer',modes:['ON_SITE']}],locations:[city,city],
            mapRequest:{turnId:'latest',queries:['NE PRIKAZUJ','Druga'],suggestions:[first,hit],expiresAt}}}
        return actOn(()=>root.render(h(ConversationMap,{key,draft,index:0,previous,active:true,enabled:true,allowSearch,more:true,
          onConfirm:()=>assert.fail('unexpected save'),onExpand:noop,onCollapse:noop,onPan:noop})))
      }
      const title=()=>find('map-address').children
      await draw('same',hit)
      assert.equal(title(),hit.privateLabel)
      await draw('same',{...hit,privateLabel:'Noviji naziv'})
      assert.equal(title(),'Noviji naziv')
      for(const changed of [other,{...hit,resolutionId:'changed'},{...hit,latitude:latitude+0.000001},
          {...hit,longitude:longitude+0.000001},{...hit,placeId:'gn:792680'},{...hit,city:'Drugo'},
          {...hit,area:'Drugi deo'},{...hit,privateLabel:' '},{...hit,privateLabel:undefined},
          'missing','several','unavailable',null] as const) {
        await draw('same',changed)
        assert.equal(title(),city)
      }
      await draw('revoked',hit,point,undefined,false)
      assert.equal(title(),city)
      await draw('expired',hit,point,Date.now())
      assert.ok(!widgets.has('map-address') && widgets.has('inline-find'))
      const manual={...point,resolutionId:undefined}
      await draw('manual',hit,manual)
      assert.equal(title(),geo.pinTitle(geo.startingPin(city,'RS',false,manual)!,'sr-Latn'))
      assert.notEqual(title(),hit.privateLabel)
      await draw('saved',hit,{...point,privateLabel:'Potvrđeni naziv'})
      assert.equal(title(),'Potvrđeni naziv')
      await draw('corrected',other,{...point,resolutionId:other.resolutionId,longitude:other.longitude})
      assert.equal(title(),other.privateLabel)
      await actOn(()=>find('map-inline').onPick!({latitude,longitude:other.longitude+0.001}))
      assert.notEqual(title(),other.privateLabel)
      assert.equal(lookups.length,from)
    })
    await t.test('an ambiguous two-stop lookup offers a manual departure but cannot confirm the town centre',async()=>{
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      const from=lookups.length
      for (const issue of ['several','missing'] as const) {
        const draft:Draft={id:'manual-route-'+issue,market:'RS',role:'NEED',stage:'ASK',version:1,points:[],pointHints:[],
          missing:['address'],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,turns:[],
          facts:{intent:'REQUEST',services:[{id:'test',label:'Prevoz robe',modes:['ON_SITE']}],locations:['Novi Sad','Novi Sad'],
            mapNext:{turnId:'route',topic:'payment'},
            mapRequest:{turnId:'route',queries:['Prva',null],suggestions:[issue,null]}}}
        await actOn(()=>root.render(h(InlinePoint,{key:draft.id,draft,active:true,assist:true,suggestMap:true,
          onPan:noop,onSave:()=>assert.fail('a manual map must not save a city centre')})))
        assert.ok(!widgets.has('map-inline'))
        await press('inline-point-0')
        assert.equal(find('map-inline').pinRole,'start')
        assert.equal(find('confirm-inline-pin').disabled,true)
        await actOn(()=>find('confirm-inline-pin').onPress!())
        await press('inline-collapse')
        assert.ok(!widgets.has('map-inline'))
        await press('inline-point-0')
        assert.equal(find('confirm-inline-pin').disabled,true)
        assert.equal(lookups.length,from)
      }
    })
    await t.test('a pending map offer waits for focus and only a new draft revision can offer again',async()=>{
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      const from=lookups.length
      const show=(version:number,suggestMap:boolean,active=true)=>{
        const draft:Draft={id:'map-offer',market:'RS',role:'NEED',stage:'ASK',version,points:[],pointHints:[],
          missing:['pin'],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,turns:[],
          facts:{services:[{id:'test',label:'Primer',modes:['ON_SITE']}],locations:['Detelinara, Novi Sad']}}
        return actOn(()=>root.render(h(InlinePoint,{key:draft.id,draft,active,assist:true,suggestMap,
          onPan:noop,onSave:()=>assert.fail('opening a map must not confirm it')})))
      }
      await show(1,true,false)
      assert.ok(!widgets.has('map-inline'))
      await show(1,false)
      await press('inline-collapse')
      await show(1,true)
      assert.ok(!widgets.has('map-inline'))
      await show(2,true)
      assert.ok(widgets.has('map-inline'))
      assert.equal(lookups.length,from)
    })
    await t.test('both pickers reject a press on an old frame, stale lookups and a duplicate press',async t=>{
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      const saved:Confirmed[][]=[]
      const pending:((value:typeof reading)=>void)[]=[]
      reverse=()=>new Promise(resolve=>pending.push(resolve))
      t.mock.timers.enable({apis:['setTimeout']})
      const at=(longitude:number)=>({latitude:reading.latitude,longitude})
      for (const full of [false,true]) {
        const map=full?'map-pick':'map-inline'
        const submit=full?'confirm-pin':'confirm-inline-pin'
        const mount=async(name:string)=>{
          const id=map+'-'+name
          const draft:Draft={id,market:'RS',role:'NEED',stage:'ASK',version:1,points:[],pointHints:[],
            missing:['pin'],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,turns:[],
            facts:{services:[{id:'test',label:'Primer',modes:['ON_SITE']}],locations:['Novi Sad'],
              mapRequest:{turnId:'new',queries:[reading.label],suggestions:[{...reading,privateLabel:reading.label}]}}}
          await actOn(()=>root.render(h(InlinePoint,{key:id,draft,active:true,assist:true,suggestMap:true,
            onPan:noop,onSave:points=>saved.push(points)})))
          if (full) await press('inline-expand')
          assert.equal(find(submit).disabled,false)
        }
        await mount('tap')
        if (full) {
          await press('pin-note')
          await actOn(()=>find('Ulaz, sprat ili napomena').onChangeText!('  Drugi ulaz  '))
          await press('Sačuvajte')
          assert.equal(saved.length,0,'editing the note does not confirm the pin')
          await press(submit)
          assert.equal(saved[0]![0]!.note,'Drugi ulaz')
          saved.length=0
          await mount('after-note')
        }
        const stale=find(submit).onPress!
        await actOn(()=>{find(map).onPinTouch!(true);stale()})
        await actOn(()=>{find(map).onPinTouch!(false);t.mock.timers.tick(240);stale()})
        assert.equal(saved.length,0,'native single tap has not been reported yet')
        assert.equal(find(submit).disabled,true)
        await actOn(()=>{find(map).onMoving!(true);t.mock.timers.tick(700)})
        assert.equal(find(submit).disabled,true,'movement outlives touch')
        await actOn(()=>find(map).onMoving!(false))
        assert.equal(find(submit).disabled,false)
        await actOn(()=>{find(map).onPinTouch!(true);find(map).onPinTouch!(false);t.mock.timers.tick(600)})
        assert.equal(find(submit).disabled,false,'cancelled touch without a camera event')
        await mount('move')
        await actOn(()=>{find(map).onMoving!(true);find(submit).onPress!()})
        assert.equal(saved.length,0)
        await mount('pick')
        await actOn(()=>{find(map).onPick!(at(19.789));find(submit).onPress!()})
        assert.equal(saved.length,0)
        assert.equal(find(submit).disabled,true)
        await actOn(()=>{t.mock.timers.tick(500)})
        await actOn(()=>find(map).onPick!(at(19.811)))
        await actOn(()=>{t.mock.timers.tick(500)})
        assert.equal(pending.length,2)
        const [late,last]=pending.splice(0)
        await actOn(()=>last!({...reading,...at(19.811),resolutionId:'last'}))
        await actOn(()=>late!({...reading,...at(19.789),resolutionId:'late'}))
        assert.equal(saved.length,0)
        assert.equal(find(submit).disabled,false)
        await actOn(()=>{find(submit).onPress!();find(submit).onPress!()})
        assert.equal(saved.length,1)
        assert.equal(saved[0]![0]!.resolutionId,'last')
        assert.equal(saved[0]![0]!.longitude,19.811)
        saved.length=0
      }
      reverse=undefined
    })
    const previewA={label:'Probni trg, Novi Sad',latitude:45.251,longitude:19.851}
    const previewB={label:'Probni park, Novi Sad',latitude:45.242,longitude:19.824}
    type MapRequest=NonNullable<Draft['facts']['mapRequest']>
    function previewDraft(id:string,override:Partial<MapRequest>={}):Draft {
      return {id,role:'NEED',market:'RS',stage:'ASK',version:1,updatedAt:'',baseProfileVersion:null,
        points:[],pointHints:[],resultId:null,mediaIds:[],missing:['address'],
        turns:[{requestId:'now',version:0,text:'Probni',state:'DONE',reply:'Proverite mesto.',placesChanged:true,at:''}],
        facts:{services:[{id:'sample',label:'Primer',modes:['ON_SITE']}],locations:['Novi Sad'],
          mapRequest:{turnId:'now',queries:['Probni, Novi Sad'],suggestions:['several'],
            previews:[[previewA,previewB]],expiresAt:Date.now()+60_000,...override}}}
    }
    const displayPreviews=(draft:Draft,assist=true,onSave:(value:Confirmed[])=>void=()=>assert.fail('unexpected pin'))=>{
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      return actOn(()=>root.render(h(InlinePoint,{key:draft.id,draft,active:true,assist,suggestMap:true,onPan:noop,onSave})))
    }
    const checkQuiet=()=>{
      assert.equal(occurrences('Izaberite mesto'),0)
      assert.ok(!widgets.has('map-inline') && !widgets.has('map-pick') && !widgets.has('find-place'))
      assert.ok(![...widgets.keys()].some(k=>/^(inline-preview-|preview-place-)/.test(k)))
    }
    const searchStop=async(i:number)=>{
      checkQuiet()
      await press('inline-point-'+i)
      assert.ok(widgets.has('find-place') && !widgets.has('preview-place-0'))
      await press('search-address')
    }
    await t.test('five similar addresses stay out of chat and are distinct after an explicit map search',async t=>{
      await actOn(()=>root.render(null))
      t.mock.timers.enable({apis:['setTimeout']})
      const from=lookups.length,saved:Confirmed[][]=[]
      const areas=['Sever','Jug','Исток','Zapad','Centar']
      const labels=areas.map(area=>'32a, Probna ulica, '+area)
      const views=labels.map((label,i)=>({...previewB,label:label+', Novi Sad, Srbija',latitude:45.23+i/100}))
      const draft=previewDraft('same-road',{queries:['Probna ulica 32a, Novi Sad'],previews:[views]})
      await displayPreviews(draft,true,value=>saved.push(value))
      await searchStop(0)
      const rows=views.map((_,i)=>find('preview-place-'+i) as Widget & {detail?:string})
      assert.deepEqual(rows.map(row=>[row.label,row.detail].filter(Boolean).join(', ')),views.map(x=>x.label))
      assert.deepEqual(rows.map(row=>row.label),labels)
      await press('preview-place-4')
      assert.deepEqual(find('map-pick').initialCamera?.center,geo.areaView(views[4]!).pin)
      assert.ok(find('confirm-pin').disabled)
      await actOn(()=>closeEditor!())
      await searchStop(0)
      await press('preview-place-2')
      assert.deepEqual(find('map-pick').initialCamera?.center,geo.areaView(views[2]!).pin)
      assert.equal(lookups.length,from)
      assert.equal(saved.length,0)
      await actOn(()=>find('map-pick').onPick!({latitude:reading.latitude,longitude:reading.longitude}))
      await actOn(()=>{t.mock.timers.tick(500)})
      assert.equal(lookups.length,from+1)
      assert.equal(saved.length,0)
      await press('confirm-pin')
      assert.deepEqual(saved.map(row=>row.map(pin=>pin.resolutionId)),[['proof']])
    })
    await t.test('a manual edit of stop two keeps only the original live views of the other stops',async t=>{
      await actOn(()=>root.render(null))
      t.mock.timers.enable({apis:['Date','setTimeout'],now:Date.now()})
      const from=lookups.length
      const a={...previewA,label:'Плави круг А, Ниш'},b={...previewB,label:'Plavi krug B, Niš'}
      const c={label:'Соколана, Крагујевац',latitude:44.01,longitude:20.91}
      const draft=previewDraft('other-stop',{queries:['Plavi krug, Niš',null,'Sokolana, Kragujevac'],
        suggestions:['several',null,'missing'],previews:[[a,b],null,[c]]})
      draft.version=2
      draft.facts.locations=['Ниш','Beograd','Крагујевац']
      draft.pointHints=[null,null,null]
      draft.facts.locationChange={turnId:'move',stops:[2]}
      draft.turns.push({...draft.turns[0]!,requestId:'move',version:1,text:'Drugu ću na mapi.'})
      assert.equal(suggestions.previewPlaces(draft,1),undefined)
      assert.deepEqual(suggestions.previewPlaces(draft,2),[c])
      await displayPreviews(draft)
      await searchStop(0)
      const key='preview-place-0'
      assert.equal(find(key).label,'Плави круг А')
      const prior=find(key).onPress!
      await displayPreviews(draft,false)
      await actOn(prior)
      assert.ok(!widgets.has(key) && !widgets.has('map-pick'))
      await displayPreviews(draft)
      await searchStop(0)
      const late=find(key).onPress!
      await actOn(()=>{t.mock.timers.tick(60_000);late()})
      assert.ok(!widgets.has(key) && !widgets.has('map-pick'))
      assert.equal(suggestions.previewPlaces(draft,2),undefined)
      assert.equal(lookups.length,from)
    })
    await t.test('a retained preview needs the actual source, matching edit and cleared slots',()=>{
      const draft=previewDraft('no-leaks',{queries:['Probni, Novi Sad',null],
        suggestions:['several',null],previews:[[previewA,previewB],null]})
      draft.version=2
      draft.facts.locations=['Novi Sad','Beograd']
      draft.pointHints=[null,null]
      draft.facts.locationChange={turnId:'move',stops:[2]}
      const source=draft.turns[0]!,edit={...source,requestId:'move',version:1}
      draft.turns=[source,edit]
      const views=()=>suggestions.previewPlaces(draft,0)
      for (const turns of [[edit],[{...source,placesChanged:false},edit],[source,{...edit,version:0}],
        [source,{...edit,requestId:'other'}],[source,edit,{...edit,requestId:'new',version:2}]]) {
        draft.turns=turns
        assert.equal(views(),undefined)
      }
      draft.turns=[source,edit]
      const req=draft.facts.mapRequest!
      for (const stale of [{queries:[req.queries[0]!,'Trg, Beograd']},
        {suggestions:[req.suggestions![0]!,'missing' as const]},{previews:[req.previews![0]!,[previewA]]}]) {
        draft.facts.mapRequest={...req,...stale}
        assert.equal(views(),undefined)
      }
      draft.facts.mapRequest=req
      delete draft.facts.locationChange
      assert.equal(views(),undefined)
    })
    await t.test('one public area is an unconfirmed view, never a pin or an extra search',async()=>{
      const from=lookups.length
      const draft=previewDraft('area-only',{queries:[previewB.label],suggestions:['missing'],previews:[[previewB]]})
      await displayPreviews(draft)
      const view={center:geo.areaView(previewB).pin,zoom:14}
      assert.deepEqual(find('map-inline').initialCamera,view)
      assert.equal(find('map-address').children,previewB.label)
      assert.ok(find('confirm-inline-pin').disabled && !widgets.has('inline-preview-0-0'))
      assert.ok(widgets.has('Search by LocationIQ.com'))
      await press('inline-expand')
      assert.deepEqual(find('map-pick').initialCamera,view)
      assert.ok(find('confirm-pin').disabled)
      await displayPreviews(draft,false)
      assert.ok(!widgets.has('map-inline') && !widgets.has('map-pick'))
      const qualified={...previewA,label:'Probni trg, Bukovac, Novi Sad'}
      const district=previewDraft('qualified',{queries:[qualified.label],suggestions:['missing'],previews:[[qualified]]})
      district.facts.locations=['Bukovac, Novi Sad']
      await displayPreviews(district)
      assert.deepEqual(find('map-inline').initialCamera?.center,geo.areaView(qualified).pin)
      assert.ok(find('confirm-inline-pin').disabled)
      assert.equal(lookups.length,from)
    })
    await t.test('manual alternatives cannot be chosen after closing the search, expiry or loss of consent',async t=>{
      await actOn(()=>root.render(null))
      t.mock.timers.enable({apis:['Date','setTimeout'],now:Date.now()})
      const from=lookups.length
      const draft=previewDraft('several-inline')
      const a='preview-place-0',b='preview-place-1'
      await displayPreviews(draft)
      await searchStop(0)
      assert.equal(find(a).label,'Probni trg')
      assert.equal(find(b).label,'Probni park')
      assert.ok(!widgets.has('map-inline') && widgets.has('find-place'))
      const old=find(a).onPress!
      await actOn(()=>{find(b).onPress!();old()})
      assert.deepEqual(find('map-pick').initialCamera,{center:geo.areaView(previewB).pin,zoom:14})
      assert.ok(!widgets.has(a) && !widgets.has(b) && find('confirm-pin').disabled)
      await actOn(()=>closeEditor!())
      checkQuiet()
      await displayPreviews(draft,false)
      await actOn(old)
      checkQuiet()
      await displayPreviews(draft)
      await searchStop(0)
      const late=find(b).onPress!
      await actOn(()=>{t.mock.timers.tick(60_000);late()})
      assert.ok(!widgets.has(a) && !widgets.has(b) && !widgets.has('map-pick'))
      assert.equal(lookups.length,from)
    })
    await t.test('a correction in the same city retires the list and callbacks of the earlier revision',async()=>{
      const draft=previewDraft('correction'),from=lookups.length
      await displayPreviews(draft)
      await searchStop(0)
      const old=find('preview-place-0').onPress!
      const newer=previewDraft(draft.id,{turnId:'newer',queries:[previewB.label],
        suggestions:['missing'],previews:[[previewB]]})
      newer.version=2
      newer.turns=[...draft.turns,{...draft.turns[0]!,requestId:'newer',version:1,text:'Probni park'}]
      await displayPreviews(newer)
      await actOn(old)
      assert.deepEqual(find('map-inline').initialCamera?.center,geo.areaView(previewB).pin)
      await displayPreviews({...newer,version:3,facts:{...newer.facts,mapRequest:undefined,awaitingAddress:true}})
      assert.ok(!widgets.has('map-inline') && !widgets.has('inline-preview-0-0'))
      await press('inline-point-0')
      assert.notDeepEqual(find('map-inline').initialCamera?.center,geo.areaView(previewB).pin)
      assert.ok(find('confirm-inline-pin').disabled)
      assert.equal(lookups.length,from)
    })
    await t.test('an ambiguous stop waits for a reply, and a manual route advances one pin at a time',async t=>{
      await actOn(()=>root.render(null))
      t.mock.timers.enable({apis:['setTimeout']})
      const from=lookups.length,saved:Confirmed[][]=[]
      const start={...reading,privateLabel:'Probno polazište',resolutionId:'first'}
      const draft=previewDraft('ordered-previews',{queries:['Polazište, Novi Sad','Probni, Novi Sad',null],
        suggestions:[start,'several',null],previews:[null,[previewA,previewB],null]})
      const end:Confirmed={...reading,confirmed:true,resolutionId:'last',note:'Kapija'}
      draft.facts.locations=['Novi Sad','Novi Sad','Novi Sad']
      draft.pointHints=[null,null,end]
      await displayPreviews(draft,true,value=>saved.push(value))
      checkQuiet()
      await press('inline-point-0')
      assert.equal(find('map-address').children,start.privateLabel)
      assert.ok(!widgets.has('inline-preview-1-0'))
      await press('confirm-inline-pin')
      await searchStop(1)
      await press('preview-place-1')
      assert.deepEqual(find('map-pick').initialCamera?.center,geo.areaView(previewB).pin)
      assert.ok(find('confirm-pin').disabled)
      assert.equal(lookups.length,from)
      await actOn(()=>find('map-pick').onPick!({latitude:reading.latitude,longitude:reading.longitude}))
      await actOn(()=>{t.mock.timers.tick(500)})
      assert.equal(lookups.length,from+1)
      assert.equal(saved.length,0)
      await press('confirm-pin')
      assert.deepEqual(saved.map(row=>row.map(p=>p.resolutionId)),[['first','proof','last']])
      assert.deepEqual(saved[0]![2],end)
    })
    await t.test('a delayed press cannot reopen the preceding station even when both queries and views repeat',async t=>{
      await actOn(()=>root.render(null))
      t.mock.timers.enable({apis:['setTimeout']})
      const from=lookups.length
      const draft=previewDraft('returning-route',{queries:['Probni, Novi Sad','Probni, Novi Sad'],
        suggestions:['several','several'],previews:[[previewA,previewB],[previewA,previewB]]})
      draft.facts.locations=['Novi Sad','Novi Sad']
      await displayPreviews(draft)
      await searchStop(0)
      const late=find('preview-place-0').onPress!
      await press('preview-place-1')
      await actOn(()=>find('map-pick').onPick!({latitude:reading.latitude,longitude:reading.longitude}))
      await actOn(()=>{t.mock.timers.tick(500)})
      await press('confirm-pin')
      checkQuiet()
      await actOn(late)
      checkQuiet()
      await searchStop(1)
      await press('preview-place-0')
      assert.equal(find('map-pick').pinRole,'end')
      assert.deepEqual(find('map-pick').initialCamera?.center,geo.areaView(previewA).pin)
      assert.equal(lookups.length,from+1)
    })
    await t.test('unknown, malformed, out-of-order or stale search results do not expose any public candidates',async()=>{
      const from=lookups.length
      const rejected:Partial<MapRequest>[]=[{queries:[null]},{queries:[' ']},{queries:[]},{turnId:'old'},
        {queries:['Probni, Niš']},{queries:['Novi Sad, Novi Sad']},
        {queries:[previewB.label],suggestions:['missing'],previews:[[previewA]]},
        {queries:[previewB.label],suggestions:['missing'],previews:[[{...previewB,label:'Novi Sad, Srbija'}]]},
        {expiresAt:undefined},{expiresAt:Date.now()-1},{suggestions:['unavailable']},{suggestions:[]},
        {previews:[]},{previews:[null]},{previews:[[previewA]]},{suggestions:['missing']},
        {previews:[[previewA,{...previewB,label:previewA.label}]]},
        {previews:[[previewA,{...previewA,label:previewB.label}]]},
        {previews:[[previewA,{...previewB,latitude:NaN}]]},
        {previews:[Array.from({length:6},(_,i)=>({...previewB,latitude:45+i/100,label:'Primer '+i+', Novi Sad'}))]}]
      for(const [i,changes] of rejected.entries()){
        await displayPreviews(previewDraft('excluded-'+i,changes))
        assert.ok(!widgets.has('inline-preview-0-0') && !widgets.has('map-inline'),String(i))
      }
      const old=previewDraft('old-place')
      old.turns.push({...old.turns[0]!,requestId:'new-place',placesChanged:true})
      await displayPreviews(old)
      assert.ok(!widgets.has('inline-preview-0-0') && !widgets.has('map-inline'))
      const replaced=previewDraft('manual-replacement')
      replaced.facts.locationChange={turnId:'replacement',stops:[1]}
      await displayPreviews(replaced)
      assert.ok(!widgets.has('inline-preview-0-0') && !widgets.has('map-inline'))
      await displayPreviews({...previewDraft('other-market'),market:'BA'})
      assert.ok(!widgets.has('inline-preview-0-0') && !widgets.has('map-inline'))
      const saved=previewDraft('saved-point')
      saved.points=[{...reading,confirmed:true}]
      await displayPreviews(saved)
      assert.ok(!widgets.has('inline-preview-0-0') && !widgets.has('map-inline'))
      assert.ok(find('inline-point-0').accessibilityLabel?.includes('Potvrđeno'))
      const wrongVersion=previewDraft('wrong-version')
      wrongVersion.turns[0]!.version=wrongVersion.version
      await displayPreviews(wrongVersion)
      assert.ok(!widgets.has('inline-preview-0-0') && !widgets.has('map-inline'))
      const later=previewDraft('bad-destination',{queries:[null,'Probni, Novi Sad'],
        previews:[null,[previewA]],suggestions:[null,'several']})
      later.facts.locations=['Novi Sad','Novi Sad']
      later.facts.mapNext={turnId:'now',topic:'details'}
      later.pointHints=[{...reading,confirmed:true},null]
      await displayPreviews(later)
      assert.ok(!widgets.has('map-inline') && !widgets.has('inline-preview-1-0'))
      await press('inline-point-1')
      assert.ok(find('confirm-inline-pin').disabled)
      assert.equal(lookups.length,from)
    })
    await t.test('a fresh landmark focuses both maps on its verified point only, never a city in its place',async()=>{
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      const saved:Confirmed[][]=[]
      const from=lookups.length
      const hit={...reading,privateLabel:reading.label}
      const query={turnId:'new',queries:['Probni objekat, Novi Sad']}
      type Request=NonNullable<Draft['facts']['mapRequest']>
      const show=(id:string,mapRequest?:Request,assist=true,missing=['pin'])=>{
        const draft:Draft={id,market:'RS',role:'NEED',stage:'ASK',version:1,points:[],pointHints:[],
          missing,updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,turns:[],
          facts:{services:[{id:'test',label:'Primer',modes:['ON_SITE']}],locations:['Novi Sad'],mapRequest}}
        return actOn(()=>root.render(h(InlinePoint,{key:id,draft,active:true,assist,suggestMap:true,
          onPan:noop,onSave:points=>saved.push(points)})))
      }
      const collapsed=()=>{
        assert.ok(widgets.has('inline-point-0'))
        assert.ok(!widgets.has('map-inline') && !widgets.has('map-pick'))
      }
      await show('city',undefined,true,['address'])
      collapsed()
      for (const issue of ['missing','several',null] as const) {
        await show('result-'+issue,{...query,suggestions:[issue]})
        collapsed()
      }
      await show('no-result',query,true,[])
      collapsed()
      await show('unknown-anchor',{...query,suggestions:[{...hit,placeId:'unknown'}]})
      collapsed()
      await show('revoked',{...query,suggestions:[hit]},false)
      collapsed()
      await press('inline-point-0')
      assert.ok(widgets.has('map-inline'),'manual mode offers a viewport without showing the revoked result')
      assert.notDeepEqual(find('map-inline').initialCamera?.center,{latitude:hit.latitude,longitude:hit.longitude})
      assert.equal(find('confirm-inline-pin').disabled,true)
      assert.notEqual(find('map-address').children,hit.privateLabel)
      await show('outage',{...query,suggestions:['unavailable']})
      collapsed()
      await press('inline-point-0')
      assert.ok(widgets.has('map-inline') && widgets.has('inline-find') && !widgets.has('confirm-inline-pin'))
      await show('found',{...query,suggestions:[hit]})
      const center={latitude:hit.latitude,longitude:hit.longitude}
      assert.deepEqual(find('map-inline').initialCamera,{center,zoom:16})
      assert.equal(find('map-inline').interactive,true)
      assert.ok(!widgets.has('map-pick'))
      await press('inline-expand')
      assert.deepEqual(find('map-pick').initialCamera,{center,zoom:17})
      assert.equal(lookups.length,from)
      assert.equal(saved.length,0)
    })
    await t.test('a return to the same suggested pin needs a separate tap and keeps the middle visit in order',async()=>{
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      const from=lookups.length
      const start={...reading,privateLabel:'Početak i povratak'}
      const middle={...reading,privateLabel:'Međustanica',longitude:19.77,resolutionId:'second'}
      const saved:Confirmed[][]=[]
      const draft:Draft={id:'trip',market:'RS',role:'NEED',stage:'ASK',version:1,points:[],pointHints:[],
        missing:['pin'],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,turns:[],
        facts:{services:[{id:'test',label:'Prevoz robe',modes:['ON_SITE']}],locations:['Futog','Futog','Futog'],
          mapRequest:{turnId:'a',queries:['Prvi, Futog','Drugi, Futog','Prvi, Futog'],suggestions:[start,middle,start]}}}
      const show=(key:string)=>actOn(()=>root.render(h(InlinePoint,{key,draft,active:true,assist:true,
        onPan:noop,onSave:points=>saved.push(points)})))
      await show('first')
      await press('inline-point-0')
      assert.equal(find('map-address').children,start.privateLabel)
      await press('confirm-inline-pin')
      assert.equal(find('map-address').children,middle.privateLabel)
      await press('confirm-inline-pin')
      assert.equal(find('map-address').children,start.privateLabel)
      assert.equal(saved.length,0)
      await show('resumed')
      await press('inline-point-2')
      assert.equal(find('map-address').children,start.privateLabel)
      assert.equal(saved.length,0)
      await press('confirm-inline-pin')
      assert.deepEqual(saved.map(points=>points.map(p=>p.resolutionId)),[['proof','second','proof']])
      assert.equal(lookups.length,from)
    })
    await t.test('distinct search labels open only a map view and cannot survive an edit or revoked permission',async()=>{
      const {GeoSearch}=modules['./geo-lookup'] as typeof import('../../src/interview/geo-lookup.tsx')
      const selected:geo.PinChoice[]=[]
      const show=(manual=false)=>actOn(()=>root.render(h(GeoSearch,{key:'previews',initial:'Probna hala',market:'RS',
        manual,assign:false,onLocal:()=>assert.fail('unexpected local suggestion'),onCandidate:item=>selected.push(item)})))
      const one={label:'Hala A, Ogledna 8, Novi Sad',latitude:45.26,longitude:19.82}
      const two={label:'Hala B, Ulica primera 7, Novi Sad',latitude:45.25,longitude:19.84}
      const start=lookups.length, written=writes.length
      searchResult={candidates:[one,two]}
      await show()
      assert.ok(!widgets.has('preview-place-0'))
      await press('search-address')
      assert.equal(selected.length,0)
      assert.equal(find('preview-place-0').label,'Hala A')
      assert.equal(find('preview-place-1').label,'Hala B')
      const old=find('preview-place-0').onPress!
      await press('preview-place-1')
      assert.equal(selected[0]?.provided,false)
      assert.equal(selected[0]?.receipt,undefined)
      assert.equal(selected[0]?.privateLabel,two.label)
      assert.deepEqual(selected[0]?.pin,{latitude:two.latitude,longitude:two.longitude})
      assert.equal(lookups.length,start+1)
      await actOn(()=>find('find-place').onChangeText!('Druga hala'))
      assert.ok(!widgets.has('preview-place-0'))
      await actOn(old)
      await press('search-address')
      const stale=find('preview-place-1').onPress!
      await show(true)
      assert.ok(!widgets.has('preview-place-1') && !widgets.has('search-address'))
      await actOn(stale)
      await show()
      assert.ok(!widgets.has('preview-place-0'))
      assert.equal(selected.length,1)
      assert.equal(lookups.length,start+2)
      assert.equal(writes.length,written)
      searchResult=undefined
    })
    await t.test('the full map consumes the first of two immediate taps on the same result list',async()=>{
      const {PointEditor}=modules['./point-editor'] as typeof import('../../src/interview/point-editor.tsx')
      const draft=previewDraft('two-taps')
      draft.facts.locations=['Niš']
      delete draft.facts.mapRequest
      const first={label:'Ђачко игралиште Запад, Ниш, Србија',latitude:43.32,longitude:21.89}
      const second={label:'Đačko igralište Istok, Niš, Srbija',latitude:43.31,longitude:21.90}
      searchResult={candidates:[first,second]}
      const from=lookups.length
      await actOn(()=>root.render(h(PointEditor,{draft,index:0,previous:null,assist:true,initialSearch:'find',
        onSave:()=>assert.fail('automatic save'),onClose:()=>assert.fail('automatic close')})))
      await actOn(()=>find('find-place').onChangeText!('Đačko igralište, Niš'))
      await press('search-address')
      const choose=find('preview-place-1').onPress!, late=find('preview-place-0').onPress!
      await actOn(()=>{choose();late()})
      assert.equal(lookups.length,from+1)
      assert.ok(find('confirm-pin').disabled)
      assert.deepEqual(find('map-pick').initialCamera?.center,geo.areaView(second).pin)
    })

    await t.test('an explicit locality has the same meaning on both maps in both scripts',async()=>{
      const {GeoSearch}=modules['./geo-lookup'] as typeof import('../../src/interview/geo-lookup.tsx')
      const text='Плави круг, Ниш'
      const from=lookups.length,written=writes.length,chosen:geo.PinChoice[]=[]
      const a={label:'Plavi krug istok, Niš, Srbija',latitude:43.32,longitude:21.89}
      const b={label:'Плави круг запад, Ниш',latitude:43.33,longitude:21.90}
      await actOn(()=>root.render(h(GeoSearch,{key:'structured',initial:text,market:'RS',
        manual:false,assign:false,onLocal:()=>assert.fail('local result'),onCandidate:item=>chosen.push(item)})))
      for(const invalid of [{...b,label:'Druga hala, Niš'},{...b,label:'Plavi krug, Kragujevac'},
          {...a,label:b.label}]) {
        searchResult={candidates:[a,invalid]}
        await press('search-address')
        assert.ok(!widgets.has('preview-place-0') && !widgets.has('preview-place-1'))
        assert.equal(find('find-place').value,text)
      }
      searchResult={candidates:[a,b]}
      await press('search-address')
      assert.equal(find('preview-place-0').label,'Plavi krug istok')
      await press('preview-place-1')
      assert.equal(chosen.length,1)
      assert.equal(chosen[0]?.provided,false)
      assert.equal(chosen[0]?.receipt,undefined)
      assert.equal(lookups.length-from,4)
      assert.equal(writes.length,written)
      searchResult=undefined
    })
    await t.test('expanded map distinguishes several from unverified results without asking for the same city',async()=>{
      const {GeoSearch}=modules['./geo-lookup'] as typeof import('../../src/interview/geo-lookup.tsx')
      const initial='TC Promenada, Novi Sad'
      const from=lookups.length
      const fail=()=>assert.fail('an inconclusive lookup cannot supply a pin')
      const selected:geo.PinChoice[]=[]
      await actOn(()=>root.render(h(GeoSearch,{initial,market:'RS',manual:false,assign:false,onLocal:fail,
        onCandidate:item=>selected.push(item)})))
      assert.equal(lookups.length,from)
      for (const [candidates,expected] of [
        [[reading,{...reading,longitude:19.8}],'Više mesta odgovara pretrazi. Dodajte bliži detalj.'],
        [[reading],'Mesto nije potvrđeno. Precizirajte naziv ili pomerite pin.'],
        [[],'Mesto nije potvrđeno. Precizirajte naziv ili pomerite pin.'],
      ] as const) {
        searchResult={candidates}
        await press('search-address')
        assert.equal(find('notice').value,expected)
        assert.equal(find('find-place').value,initial)
      }
      searchResult={areaOnly:true,candidates:[{...reading,label:'Нови Сад, Србија'}]}
      await press('search-address')
      assert.equal(find('notice').value,'Mesto nije potvrđeno. Precizirajte naziv ili pomerite pin.')
      assert.equal(find('find-place').value,initial)
      assert.equal(selected.length,0)
      await actOn(()=>find('find-place').onChangeText!('Novi Sad'))
      await press('search-address')
      assert.equal(selected.length,1)
      assert.equal(selected[0]?.provided,false)
      assert.equal(selected[0]?.receipt,undefined)
      searchResult=undefined
      assert.equal(lookups.length-from,5)
    })
    await t.test('profile review places shared areas by on-site offers only and never shows a bio on a task',async()=>{
      const draft:Draft={id:'common',market:'RS',role:'WORKER',stage:'READY',version:1,points:[],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:0,resultId:null,missing:[],
        facts:{territoryIds:['gn:3194360'],areas:['Novi Sad'],bio:'Opis za profil',services:[
          {id:'a',label:'Pratnja',modes:['ON_SITE'],capacity:'PRIVATE'},
          {id:'b',label:'Prevod',modes:['REMOTE'],capacity:'BUSINESS'},
          {id:'c',label:'Obuka',modes:['ON_SITE','REMOTE'],capacity:'PRIVATE'},
        ]},turns:[{requestId:'common',state:'DONE',text:'Pružam usluge.',reply:'Spremno.',at:''}]}
      Object.assign(session,{draft,loadFailed:false,issue:undefined,text:'',chatMediaIds:[]})
      await actOn(()=>root.render(h(Interview,{role:'WORKER',key:draft.id})))
      await press('review-draft')
      assert.equal(reviewHeader.title,'Pregledajte profil')
      assert.ok(reviewHeader.back && reviewHeader.end)
      const expected=['Pratnja','Novi Sad','Prevod','Obuka','Novi Sad','Opis za profil']
      assert.deepEqual([...texts].map(w=>w.children).filter(x=>expected.includes(String(x))),expected)
      assert.equal(occurrences('Javni opis „O meni“'),1)
      const need:Draft={...draft,id:'need',role:'NEED',baseProfileVersion:null,facts:{
        intent:'REQUEST',title:'Dva teksta',description:'Potreban je prevod.',schedule:{kind:'FLEXIBLE'},
        services:[{id:'b',label:'Prevod',modes:['REMOTE']}],bio:'Opis za profil',people:1,priceMode:'OFFERS'}}
      Object.assign(session,{draft:need})
      await actOn(()=>root.render(h(Interview,{role:'NEED',key:need.id})))
      await press('review-draft')
      assert.equal(occurrences('Potreban je prevod.'),1)
      assert.equal(occurrences('Dva teksta'),1)
      assert.deepEqual(reviewHeader,{title:undefined,back:undefined,end:undefined})
      assert.equal(find('edit-draft').label,'Izmenite kroz razgovor')
      assert.equal(occurrences('Prevod'),1)
      for(const hidden of ['Opis za profil','Javni opis „O meni“']) assert.equal(occurrences(hidden),0)
      const count=writes.length
      await press('edit-draft')
      assert.ok(widgets.has('review-draft') && !widgets.has('accept-draft'))
      await press('review-draft')
      assert.equal(backListeners.size,1)
      await actOn(()=>{assert.equal([...backListeners][0]!(),true)})
      assert.ok(widgets.has('review-draft') && !widgets.has('accept-draft'))
      assert.equal(writes.length,count)
      assert.equal(session.draft,need)
    })
    await t.test('a long appointment keeps its duration in the card and editing never submits the earlier proposal',async()=>{
      const draft:Draft={id:'overnight',market:'RS',role:'NEED',stage:'READY',version:1,points:[],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,missing:[],
        facts:{intent:'REQUEST',title:'Čas',description:'Jedan čas na daljinu',people:1,priceMode:'OFFERS',
          services:[{id:'drawing',label:'Ilustracija',modes:['REMOTE']}],durationMinutes:90,
          schedule:{kind:'FIXED_WINDOW',startsAt:'2030-12-27T17:00:00Z',endsAt:'2030-12-28T18:00:00Z'}},
        turns:[{requestId:'terms',state:'DONE',text:'Sat i po.',reply:'Proverite termin.',at:''}]}
      Object.assign(session,{draft,loadFailed:false,issue:undefined,text:'',chatMediaIds:[]})
      const before=writes.length
      const show=()=>actOn(()=>root.render(h(Interview,{role:'NEED',key:draft.id})))
      await show()
      const line=[...texts].find(w=>typeof w.children==='string' && w.children.endsWith(' · 1 h 30 min'))
      assert.ok(line)
      assert.equal(line.numberOfLines,undefined,'the end of the time range can take a third line on a narrow screen')
      await press('review-draft')
      assert.equal(find('edit-draft-duration').accessibilityLabel,'Izmenite trajanje, 1 h 30 min')
      await press('edit-draft')
      assert.equal(find('interview-input').value,'')
      assert.equal(occurrences('Proverite termin.'),1)
      assert.ok(!widgets.has('accept-draft'))
      await actOn(()=>find('interview-input').onChangeText!('Ipak dva sata.'))
      await show()
      assert.ok(!widgets.has('review-draft'))
      assert.equal(find('interview-input').value,'Ipak dva sata.')
      assert.equal(writes.length,before)
    })
    await t.test('the full review displays each named territory only under the service it belongs to',async()=>{
      const draft:Draft={id:'split',market:'RS',role:'WORKER',stage:'READY',version:1,points:[],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:0,resultId:null,missing:[],
        facts:{territoryIds:['country:RS'],areas:['Srbija'],services:[
          {id:'one',label:'Krečenje',modes:['ON_SITE'],capacity:'PRIVATE',territoryIds:['gn:3194360'],areas:['Novi Sad']},
          {id:'two',label:'Obuka',modes:['ON_SITE','REMOTE'],capacity:'BUSINESS',territoryIds:['country:RS'],areas:['Srbija']},
          {id:'three',label:'Prevod',modes:['REMOTE'],capacity:'PRIVATE'},
        ]},turns:[{requestId:'offer',state:'DONE',text:'Radim.',reply:'Spremno.',at:''}]}
      Object.assign(session,{draft,loadFailed:false,issue:undefined,text:'',chatMediaIds:[]})
      await actOn(()=>root.render(h(Interview,{role:'WORKER',key:draft.id})))
      assert.ok(!widgets.has('map-inline') && !widgets.has('choose-location'))
      await press('review-draft')
      assert.ok(widgets.has('accept-draft'))
      assert.equal(occurrences('Područje rada'),2)
      const labels=[...texts].map(w=>w.children).filter(x=>['Krečenje','Obuka','Prevod','Novi Sad','Srbija'].includes(String(x)))
      assert.deepEqual(labels,['Krečenje','Novi Sad','Obuka','Srbija','Prevod'])
      savedWork.data={userId:'local',version:1,active:true,services:[{id:'three',modes:['REMOTE'],
        capacity:'PRIVATE',label:'Prevod'}],bio:null,radiusKm:null,areas:[]}
      Object.assign(session,{draft:{...draft,baseProfileVersion:1}})
      await actOn(()=>root.render(h(Interview,{role:'WORKER',key:draft.id})))
      assert.equal(occurrences('Na lokaciji · Novi Sad · Privatno'),1)
      assert.equal(occurrences('Na lokaciji · Srbija · Trgovac'),1)
      assert.equal(occurrences('Na daljinu · Privatno'),1)
      assert.equal(occurrences('Na daljinu · Trgovac'),1)
      assert.equal(find('accept-draft').disabled,false)
      assert.ok(!widgets.has('confirm-work-changes'))
      savedWork.data=undefined
    })
    for (const role of ['NEED','WORKER'] as const) await t.test(role+' shows only the current proposal and cannot accept a superseded one',async()=>{
      const need=role==='NEED',app=fixture()
      const draft:Draft={id:'live-'+role,market:'RS',role,stage:'READY',version:1,points:[],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:need?null:0,resultId:null,missing:[],
        facts:need ? {intent:'REQUEST',title:'Prvi predlog',description:'Dve ilustracije',schedule:{kind:'FLEXIBLE'},
          people:1,priceMode:'OFFERS',services:[{id:'drawing',label:'Ilustracija',modes:['REMOTE']}]} :
          {intent:'OFFER',services:[{id:'drawing',label:'Prvi predlog',modes:['REMOTE'],capacity:'PRIVATE'}]},
        turns:[{requestId:'first',state:'DONE',text:'Ilustracija',reply:'Pregledajte predlog.',at:''}]}
      let remote=draft
      app.io.get=async()=>remote
      const page=await app.open(role,draft.id)
      const original=session.mutate
      let pending:Promise<void>|undefined
      const show=async(next:Draft)=>{
        remote=next
        await page.refocus()
        Object.assign(session,{draft:page.snapshot().draft,loadFailed:false,issue:undefined,text:'',chatMediaIds:[],
          mutate:(...args:Parameters<typeof page.mutate>)=>{pending=page.mutate(...args)}})
        await actOn(()=>root.render(h(Interview,{role,key:draft.id})))
      }
      try {
        await show(draft)
        assert.equal(occurrences('Spremno za pregled'),1)
        const late=find('review-draft').onPress!
        await actOn(()=>voiceBusy(true))
        assert.equal(occurrences('Spremno za pregled'),0)
        await actOn(late)
        assert.ok(!widgets.has('accept-draft'))
        await actOn(()=>voiceBusy(false))
        assert.equal(occurrences('Spremno za pregled'),1)
        const open=find('review-draft').onPress!
        assert.ok(page.write('Izmenio bih nešto'))
        assert.equal(page.snapshot().draft,draft)
        session.text=page.snapshot().text
        await actOn(()=>root.render(h(Interview,{role,key:draft.id})))
        await actOn(open)
        assert.ok(!widgets.has('review-draft') && !widgets.has('accept-draft'))
        assert.equal(page.mutate(need?'tasks.publish':'work.accept',{},undefined,draft),undefined)
        assert.equal(page.snapshot().text,'Izmenio bih nešto')
        assert.ok(page.write(''))
        if (need) {
          assert.ok(page.addChatPhotos(['private-photo']))
          assert.equal(page.mutate('tasks.publish',{},undefined,draft),undefined)
          assert.ok(page.removeChatPhoto('private-photo'))
        }
        await show({...draft,stage:'ASK',missing:[],turns:[...draft.turns,
          {requestId:'clarify',state:'DONE',text:'Izmenio bih nešto',reply:'Šta biste izmenili?',at:''}]})
        assert.ok(!widgets.has('review-draft') && !widgets.has('accept-draft'))
        assert.equal(app.commits.length,0)
        // An unchanged TALK preserves the business fields and decision in SQL.
        const aside:Draft={...draft,version:2,turns:[...draft.turns,
          {requestId:'aside',state:'DONE',text:'Kako radi aplikacija?',reply:'Objašnjenje.',at:''}]}
        await show(aside)
        assert.equal(occurrences('Spremno za pregled'),1)
        assert.equal(occurrences('Prvi predlog'),1)
        await press('review-draft')
        const previousAccept=find('accept-draft').onPress!
        await show({...aside,stage:'ASK',version:3,missing:[need?'price':'areas']})
        assert.ok(!widgets.has('review-draft') && !widgets.has('accept-draft'))
        await show({...aside,version:4,missing:[need?'price':'areas']})
        assert.ok(!widgets.has('review-draft') && !widgets.has('accept-draft'))
        if (need) {
          const suggested:Confirmed={placeId:'gn:3194360',latitude:45.25,longitude:19.83,confirmed:true}
          await show({...aside,version:5,pointHints:[suggested],facts:{...aside.facts,locations:['Novi Sad'],
            services:[{id:'drawing',label:'Ilustracija',modes:['ON_SITE']}]}})
          assert.ok(!widgets.has('review-draft') && !widgets.has('accept-draft'))
        }
        const updated:Draft={...aside,version:6,facts:need?{...aside.facts,title:'Novi predlog'}:
          {intent:'OFFER',services:[{id:'new',label:'Novi predlog',modes:['REMOTE'],capacity:'PRIVATE'}]}}
        await show(updated)
        assert.equal(occurrences('Spremno za pregled'),1)
        assert.equal(occurrences('Prvi predlog'),0)
        assert.equal(occurrences('Novi predlog'),1)
        await actOn(previousAccept)
        await pending
        assert.deepEqual(app.commits.map(op=>op.body.version),[],'a delayed old tap cannot authorize a newer draft')
        const openPrevious=find('review-draft').onPress!
        await press('review-draft')
        if (need) {
          await show({...updated,version:7,mediaIds:['local-photo']})
          assert.ok(widgets.has('accept-draft'),'adding a photo in this review must keep it open')
        }
        const changed:Draft={...updated,version:8,facts:need?
          {...updated.facts,priceMode:'MY_PRICE',price:{minor:1000000,currency:'RSD'},priceBasis:'TOTAL',people:2} :
          {...updated.facts,bio:'Radim u studiju.'},
          turns:[...updated.turns,{requestId:'another-turn',state:'DONE',text:'Izmena.',reply:'Pregledajte.',at:''}]}
        await show(changed)
        assert.ok(!widgets.has('accept-draft'),'a new READY turn needs a fresh review')
        assert.equal(occurrences('Spremno za pregled'),1)
        await actOn(openPrevious)
        assert.ok(!widgets.has('accept-draft'),'a delayed summary tap cannot open a newer proposal')
        assert.equal(app.commits.length,0)
        await press('review-draft')
        await press('accept-draft')
        await pending
        assert.deepEqual(app.commits.map(op=>op.body.version),[8])
      } finally {
        page.close()
        session.mutate=original
      }
    })
    await t.test('a lost activation receipt allows an explicit retry of the same approved profile in its review',async()=>{
      const app=fixture()
      const service:WorkProfile['services'][number]={id:'draw',label:'Crtanje',modes:['REMOTE'],capacity:'PRIVATE'}
      const draft:Draft={id:'work-retry',market:'RS',role:'WORKER',stage:'READY',version:2,points:[],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:3,resultId:null,missing:[],
        facts:{services:[service]},
        turns:[{requestId:'offer',state:'DONE',text:'Samo crtanje',reply:'Pregledajte profil.',at:''}]}
      const old:WorkProfile={userId:'local',version:3,active:true,areas:[],radiusKm:null,bio:null,
        services:[service,{id:'design',label:'Dizajn',modes:['REMOTE'],capacity:'PRIVATE'}]}
      savedWork.data=old
      app.io.get=async()=>draft
      app.io.commit=async op=>{
        app.commits.push(op)
        if(app.commits.length===1) throw {code:'NETWORK',uncertain:true}
        return {id:'work'}
      }
      const page=await app.open('WORKER',draft.id)
      const ui=modules['./session'] as {useDraftSession:()=>object}
      const original=ui.useDraftSession
      let pending:Promise<void>|undefined
      const show=async()=>{
        const state=page.snapshot()
        ui.useDraftSession=()=>({...session,...state,busy:state.progress!=='idle'||!!state.pending||state.loadFailed,
          mutate:(...args:Parameters<typeof page.mutate>)=>{pending=page.mutate(...args)},
          retry:()=>{pending=page.retry(state)}})
        await actOn(()=>root.render(h(Interview,{role:'WORKER',key:draft.id})))
      }
      try {
        await show()
        await press('review-draft')
        assert.ok(find('accept-draft').disabled)
        await press('confirm-work-changes')
        await press('accept-draft')
        await pending
        await show()
        await press('Proverite ishod')
        await pending
        await show()
        assert.equal(page.snapshot().unreceived,true)
        assert.equal(app.commits.length,1)
        savedWork.data={...old,version:4}
        await show()
        assert.ok(find('Pokušajte ponovo').disabled,'a different profile revision still blocks resend')
        savedWork.data=old
        await show()
        await press('Pokušajte ponovo')
        await pending
        await show()
        assert.equal(app.commits.length,2)
        assert.deepEqual(app.commits[1],app.commits[0])
        assert.ok(widgets.has('visit-result'))
        assert.equal(backListeners.size,0)
      } finally {
        page.close()
        savedWork.data=undefined
        ui.useDraftSession=original
      }
    })
    await t.test('Android Back closes a visible review and passes through immediately after saving',async()=>{
      const draft:Draft={id:'review-back',market:'RS',role:'WORKER',stage:'READY',version:1,points:[],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:1,resultId:null,missing:[],
        facts:{services:[{id:'drawing',label:'Ilustracija',modes:['REMOTE'],capacity:'PRIVATE'}]},
        turns:[{requestId:'review-back',state:'DONE',text:'Crtam',reply:'Spremno.',at:''}]}
      const show=()=>actOn(()=>root.render(h(Interview,{role:'WORKER',key:draft.id})))
      Object.assign(session,{draft,loadFailed:false,issue:undefined,text:'',chatMediaIds:[]})
      await show()
      assert.equal(backListeners.size,0)
      await press('review-draft')
      assert.ok(widgets.has('accept-draft'))
      assert.equal(backListeners.size,1)
      assert.equal(fixedReviewActions,true)
      Object.assign(display,{width:320,height:568,fontScale:2})
      await show()
      assert.equal(fixedReviewActions,false,'confirmation must scroll with a long declaration')
      assert.ok(widgets.has('accept-draft'))
      Object.assign(display,{width:360,height:720,fontScale:1})
      await show()
      assert.equal(fixedReviewActions,true)
      assert.equal(backListeners.size,1)
      await actOn(()=>{assert.equal([...backListeners][0]!(),true)})
      assert.ok(widgets.has('review-draft'))
      assert.equal(backListeners.size,0)
      await press('review-draft')
      Object.assign(session,{published:'saved-profile'})
      try {
        await show()
        assert.ok(widgets.has('visit-result'))
        assert.equal(backListeners.size,0,'the hidden review must not consume the first Back press')
      } finally {
        Reflect.deleteProperty(session,'published')
      }
    })
    await t.test('a new edit keeps the saved work bio readable while composing, without exposing a stale action',async()=>{
      const bio='Isključivo probni tekst za proveru prikaza.'
      const draft:Draft={id:'current-work',market:'RS',role:'WORKER',stage:'READY',version:1,points:[],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:3,resultId:null,missing:[],turns:[],
        facts:{services:[{id:'x',label:'Montaža videa',modes:['REMOTE'],capacity:'PRIVATE'}],bio}}
      const show=()=>actOn(()=>root.render(h(Interview,{role:'WORKER',key:draft.id})))
      const saved=savedWork.data, before=writes.length, from=lookups.length
      Object.assign(session,{draft,text:'',busy:false,loadFailed:false,issue:undefined,chatMediaIds:[],
        pending:undefined,sentId:undefined,restoredRequestId:undefined})
      savedWork.data={userId:'local',active:true,version:3,bio,radiusKm:null,areas:[],
        services:[{id:'x',label:'Montaža videa',modes:['REMOTE'],capacity:'PRIVATE'}]}
      await show()
      assert.ok(widgets.has('review-draft'))
      await press('review-draft')
      assert.equal(occurrences(bio),1)
      await press('edit-draft')
      await actOn(()=>find('interview-input').onChangeText!('Izmene u mom opisu'))
      await show()
      assert.equal(find('interview-input').value,'Izmene u mom opisu')
      assert.ok(!widgets.has('review-draft') && !widgets.has('accept-draft'))
      assert.equal(occurrences(bio),1,'first correction needs the old text')
      for(const patch of [
        {profileChanged:true},
        {baseProfileVersion:0},
        {turns:[{requestId:'chat',state:'DONE',text:'Moj novi opis',reply:'Spremno.',at:''}]},
        {facts:{...draft.facts,bio:undefined,bioSuggestion:bio}},
      ]) {
        Object.assign(session,{draft:{...draft,...patch}})
        await show()
        assert.equal(occurrences(bio),0)
      }
      Object.assign(session,{draft,text:'',loadFailed:true})
      await show()
      assert.equal(occurrences(bio),0)
      assert.equal(writes.length,before)
      assert.equal(lookups.length,from)
      Object.assign(session,{loadFailed:false})
      savedWork.data=saved
    })
    await t.test('the first profile needs no comparison, an edit compares only the matching owner and version',async()=>{
      const draft:Draft={id:'compare-work',market:'RS',role:'WORKER',stage:'READY',version:3,points:[],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:0,resultId:null,missing:[],
        facts:{services:[{id:'help',label:'Fizička pomoć',modes:['ON_SITE'],capacity:'PRIVATE'}],
          areas:['Novi Sad'],territoryIds:['gn:3194360'],bio:'Novi opis'},
        turns:[{requestId:'edit-work',state:'DONE',text:'Pomažem',reply:'Spremno.',at:''}]}
      const show=()=>actOn(()=>root.render(h(Interview,{role:'WORKER',key:draft.id})))
      Object.assign(session,{draft,loadFailed:false,issue:undefined,text:'',chatMediaIds:[]})
      writes.length=0
      await show()
      await press('review-draft')
      assert.equal(compareProfile,false)
      assert.equal(find('accept-draft').disabled,false)
      assert.ok(!widgets.has('confirm-work-changes'))
      const profile:WorkProfile={userId:'local',active:true,version:5,radiusKm:null,bio:'Stari opis',areas:[],
        territoryIds:['country:RS'],territories:[{id:'country:RS',name:'Srbija',kind:'COUNTRY'}],services:[
          {id:'help',label:'Fizička pomoć',modes:['ON_SITE'],capacity:'BUSINESS'},
          {id:'class',label:'Časovi plesa',modes:['REMOTE'],capacity:'PRIVATE'}]}
      Object.assign(session,{draft:{...draft,baseProfileVersion:5}})
      savedWork.isFetching=true
      await show()
      assert.equal(compareProfile,true)
      assert.equal(find('accept-draft').disabled,true)
      assert.ok(!widgets.has('confirm-work-changes'))
      savedWork.isFetching=false
      for (const data of [null,{...profile,userId:'other'},{...profile,version:6}]) {
        savedWork.data=data
        await show()
        assert.equal(find('accept-draft').disabled,true)
        assert.ok(widgets.has(data?.version===6?'open-current-profile':'reload-work-comparison'))
        assert.equal(occurrences('Stari opis'),0)
      }
      savedWork.data=profile
      await show()
      for(const text of ['Časovi plesa','Fizička pomoć','Stari opis','Novi opis',
        'Na lokaciji · Srbija · Trgovac','Na lokaciji · Novi Sad · Privatno']) assert.equal(occurrences(text),1,text)
      assert.equal(find('accept-draft').disabled,true)
      await actOn(()=>find('accept-draft').onPress!())
      assert.equal(writes.length,0)
      await press('confirm-work-changes')
      assert.equal(find('accept-draft').disabled,false)
      Object.assign(session,{draft:{...draft,baseProfileVersion:5,version:4}})
      await show()
      assert.equal(find('accept-draft').disabled,true,'a new draft revision needs its own consent')
      await press('confirm-work-changes')
      await actOn(()=>{assert.equal([...backListeners][0]!(),true)})
      await press('review-draft')
      assert.equal(find('accept-draft').disabled,true,'reopening the preview must not reuse an unsent confirmation')
      await press('confirm-work-changes')
      await press('accept-draft')
      assert.deepEqual(writes,[['work.accept',{profileVersion:5,confirmCapacity:true},null,session.draft]])
      assert.ok(!widgets.has('resume-samples'))
      writes.length=0
      savedWork.data={...profile,active:false,photoIds:['painting','floor']}
      await show()
      assert.equal(find('resume-samples').value,'painting,floor')
      assert.equal(occurrences('Radovi su javni samo dok je radni profil aktivan.'),1)
      assert.equal(find('accept-draft').disabled,true,'consent from the active profile is not reused')
      await press('confirm-work-changes')
      savedWork.data={...profile,active:false,photoIds:['wall']}
      await show()
      assert.equal(find('resume-samples').value,'wall')
      assert.equal(find('accept-draft').disabled,true,'the confirmed gallery was replaced on another device')
      await press('confirm-work-changes')
      await press('accept-draft')
      assert.deepEqual(writes,[['work.accept',{profileVersion:5,confirmCapacity:true,previousIds:['wall']},null,session.draft]])
      writes.length=0
      savedWork.data={...profile,active:false}
      await show()
      assert.ok(!widgets.has('resume-samples'))
      assert.equal(occurrences('Radovi su javni samo dok je radni profil aktivan.'),0)
      await press('confirm-work-changes')
      await press('accept-draft')
      assert.deepEqual(writes,[['work.accept',{profileVersion:5,confirmCapacity:true,previousIds:[]},null,session.draft]])
      savedWork.data=undefined
      writes.length=0
    })
    await t.test('long unchanged lists fold without hiding the new service or requesting a second consent',async()=>{
      const services:WorkProfile['services']=[1,2,3,4].map(n=>({id:String(n),label:'Rad '+n,modes:['REMOTE'],capacity:'PRIVATE'}))
      const draft:Draft={id:'extra-work',market:'RS',role:'WORKER',stage:'READY',version:3,points:[],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:3,resultId:null,missing:[],
        facts:{services:[...services,{id:'extra',label:'Novi časovi',modes:['REMOTE'],capacity:'PRIVATE'}]},
        turns:[{requestId:'extra-work',state:'DONE',text:'Nudim i časove.',reply:'Spremno.',at:''}]}
      savedWork.data={userId:'local',version:3,active:true,services,bio:null,radiusKm:null,areas:[]}
      Object.assign(session,{draft,loadFailed:false,issue:undefined,text:'',chatMediaIds:[]})
      await actOn(()=>root.render(h(Interview,{role:'WORKER',key:draft.id})))
      await press('review-draft')
      assert.equal(occurrences('Novi časovi'),1)
      assert.equal(occurrences('Rad 4'),0)
      await press('unchanged-work')
      assert.equal(occurrences('Rad 4'),1)
      assert.equal(find('accept-draft').disabled,false)
      assert.ok(!widgets.has('confirm-work-changes'))
      savedWork.data=undefined
    })
    await t.test('a new profile supersedes the open review, but leaves the older conversation readable',async()=>{
      const draft:Draft={id:'old-offer',market:'RS',role:'WORKER',stage:'READY',version:3,points:[],pointHints:[],
        updatedAt:'',mediaIds:[],baseProfileVersion:2,resultId:null,missing:[],
        facts:{services:[{id:'drawing',label:'Ilustracija',modes:['REMOTE'],capacity:'PRIVATE'}]},
        turns:[{requestId:'offer',state:'DONE',text:'Crtam',reply:'Spremno.',at:''}]}
      const show=()=>actOn(()=>root.render(h(Interview,{role:'WORKER',key:'offer'})))
      Object.assign(session,{draft,loadFailed:false,issue:undefined,text:'',chatMediaIds:[]})
      writes.length=0
      await show()
      await press('review-draft')
      assert.equal(find('accept-draft').label,'Sačuvajte i aktivirajte profil')
      Object.assign(session,{draft:{...draft,profileChanged:true},text:'Moja dopuna'})
      await show()
      for (const id of ['accept-draft','review-draft','interview-input','interview-send','edit-draft'])
        assert.ok(!widgets.has(id),id)
      assert.ok(widgets.has('answer-options-offer') && widgets.has('interview-new-chat'))
      assert.ok(!widgets.has('draft-menu'))
      assert.equal(find('previous-profile-input').selectable,true)
      assert.equal(find('previous-profile-input').children,session.text)
      assert.equal(find('open-current-profile').label,'Otvorite radni profil')
      await press('open-current-profile')
      assert.deepEqual(destinations,['/radni-profil'])
      assert.deepEqual(writes,[])
    })
    await t.test('a retried worker message has one unanswered bubble and keeps its editable input and earlier replies',async()=>{
      const text='Radim i u Kikindi.'
      const failed={requestId:'first',state:'FAILED' as const,text,reply:null,at:''}
      const answered={...failed,requestId:'answered',state:'DONE' as const,reply:'Koji kraj još pokrivate?'}
      const draft:Draft={id:'offer-area',market:'RS',role:'WORKER',stage:'ASK',version:1,
        points:[],pointHints:[],updatedAt:'',mediaIds:[],baseProfileVersion:0,resultId:null,missing:[],
        facts:{services:[]},turns:[answered,failed,{...failed,requestId:'again'}]}
      const show=()=>actOn(()=>root.render(h(Interview,{role:'WORKER',key:'repeat'})))
      Object.assign(session,{draft,loadFailed:false,issue:{code:'INVALID_COVERAGE'},text,chatMediaIds:[],focus:undefined})
      writes.length=0
      await show()
      assert.equal(occurrences(text),2,'one answered and one unanswered message')
      assert.equal(occurrences(answered.reply),1)
      assert.equal(occurrences('Bez odgovora'),1)
      assert.equal(find('interview-input').value,text)
      assert.ok(!widgets.has('recover-edit'))
      Object.assign(session,{sentId:undefined,restoredRequestId:'again',issue:undefined})
      await show()
      assert.equal(occurrences('Bez odgovora'),0,'an orphan label would sit under the previous successful answer')
      assert.equal(occurrences('Odgovor nije stigao. Možete ponovo poslati poruku.'),1)
      assert.ok(widgets.has('interview-restored'))
      assert.equal(occurrences(text),1)
      assert.deepEqual(writes,[])
      Object.assign(session,{sentId:'again',restoredRequestId:'again',issue:{code:'MODEL_TIMEOUT'}})
      await show()
      assert.equal(occurrences(text),1,'the matching restored input does not duplicate its failed turn')
      assert.equal(occurrences('Bez odgovora'),0)
      assert.equal(occurrences(answered.reply),1)
      assert.equal(find('interview-input').value,text)
      session.text='Radim i u Kikindi i Senti.'
      await show()
      assert.ok(!widgets.has('interview-restored'))
      assert.equal(occurrences(text),2,'editing restores the original message in history')
      assert.equal(find('interview-input').value,session.text)
      Object.assign(session,{sentId:undefined,restoredRequestId:undefined,issue:{code:'INVALID_COVERAGE'}})
      session.text=''
      await show()
      await press('recover-edit')
      assert.equal(session.text,text)
      assert.equal(draft.turns.length,3)
      assert.deepEqual(writes,[])
      const packet={draftId:draft.id,requestId:'sent',role:draft.role,version:draft.version,text}
      Object.assign(session,{text:'',issue:undefined,pending:{kind:'interview',packet}})
      await show()
      assert.equal(occurrences('Bez odgovora'),0)
      assert.equal(occurrences(text),2)
      Object.assign(session,{recovery:'network',online:false,issue:{code:'NETWORK'}})
      await show()
      assert.equal(occurrences('Čim se veza vrati, proverićemo da li je poruka stigla.'),1)
      assert.equal(occurrences(text),2)
      Object.assign(session,{online:true})
      await show()
      assert.equal(occurrences('Proveravamo da li je poruka stigla…'),1)
      assert.equal(occurrences('Čim se veza vrati, proverićemo da li je poruka stigla.'),0)
      assert.ok(!widgets.has('interview-retry'))
      Object.assign(session,{recovery:undefined,online:undefined,issue:undefined})
      const active={...failed,requestId:'sent',state:'SENT' as const}
      Object.assign(session,{draft:{...draft,turns:[...draft.turns,active]} satisfies Draft})
      await show()
      assert.equal(occurrences('Bez odgovora'),0)
      assert.equal(occurrences(text),2)
      const delivered={...answered,requestId:'sent',reply:'Do kojih mesta dolazite?'}
      Object.assign(session,{pending:undefined,draft:{...draft,turns:[...draft.turns,delivered]}})
      await show()
      assert.equal(occurrences('Bez odgovora'),0)
      assert.equal(occurrences(text),2)
      assert.equal(occurrences(delivered.reply),1)
      assert.equal(occurrences(answered.reply),1)
      assert.deepEqual(writes,[])
    })
    await t.test('a task retry is one bubble during delivery, including a reopened SENT',async()=>{
      const text='Prilažem dimenzije ormara'
      const failed={requestId:'previous',text,state:'FAILED' as const,reply:null,at:''}
      const draft:Draft={id:'retry',market:'RS',role:'NEED',stage:'ASK',version:1,
        points:[],pointHints:[],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,
        missing:[],facts:{services:[]},turns:[failed]}
      const packet={draftId:draft.id,requestId:'retrying',role:draft.role,version:1,text,chatMediaIds:['photo']}
      const show=()=>actOn(()=>root.render(h(Interview,{role:'NEED',key:'task-retry'})))
      Object.assign(session,{draft,issue:undefined,text:'',chatMediaIds:[],sentId:undefined,
        pending:{kind:'interview',packet,restoredRequestId:failed.requestId}})
      await show()
      assert.equal(occurrences(text),1)
      assert.equal(occurrences('Bez odgovora'),0)
      assert.ok(!widgets.has('interview-report-interruption'))
      Object.assign(session,{draft:{...draft,turns:[failed,{...failed,requestId:packet.requestId,state:'SENT'}]}})
      await show()
      assert.equal(occurrences(text),1)
      Object.assign(session,{pending:{kind:'interview',packet}})
      await show()
      assert.equal(occurrences(text),2,'a different photo with the same caption is a separate turn')
      Object.assign(session,{pending:undefined})
    })
    await t.test('zero replies open technical support without sending anything or identifying a conversation',async()=>{
      for (const role of ['NEED','WORKER'] as const) {
        const text='Probni tekst'
        const failed={requestId:'first',text,state:'FAILED' as const,reply:null,at:''}
        const draft:Draft={id:'unanswered',market:'RS',role,stage:'EMPTY',version:0,
          points:[],pointHints:[],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,
          missing:[],facts:{services:[]},turns:[failed]}
        const show=()=>actOn(()=>root.render(h(Interview,{role,key:'unanswered-'+role})))
        const previous=writes.length
        Object.assign(session,{draft,text:'',chatMediaIds:[],sentId:undefined,pending:undefined,
          issue:undefined,restoredRequestId:undefined,focus:undefined})
        await show()
        assert.equal(occurrences('Bez odgovora'),1)
        assert.ok(!widgets.has('answer-options-first'))
        await press('interview-report-interruption')
        assert.equal(destinations.pop(),'/podrska?topic=TECHNICAL')
        Object.assign(session,{text,restoredRequestId:failed.requestId,issue:{code:'MODEL_TIMEOUT'}})
        await show()
        assert.ok(widgets.has('interview-restored'))
        await press('interview-report-interruption')
        assert.equal(destinations.pop(),'/podrska?topic=TECHNICAL')
        assert.equal(session.text,text)
        assert.equal(writes.length,previous)
        Object.assign(session,{draft:undefined})
        await show()
        assert.ok(widgets.has('notice'),'the terminal receipt can arrive without the transcript')
        await press('interview-report-interruption')
        assert.equal(destinations.pop(),'/podrska?topic=TECHNICAL')
        Object.assign(session,{issue:undefined,restoredRequestId:undefined})
        await show()
        assert.ok(!widgets.has('interview-report-interruption'),'ordinary first input')
        Object.assign(session,{draft:{...draft,stage:'ASK',turns:[failed,
          {...failed,requestId:'success',state:'DONE',reply:'Hvala.'}]},text:'',restoredRequestId:undefined,issue:undefined})
        await show()
        assert.ok(!widgets.has('interview-report-interruption') && widgets.has('answer-options-success'))
      }
    })
    await t.test('a reopened failed request is shown once in its own editor, with the failure status',async()=>{
      for(const role of ['NEED','WORKER'] as const) {
        const text='Može i popodne.'
        const failed={requestId:'original',text,state:'FAILED' as const,reply:null,at:''}
        const answered={...failed,requestId:'answered',state:'DONE' as const,reply:'Koji dan?'}
        const draft:Draft={id:'reopened',market:'RS',role,stage:'ASK',version:1,
          points:[],pointHints:[],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,
          missing:[],facts:{services:[]},turns:[answered,failed]}
        const show=()=>actOn(()=>root.render(h(Interview,{role,key:'restored-'+role})))
        Object.assign(session,{draft,text,chatMediaIds:role==='NEED'?['photo']:[],sentId:undefined,
          issue:undefined,restoredRequestId:failed.requestId,focus:undefined})
        await show()
        assert.equal(occurrences(text),1,'only the previous answered bubble')
        assert.equal(occurrences(answered.reply),1)
        assert.equal(occurrences('Bez odgovora'),0)
        assert.equal(occurrences('Odgovor nije stigao. Možete ponovo poslati poruku.'),1)
        assert.ok(widgets.has('interview-restored'))
        assert.equal(find('interview-input').value,text)
        if (role==='NEED') {
          Object.assign(session,{draft:{...draft,turns:[answered,{...failed,chatMediaIds:['different']}]}})
          await show()
          assert.equal(occurrences(text),2,'never hide a separate photo from the history')
          assert.equal(occurrences('Bez odgovora'),1)
          assert.ok(!widgets.has('interview-restored'))
          Object.assign(session,{draft})
        }
        for(const restoredRequestId of [answered.requestId,undefined]) {
          Object.assign(session,{restoredRequestId})
          await show()
          assert.equal(occurrences(text),2,'independent input must not hide the failed bubble')
        }
      }
    })
    await t.test('recovering a failed text only fills an empty composer and never resends',async()=>{
      for (const role of ['NEED','WORKER'] as const) {
        const failed={requestId:'unanswered',state:'FAILED' as const,text:'Samo posle podne',reply:null,at:''}
        const draft:Draft={id:'unanswered',market:'RS',role,stage:'EMPTY',version:0,
          points:[],pointHints:[],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,missing:[],
          facts:{services:[]},turns:[failed]}
        const show=()=>actOn(()=>root.render(h(Interview,{role,key:'recover-'+role})))
        Object.assign(session,{draft,loadFailed:false,issue:undefined,text:'',chatMediaIds:[],focus:undefined})
        writes.length=0
        await show()
        assert.equal(find('recover-edit').label,'Vratite tekst')
        await press('recover-edit')
        await show()
        assert.equal(find('interview-input').value,failed.text)
        assert.equal(occurrences(failed.text),0,'the explicit recovery also identifies this exact request')
        assert.ok(!widgets.has('recover-edit'))
        session.text='Drugi tekst'
        await show()
        assert.ok(!widgets.has('recover-edit'))
        if (role==='NEED') {
          Object.assign(session,{text:'',chatMediaIds:['private-photo']})
          await show()
          assert.ok(!widgets.has('recover-edit'))
        }
        Object.assign(session,{text:'',chatMediaIds:[],draft:{...draft,turns:[{...failed,text:''}]}})
        await show()
        assert.ok(!widgets.has('recover-edit'))
        Object.assign(session,{draft:{...draft,stage:'ASK',turns:[{...failed,version:0,focus:{field:'places',placeIndex:0}}]}})
        await show()
        assert.equal(find('recover-edit').label,'Nastavite izmenu')
        await press('recover-edit')
        assert.equal(session.text,failed.text)
        assert.deepEqual(writes,[])
      }
    })
    await t.test('an ordinary city PICK after an earlier lookup stays manual, even with a locationChange receipt',async()=>{
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      const from=lookups.length
      for (const assist of [true,false]) for (const stage of ['ASK','READY'] as const) {
        const draft:Draft={id:'pick-'+stage+'-'+assist,market:'RS',role:'NEED',stage,version:2,points:[],pointHints:[null],
          missing:stage==='ASK'?['pin']:[],updatedAt:'',mediaIds:[],baseProfileVersion:null,resultId:null,
          turns:[{requestId:'new',text:'Novi Sad',state:'DONE',reply:'Mesto?',placesChanged:true,at:''}],
          facts:{intent:'REQUEST',services:[{id:'test',label:'Primer',modes:['ON_SITE']}],locations:['Novi Sad'],
            locationChange:{turnId:'new',stops:[1]},...(stage==='ASK' && {mapNext:{turnId:'new',topic:'time' as const}})}}
        await actOn(()=>root.render(h(InlinePoint,{key:draft.id,draft,active:true,assist,suggestMap:true,
          onPan:noop,onSave:()=>assert.fail('no automatic confirmation')})))
        if (stage==='ASK') {
          assert.ok(!widgets.has('map-inline') && !widgets.has('inline-point'))
          await press('inline-point-0')
        }
        assert.ok(widgets.has('map-inline') && find('confirm-inline-pin').disabled)
      }
      assert.equal(lookups.length,from)
    })
    await t.test('changing just one stop never opens an unresolved city or discards the other saved pins',async()=>{
      const {InlinePoint}=modules['./inline-point'] as typeof import('../../src/interview/inline-point.tsx')
      const from=lookups.length
      for (const slot of [1,2,0]) for (const mode of ['city','district','hit'] as const) {
        const hints:Confirmed[]=[0,1,2].map(i=>({placeId:reading.placeId,city:reading.city,area:null,confirmed:true,
          latitude:45.25,longitude:19.81+i*.01,resolutionId:'original-'+i,note:'Napomena '+i}))
        const hit={...reading,latitude:45.263,longitude:19.849,privateLabel:'Probna 12',resolutionId:'new'}
        const changed=mode==='district'?'Detelinara, Novi Sad':reading.city
        const draft:Draft={id:'change-'+mode+'-'+slot,market:'RS',role:'NEED',stage:'ASK',version:3,points:[],
          pointHints:hints.map((p,i)=>i===slot?null:p),missing:['pin'],updatedAt:'',mediaIds:[],baseProfileVersion:null,
          resultId:null,turns:[{requestId:'new',text:'Izmena',state:'DONE',reply:'Mesto?',placesChanged:true,at:''}],
          facts:{intent:'REQUEST',services:[{id:'test',label:'Prevoz',modes:['ON_SITE']}],
            locations:hints.map((_,i)=>i===slot?changed:reading.city),
            locationChange:{turnId:'new',stops:[slot+1]},mapNext:{turnId:'new',topic:'time'},
            ...(mode==='hit' && {mapRequest:{turnId:'new',queries:hints.map((_,i)=>i===slot?'Probna 12':null),
              suggestions:hints.map((_,i)=>i===slot?hit:null)}})}}
        const saved:Confirmed[][]=[]
        await actOn(()=>root.render(h(InlinePoint,{key:draft.id,draft,active:true,assist:mode==='hit',suggestMap:true,
          onPan:noop,onSave:items=>saved.push(items)})))
        if (mode==='city') {
          assert.ok(!widgets.has('map-inline'),'an older neighbouring pin is not a choice for stop '+(slot+1))
          await press('inline-point-'+slot)
        }
        const pin={latitude:hit.latitude,longitude:hit.longitude}
        if (mode==='hit') assert.deepEqual(find('map-inline').initialCamera?.center,pin)
        else {
          assert.deepEqual(find('map-inline').initialCamera?.center,geo.startingPin(changed,'RS',false,null)!.pin)
          assert.ok(find('confirm-inline-pin').disabled)
          await actOn(()=>find('map-inline').onPick!(pin))
        }
        assert.equal(saved.length,0)
        await press('confirm-inline-pin')
        assert.equal(saved.length,1)
        assert.equal(saved[0]!.length,3)
        for (const [i,p] of saved[0]!.entries()) {
          if (i!==slot) assert.deepEqual(p,hints[i])
          else {
            assert.equal(p.latitude,pin.latitude)
            assert.equal(p.longitude,pin.longitude)
            assert.equal(p.resolutionId,mode==='hit'?'new':undefined)
            assert.ok(!p.note)
          }
        }
      }
      assert.equal(lookups.length,from)
    })
    await t.test('only a known district opens an unconfirmed local view beside a clarification',async()=>{
      const from=lookups.length
      writes.length=0
      mapEnabled=true
      const ask='U kom delu grada ili na kojoj adresi?'
      const show=(draft:Draft)=>actOn(()=>{
        Object.assign(session,{draft,issue:undefined,loadFailed:false,sentId:'a',restoredRequestId:undefined,text:'',chatMediaIds:[]})
        root.render(h(Interview,{key:draft.id,role:'NEED'}))
      })
      let index=0
      for (const label of ['Novi Sad','Jugovićevo, Novi Sad','Нови Сад, Детелинара']) {
        for (const missing of ['address','pin']) {
          const draft:Draft={id:'district-'+(++index),role:'NEED',market:'RS',stage:'ASK',version:1,updatedAt:'',
            baseProfileVersion:null,points:[],pointHints:[],resultId:null,mediaIds:[],missing:[missing],
            turns:[{requestId:'a',text:'Krečenje. '+label,state:'DONE',reply:ask,placesChanged:true,at:''}],
            facts:{services:[{id:'service',label:'Krečenje',modes:['ON_SITE']}],locations:[label],
              mapNext:{turnId:'a',topic:'time'},...(missing==='address' && {awaitingAddress:true})}}
          await show({...draft,stage:'EMPTY',version:0,turns:[],facts:{services:[]}})
          await show(draft)
          const view=geo.startingPin(label,'RS',false,null)!
          assert.equal(occurrences(ask),1)
          assert.equal(widgets.has('map-inline'),label!=='Novi Sad')
          if (label==='Novi Sad') {
            const link=find('inline-point-0')
            assert.ok(link.accessibilityLabel?.includes(label))
            assert.equal(React.Children.count(link.children),1)
            await press('inline-point-0')
          }
          assert.deepEqual(find('map-inline').initialCamera,{center:view.pin,zoom:view.zoom})
          assert.equal(find('map-address').children,geo.pinTitle(view,'sr-Latn'))
          assert.equal(find('confirm-inline-pin').disabled,true)
          await actOn(()=>find('confirm-inline-pin').onPress!())
          await press('inline-collapse')
          await show({...draft,version:2})
          assert.ok(!widgets.has('map-inline'))
        }
      }
      assert.equal(lookups.length,from)
      assert.equal(writes.length,0)
    })
    await t.test('a verified native map is the reply, never an implicit confirmation',async()=>{
      const id='map-answer'
      const draft:Draft={id,role:'NEED',market:'RS',stage:'ASK',version:1,updatedAt:'',baseProfileVersion:null,
        points:[],pointHints:[],resultId:null,mediaIds:[],missing:['pin'],
        turns:[{requestId:'a',text:reading.label,state:'DONE',reply:'',mapAck:true,placesChanged:true,at:''}],
        facts:{services:[{id:'service',label:'Primer',modes:['ON_SITE']}],locations:['Novi Sad'],
          mapRequest:{turnId:'a',queries:[reading.label],suggestions:[{...reading,privateLabel:reading.label}]},
          mapNext:{turnId:'a',topic:'time'}}}
      mapEnabled=true
      const show=(d:Draft)=>actOn(()=>{
        Object.assign(session,{draft:d,issue:undefined,loadFailed:false,sentId:'a',restoredRequestId:undefined,text:'',chatMediaIds:[]})
        root.render(h(Interview,{key:id,role:'NEED'}))
      })
      writes.length=0
      const from=lookups.length
      await show({...draft,version:0,stage:'EMPTY',turns:[],facts:{services:[]}})
      await show(draft)
      assert.equal(find('map-address').children,reading.label)
      assert.ok(!widgets.has('interview-report-interruption'),'the initial unconfirmed suggestion is not a stall')
      assert.ok(!widgets.has('answer-options-a') && !widgets.has('review-draft'))
      assert.equal(writes.length,0)
      // The map can expand after the automatic scroll to the compact row.
      const current=thread
      assert.ok(current && widgets.has('confirm-inline-pin'))
      const frames:FrameRequestCallback[]=[]
      const raf=globalThis.requestAnimationFrame
      globalThis.requestAnimationFrame=cb=>frames.push(cb)
      try {
        const before=scrolls
        current.onContentSizeChange?.(360,1280)
        frames.shift()?.(16)
        assert.equal(scrolls,before+1)
        current.onScrollBeginDrag!()
        current.onScrollEndDrag!({nativeEvent:{contentSize:{height:1280},layoutMeasurement:{height:640},contentOffset:{y:40}}})
        current.onContentSizeChange?.(360,1290)
        frames.shift()?.(32)
        assert.equal(scrolls,before+1)
      } finally {globalThis.requestAnimationFrame=raf}
      await press('confirm-inline-pin')
      assert.equal(writes.length,1)
      assert.equal(writes[0]![0],'drafts.points')
      const points=(writes[0]![1] as {points:Confirmed[]}).points
      assert.deepEqual(points.map(p=>p.resolutionId),[reading.resolutionId])
      assert.deepEqual(points.map(p=>[p.latitude,p.longitude]),[[reading.latitude,reading.longitude]])
      const saved={...draft,version:2,points,facts:{...draft.facts,mapRequest:undefined}}
      await show(saved)
      assert.ok(!widgets.has('map-inline') && !widgets.has('answer-options-a'))
      assert.ok(!widgets.has('map-no-reply'),'a saved point alone does not prove a missing reply')
      await press('interview-report-interruption')
      assert.equal(destinations.pop(),'/podrska?topic=TECHNICAL')
      Object.assign(session,{mapRead:{turnId:'a'},online:true})
      await show(saved)
      assert.ok(!widgets.has('interview-report-interruption'),'the receipt is still being checked')
      Object.assign(session,{mapRead:undefined,online:undefined})
      Object.assign(session,{mapNoReply:'a',askingMap:'a'})
      await show(saved)
      assert.ok(!widgets.has('interview-report-interruption'))
      Object.assign(session,{askingMap:undefined})
      await show(saved)
      assert.ok(widgets.has('map-no-reply') && !widgets.has('answer-options-a'))
      await press('interview-report-interruption')
      assert.equal(destinations.pop(),'/podrska?topic=TECHNICAL')
      assert.equal(writes.length,1,'the only mutation is still the explicit pin confirmation')
      const afterMap={turnId:'a',reply:'Kada Vam odgovara?'}
      await show({...saved,facts:{...saved.facts,mapNext:undefined,afterMap}})
      assert.ok(!widgets.has('interview-report-interruption'))
      Object.assign(session,{mapNoReply:undefined})
      assert.ok(widgets.has('answer-options-a'))
      assert.equal(occurrences(afterMap.reply),1)
      const report=async(second:boolean)=>{
        const previous=destinations.length
        await press(second?'after-map-options-a':'answer-options-a')
        await press('Prijavite odgovor pomoćnika')
        assert.equal(destinations.length,previous+1)
        assert.equal(destinations.pop(),'/podrska?draftId=map-answer&turnId=a'+(second?'&segment=afterMap':''))
      }
      assert.ok(!widgets.has('after-map-options-a'))
      await report(false)
      const both={...draft.turns[0]!,mapAck:undefined,reply:'Pogledajte mesto.'}
      await show({...saved,turns:[both],facts:{...saved.facts,mapNext:undefined,afterMap}})
      assert.equal(occurrences(afterMap.reply),1)
      await report(true)
      await report(false)
      await show({...saved,turns:[{...both,afterMapReply:afterMap.reply}]})
      await report(true)
      const expired={...draft,id:'expired',facts:{...draft.facts,mapRequest:undefined}}
      Object.assign(session,{draft:expired})
      await actOn(()=>root.render(h(Interview,{key:expired.id,role:'NEED'})))
      assert.ok(!widgets.has('map-inline'))
      assert.ok(find('inline-point-0').accessibilityLabel?.includes('Predlog je istekao.'))
      await press('inline-point-0')
      assert.ok(widgets.has('find-place') && !widgets.has('map-pick'))
      assert.equal(lookups.length,from)
      assert.equal(writes.length,1)
      mapEnabled=false
    })
    await t.test('a recovered two-stop reply waits for device settings, keeps the exact second proposal and resumes at the first unfinished stop',async()=>{
      const id='restore-in-order'
      const first={...reading,latitude:45.26,longitude:19.82,resolutionId:'start-1',privateLabel:'Probna 12'}
      const second={...reading,latitude:45.28,longitude:19.83,resolutionId:'end-2',privateLabel:'Probna pijaca'}
      const draft:Draft={id,role:'NEED',market:'RS',stage:'ASK',version:1,updatedAt:'',baseProfileVersion:null,
        points:[],pointHints:[],resultId:null,mediaIds:[],missing:['pin'],
        turns:[{requestId:'route',text:'Prevoz',state:'DONE',reply:'',mapAck:true,placesChanged:true,at:''}],
        facts:{services:[{id:'service',label:'Prevoz',modes:['ON_SITE']}],locations:['Novi Sad','Novi Sad'],
          mapRequest:{turnId:'route',queries:['Probna 12','Probna pijaca'],suggestions:[first,second]},
          mapNext:{turnId:'route',topic:'time'}}}
      const show=(key:string,d:Draft=draft)=>actOn(()=>{
        Object.assign(session,{draft:d,issue:undefined,loadFailed:false,sentId:undefined,restoredRequestId:undefined,
          text:'',chatMediaIds:[],busy:false,progress:'idle',heldPhotos:undefined,pending:undefined})
        root.render(h(Interview,{key,role:'NEED'}))
      })
      const from=lookups.length
      writes.length=0
      mapEnabled=true
      readingPreference=true
      await show('before')
      assert.ok(!widgets.has('map-inline'))
      assert.ok(find('inline-point-0').disabled)
      readingPreference=false
      await show('before')
      assert.equal(find('map-address').children,first.privateLabel)
      await press('inline-expand')
      assert.ok(widgets.has('map-pick') && closeEditor)
      await actOn(()=>closeEditor!())
      assert.ok(!widgets.has('map-pick'))
      await press('confirm-inline-pin')
      assert.equal(find('map-address').children,second.privateLabel)
      assert.equal(find('map-inline').pinRole,'end')
      assert.equal(writes.length,0)
      await press('inline-collapse')
      await show('before')
      assert.ok(!widgets.has('map-inline'))
      await show('resumed')
      assert.equal(find('map-address').children,second.privateLabel)
      assert.equal(find('map-inline').pinRole,'end')
      await press('confirm-inline-pin')
      assert.equal(writes.length,1)
      assert.deepEqual((writes[0]![1] as {points:Confirmed[]}).points.map(p=>p.resolutionId),['start-1','end-2'])
      assert.equal(lookups.length,from,'opening or resuming does not call the geocoder again')
      mapEnabled=false
    })
    await t.test('an inconclusive second stop waits for a choice, while a deliberate manual route continues in order',async()=>{
      const id='pending-end'
      const pin:Confirmed={...reading,confirmed:true,latitude:45.26,longitude:19.82,resolutionId:'confirmed-origin'}
      const draft:Draft={id,role:'NEED',market:'RS',stage:'ASK',version:1,updatedAt:'',baseProfileVersion:null,
        points:[],pointHints:[pin,null],resultId:null,mediaIds:[],missing:['address'],
        turns:[{requestId:'route',text:'Prevoz',state:'DONE',reply:'Označite odredište.',placesChanged:true,at:''}],
        facts:{services:[{id:'service',label:'Prevoz',modes:['ON_SITE']}],locations:['Novi Sad','Novi Sad'],
          mapRequest:{turnId:'route',queries:[null,'Probna ulica'],suggestions:[null,'several']},
          mapNext:{turnId:'route',topic:'time'}}}
      const show=(d:Draft,key=id)=>actOn(()=>{
        Object.assign(session,{draft:d,sentId:undefined,text:'',chatMediaIds:[]})
        root.render(h(Interview,{key,role:'NEED'}))
      })
      const from=lookups.length
      writes.length=0
      await show(draft)
      assert.ok(!widgets.has('map-inline'),'a prior pin alone is not a reason to show a city centre')
      await press('inline-point-1')
      assert.equal(find('map-inline').pinRole,'end')
      assert.ok(find('confirm-inline-pin').disabled)
      await press('inline-collapse')
      const aside:Draft={...draft,version:2,turns:[...draft.turns,
        {requestId:'price',state:'DONE',text:'Cena?',reply:'Imate li još detalja?',at:''}]}
      await show(aside)
      assert.ok(!widgets.has('map-inline'),'a side question is not a new route')
      await show({...draft,id:'manual-start',pointHints:[],facts:{...draft.facts,mapRequest:undefined,awaitingAddress:true}},'manual-start')
      assert.ok(!widgets.has('map-inline'),'a city alone is not a verified street')
      await press('inline-point-0')
      assert.equal(find('map-inline').pinRole,'start')
      assert.ok(find('confirm-inline-pin').disabled)
      await actOn(()=>find('map-inline').onPick!({latitude:45.26,longitude:19.82}))
      await press('confirm-inline-pin')
      assert.equal(find('map-inline').pinRole,'end')
      assert.ok(find('confirm-inline-pin').disabled)
      assert.equal(lookups.length,from)
      assert.equal(writes.length,0)
    })
    await t.test('a ready draft with several results leaves room for a reply, even on reopen',async()=>{
      const from=lookups.length
      const views=Array.from({length:5},(_,i)=>({...previewB,latitude:45.245+i/100,label:'Primer '+i+', Novi Sad'}))
      const draft=previewDraft('five-previews',{queries:['Primer, Novi Sad'],previews:[views]})
      draft.stage='READY'
      draft.missing=[]
      Object.assign(draft.facts,{title:'Montaža',description:'Postavljanje police.',priceMode:'OFFERS',people:1,
        schedule:{kind:'FLEXIBLE'}})
      const show=()=>actOn(()=>{
        Object.assign(session,{draft,issue:undefined,loadFailed:false,sentId:'now',restoredRequestId:undefined,text:'',chatMediaIds:[]})
        root.render(h(Interview,{key:draft.id,role:'NEED'}))
      })
      mapEnabled=true
      writes.length=0
      await show()
      checkQuiet()
      assert.ok(!widgets.has('review-draft'))
      await actOn(()=>root.render(null))
      await show()
      await searchStop(0)
      await press('preview-place-4')
      assert.deepEqual(find('map-pick').initialCamera?.center,geo.areaView(views[4]!).pin)
      assert.ok(!widgets.has('preview-place-4') && find('confirm-pin').disabled)
      assert.equal(lookups.length,from)
      assert.equal(writes.length,0)
      mapEnabled=false
      await show()
      checkQuiet()
    })
    await t.test('a proposal held for job clarification stays private until explicit confirmation, including on reopen',async()=>{
      const id='held-point'
      const city='Novi Sad', label='SPENS'
      const hit={city,area:'Stari grad',privateLabel:label,resolutionId:'held',placeId:'gn:3194360',latitude:45.247,longitude:19.845}
      const ask:Draft={id,role:'NEED',market:'RS',stage:'ASK',version:1,updatedAt:'',baseProfileVersion:null,
        points:[],pointHints:[],resultId:null,mediaIds:[],missing:['service'],
        turns:[{requestId:'a',version:0,text:label,state:'DONE',reply:'Šta treba uraditi?',placesChanged:true,at:''}],
        facts:{services:[],locations:[city],people:1,schedule:{kind:'FLEXIBLE'},
          priceMode:'MY_PRICE',price:{minor:400000,currency:'RSD'},priceBasis:'TOTAL',
          mapRequest:{turnId:'a',queries:[label],suggestions:[hit],expiresAt:Date.now()+60000},
          mapNext:{turnId:'a',topic:'service'}}}
      const ready:Draft={...ask,stage:'READY',version:2,missing:[],
        turns:[...ask.turns,{requestId:'b',version:1,text:'Montaža polica',state:'DONE',reply:'Potvrdite položaj.',at:''}],
        facts:{...ask.facts,services:[{id:'service',label:'Montaža polica',modes:['ON_SITE']}],
          title:'Montaža dve police',description:'Montaža na betonski zid.',mapNext:undefined}}
      const show=(draft:Draft,sentId?:string)=>actOn(()=>{
        Object.assign(session,{draft,issue:undefined,loadFailed:false,sentId,restoredRequestId:undefined,text:'',chatMediaIds:[]})
        root.render(h(Interview,{key:sentId?id:id+'-return',role:'NEED'}))
      })
      mapEnabled=true
      writes.length=0
      const from=lookups.length
      await show(ask,'a')
      assert.ok(!widgets.has('map-inline') && !widgets.has('inline-point-0') && !widgets.has('review-draft'))
      await show(ready,'b')
      assert.equal(find('map-address').children,label)
      assert.ok(!find('confirm-inline-pin').disabled && !widgets.has('review-draft'))
      await show(ready)
      assert.ok(widgets.has('map-inline') && !widgets.has('review-draft'),'returning reopens the pending map only')
      assert.equal(find('map-address').children,label)
      assert.equal(writes.length,0)
      const confirm=find('confirm-inline-pin')
      assert.ok(!confirm.disabled)
      await actOn(()=>{confirm.onPress!();confirm.onPress!()})
      assert.equal(writes.length,1)
      assert.equal(writes[0]![0],'drafts.points')
      const pins=(writes[0]![1] as {points:Confirmed[]}).points
      assert.deepEqual(pins.map(p=>[p.confirmed,p.resolutionId,p.latitude,p.longitude]),[[true,hit.resolutionId,hit.latitude,hit.longitude]])
      assert.ok(!widgets.has('review-draft'))
      await show({...ready,version:3,points:pins,facts:{...ready.facts,mapRequest:undefined}})
      assert.ok(widgets.has('review-draft') && !widgets.has('map-inline'))
      assert.equal(lookups.length,from)
      mapEnabled=false
    })
    await t.test('two spoken clarifications wait for both results, then confirm each stop once and review once',async()=>{
      const draft=previewDraft('doubly-ambiguous',{queries:['Probni, Novi Sad','Probni, Novi Sad'],
        suggestions:['several','several'],previews:[[previewA,previewB],[previewA,previewB]]})
      draft.facts.locations=['Novi Sad','Novi Sad']
      draft.turns[0]!.reply='Koji deo grada je polazište?'
      const hit={...reading,privateLabel:'Probno polazište',resolutionId:'a1'}
      const end={...reading,privateLabel:'Probno odredište',resolutionId:'a2',latitude:45.258}
      const half:Draft={...draft,version:2,turns:[...draft.turns,{requestId:'two',version:1,text:'Prvi kraj',
        state:'DONE',reply:'U kom delu je odredište?',placesChanged:true,at:''}],
        facts:{...draft.facts,mapRequest:{turnId:'two',queries:['Prvi, Novi Sad','Probni, Novi Sad'],
          suggestions:[hit,'several'],expiresAt:Date.now()+60000},locationChange:{turnId:'two',stops:[1]}}}
      const done:Draft={...half,version:3,missing:[],stage:'READY',turns:[...half.turns,
        {requestId:'three',version:2,text:'Drugi kraj',state:'DONE',mapAck:true,reply:'',placesChanged:true,at:''}],
        facts:{...half.facts,mapRequest:{turnId:'three',queries:['Prvi, Novi Sad','Drugi, Novi Sad'],
          suggestions:[hit,end],expiresAt:Date.now()+60_000},locationChange:{turnId:'three',stops:[2]},
          title:'Dostava',description:'Dostava probne pošiljke.',schedule:{kind:'FLEXIBLE'},priceMode:'OFFERS',people:1}}
      const show=(d:Draft,key=d.id)=>actOn(()=>{
        Object.assign(session,{draft:d,pending:undefined,sentId:d.turns.at(-1)?.requestId,progress:'idle',
          text:'',loadFailed:false,issue:undefined,chatMediaIds:[],heldPhotos:undefined,busy:false})
        root.render(h(Interview,{role:'NEED',key}))
      })
      await actOn(()=>root.render(null))
      mapEnabled=true
      writes.length=0
      const from=lookups.length
      await show(draft)
      checkQuiet()
      assert.equal(occurrences(draft.turns[0]!.reply!),1)
      await show(half)
      checkQuiet()
      assert.equal(occurrences(half.turns[1]!.reply!),1)
      await show(done)
      assert.equal(find('map-address').children,hit.privateLabel)
      await press('confirm-inline-pin')
      assert.equal(find('map-address').children,end.privateLabel)
      assert.equal(writes.length,0)
      assert.ok(!widgets.has('review-draft'))
      await press('inline-collapse')
      await show(done)
      checkQuiet()
      await show(done,'restart')
      assert.equal(find('map-address').children,end.privateLabel)
      await press('confirm-inline-pin')
      assert.equal(writes.length,1)
      const pins=(writes[0]![1] as {points:Confirmed[]}).points
      assert.deepEqual(pins.map(p=>p.resolutionId),['a1','a2'])
      await show({...done,points:pins,version:4,facts:{...done.facts,mapRequest:undefined,locationChange:undefined}},'restart')
      assert.ok(widgets.has('review-draft') && !widgets.has('map-inline'))
      await press('review-draft')
      assert.ok(widgets.has('accept-draft'))
      await press('edit-draft')
      assert.ok(!widgets.has('map-inline') && !widgets.has('accept-draft'))
      assert.equal(lookups.length,from)
      assert.equal(writes.length,1)
      mapEnabled=false
    })
  } finally {
    await actOn(()=>root.unmount())
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT','requestAnimationFrame','cancelAnimationFrame'])
      Reflect.deleteProperty(globalThis,key)
  }
})
