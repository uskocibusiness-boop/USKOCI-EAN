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

const require=createRequire(import.meta.url)
const {renderToStaticMarkup}=require('react-dom/server')
const {color,statusFrame}=theme
const ink={green:color.green,gray:color.secondary,amber:color.amber,red:color.danger}
const job={id:'t',state:'OPEN',title:'Primer',owner:{name:'Probno ime učesnika'},mode:'REMOTE',people:1,free:1,
  currency:'RSD',amount:null,publishedAt:'2026-01-01T10:00:00Z',zone:'Europe/Belgrade'}
const item={id:'a',mine:true,task:job,person:job.owner,currency:'RSD',amount:10000}
type Props={style?:unknown;children?:React.ReactNode;tone?:string;ink?:string;onPress?:()=>void;numberOfLines?:number}
type Card=React.ComponentType<Record<string,unknown>>
const empty=()=>null,t=(s:string)=>s

// Exercise the actual cards, labels and route handlers at single-column and compact sizes.
function preview(width:number,fontScale:number) {
  let frame:Record<string,unknown>,route:string
  const presses:(()=>void)[]=[]
  const labels:unknown[]=[]
  const box=(p:Props)=>{
    const style=Object.assign({},...[p.style].flat().filter(Boolean))
    if (style.borderWidth) frame=style
    if (p.onPress) presses.push(p.onPress)
    if (p.tone==='label') labels.push([p.children,p.ink,p.numberOfLines])
    if (fontScale>1.25 && p.children===job.owner.name) assert.equal(p.numberOfLines,undefined)
    return p.children
  }
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'expo-router':{router:{push:(s:string)=>{route=s}}},
    'react-native':{View:box,useWindowDimensions:()=>({width,fontScale}),StyleSheet:{create:(o:object)=>o}},
    '@/ui/controls':{T:box,Touch:box},'@/ui/theme':theme,'@/ui/home-layout':layout,'@/ui/page':{Rule:empty},
    '@/ui/icons':{CheckIcon:empty},'@/ui/art':{Art:empty},'@/account/shared':{Portrait:empty},
    '@/i18n':{useT:()=>t,useLocale:()=>({t,language:'sr-Latn'})},'@/i18n/quantities':quantities,'@/region':region,
    '@/alerts/use-activity':{ThreadCounts:React.createContext(new Map())},'@/alerts/activity':activity,
    '@/account/service-capacity':{CapacityBadge:empty},'./models':agreements,'@/jobs/deadline':deadlines,
    './format':format,'@/jobs/format':format,
  }
  function load(file:string) {
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+file+'.tsx',import.meta.url),'utf8'),{
      fileName:file+'.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
    }).outputText
    const out:Record<string,Card>={}
    new Function('exports','require',code)(out,(key:string)=>mocks[key]??{})
    return out
  }
  const cards=load('jobs/card')
  mocks['./card']=mocks['@/jobs/card']=cards
  const application=load('jobs/application-card').ApplicationCard!
  const agreement=load('agreements/card').AgreementCard!
  function check(view:Card,props:Record<string,unknown>,tone:keyof typeof statusFrame,label:string,destination:string) {
    labels.length=0
    frame={}
    presses.length=0
    route=''
    renderToStaticMarkup(React.createElement(view,{compact:width<360,align:true,...props}))
    assert.deepEqual(labels,[[label,ink[tone],undefined]])
    assert.equal(frame.backgroundColor,color.paper)
    assert.equal(frame.borderWidth,1)
    assert.equal(frame.borderColor,props.selected?color.green:statusFrame[tone].borderColor)
    assert.equal(frame.opacity,undefined)
    assert.equal(frame.transform,undefined)
    assert.equal(presses.length,1)
    presses[0]!()
    assert.equal(route,destination)
  }
  return {task:cards.JobCard!,application,agreement,check}
}

for (const [width,scale] of [[411,1],[320,1.6],[320,2]] as const) {
  test(`card text, frame and destination stay together at ${width} dp, font ${scale}`,()=>{
    const {task,application,agreement,check}=preview(width,scale)
    check(task,{job,compact:false},'green','Objavljen','/zadatak/t')
    check(task,{job:{...job,mine:true}},'green','Moj oglas','/zadatak/t')
    check(task,{job:{...job,mine:true,state:'CLOSED'},own:true},'gray','Potraga zatvorena','/zadatak/t')
    check(task,{job:{...job,applied:'PENDING'},selected:true},'amber','Čeka se izbor','/zadatak/t')
    check(application,{item:{...item,state:'PENDING'}},'amber','Čeka se izbor','/prijava/a')
    check(application,{item:{...item,state:'WITHDRAWN'}},'gray','Povučena','/prijava/a')
    for (const [state,tone,label] of [['ACTIVE','green','Dogovoreno'],['PROBLEM','red','Nije završeno'],
      ['AWAITING','amber','Čeka se potvrda'],['CANCELLED','gray','Prekinuto'],['DONE','green','Završeno']] as const) {
      check(agreement,{item:{...item,state}},tone,label,'/dogovor/a')
      check(application,{item:{...item,state:'SELECTED',agreementId:'a',agreementState:state}},tone,label,'/dogovor/a')
    }
    check(agreement,{item:{...item,state:'AWAITING',owner:true},sameJob:true},'amber','Proverite završetak','/dogovor/a')
    check(agreement,{item:{...item,state:'CANCEL_PENDING',cancelUntil:'2020-01-01T00:00:00Z'}},'gray','Predlog istekao','/dogovor/a')
    check(agreement,{item:{...item,state:'DONE',mayReview:true}},'green','Ocenite saradnju','/dogovor/a')
  })
}
