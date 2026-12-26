import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React from 'react'
import ts from 'typescript'
import * as theme from '../../src/ui/theme.ts'
import * as layout from '../../src/ui/home-layout.ts'
import * as format from '../../src/jobs/format.ts'
import * as deadlines from '../../src/jobs/deadline.ts'
import * as agreements from '../../src/agreements/models.ts'
import * as activity from '../../src/alerts/activity.ts'
import * as region from '../../src/region/index.ts'
import * as quantities from '../../src/i18n/quantities.ts'
import * as capacity from '../../src/account/capacity.ts'

const require=createRequire(import.meta.url)
const {renderToStaticMarkup}=require('react-dom/server')
const {color,statusFrame}=theme
const job={id:'t',state:'OPEN',title:'Primer',owner:{name:'Probno ime učesnika'},mode:'REMOTE',people:1,free:1,
  currency:'RSD',amount:null,publishedAt:'2026-01-01T10:00:00Z',zone:'Europe/Belgrade'}
const item={id:'a',mine:true,task:job,person:job.owner,currency:'RSD',amount:10000,capacity:'BUSINESS'}
type Props={ink?:string;muted?:boolean;style?:unknown;children?:React.ReactNode;tone?:string;onPress?:()=>void;numberOfLines?:number;accessibilityLabel?:string}
type Card=React.ComponentType<Record<string,unknown>>
const empty=()=>null,t=(s:string)=>s

// Exercise the actual cards, labels and route handlers at single-column and compact sizes.
function preview(width:number,fontScale:number) {
  let frame:Record<string,unknown>,route:string
  const unread=new Map<string,number>()
  const presses:(()=>void)[]=[]
  const texts:Props[]=[]
  const cues:string[]=[]
  const mark=(name:string)=>()=>{cues.push(name);return null}
  const images:{name:string;size:number}[]=[]
  const close:(Props&{label:string})[]=[]
  const box=(p:Props)=>{
    const style=Object.assign({},...[p.style].flat().filter(Boolean))
    if (style.borderWidth) frame=style
    if (p.onPress) presses.push(p.onPress)
    if (fontScale>1.25 && p.children===job.owner.name) assert.equal(p.numberOfLines,undefined)
    return p.children
  }
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'expo-router':{router:{push:(s:string)=>{route=s}}},
    'react-native':{View:box,useWindowDimensions:()=>({width,fontScale}),StyleSheet:{create:(o:object)=>o}},
    '@/ui/controls':{T:(p:Props)=>{texts.push(p);return box(p)},Touch:box,
      IconButton:(p:Props&{label:string})=>{close.push(p);return null}},
    '@/ui/theme':theme,'@/ui/home-layout':layout,'@/ui/page':{Rule:empty},
    '@/ui/icons':{CaretDownIcon:empty,CaretUpIcon:empty,CheckIcon:empty,CaretRightIcon:empty,ChatCircleIcon:empty,ArrowBendUpLeftIcon:mark('reply'),PaperPlaneTiltIcon:mark('sent'),
      ClockIcon:mark('waiting'),ListChecksIcon:mark('inspect')},
    '@/ui/art':{Art:(p:typeof images[number])=>{images.push(p);return null}},'@/account/shared':{Portrait:empty},
    '@/i18n':{useT:()=>t,useLocale:()=>({t,language:'sr-Latn'})},'@/i18n/quantities':quantities,'@/region':region,
    '@/alerts/use-activity':{ThreadCounts:React.createContext(unread)},'@/alerts/activity':activity,
    './capacity':capacity,'./models':agreements,'@/jobs/use-deadline':{useDeadline:(time?:string)=>deadlines.deadlinePassed(time)},
    './format':format,'@/jobs/format':format,
  }
  mocks['./use-deadline']=mocks['@/jobs/use-deadline']
  function load(file:string) {
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+file+'.tsx',import.meta.url),'utf8'),{
      fileName:file+'.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
    }).outputText
    const out:Record<string,Card>={}
    new Function('exports','require',code)(out,(key:string)=>mocks[key]??{})
    return out
  }
  mocks['@/account/service-capacity']=load('account/service-capacity')
  const cards=load('jobs/card')
  mocks['./card']=mocks['@/jobs/card']=cards
  const application=load('jobs/application-card').ApplicationCard!
  const agreementsView=load('agreements/card')
  const agreement=agreementsView.AgreementCard!
  function check(view:Card,props:Record<string,unknown>,tone:keyof typeof statusFrame,label:string,destination:string,
    title=props.sameJob?job.owner.name:job.title) {
    texts.length=0
    cues.length=0
    close.length=0
    frame={}
    presses.length=0
    route=''
    const visible:string=renderToStaticMarkup(React.createElement(view,{compact:width<360,align:true,...props}))
    assert.equal(texts[0]?.children,title)
    assert.equal(texts[0]?.accessibilityLabel,title+', '+label)
    const state=(props.item as {state?:string}|undefined)?.state
    // Once the frame goes away a decision in one row must remain apparent.
    const agreementId=(props.item as {agreementId?:string}|undefined)?.agreementId
    const inline=view===application ? label!=='Čeka se izbor' && label!=='Dogovoreno'
      : props.sameJob && state!=='ACTIVE' && state!=='CANCELLED'
    assert.equal(visible.includes(label),!!inline,label)
    assert.equal(close.length,props.onDismiss?1:0)
    if (props.sameJob) {
      assert.deepEqual(frame,{}) // The job already identifies the group. Rows are separated by rules.
    } else {
      assert.equal(frame.backgroundColor,color.paper)
      assert.equal(frame.borderWidth,1)
      assert.equal(frame.borderColor,props.selected?color.green:statusFrame[tone].borderColor)
    }
    assert.equal(frame.opacity,undefined)
    assert.equal(frame.transform,undefined)
    const row=props.item as {owner?:boolean;restricted?:boolean;person?:object;capacity?:string}
    if (props.sameJob && row.owner && row.person && !row.restricted) {
      assert.ok(visible.includes(row.capacity==='BUSINESS'?'Trgovac':'Privatno lice'))
      assert.equal(presses.length,3)
      assert.notEqual(presses[1],presses[0]) // Declaration only.
      assert.equal(presses[2],presses[0]) // Same destination from the price.
    } else if(view===application && agreementId) {
      assert.equal(presses.length,2)
      presses[1]!()
      assert.equal(route,'/dogovor/'+agreementId)
    } else assert.equal(presses.length,1)
    presses[0]!()
    assert.equal(route,destination)
    return visible
  }
  return {presses,destination:()=>route,unread,task:cards.JobCard!,tag:cards.Tag!,person:cards.PersonName!,images,application,agreement,check,texts,cues,close,detail:agreementsView.AgreementTag!}
}

