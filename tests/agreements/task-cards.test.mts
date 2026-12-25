import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React from 'react'
import ts from 'typescript'
import * as capacity from '../../src/account/capacity.ts'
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
const files=['jobs/card','agreements/card','agreements/list','account/service-capacity'].map(source)
type Component=React.ComponentType<Record<string,unknown>>
type Props={children?:React.ReactNode;accessibilityLabel?:string;style?:unknown;testID?:string;onPress?:()=>void
  accessibilityState?:{expanded?:boolean};accessible?:boolean;focusable?:boolean;ink?:string}
type List={data:object[];renderItem:(entry:{item:object;index:number})=>React.ReactNode;keyExtractor:(item:object)=>string
  onViewableItemsChanged?:(event:{viewableItems:{key:string;item:object}[]})=>void}

function render(items:object[],props:Record<string,unknown>={},language:region.Language='sr-Latn',width=320,fontScale=2,visible?:number[],
  inspect?:(live:Set<Props>,routes:string[])=>void) {
  const t=(s:string)=>language==='sr-Latn'?s:catalog[s]?.[language]??s
  const texts:React.ReactNode[]=[],labels:string[]=[],routes:string[]=[],photos:(string|null)[]=[],actions:Props[]=[]
  const live=new Set<Props>()
  const inside=React.createContext(false)
  const track=(p:Props)=>React.useLayoutEffect(()=>{
    live.add(p)
    return ()=>{live.delete(p)}
  },[p])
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
    '@/ui/controls':{IconButton:empty,Touch:(p:Props)=>{
        assert.equal(React.useContext(inside),false,'a button cannot contain another button')
        track(p)
        actions.push(p)
        return React.createElement(inside.Provider,{value:true},p.children)
      },
      T:(p:Props)=>{
        track(p)
        texts.push(Array.isArray(p.children)?p.children.join(''):p.children)
        if(p.accessibilityLabel)labels.push(p.accessibilityLabel)
        return null
      }},
    '@/ui/icons':{CaretDownIcon:empty,CaretUpIcon:empty,ChatCircleIcon:empty,FlagIcon:cue('flag'),StarIcon:cue('review'),ListChecksIcon:cue('check'),ArrowBendUpLeftIcon:cue('reply'),
      CaretRightIcon:()=>{arrows++;return null},UserIcon:()=>{neutral++;return null}},
    '@/ui/loading':{Reveal:box},'@/ui/art':{Art:empty},'@/ui/search':{SearchBar:empty},
    '@/account/shared':{Portrait:(p:{avatarId:string|null;deferred?:boolean})=>{photos.push(p.deferred?null:p.avatarId);return null}},
    '@/alerts/use-activity':{ThreadCounts:React.createContext(new Map([['thread-one',120],['thread-two',3]]))},'@/alerts/activity':activity,
    '@/i18n':{useT:()=>t,useLocale:()=>({t,language})},'@/i18n/quantities':quantities,
    './capacity':capacity,'./format':format,'@/jobs/format':format,'./groups':groups,'./models':agreements,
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
  mocks['@/account/service-capacity']=load(3)
  mocks['@/jobs/card']=load(0)
  mocks['./card']=load(1)
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty})
  try {
    flushSync(()=>root.render(React.createElement(load(2).AgreementList!,props)))
    if (inspect) inspect(live,routes)
    else for (const action of actions) {
      if (action.focusable===false) assert.ok(actions.some(p=>p.focusable!==false && p.onPress===action.onPress))
      else action.onPress!()
    }
  } finally { root.unmount() }
  const border=Object.assign({},...[actions[0]?.style].flat().filter(Boolean)).borderColor
  return {t,texts,labels,actions,routes,photos,neutral,arrows,request,cursor,border,cues}
}

