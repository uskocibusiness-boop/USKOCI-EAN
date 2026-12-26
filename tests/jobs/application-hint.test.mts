import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as status from '../../src/account/capacity.ts'
import * as capacity from '../../src/jobs/apply-capacity.ts'
import * as deadline from '../../src/jobs/deadline.ts'
import * as offer from '../../src/jobs/offer.ts'
import type { Job } from '../../src/jobs/models.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
type Control={testID?:string;children?:React.ReactNode;footer?:React.ReactNode;end?:React.ReactNode;keyboard?:boolean;disabled?:boolean;visible?:boolean;onClose?():void
  selected?:boolean;value?:string;onPress?():void;onChangeText?(v:string):void}

test('a capacity suggestion stays visible and editable, while only sending declares the actual choice',async context=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const mounted=new Set<Control>()
  function widget(p:Control) {
    React.useLayoutEffect(()=>{mounted.add(p);return ()=>{mounted.delete(p)}})
    if (p.visible===false) return null
    return typeof p.children==='string'||typeof p.children==='number'?null:h(React.Fragment,null,p.end,p.children,p.footer)
  }
  const control=(id:string)=>[...mounted].find(w=>w.testID===id)
  const texts=()=>[...mounted].flatMap(w=>typeof w.children==='string'?[w.children]:[]).join('\n')
  const press=(id:string)=>act(async()=>{
    const button=control(id)
    assert.ok(button?.onPress,id)
    assert.ok(!button.disabled,id)
    await button.onPress()
  })
  const calls:[string,Record<string,unknown>][]=[]
  const t=(s:string,vars?:{status:string})=>s.replace('{status}',vars?.status??'')
  const mocks:Record<string,unknown>={
    '@/alerts/use-activity':{ThreadCounts:React.createContext(new Map()),useActivity:()=>({byTask:new Map(),byThread:new Map()})},
    '@/alerts/activity':{countMark:String},
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:widget,StyleSheet:{create:(s:object)=>s},Keyboard:{dismiss:noop},
      useWindowDimensions:()=>({width:320,height:640,fontScale:1.65})},
    'expo-router':{router:{replace:noop}},'@/ui/icons':new Proxy({},{get:()=>noop}),
    '@/ui/controls':{T:widget,Touch:widget,Button:widget,IconButton:widget,Row:widget,Field:widget,Chip:widget,Notice:widget},
    '@/ui/theme':{color:{}},'@/ui/page':{Sheet:widget},
    '@/i18n':{useLocale:()=>({t,language:'sr-Latn'}),useT:()=>t},'@/i18n/quantities':{countText:noop},
    '@/account/shared':{useVisit:()=>()=>()=>true},
    '@/data/requests':{useCommand:()=>({pending:false,clear:noop,run:async(op:string,body:Record<string,unknown>)=>{
      calls.push([op,body]);return {id:'synthetic'}
    }})},
    './capacity':status,'@/account/capacity':status,'./apply-capacity':capacity,'./deadline.ts':deadline,
    './card':{Fact:widget,JobFacts:noop,PriceLine:noop},'./offer':offer,'./problem':{issue:noop},
  }
  function load(file:string) {
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+file,import.meta.url),'utf8'),{
      fileName:file,compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
    }).outputText
    const out:Record<string,unknown>={}
    new Function('exports','require',code)(out,(key:string)=>mocks[key]??{})
    return out
  }
  mocks['@/account/service-capacity']=load('account/service-capacity.tsx')
  mocks['./capacity-choice']=load('jobs/capacity-choice.tsx')
  const {Apply}=load('jobs/apply.tsx') as typeof import('../../src/jobs/apply.tsx')
  const job={id:'task',title:'Zadatak za probu',version:1,mine:false,state:'OPEN',workActive:true,people:1,free:1,
    capacities:['PRIVATE','BUSINESS'],priceMode:'MY_PRICE',slotPrices:[12000],minimumPrices:[12000],
    currency:'RSD',basis:'TOTAL',capacityHint:'BUSINESS',restricted:false} as Job
  const show=(key:string,changes:Partial<Job>={})=>act(async()=>{
    root.render(h(Apply,{key,job:{...job,...changes},visible:true,close:noop,reload:noop}))
  })
  try {
    await show('split',{people:3,free:3,slotPrices:[333334,666667,1000000],minimumPrices:[333333,666666,1000000]})
    assert.match(texts(),/Zaokruživanje zavisi od redosleda izbora/)
    await show('known')
    assert.doesNotMatch(texts(),/Zaokruživanje/)
    assert.equal(control('apply-form')?.keyboard,true)
    assert.doesNotMatch(texts(),/Kako nudite ovu uslugu/)
    assert.match(texts(),/Vi · Trgovac/)
    assert.doesNotMatch(texts(),/Pre nego što se potrošač obaveže/)
    assert.match(texts(),/Slanjem potvrđujete da uslugu nudite kao trgovac/)
    await press('provider-info')
    assert.match(texts(),/Pre nego što se potrošač obaveže/)
    assert.match(texts(),/Ime i poslovni kontakt trgovca/)
    await press('provider-info')
    assert.equal(calls.length,0)
    await press('apply-send')
    assert.equal(calls[0]?.[0],'applications.apply')
    assert.equal(calls[0]?.[1].capacity,'BUSINESS')

    await show('edit')
    await act(async()=>{control('apply-note')!.onChangeText!('Primer')})
    await press('apply-change-capacity')
    assert.equal(control('apply-BUSINESS')?.selected,true)
    await press('apply-PRIVATE')
    assert.equal(control('apply-note')?.value,'Primer')
    assert.match(texts(),/Vi · Privatno/)
    assert.doesNotMatch(texts(),/Pre nego što se potrošač obaveže/)
    assert.equal(calls.length,1)
    await press('apply-send')
    assert.equal(calls[1]?.[1].capacity,'PRIVATE')
    assert.equal(job.capacityHint,'BUSINESS')

    await show('unknown',{capacityHint:null})
    assert.match(texts(),/Kako nudite ovu uslugu/)
    assert.ok(control('apply-send')?.disabled)
    await show('unknown',{capacityHint:'BUSINESS'})
    assert.ok(control('apply-send')?.disabled,'a late refresh cannot declare a capacity')
    await press('apply-BUSINESS')
    assert.equal(control('apply-send')?.disabled,false)
    await show('unknown',{capacities:['PRIVATE'],capacityHint:'PRIVATE'})
    assert.ok(control('apply-send')?.disabled,'a changed market cannot silently switch an explicit selection')
    await press('apply-PRIVATE')
    assert.equal(control('apply-send')?.disabled,false)
    assert.ok(!control('apply-change-capacity'))
    await show('sole',{capacityHint:null,capacities:['PRIVATE']})
    assert.ok(control('apply-send')?.disabled,'even a sole legal option requires a declaration in the absence of a hint')
    await press('apply-PRIVATE')
    assert.equal(control('apply-send')?.disabled,false)
    await show('invalid',{capacityHint:'BUSINESS',capacities:['PRIVATE']})
    await show('invalid')
    assert.ok(control('apply-send')?.disabled,'an initially disallowed hint is not a valid choice after a refresh')
    assert.equal(calls.length,2)
    await context.test('a revision requires a fresh look and resumes only my edits on this visit',async visit=>{
      let current:Job={...job,people:3,free:3,priceMode:'OFFERS'}
      let actor='first',focused=true
      Object.assign(mocks,{
        '@tanstack/react-query':{useQueryClient:noop},
        './apply':{Apply},'./sections':{ownerTabs:['overview'],Sections:noop},
        './photos':{JobPhotos:({ids}:{ids:string[]})=>h(widget,{children:ids.join(',')})},'./use-deadline':{useDeadline:()=>false},
        './description':{Description:noop},'./stops':{ownerStops:noop},'@/questions':{PublicQuestions:noop},
        '@/ui/loading':{Reveal:widget},'@/auth/account':{useAccount:()=>({account:{userId:actor}})},
      })
      let readError: {code:string}|undefined
      Object.assign(mocks['@/account/shared'] as object,{Retry:()=>h(widget,{testID:'read-failed'})})
      Object.assign(mocks['@/data/requests'] as object,{useRead:()=>({
        data:current,isError:!!readError,error:readError,
      })})
      Object.assign(mocks['@/ui/page'] as object,{Screen:widget,Rule:noop})
      Object.assign(mocks['expo-router'] as object,{useIsFocused:()=>focused})
      Object.assign(mocks['@/i18n/quantities'] as object,{timeAgo:noop})
      Object.assign(mocks['./card'] as object,{JobFacts:noop,PersonName:noop,Slots:noop})
      const {JobDetail}=load('jobs/details.tsx') as typeof import('../../src/jobs/details.tsx')
      const refresh=async(changes:Partial<Job>={})=>{
        current={...current,...changes}
        await act(async()=>root.render(h(JobDetail,{id:current.id})))
      }
      const type=()=>act(async()=>{
        control('apply-note')!.onChangeText!('Sintetička poruka')
        control('apply-offer')!.onChangeText!('1200')
      })
      for(const mine of [true,false]){
        await refresh({mine,mediaIds:['first','second']})
        const visible=texts().split('\n')
        assert.ok(visible.includes(current.title))
        assert.equal(visible.filter(item=>item==='first,second').length,1)
        assert.ok(visible.indexOf('first,second') < visible.indexOf(current.title))
        await refresh({mediaIds:[]})
        assert.ok(!texts().includes('first,second') && texts().includes(current.title))
      }
      await press('apply')
      await type()
      await press('apply-change-capacity')
      await press('apply-PRIVATE')
      await press('apply-plus')
      const stale=control('apply-send')!.onPress!
      await refresh({version:2,free:1})
      await refresh({version:3})
      assert.ok(!control('apply-send'))
      await act(async()=>{await stale()})
      await press('apply')
      assert.equal(control('apply-note')!.value,'Sintetička poruka')
      assert.equal(control('apply-offer')!.value,'1200')
      assert.ok(control('apply-send')!.disabled)
      await press('apply-minus')
      await act(async()=>{await stale()})
      assert.equal(calls.length,2)
      await press('apply-send')
      assert.deepEqual(calls[2]?.[1],offer.applicationBody(current,'PRIVATE',1,'1200','Sintetička poruka','sr-Latn'))
      await press('apply')
      assert.equal(control('apply-note')!.value,'')
      for (const leave of [
        async()=>{actor='second';await refresh()},
        async()=>refresh({id:'other'}),
        async()=>{focused=false;await refresh();focused=true;await refresh()},
        async()=>{await refresh({restricted:true});await refresh({restricted:false})},
      ]) {
        await type()
        await refresh({version:current.version+1})
        await leave()
        await press('apply')
        assert.equal(control('apply-note')!.value,'')
        assert.equal(control('apply-offer')!.value,'')
      }
      await type()
      await act(async()=>{control('apply-form')!.onClose!()})
      await press('apply')
      assert.equal(control('apply-note')!.value,'')
      assert.equal(calls.length,3)
      await visit.test('network interruption conceals the task but keeps my offer only for an explicit reopen',async()=>{
        await type()
        await press('apply-change-capacity')
        await press('apply-PRIVATE')
        const before=control('apply-send')!.onPress!
        readError={code:'NETWORK'}
        await refresh()
        assert.ok(control('read-failed'))
        assert.ok(!texts().includes(current.title) && !control('apply-send') && !control('apply'))
        await act(async()=>{await before()})
        readError=undefined
        await refresh({capacityHint:'BUSINESS'})
        assert.ok(!control('apply-send'))
        await press('detail-more')
        assert.ok(control('task-support') && !control('apply-send'))
        await act(async()=>{control('task-options')!.onClose!()})
        assert.ok(!control('task-support') && !control('apply-send'))
        await press('apply')
        assert.equal(control('apply-note')!.value,'Sintetička poruka')
        assert.equal(control('apply-offer')!.value,'1200')
        assert.match(texts(),/Vi · Privatno/)
        for (const reason of ['UNAVAILABLE','SESSION_EXPIRED','ACCOUNT_CHANGED']) {
          await type()
          readError={code:reason}
          await refresh()
          readError=undefined
          await refresh()
          await press('apply')
          assert.equal(control('apply-note')!.value,'')
          assert.equal(control('apply-offer')!.value,'')
        }
        await type()
        readError={code:'NETWORK'}
        await refresh()
        readError=undefined
        await refresh({applicationId:'already-sent'})
        assert.ok(!control('apply') && !control('apply-send'))
        await refresh({applicationId:null})
        await press('apply')
        assert.equal(control('apply-note')!.value,'')
        assert.equal(calls.length,3)
      })
    })
  } finally {await act(async()=>{root.unmount()})}
})