for (const [width,scale] of [[411,1],[360,1],[320,1.6],[320,2]] as const) {
  test(`card text, frame and destination stay together at ${width} dp, font ${scale}`,()=>{
    const {task,application,agreement,check}=preview(width,scale)
    check(task,{job,compact:false},'green','Objavljen','/zadatak/t')
    check(task,{job:{...job,mine:true}},'green','Moj oglas','/zadatak/t')
    check(task,{job:{...job,mine:true,state:'CLOSED'},own:true},'gray','Potraga zatvorena','/zadatak/t')
    check(task,{job:{...job,applied:'PENDING'},selected:true},'amber','Čeka se izbor','/zadatak/t')
    check(application,{item:{...item,state:'PENDING'}},'amber','Čeka se izbor','/prijava/a')
    const past={...job,closesAt:'2020-01-01T00:00:00Z'}
    check(application,{item:{...item,task:past,state:'PENDING'}},'gray','Istekao rok','/prijava/a')
    check(application,{item:{...item,task:past,state:'WITHDRAWN'}},'gray','Povučena','/prijava/a')
    check(application,{item:{...item,state:'WITHDRAWN'}},'gray','Povučena','/prijava/a')
    for (const [state,tone,label] of [['ACTIVE','green','Dogovoreno'],['PROBLEM','red','Nije završeno'],
      ['AWAITING','amber','Čeka se potvrda'],['CANCELLED','gray','Prekinuto'],['DONE','green','Završeno']] as const) {
      check(agreement,{item:{...item,state}},tone,label,'/dogovor/a')
      check(application,{item:{...item,state:'SELECTED',agreementId:'g',agreementState:state}},tone,label,'/prijava/a')
    }
    check(agreement,{item:{...item,state:'AWAITING',owner:true},sameJob:true},'amber','Proverite završetak','/dogovor/a')
    for(const owner of [true,false]){
      check(agreement,{item:{...item,state:'ACTIVE',owner},sameJob:true},'green','Dogovoreno','/dogovor/a')
      check(agreement,{item:{...item,state:'PROBLEM',owner},sameJob:true},'red','Nije završeno','/dogovor/a')
      check(agreement,{item:{...item,state:'DONE',owner,mayReview:true},sameJob:true},'green','Ocenite saradnju','/dogovor/a')
      check(agreement,{item:{...item,state:'DONE',owner},sameJob:true},'green','Završeno','/dogovor/a')
    }
    check(agreement,{item:{...item,state:'ACTIVE',person:null,restricted:true},sameJob:true},
      'green','Dogovoreno','/dogovor/a','Kontakt nije dostupan')
    check(agreement,{item:{...item,state:'CANCEL_PENDING',cancelUntil:'2020-01-01T00:00:00Z'}},'gray','Predlog istekao','/dogovor/a')
    check(agreement,{item:{...item,state:'DONE',mayReview:true}},'green','Ocenite saradnju','/dogovor/a')
  })
  test(`pending agreements distinguish who should reply without a second decision button at ${width} dp, font ${scale}`,()=>{
    const {agreement,check,cues}=preview(width,scale)
    for (const sameJob of [false,true]) {
      const pending={...item,state:'CANCEL_PENDING',cancelUntil:'2099-01-01T00:00:00Z'}
      for (const owner of [false,true]) {
        check(agreement,{item:{...item,state:'AWAITING',owner},sameJob},'amber',
          owner?'Proverite završetak':'Čeka se potvrda','/dogovor/a')
        assert.deepEqual(cues,[owner?'inspect':'waiting'])
        for(const cancelByMe of [false,true]) {
          check(agreement,{item:{...pending,owner,cancelByMe},sameJob},'amber',
            cancelByMe?'Poslali ste predlog prekida':'Odgovorite na predlog prekida','/dogovor/a')
          assert.deepEqual(cues,[cancelByMe?'sent':'reply'])
        }
      }
      check(agreement,{item:{...pending,cancelByMe:false,person:null,restricted:true},sameJob},'amber',
        'Odgovorite na predlog prekida','/dogovor/a',sameJob?'Kontakt nije dostupan':job.title)
      assert.deepEqual(cues,['reply'])
      check(agreement,{item:{...pending,cancelByMe:null},sameJob},'amber','Predlog prekida','/dogovor/a')
      assert.deepEqual(cues,[])
      check(agreement,{item:{...pending,cancelByMe:false,cancelUntil:'2020-01-01T00:00:00Z'},sameJob},
        'gray','Predlog istekao','/dogovor/a')
      assert.deepEqual(cues,[])
    }
  })
  test(`map title and dismiss action remain separate at ${width} dp, font ${scale}`,()=>{
    const {task,check,close,texts}=preview(width,scale)
    const title='Postavljanje polica u dnevnoj sobi i kuhinji na dva različita zida'
    let dismissed=false
    check(task,{job:{...job,title,applied:'PENDING'},compact:true,selected:true,onDismiss:()=>{dismissed=true}},
      'amber','Čeka se izbor','/zadatak/t',title)
    assert.equal(texts[0]?.numberOfLines,undefined)
    assert.equal(dismissed,false)
    assert.equal(close[0]?.label,'Zatvorite')
    close[0]?.onPress?.()
    assert.equal(dismissed,true)
  })
}

