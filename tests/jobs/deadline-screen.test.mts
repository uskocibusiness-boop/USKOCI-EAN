import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as deadline from '../../src/jobs/deadline.ts'
import * as offer from '../../src/jobs/offer.ts'
import * as theme from '../../src/ui/theme.ts'
import * as capacity from '../../src/jobs/apply-capacity.ts'
import * as format from '../../src/jobs/format.ts'
import * as agreements from '../../src/agreements/models.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
type Widget={testID?:string;label?:string;text?:string;value?:string;visible?:boolean;disabled?:boolean;
  children?:React.ReactNode;header?:React.ReactNode;footer?:React.ReactNode;onPress?():void;
  submitID?:string;onSubmit?():void;onChangeText?(v:string):void}
const noop=()=>null

// Drive the actual pages, sheets and their pending callbacks against one fake clock.
test('istek dok je prozor otvoren ili telefon u pozadini ne šalje zakašnjelu potvrdu',async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date'],now:Date.UTC(2027,4,10)})
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const widgets=new Map<string,Widget>(),listeners=new Set<(state:string)=>void>()
  const sent:string[]=[]
  const appState=(state:string)=>listeners.forEach(fn=>fn(state))
  const fire=async(fn:()=>void)=>act(async()=>{fn()})
  function Button(p:Widget) {
    React.useLayoutEffect(()=>{
      const key=p.testID||p.label||p.text
      if(!key) return
      widgets.set(key,p)
      return ()=>{widgets.delete(key)}
    })
    return null
  }
  const box=(p:Widget)=>p.visible===false?null:h(React.Fragment,null,p.header,p.children,p.footer)
  const control=(id:string)=>{const p=widgets.get(id);assert.ok(p,id);return p}
  const press=(id:string)=>fire(()=>{const p=control(id);assert.ok(!p.disabled && p.onPress,id);p.onPress()})
  let data:object
  const card={Fact:box,JobFacts:noop,PersonName:noop,PriceLine:noop,Slots:noop,Tag:Button}
  const mocks:Record<string,unknown>={
    '@/alerts/use-activity':{ThreadCounts:React.createContext(new Map()),useActivity:()=>({byTask:new Map(),byThread:new Map()})},
    '@/alerts/activity':{countMark:String},
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:box,StyleSheet:{create:(s:object)=>s},Keyboard:{dismiss:noop},
      useWindowDimensions:()=>({width:360,height:720,fontScale:1}),AppState:{
        addEventListener:(_:string,fn:(s:string)=>void)=>{listeners.add(fn);return {remove:()=>listeners.delete(fn)}},
      }},
    'expo-router':{useIsFocused:()=>true,useNavigation:()=>({getState:noop})},'@tanstack/react-query':{useQueryClient:noop},
    '@/auth/account':{useAccount:()=>({account:{userId:'me'}})},'@/account/shared':{useVisit:()=>()=>()=>true},
    '@/account/person-dialog':{PersonDialog:(p:Widget)=>h(Button,{testID:p.submitID,onPress:p.onSubmit,disabled:p.disabled})},
    '@/account/service-capacity':{ProviderDisclosure:noop},'@/data/requests':{
      useRead:()=>({data,fetchStatus:'idle'}),useCommand:()=>({clear:noop,run:async(op:string)=>{sent.push(op)}}),
    },
    '@/i18n':{useLocale:()=>({t:(s:string)=>s,language:'sr-Latn'})},'@/i18n/quantities':{timeAgo:noop,countText:noop},
    '@/region':{formatDateTime:noop},'@/ui/theme':theme,'@/ui/icons':new Proxy({},{get:()=>noop}),
    '@/ui/page':{Rule:noop,Screen:box,Sheet:box},'@/ui/loading':{Reveal:box},'@/ui/art':{Art:noop},
    '@/ui/controls':{Button,LinkButton:Button,IconButton:Button,Row:Button,Field:Button,Notice:Button,Touch:Button,T:noop},
    './deadline.ts':deadline,'@/jobs/deadline':deadline,'./offer':offer,'@/jobs/offer':offer,
    './apply-capacity':capacity,'./capacity-choice':{CapacityChoice:noop,ApplyDeclaration:noop},
    './format':format,'@/jobs/format':format,'./problem':{issue:noop},'@/jobs/problem':{issue:noop},
    './stops':{ownerStops:noop},'@/jobs/stops':{agreementStops:noop},'@/questions':{PublicQuestions:noop},
    './sections':{ownerTabs:['overview']},'@/jobs/sections':{Sections:noop},'./description':{Description:noop},
    '@/jobs/description':{Description:noop},'./card':card,'@/jobs/card':card,'./models':agreements,
    './refresh':{detailFreshness:noop,observeAccess:()=>noop,agreementAccess:()=>'active',hideAgreement:noop},
  }
  function load(file:string) {
    const source=readFileSync(new URL('../../src/'+file,import.meta.url),'utf8')
    const code=ts.transpileModule(source,{fileName:file,compilerOptions:{target:ts.ScriptTarget.ES2022,
      module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX}}).outputText
    const out:Record<string,React.ComponentType<{id:string}>>={}
    new Function('exports','require',code)(out,(k:string)=>mocks[k]??{})
    return out
  }
  mocks['./use-deadline']=mocks['@/jobs/use-deadline']=load('jobs/use-deadline.ts')
  mocks['./apply']=load('jobs/apply.tsx')
  const job=load('jobs/details.tsx').JobDetail!
  const application=load('jobs/applications.tsx').ApplicationDetail!
  mocks['./card']=load('agreements/card.tsx')
  mocks['./action']=load('agreements/action.tsx')
  const agreement=load('agreements/details.tsx').AgreementPage!
  const closing=()=>new Date(Date.now()+500).toISOString()
  const task={id:'demo',title:'Primer',version:1,state:'OPEN',free:1,people:1,workActive:true,
    capacities:['PRIVATE'],capacityHint:'PRIVATE',priceMode:'MY_PRICE',slotPrices:[300],minimumPrices:[300],closesAt:closing()}
  data=task
  await fire(()=>root.render(h(job,{id:'demo'})))
  await press('apply')
  await fire(()=>control('apply-note').onChangeText!('Primer beleške'))
  assert.equal(control('apply-send').disabled,false)
  const send=control('apply-send').onPress!
  await fire(()=>t.mock.timers.tick(500))
  assert.ok(!widgets.has('apply')&&!widgets.has('apply-send'))
  assert.equal(control('apply-note').value,'Primer beleške')
  control('Zadatak više ne prima prijave.')
  await fire(send)

  data={id:'demo',task:{...task,closesAt:closing()},version:1,state:'PENDING',worker:{id:'worker'},
    capacity:'PRIVATE',selectionAmount:300,selectionStatus:'ELIGIBLE'}
  await fire(()=>root.render(h(application,{id:'demo'})))
  await press('offer-select')
  const select=control('confirm-offer').onPress!
  await fire(()=>appState('background'))
  await fire(()=>t.mock.timers.tick(500))
  await fire(select)
  await fire(()=>appState('active'))
  assert.ok(!widgets.has('offer-select')&&!widgets.has('confirm-offer'))
  control('Istekao rok')

  const current={id:'demo',task,version:1,events:[],reviews:[],state:'CANCEL_PENDING',cancelUntil:closing()}
  data={...current,state:'ACTIVE'}
  await fire(()=>root.render(h(agreement,{id:'demo'})))
  control('step-submit')
  assert.ok(!widgets.has('Dogovoreno'))
  data=current
  await fire(()=>root.render(h(agreement,{id:'demo'})))
  await press('step-accept')
  const accept=control('agreement-submit').onPress!
  await fire(()=>t.mock.timers.tick(500))
  await fire(accept)
  assert.ok(!widgets.has('step-accept')&&!widgets.has('step-decline')&&!widgets.has('agreement-submit'))
  control('Predlog istekao')
  data={...current,version:2,state:'DONE',mayReview:true,reviewUntil:closing()}
  await fire(()=>root.render(h(agreement,{id:'demo'})))
  await press('step-review')
  await press('rate-5')
  await fire(()=>control('agreement-note').onChangeText!('Primer ocene'))
  const rate=control('agreement-submit').onPress!
  await fire(()=>t.mock.timers.tick(500))
  await fire(rate)
  assert.ok(!widgets.has('step-review')&&!widgets.has('agreement-submit'))
  assert.equal(control('agreement-note').value,'Primer ocene')
  control('Rok za ocenjivanje je istekao.')
  assert.deepEqual(sent,[])
  await fire(()=>root.unmount())
  assert.equal(listeners.size,0)
})