test('one owner task exposes the public price once and opens all agreements with one press',()=>{
  for(const language of ['sr-Latn','sr-Cyrl','en','mk'] as const)for(const [width,scale] of [[320,2],[375,1]]) {
    const view=render([card],{},language,width,scale)
    const {t,texts}=view
    assert.deepEqual(texts,[job.title,format.amountText(job,language,t),format.priceUnit(job.basis,t),
      t('Na daljinu'),t('Fleksibilno'),t('Moj zadatak'),'10/12'])
    assert.ok(view.labels.includes([t('Moj zadatak'),t('Dogovori'),quantities.countText('person',10,language)].join(', ')))
    assert.deepEqual(view.photos,['allowed',null])
    assert.equal(view.neutral,1)
    assert.equal(view.arrows,1)
    assert.deepEqual(view.routes,['/zadatak/task?tab=agreements'])
    assert.equal(view.actions[0]?.testID,'agreement-task-task')
    assert.equal(view.request.byTask,true)
    assert.deepEqual(view.cursor,{before:now,beforeId:'task'})
  }
})

test('the role stays visible with filters and a matched team never supplies the occupation of a task',()=>{
  const task={...job,people:3,free:0,pending:12,basis:'TOTAL',amount:1000000}
  const team={...card,task,ownerSummary:{...card.ownerSummary,count:1,covers:2,people:[{initial:'T',avatarId:'team'}]}}
  for (const language of ['sr-Latn','sr-Cyrl','bs','hr','sl','mk','sq','en'] as const) {
    const result=render([team],{selection:{role:'OWNER',text:'Team'}},language,320,2)
    assert.ok(result.texts.includes(result.t('Moj zadatak')))
    assert.ok(result.texts.includes(quantities.countText('person',2,language)))
    assert.ok(result.texts.includes(result.t('za ceo zadatak')))
    assert.ok(result.texts.includes('3/3'))
    assert.ok(!result.texts.includes('2/3') && !result.texts.includes('1/3'))
    assert.deepEqual(result.photos,['team'])
    assert.deepEqual(result.routes,['/zadatak/task?tab=agreements'])
  }
  const past=render([{...team,task:{...task,free:2}}],{active:false,selection:{role:'OWNER',state:'CANCELLED'}})
  assert.deepEqual(past.texts.slice(-4),['Moj zadatak','2 osobe','Sada','1/3'])
  assert.ok(!past.texts.includes('2/3'))
  const restored=render([team],{active:false})
  assert.deepEqual(restored.texts.slice(-4),['Moj zadatak','2 osobe','Sada','3/3'])
})

test('a filtered worker sees the publisher, rating, notices and true occupancy without other workers',()=>{
  const task={...job,mine:false,people:3,free:0}
  const person={...job.owner,name:'Veoma dugo ime naručioca',rating:4.5,reviews:19}
  const row={id:'worker',taskId:job.id,owner:false,task,person,updatedAt:now,applicationId:'thread-one',
    covers:2,state:'CANCEL_PENDING',cancelByMe:false,cancelUntil:'2026-12-26T09:00:00Z',
    amount:666667,basis:'TOTAL',currency:'RSD',restricted:false}
  for (const [w,scale] of [[320,2],[360,1],[412,1]]) {
    const view=render([row],{selection:{role:'WORKER'}},'sr-Latn',w,scale)
    assert.deepEqual(view.photos,[null])
    assert.deepEqual(view.routes,['/dogovor/worker'])
    const seats=w/scale<315?'2 osobe':'· 2 osobe'
    for (const label of ['Uskačem','3/3',person.name,'4,5 (19)',seats,'99+','ukupno'])
      assert.equal(view.texts.filter(text=>text===label).length,1,label)
    assert.deepEqual(view.cues,['reply'])
    assert.ok(view.labels.includes('Nepročitane poruke 99+'))
    assert.ok(!view.texts.includes('Moj zadatak'))
  }
  const ended=render([{...row,state:'CANCELLED',covers:1,cancelUntil:null,cancelByMe:null,
    cancellation:{kind:'UNILATERAL',byMe:true,at:now,reason:'Proba'}}],{active:false})
  for(const value of ['Uskačem','1 osoba','Sada','3/3']) assert.ok(ended.texts.includes(value))
  const unavailable=render([{...row,person:null,restricted:true}])
  assert.deepEqual(unavailable.photos,[])
  assert.ok(unavailable.texts.includes('Kontakt nije dostupan') && unavailable.texts.includes('Uskačem'))
  assert.ok(!unavailable.texts.includes('99+'))
  const older=render([{...row,owner:true,task:{...task,free:undefined}}],{selection:{role:'OWNER'}})
  assert.ok(older.texts.includes('Moj zadatak'))
  assert.ok(!older.texts.some(t=>String(t).includes('NaN')))
})

