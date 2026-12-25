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
import * as region from '../../src/region/index.ts'
import * as quantities from '../../src/i18n/quantities.ts'

const require=createRequire(import.meta.url)
const {renderToStaticMarkup}=require('react-dom/server')
const job={id:'t',mine:true,state:'OPEN',title:'Primer',owner:{name:'Autor'},mode:'REMOTE',people:4,free:3,
  currency:'RSD',amount:null,publishedAt:'2026-01-01T10:00:00Z',zone:'Europe/Belgrade'}
const faces=[{initial:'A',avatarId:'photo'},{initial:'Č',avatarId:null},{initial:null,avatarId:null}]
type Props={children?:React.ReactNode;style?:unknown;onPress?:()=>void;accessibilityLabel?:string;testID?:string}
type Component=React.ComponentType<Record<string,unknown>>
const empty=()=>null,t=(s:string)=>s

function render(props:Record<string,unknown>,width=360,fontScale=1){
  const labels:string[]=[]
  const presses:Props[]=[]
  const files:(string|null)[]=[]
  const routes:string[]=[]
  let neutral=0
  const parents=React.createContext(false)
  const box=(p:Props)=>p.children
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'expo-router':{router:{push:(s:string)=>routes.push(s)}},
    'react-native':{View:box,useWindowDimensions:()=>({width,fontScale}),StyleSheet:{create:(o:object)=>o}},
    '@/ui/controls':{T:(p:Props)=>{
      if(p.accessibilityLabel)labels.push(p.accessibilityLabel)
      return box(p)
    },Touch:(p:Props)=>{
      assert.equal(React.useContext(parents),false,'a button must never wrap another button')
      presses.push(p)
      return React.createElement(parents.Provider,{value:true},p.children)
    },IconButton:empty},
    '@/ui/theme':theme,'@/ui/home-layout':layout,'@/ui/page':{Rule:empty},
    '@/ui/icons':{CheckIcon:empty,CaretRightIcon:empty,UserIcon:()=>{neutral++;return null}},
    '@/ui/art':{Art:empty},'@/account/shared':{Portrait:(p:{avatarId:string|null;deferred?:boolean})=>{files.push(p.deferred?null:p.avatarId);return null}},
    '@/i18n':{useT:()=>t,useLocale:()=>({t,language:'sr-Latn'})},'@/i18n/quantities':quantities,'@/region':region,
    './format':format,'./use-deadline':{useDeadline:(time?:string)=>deadlines.deadlinePassed(time)},
  }
  const out:Record<string,Component>={}
  const code=ts.transpileModule(readFileSync('src/jobs/card.tsx','utf8'),{
    compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  new Function('exports','require',code)(out,(key:string)=>mocks[key]??{})
  const visible:string=renderToStaticMarkup(React.createElement(out.JobCard!,{compact:true,own:true,...props}))
  for(const p of presses)p.onPress!()
  return {visible,presses,files,neutral,routes,labels}
}

test('an elapsed owner deadline agrees across title, summary and available actions',()=>{
  const closed={...job,closesAt:'2020-01-01T00:00:00Z',pendingApplicants:faces}
  for(const compact of [false,true])for(const pending of [0,2]){
    const view=render({job:{...closed,pending},compact,showApplicantPhotos:true})
    assert.ok(view.labels.includes('Primer, Istekao rok'))
    assert.match(view.visible,/Istekao rok/)
    assert.doesNotMatch(view.visible,/Nema novih prijava|Još 3 mesta/)
    assert.deepEqual(view.routes,['/zadatak/t'])
    assert.deepEqual(view.files,[])
  }
  assert.ok(render({job:{...closed,state:'CANCELLED'}}).labels.includes('Primer, Otkazan'))
  const chosen=render({job:{...closed,mine:false,applied:'SELECTED'},own:false,selected:true})
  assert.ok(chosen.labels.includes('Primer, Izabrana'))
})

for(const [width,scale] of [[320,2],[360,1],[411,1.25],[710,1]] as const) {
  test('own card separates applications and occupied places at '+width+' dp, font '+scale,()=>{
    for (const count of [1,2,3,4,25]) {
      const {visible,presses,neutral,routes,files}=render({job:{...job,pending:count,pendingApplicants:faces},
        showApplicantPhotos:true},width,scale)
      assert.deepEqual(routes,['/zadatak/t','/zadatak/t?tab=queue'])
      const summary=quantities.countText('application',count,'sr-Latn')
      assert.ok(visible.startsWith(job.title) && visible.includes(summary) && visible.includes('1/4'))
      assert.ok(presses[1]?.accessibilityLabel?.includes(summary))
      assert.equal(visible.includes('+'),count>3)
      if(count>3)assert.ok(visible.includes('+'+(count-3)))
      assert.deepEqual(files,count===1?['photo']:['photo',null])
      assert.equal(neutral,count>=3?1:0)
    }
  })
}
test('older servers, hidden rail items, changed ownership and expiry have no unnecessary reads',()=>{
  const row={...job,pending:3}
  const old=render({job:row})
  assert.deepEqual(old.files,[])
  assert.deepEqual(old.routes,['/zadatak/t','/zadatak/t?tab=queue'])
  const current={...row,pendingApplicants:faces}
  assert.deepEqual(render({job:current,showApplicantPhotos:false}).files,[null,null])
  for (const props of [{own:false},{selected:true},{job:{...current,pending:0}},{job:{...current,free:0}},
    {job:{...current,restricted:true}},{job:{...current,state:'CLOSED'}},
    {job:{...current,closesAt:'2020-01-01T00:00:00Z'}}]) {
    const view=render({job:current,showApplicantPhotos:true,...props})
    assert.deepEqual(view.routes,['/zadatak/t'])
    assert.deepEqual(view.files,[])
  }
  assert.deepEqual(render({job:{...current,mine:false},showApplicantPhotos:true}).routes,['/zadatak/t'])
})
