import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React from 'react'
import ts from 'typescript'
import * as calendarDates from '../../src/discovery/dates.ts'
import * as groups from '../../src/agreements/groups.ts'
import * as agreements from '../../src/agreements/models.ts'
import * as activity from '../../src/alerts/activity.ts'
import * as theme from '../../src/ui/theme.ts'
import * as layout from '../../src/ui/home-layout.ts'
import * as format from '../../src/jobs/format.ts'
import * as region from '../../src/region/index.ts'
import * as quantities from '../../src/i18n/quantities.ts'
import {deadlinePassed} from '../../src/jobs/deadline.ts'
import {catalog} from '../../src/i18n/catalog.ts'

const require=createRequire(import.meta.url)
const empty=()=>null
const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
doc.defaultView={document:doc,HTMLIFrameElement:class{}}
Object.assign(globalThis,{window:doc.defaultView,document:doc})
const {createRoot}=require('react-dom/client')
const {flushSync}=require('react-dom')
const now='2026-12-25T08:15:00Z'
const job:groups.TaskAgreements['task']={
  id:'task',version:2,mine:true,title:'Primer',mode:'REMOTE',places:[],people:12,free:2,
  owner:{id:'owner',name:'Autor',avatarId:null,rating:null,reviews:0},market:'RS',
  amount:440012,basis:'PER_PERSON',currency:'RSD',priceMode:'MY_PRICE',
  publishedAt:now,zone:'Europe/Belgrade',timeKind:'FLEXIBLE',startsAt:null,endsAt:null,durationMinutes:null,
  state:'OPEN',pending:1,pendingApplicants:[{initial:'P',avatarId:'pending'}],closesAt:null,applied:null,
}
const card:groups.TaskAgreements={
  owner:true,id:job.id,taskId:job.id,task:job,updatedAt:now,ownerSummary:{
    count:8,covers:10,problem:false,waiting:false,actionUntil:null,reviewUntil:null,
    people:[{initial:'A',avatarId:'allowed'},{initial:null,avatarId:null},{initial:'Č',avatarId:null}],
  },
}
const source=(name:string)=>ts.transpileModule(readFileSync(new URL('../../src/'+name+'.tsx',import.meta.url),'utf8'),{
  fileName:name+'.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
}).outputText
const files=['jobs/card','agreements/card','agreements/list'].map(source)
type Component=React.ComponentType<Record<string,unknown>>
type Props={children?:React.ReactNode;accessibilityLabel?:string;style?:unknown;testID?:string;onPress?:()=>void}
type List={data:object[];renderItem:(entry:{item:object;index:number})=>React.ReactNode;keyExtractor:(item:object)=>string
  onViewableItemsChanged?:(event:{viewableItems:{key:string;item:object}[]})=>void}

function render(items:object[],props:Record<string,unknown>={},language:region.Language='sr-Latn',width=320,fontScale=2,visible?:number[]) {
  const t=(s:string)=>language==='sr-Latn'?s:catalog[s]?.[language]??s
  const texts:React.ReactNode[]=[],labels:string[]=[],routes:string[]=[],photos:(string|null)[]=[],actions:Props[]=[]
  const box=(p:Props)=>p.children
  const cues:string[]=[]
  const cue=(type:string)=>()=>{cues.push(type);return null}
  let neutral=0,arrows=0,request:Record<string,unknown>={},cursor:unknown
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'expo-router':{router:{push:(path:string)=>routes.push(path)}},
    'react-native':{View:box,StyleSheet:{create:(s:object)=>s},useWindowDimensions:()=>({width,fontScale}),
      FlatList:({data,renderItem,keyExtractor,onViewableItemsChanged}:List)=>{
        // Report the viewport to the list before collecting one complete render of all mounted rows.
        const [ready,show]=React.useState(false)
        React.useLayoutEffect(()=>{
          const viewableItems=data.filter((_,i)=>!visible || visible.includes(i)).map(item=>({item,key:keyExtractor(item)}))
          onViewableItemsChanged?.({viewableItems})
          show(true)
        },[])
        return ready && data.map((item,index)=>
          React.createElement(React.Fragment,{key:keyExtractor(item)},renderItem({item,index})))
      }},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({left:0,right:0})},
    '@/region':region,'@/discovery/dates':calendarDates,'@/ui/home-layout':layout,'@/ui/theme':theme,'@/ui/page':{Rule:empty},
    '@/ui/controls':{IconButton:empty,Touch:(p:Props)=>{actions.push(p);return p.children},
      T:(p:Props)=>{
        texts.push(Array.isArray(p.children)?p.children.join(''):p.children)
        if(p.accessibilityLabel)labels.push(p.accessibilityLabel)
        return null
      }},
    '@/ui/icons':{FlagIcon:cue('flag'),StarIcon:cue('review'),ListChecksIcon:cue('check'),ArrowBendUpLeftIcon:cue('reply'),
      CaretRightIcon:()=>{arrows++;return null},UserIcon:()=>{neutral++;return null}},
    '@/ui/loading':{Reveal:box},'@/ui/art':{Art:empty},'@/ui/search':{SearchBar:empty},
    '@/account/shared':{Portrait:(p:{avatarId:string|null})=>{photos.push(p.avatarId);return null}},
    '@/alerts/use-activity':{ThreadCounts:React.createContext(new Map())},'@/alerts/activity':activity,
    '@/i18n':{useT:()=>t,useLocale:()=>({t,language})},'@/i18n/quantities':quantities,
    './format':format,'@/jobs/format':format,'./groups':groups,'./models':agreements,
    '@/jobs/use-deadline':{useDeadline:(end?:string)=>deadlinePassed(end,Date.parse(now))},
    '@/messages/use-results':{useResults:()=>({})},
    '@/data/pages':{useTerm:(s:string)=>s.trim(),usePages:(op:string,body:typeof request,next:(item:object)=>unknown)=>{
      assert.equal(op,'agreements.list')
      request=body
      cursor=next(items[items.length-1]!)
      return {items}
    }},
  }
  function load(index:number) {
    const out:Record<string,Component>={}
    new Function('exports','require',files[index]!)(out,(key:string)=>mocks[key]??{})
    return out
  }
  mocks['@/jobs/card']=load(0)
  mocks['./card']=load(1)
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty})
  try {
    flushSync(()=>root.render(React.createElement(load(2).AgreementList!,props)))
    for (const action of actions) action.onPress!()
  } finally { root.unmount() }
  const border=Object.assign({},...[actions[0]?.style].flat().filter(Boolean)).borderColor
  return {t,texts,labels,actions,routes,photos,neutral,arrows,request,cursor,border,cues}
}