test('a partial group never presents the full task budget as the amount of one remaining agreement',()=>{
  const task={...job,people:3,free:2,basis:'TOTAL' as const,amount:1000000}
  const group={...card,task,ownerSummary:{...card.ownerSummary,count:1,covers:1,people:[{initial:'V',avatarId:null}]}}
  for(const language of ['sr-Latn','sr-Cyrl','bs','hr','sl','mk','sq','en'] as const) {
    const {t,texts}=render([group],{},language,320,2)
    assert.equal(texts[1],format.amountText(task,language,t))
    assert.equal(texts[2],t('za ceo zadatak'))
    assert.notEqual(texts[2],format.priceUnit('TOTAL',t))
    const team={...group,ownerSummary:{...group.ownerSummary,covers:3}}
    assert.equal(render([team],{},language,320,2).texts[2],format.priceUnit('TOTAL',t))
  }
})

test('only matching agreements supply the faces and covered places, even for one team',()=>{
  const dates={fromDate:'2026-12-01',toDate:'2026-12-25'}
  const summary={...card.ownerSummary,count:1,covers:2,people:[{initial:'D',avatarId:'team'}]}
  const selection={role:'OWNER',state:'DONE',text:'  ime ',dates}
  const view=render([{...card,ownerSummary:summary,task:{...job,priceMode:'OFFERS',amount:null,basis:null}}],
    {active:false,selection})
  assert.deepEqual(view.request,{byTask:true,role:'OWNER',state:'DONE',query:'ime',active:false,...dates})
  assert.deepEqual(view.texts,['Primer','Po dogovoru','Na daljinu','Fleksibilno','Moj zadatak','2 osobe','Sada','10/12'])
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
  assert.ok(!inner.texts.some(t=>t==='Moj zadatak'||t==='Uskačem'||t==='10/12'))
  assert.equal(inner.request.taskId,'task')
  assert.equal(inner.request.withApplicationNote,true)
  assert.equal('withApplicationNote' in mixed.request,false)
  assert.deepEqual(inner.routes,['/dogovor/one','/dogovor/two'])
  assert.equal(inner.texts.filter(t=>t===region.formatMoney({minor:123400,currency:'RSD'},'sr-Latn','code')).length,2)
})