test('poslata prijava je oznaka samo konkretnog aktivnog reda i ostavlja X na mapi dostupan',()=>{
  for (const [width,scale] of [[390,1],[320,2]] as const) {
    const {task,application,images,close,check}=preview(width,scale)
    const sent={...job,applied:'PENDING'}
    const count=()=>images.filter(image=>image.name==='applications').length
    for(const props of [{},{compact:true},{compact:true,selected:true,onDismiss:empty}]) {
      images.length=0
      check(task,{job:sent,...props},'amber','Čeka se izbor','/zadatak/t')
      assert.equal(count(),1)
      assert.equal(close.length,'onDismiss' in props?1:0)
    }
    for(const [props,tone,label] of [[{mine:true},'green','Moj oglas'],[{applied:'WITHDRAWN'},'gray','Povučena'],
      [{applied:'DECLINED'},'gray','Niste izabrani'],[{applied:'SELECTED'},'green','Izabrana'],
      [{closesAt:'2020-01-01T00:00:00Z'},'gray','Istekao rok']] as const) {
      images.length=0
      check(task,{job:{...sent,...props}},tone,label,'/zadatak/t')
      assert.equal(count(),0)
    }
    for(const compact of [false,true]) {
      images.length=0
      const mine={...item,task:{...sent,priceMode:'OFFERS'},state:'PENDING',basis:'TOTAL',covers:1}
      const visible=check(application,{item:mine,compact},'amber','Čeka se izbor','/prijava/a')
      assert.match(visible,/Traže se ponude.*Vaša ponuda.*100 RSD/)
      assert.equal(count(),1)
      images.length=0
      const old=check(application,{item:{...mine,id:'old',state:'WITHDRAWN'},compact},'gray','Povučena','/prijava/old')
      assert.match(old,/Povučena/)
      assert.equal(count(),0)
    }
  }
})