test('one owner task exposes the public price once and opens all agreements with one press',()=>{
  for(const language of ['sr-Latn','sr-Cyrl','en','mk'] as const)for(const [width,scale] of [[320,2],[375,1]]) {
    const view=render([card],{},language,width,scale)
    const {t,texts}=view
    assert.deepEqual(texts,[job.title,format.amountText(job,language,t),format.priceUnit(job.basis,t),
      t('Na daljinu'),t('Fleksibilno'),quantities.countText('person',10,language)])
    assert.deepEqual(view.photos,['allowed',null])
    assert.equal(view.neutral,1)
    assert.equal(view.arrows,1)
    assert.deepEqual(view.routes,['/zadatak/task?tab=agreements'])
    assert.equal(view.actions[0]?.testID,'agreement-task-task')
    assert.equal(view.request.byTask,true)
    assert.deepEqual(view.cursor,{before:now,beforeId:'task'})
  }
})

test('only matching agreements supply the faces and covered places, even for one team',()=>{
  const dates={fromDate:'2026-12-01',toDate:'2026-12-25'}
  const summary={...card.ownerSummary,count:1,covers:2,people:[{initial:'D',avatarId:'team'}]}
  const selection={role:'OWNER',state:'DONE',text:'  ime ',dates}
  const view=render([{...card,ownerSummary:summary,task:{...job,priceMode:'OFFERS',amount:null,basis:null}}],
    {active:false,selection})
  assert.deepEqual(view.request,{byTask:true,role:'OWNER',state:'DONE',query:'ime',active:false,...dates})
  assert.deepEqual(view.texts,['Primer','Po dogovoru','Na daljinu','Fleksibilno','2 osobe'])
  assert.deepEqual(view.photos,['team'])
  assert.deepEqual(view.routes,['/zadatak/task?tab=agreements'])
  const hourly=render([{...card,task:{...job,basis:'HOURLY',mode:'ON_SITE'}}])
  assert.ok(hourly.texts.includes('po satu po osobi'))
  assert.ok(hourly.texts.includes('Na lokaciji'))
})

test('owner calls to action are voiced and respect server deadlines without extra visible labels',()=>{
  const inspect=(change:Partial<groups.TaskAgreements['ownerSummary']>)=>
    render([{...card,ownerSummary:{...card.ownerSummary,...change}}])
  const future='2026-12-26T08:15:00Z'
  const waiting=inspect({waiting:true})
  assert.deepEqual(inspect({}).cues,[])
  assert.deepEqual(waiting.cues,['check'])
  assert.deepEqual(inspect({problem:true}).cues,['flag'])
  assert.deepEqual(inspect({reviewUntil:future}).cues,['review'])
  assert.equal(waiting.border,theme.statusFrame.amber.borderColor)
  assert.match(waiting.labels[0]!,/Proverite završetak/)
  const mixed=inspect({problem:true,actionUntil:future})
  assert.equal(mixed.border,theme.statusFrame.red.borderColor)
  assert.match(mixed.labels[0]!,/Prijavljen problem, Odgovorite na predlog prekida/)
  assert.deepEqual(mixed.texts,waiting.texts)
  const both=inspect({waiting:true,problem:true,actionUntil:future})
  assert.equal(both.border,theme.statusFrame.red.borderColor)
  assert.match(both.labels[0]!,/Prijavljen problem, Proverite završetak, Odgovorite na predlog prekida/)
  assert.deepEqual(both.texts,waiting.texts)
  assert.deepEqual(both.cues,['reply'])
  const after=inspect({waiting:true,actionUntil:now})
  assert.deepEqual(after.cues,['check'])
  assert.equal(after.border,theme.statusFrame.amber.borderColor)
  assert.match(after.labels[0]!,/Proverite završetak/)
  assert.doesNotMatch(after.labels[0]!,/Odgovorite na predlog prekida/)
  const only=inspect({waiting:false,actionUntil:future})
  assert.match(only.labels[0]!,/Odgovorite na predlog prekida/)
  assert.doesNotMatch(only.labels[0]!,/Proverite završetak/)
  assert.match(inspect({reviewUntil:future}).labels[0]!,/Ocenite saradnju/)
  const expired=inspect({actionUntil:now,reviewUntil:now})
  assert.deepEqual(expired.cues,[])
  assert.equal(expired.border,theme.statusFrame.green.borderColor)
  assert.doesNotMatch(expired.labels[0]!,/Odgovorite|Ocenite/)
})