test('task owner can read either declaration without opening a row or mixing amounts, seats and alerts',()=>{
  const one={id:'one',taskId:job.id,owner:true,task:job,updatedAt:now,person:{...job.owner,name:'Prvi'},
    applicationId:'thread-one',capacity:'BUSINESS',covers:1,state:'AWAITING',amount:333333,basis:'TOTAL',currency:'RSD',restricted:false} as const
  const two={...one,id:'two',person:{...job.owner,name:'Drugo veoma dugo probno ime i prezime'},
    applicationId:'thread-two',capacity:'PRIVATE',covers:2,state:'CANCEL_PENDING',cancelByMe:false,
    cancelUntil:'2026-12-26T09:00:00Z',amount:666667}
  for (const [width,scale] of [[360,1],[412,1],[320,2]]) {
    const view=render([one,two],{taskId:'task'},'sr-Latn',width,scale,undefined,(live,routes)=>{
      const text=()=>[...live].map(p=>typeof p.children==='string'?p.children:'').join(' ')
      const toggle=(role:string)=>[...live].find(p=>p.accessibilityLabel==='Nastupa kao · '+role)!
      const expand=(role:string)=>flushSync(()=>toggle(role).onPress!())
      const buttons=[...live].filter(p=>p.onPress)
      assert.deepEqual(buttons.filter(p=>p.focusable!==false).map(p=>p.testID),
        ['agreement-one','provider-info','agreement-two','provider-info'])
      assert.equal(buttons.length,6)
      for (const role of ['Trgovac','Privatno lice']) {
        const style=Object.assign({},...[toggle(role).style].flat().filter(Boolean))
        assert.ok(style.minWidth>=44 && style.minHeight>=44)
        assert.equal(style.maxWidth,'100%')
        assert.equal([...live].filter(p=>p.children===role && p.ink===theme.color.destructive).length,1)
      }
      assert.doesNotMatch(text(),/prava potrošača|ako izvršilac/i)
      expand('Trgovac')
      assert.match(text(),/prava potrošača/)
      assert.equal(toggle('Trgovac').accessibilityState?.expanded,true)
      assert.equal(toggle('Privatno lice').accessibilityState?.expanded,false)
      expand('Trgovac')
      expand('Privatno lice')
      assert.doesNotMatch(text(),/prava potrošača/)
      assert.match(text(),/Ako izvršilac zaista/)
      expand('Privatno lice')
      assert.doesNotMatch(text(),/Ako izvršilac zaista/)
      assert.deepEqual(routes,[])
      for (const button of buttons.filter(p=>p.testID!=='provider-info')) {
        if (button.focusable===false) assert.equal(button.accessible,false)
        button.onPress!()
      }
      assert.deepEqual(routes,['/dogovor/one','/dogovor/one','/dogovor/two','/dogovor/two'])
    })
    assert.deepEqual(view.cues,['check','reply'])
    assert.deepEqual(view.labels,['Prvi, Proverite završetak','Nepročitane poruke 99+',
      two.person.name+', Odgovorite na predlog prekida','Nepročitane poruke 3'])
    for (const count of ['1 osoba','2 osobe']) assert.equal(view.texts.filter(value=>value===count).length,1)
    assert.equal(view.actions.filter(p=>p.testID?.startsWith('agreement-')).length,2)
    for (const row of [one,two])assert.equal(view.texts.filter(value=>value===format.amountText(row,'sr-Latn',view.t)).length,1)
  }
  for (const entry of [{...one,owner:false},{...one,restricted:true,person:null},{...one,person:null}]) {
    const view=render([entry],{taskId:'task'})
    assert.deepEqual(view.routes,['/dogovor/one'])
    assert.ok(!view.actions.some(p=>p.testID==='provider-info'))
    assert.ok(!view.texts.includes('Trgovac'))
  }
  const cancelled=render([{...two,state:'CANCELLED',cancelUntil:null,cancelByMe:null,
    cancellation:{kind:'UNILATERAL',byMe:true,at:now,reason:'Probni razlog'}}],{taskId:'task'})
  assert.deepEqual(cancelled.routes,['/dogovor/two'])
  assert.ok(cancelled.texts.includes('Privatno lice'))
  assert.ok(cancelled.texts.some(t=>String(t).includes('Razlog prekida · Probni razlog')))
  assert.ok(cancelled.texts.some(t=>String(t).includes('Prekinuto · ')))
  const old=render([{...one,capacity:undefined}],{taskId:'task'})
  assert.deepEqual(old.routes,['/dogovor/one'])
  assert.ok(old.texts.includes('Svojstvo nije potvrđeno'))
  assert.ok(!old.actions.some(p=>p.testID==='provider-info'))
})

test('a message belongs only to its own visible applicant inside this task',()=>{
  const item={id:'one',taskId:job.id,owner:true,task:job,updatedAt:now,person:job.owner,
    applicationId:'thread-one',capacity:'PRIVATE',covers:3,state:'ACTIVE',restricted:false,
    amount:123400,basis:'TOTAL',currency:'RSD',applicationNote:'  Donosim \n svoj alat.  '}
  for(const [width,scale] of [[412,1],[360,1],[320,2]]) {
    const view=render([item],{taskId:job.id},'sr-Latn',width,scale)
    assert.deepEqual(view.routes,['/dogovor/one','/prijava/thread-one'])
    assert.ok(view.texts.includes('Donosim svoj alat.'))
    assert.ok(view.texts.includes('3 osobe'))
    assert.ok(!render([item],{},'sr-Latn',width,scale).texts.includes('Donosim svoj alat.'))
    for (const patch of [{restricted:true},{person:null},{owner:false},{applicationNote:'   '},{applicationNote:null}]) {
      const hidden=render([{...item,...patch}],{taskId:job.id},'sr-Latn',width,scale)
      assert.deepEqual(hidden.routes,['/dogovor/one'])
      assert.ok(!hidden.texts.includes('Donosim svoj alat.'))
    }
  }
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
        view.t('Na daljinu'),view.t('Fleksibilno'),line,view.t('Moj zadatak'),quantities.countText('person',3,language),
        ...active?[]:[view.t('Sada')],'10/12'])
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