test('one job heading preserves each active agreement price, rating, private thread and destination',()=>{
  for (const [width,scale] of [[411,1],[320,1],[320,2]] as const) {
    const {agreement,presses,destination,unread}=preview(width,scale)
    unread.set('u2',3)
    const show=(id:string,name:string,amount:number,part:string,covers=1)=>renderToStaticMarkup(
      React.createElement(agreement,{part,item:{...item,id,owner:true,applicationId:'u'+id,state:'ACTIVE',amount,
        task:{...job,people:3,free:0},person:{name,rating:id==='1'?4.5:null,reviews:id==='1'?2:0},
        capacity:id==='1'?'PRIVATE':'BUSINESS',covers,basis:'TOTAL'}}))
    const first=show('1','Bojan',333333,'first')
    const last=show('2','Vuk',666667,'last',2)
    assert.match(first,/Primer/)
    assert.match(first,/Moj zadatak/)
    assert.match(first,/3\/3/)
    assert.doesNotMatch(last,/Moj zadatak|3\/3/)
    assert.match(first,/Bojan/)
    assert.match(first,/4,5 \(2\)/)
    assert.match(first,/3\.333,33/)
    assert.doesNotMatch(first,/Vuk|6\.666|Privatno|1 osoba|Trgovac/)
    assert.match(last,/Vuk/)
    assert.match(last,/6\.666,67/)
    assert.match(last,/2 osobe/)
    assert.match(last,/Trgovac/)
    assert.doesNotMatch(last,/Primer|Bojan|3\.333/)
    assert.equal(presses.length,2)
    presses[0]!()
    assert.equal(destination(),'/dogovor/1')
    presses[1]!()
    assert.equal(destination(),'/dogovor/2')
  }
})

test('ratings keep a readable number and show a gold star only for a rated person',()=>{
  const {person,images}=preview(360,1)
  function show(rating:number|null,prominent=false) {
    images.length=0
    return renderToStaticMarkup(React.createElement(person,{person:{...job.owner,rating,reviews:rating==null?0:2},prominent}))
  }
  assert.match(show(null),/Još nema ocena/)
  assert.equal(images.length,0)
  for(const prominent of [false,true]) {
    assert.match(show(4.5,prominent),/4,5 \(2\)/)
    assert.deepEqual(images.map(({name,size})=>[name,size]),[['rating',prominent?16:14]])
  }
})

test('my application never labels its author with my own role and agreement retains trader information',()=>{
  const {application,agreement,check,detail}=preview(411,1)
  for (const compact of [false,true]) {
    const submission=check(application,{item:{...item,state:'PENDING'},compact},'amber','Čeka se izbor','/prijava/a')
    const active=check(agreement,{item:{...item,state:'ACTIVE',owner:true},compact},'green','Dogovoreno','/dogovor/a')
    assert.doesNotMatch(submission,/Trgovac|Privatno lice|Izjava izvršioca/)
    assert.equal(active.includes('Trgovac'),!compact)
  }
  assert.match(renderToStaticMarkup(React.createElement(detail,{detail:true,item:{...item,state:'ACTIVE'}})),/Dogovoreno/)
})

test('my team size is prominent by the amount instead of read as the customer information',()=>{
  for (const [width,scale] of [[411,1],[320,2]] as const) {
    const {application,check,texts,images}=preview(width,scale)
    for (const compact of [false,true]) {
      const offer={...item,state:'PENDING',task:{...job,people:6},amount:666667,basis:'TOTAL'}
      for (const [covers,label] of [[1,'1 osoba'],[2,'2 osobe'],[3,'3 osobe'],[5,'5 osoba'],[6,'6 osoba']] as const) {
        images.length=0
        const visible=check(application,{item:{...offer,covers},compact},'amber','Čeka se izbor','/prijava/a')
        const team=texts.filter(p=>p.children===label)
        assert.equal(team.length,1)
        assert.equal(team[0]?.tone,'action')
        assert.ok(!team[0]?.muted)
        assert.equal(images.filter(p=>p.name==='people').length,1)
        assert.ok(visible.indexOf('RSD')>=0 && visible.indexOf('RSD')<visible.indexOf(label))
        assert.ok(visible.indexOf(label)<visible.indexOf('Na daljinu'))
      }
      images.length=0
      const solo=check(application,{item:{...offer,task:job,covers:1},compact},'amber','Čeka se izbor','/prijava/a')
      assert.doesNotMatch(solo,/1 osoba/)
      assert.ok(!images.some(p=>p.name==='people'))
    }
  }
})

test('pending decisions keep the exact outcome in dark ink on applications',()=>{
  const {tag,texts}=preview(360,1)
  for (const [agreementState,label] of [['CANCEL_PENDING','Predlog prekida'],['AWAITING','Proverite završetak']] as const) {
    const status=format.candidateBadge({state:'SELECTED',mine:false,agreementState},'FILLED',false,t)
    assert.ok(status)
    assert.equal(renderToStaticMarkup(React.createElement(tag,{...status})),label)
    assert.equal(texts.at(-1)?.ink,color.ink)
  }
})