test('worker, legacy owner and task rows retain their own agreement amount and route',()=>{
  const entry={id:'one',taskId:job.id,owner:true,task:job,updatedAt:now,person:job.owner,
    covers:1,state:'ACTIVE',amount:123400,basis:'TOTAL',currency:'RSD',restricted:false}
  const worker={...entry,id:'worker',owner:false,task:{...job,mine:false}}
  const mixed=render([card,worker])
  assert.deepEqual(mixed.routes,['/zadatak/task?tab=agreements','/dogovor/worker'])
  assert.deepEqual(mixed.cursor,{before:now,beforeId:'worker'})
  assert.deepEqual(render([entry]).routes,['/dogovor/one'])
  const inner=render([entry,{...entry,id:'two'}],{taskId:'task'})
  assert.equal('byTask' in inner.request,false)
  assert.equal(inner.request.taskId,'task')
  assert.deepEqual(inner.routes,['/dogovor/one','/dogovor/two'])
  assert.equal(inner.texts.filter(t=>t===region.formatMoney({minor:123400,currency:'RSD'},'sr-Latn','code')).length,2)
})

test('owner dates follow the actual matches on both tabs, independent of the task and its sort stamp',()=>{
  const dates={fromDate:'2026-10-20',toDate:'2026-10-31'}
  for (const language of ['sr-Latn','sr-Cyrl','en','mk'] as const) for (const active of [true,false]) {
    for (const toDate of ['2026-10-25','2026-10-27']) {
      const matchedDates={fromDate:'2026-10-25',toDate}
      const ownerSummary={...card.ownerSummary,count:2,covers:3,matchedDates,
        people:[{initial:'B',avatarId:'second'},{initial:null,avatarId:null}]}
      const selection={role:'OWNER',dates}
      const view=render([{...card,ownerSummary}],{active,selection},language)
      const label=view.t(active?'Datum sklapanja':'Datum završetka ili prekida')
      const line=label+' · '+calendarDates.dateLabel(matchedDates,language)
      assert.deepEqual(view.request,{byTask:true,role:'OWNER',state:undefined,active,...dates,query:undefined})
      assert.deepEqual(view.cursor,{before:now,beforeId:'task'})
      assert.deepEqual(view.texts,[job.title,format.amountText(job,language,view.t),format.priceUnit(job.basis,view.t),
        view.t('Na daljinu'),view.t('Fleksibilno'),line,quantities.countText('person',3,language)])
      assert.deepEqual(view.routes,['/zadatak/task?tab=agreements'])
      assert.deepEqual(view.photos,['second'])
      assert.equal(view.neutral,1)
    }
  }
})

test('a cleared filter, old summary, invalid day or dates from another period never introduce a guessed date',()=>{
  const selection={dates:{fromDate:'2026-10-20',toDate:'2026-10-31'}}
  const expected=render([card]).texts
  const withDates=(fromDate:string,toDate=fromDate)=>
    ({...card,ownerSummary:{...card.ownerSummary,matchedDates:{fromDate,toDate}}})
  assert.deepEqual(render([withDates('2026-10-25')]).texts,expected)
  for (const item of [card,withDates('2026-10-32'),withDates('2026-10-26','2026-10-25'),
    withDates('2026-10-19','2026-10-25'),withDates('2026-10-25','2026-11-01')]) {
    assert.deepEqual(render([item],{selection}).texts,expected)
  }
})

test('mounted task rows outside the viewport do not request photos or lose their route',()=>{
  const rows=Array.from({length:10},(_,index)=>({
    ...card,id:String(index),taskId:String(index),task:{...job,id:String(index)},
    ownerSummary:{...card.ownerSummary,people:[1,2,3].map(n=>({initial:'A',avatarId:index+'-'+n}))},
  }))
  const hidden=render(rows,{},'sr-Latn',320,2,[])
  assert.deepEqual(hidden.photos.filter(Boolean),[])
  assert.equal(hidden.photos.length,30)
  const shown=render(rows,{},'sr-Latn',320,2,[1,3])
  assert.deepEqual(shown.photos.filter(Boolean),['1-1','1-2','1-3','3-1','3-2','3-3'])
  assert.deepEqual(shown.routes,rows.map(row=>'/zadatak/'+row.taskId+'?tab=agreements'))
})
