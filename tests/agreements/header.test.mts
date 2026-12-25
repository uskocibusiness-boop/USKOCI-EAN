import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as groups from '../../src/agreements/groups.ts'
import * as dates from '../../src/discovery/dates.ts'

const require=createRequire(import.meta.url)
const noop=()=>null
type Props={footer?:React.ReactNode;onClose?():void;selected?:boolean;badge?:number;testID?:string;label?:string;placeholder?:string;header?:React.ReactNode;children?:React.ReactNode
  style?:{width:number;height:number};accessibilityRole?:string;visible?:boolean;accessibilityLabel?:string
  accessibilityState?:{selected?:boolean};ref?:React.Ref<{focus():void}>;value?:string;maxLength?:number
  onPress?():void;onChangeText?(text:string):void;onFocus?():void;onBlur?():void}

test('agreement screens use the real header, tabs and persistent search input',async t=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=require('react-dom/client').createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop})
  const area=React.createContext('body')
  const controls=new Map<string,Props & {area:string}>()
  const routes:string[]=[]
  const display={width:320,fontScale:2}
  let request:{taskId?:string;active?:boolean;role?:string;state?:string;query?:string;fromDate?:string;toDate?:string}={}
  let items:{id:string}[]=[],focusCalls=0,mounts=0
  const state={loading:false,failed:false}
  function view(p:Props) {
    const parent=React.useContext(area)
    const region=p.testID || p.accessibilityRole || parent
    return p.visible===false ? null : h(area.Provider,{value:region},p.header,p.children,p.footer,
      p.onClose && h(control,{testID:'sheet-close',onPress:p.onClose}))
  }
  function control(p:Props) {
    const parent=React.useContext(area)
    React.useLayoutEffect(()=>{
      const key=p.testID || p.label
      if (!key) return
      assert.ok(!controls.has(key),key)
      controls.set(key,{...p,area:parent})
      return ()=>{controls.delete(key)}
    })
    return null
  }
  function Input(p:Props) {
    React.useImperativeHandle(p.ref,()=>({focus(){focusCalls++;p.onFocus?.()}}))
    React.useEffect(()=>{mounts++},[])
    return h(control,p)
  }
  const modules:Record<string,unknown>={
    './groups':groups,
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:view,TextInput:Input,Keyboard:{dismiss:noop},FlatList:noop,useWindowDimensions:()=>display,StyleSheet:{create:(s:object)=>s}},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({left:0,right:0})},
    'react-native-reanimated':{__esModule:true,default:{View:noop},useReducedMotion:()=>true,useAnimatedStyle:noop,
      useSharedValue:()=>({set:noop})},
    'expo-router':{useLocalSearchParams:()=>({}),router:{push:(route:string)=>routes.push(route)}},
    '@/i18n':{useT:()=>String,useLocale:()=>({t:String,language:'en'})},
    '@/auth/account':{useAccount:()=>({account:{profile:{market:'RS'}}})},
    '@/region':{localDateTime:()=>({date:'2026-12-25'}),markets:{RS:{timeZone:'Europe/Belgrade'}}},
    '@/discovery/dates':dates,
    '@/discovery/calendar':{DateRangePicker:({maxDate,onChange}:{maxDate:string;onChange:(d:dates.DateSpan)=>void})=>{
      assert.equal(maxDate,'2026-12-25')
      return h(control,{testID:'pick-range',onPress:()=>onChange(dates.span('2026-12-20','2026-11-30'))})
    }},
    '@/ui/controls':{Touch:control,IconButton:control,Chip:control,T:noop,Button:control,LinkButton:control},'./controls':{T:noop,Touch:control,IconButton:control},
    './theme':{color:{},type:{}},'@/ui/theme':{color:{}},'@/ui/page':{Screen:view,Sheet:view},
    '@/ui/icons':{MagnifyingGlassIcon:noop,CheckIcon:noop},'@/account/shared':{Retry:noop},
    '@/ui/loading':{Reveal:view,ListLoading:noop},'@/messages/use-results':{useResults:()=>state},
    '@/data/pages':{useTerm:(value:string)=>value.trim(),usePages:(op:string,args:typeof request)=>{
      assert.equal(op,'agreements.list')
      request=args
      return {items}
    }},
  }
  for (const name of ['ui/main-header','ui/switch-tabs','ui/search','agreements/list']) {
    const fileName=name+'.tsx'
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+fileName,import.meta.url),'utf8'),{
      fileName,compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
    }).outputText
    const out={}
    new Function('exports','require',code)(out,(id:string)=>modules[id]??{})
    modules['@/'+name]=out
  }
  const {Agreements,AgreementList}=modules['@/agreements/list'] as typeof import('../../src/agreements/list.tsx')
  const render=()=>act(async()=>root.render(h(Agreements)))
  const press=(id:string)=>act(async()=>controls.get(id)!.onPress!())
  try {
    await t.test('an empty tab keeps the calendar and tabs, without a redundant row',async()=>{
      await render()
      assert.equal(controls.get('agreements-schedule')?.area,'section-header')
      for (const id of ['agreements-current','agreements-previous']) assert.equal(controls.get(id)?.area,'tablist')
      for (const id of ['agreements-search','agreements-filters']) assert.ok(!controls.has(id))
      await press('agreements-schedule')
      assert.deepEqual(routes,['/raspored'])
      await press('agreements-previous')
      assert.equal(request.active,false)
      assert.ok(!controls.has('agreements-search'))
      await press('agreements-current')
      assert.equal(request.active,true)
    })
    await t.test('filters apply together and a dismissed sheet does not change the list',async()=>{
      items=[{id:'one'}]
      await render()
      for (const id of ['agreements-filters','agreements-search']) assert.equal(controls.get(id)?.area,'agreements-tools')
      for (const id of ['agreements-schedule','agreements-filters']) {
        assert.equal(controls.get(id)?.style?.width,48)
        assert.equal(controls.get(id)?.style?.height,48)
      }
      const open=()=>press('agreements-filters')
      const apply=()=>press('agreements-filter-apply')
      const role=(s:string)=>press('agreements-filter-role-'+s)
      const status=(s:string)=>press('agreements-filter-state-'+s)
      await open()
      for (const key of ['ACTIVE','AWAITING','PROBLEM','CANCEL_PENDING']) assert.ok(controls.has('agreements-filter-state-'+key))
      assert.ok(!controls.has('agreements-filter-state-DONE'))
      await role('OWNER')
      await status('AWAITING')
      assert.equal(request.state,undefined)
      assert.equal(request.role,undefined)
      await press('sheet-close')
      assert.ok(!controls.has('agreements-filter-apply'))
      await open()
      assert.ok(controls.get('agreements-filter-state-all')?.selected)
      assert.ok(controls.get('agreements-filter-role-all')?.selected)
      await role('OWNER')
      await status('AWAITING')
      items=[]
      await apply()
      assert.equal(controls.get('agreements-filters')?.badge,2)
      assert.equal(controls.get('agreements-filters')?.label,'Filteri dogovora, Vi ste objavili, Čeka se potvrda')
      assert.equal(request.role,'OWNER')
      assert.equal(request.state,'AWAITING')
      assert.equal(controls.get('agreements-search')?.placeholder,'Traži')
      assert.equal(controls.get('agreements-search')?.accessibilityLabel,'Ime ili zadatak')
      assert.equal(controls.get('agreements-search')?.maxLength,100)
      await act(async()=>controls.get('agreements-search')!.onChangeText!('Polica'))
      await open()
      await role('WORKER')
      await apply()
      assert.equal(request.state,'AWAITING')
      await press('agreements-previous')
      assert.equal(request.active,false)
      assert.equal(request.role,'WORKER')
      assert.equal(request.state,undefined)
      assert.equal(request.query,'Polica')
      assert.equal(controls.get('agreements-filters')?.badge,1)
      await open()
      for (const key of ['DONE','CANCELLED']) assert.ok(controls.has('agreements-filter-state-'+key))
      assert.ok(!controls.has('agreements-filter-state-AWAITING'))
      await status('CANCELLED')
      await apply()
      assert.equal(request.state,'CANCELLED')
      await press('agreements-schedule')
      assert.deepEqual(routes,['/raspored','/raspored'])
      Object.assign(display,{width:390,fontScale:1})
      await render()
      assert.equal(controls.get('agreements-search')?.placeholder,'Ime ili zadatak')
      assert.equal(controls.get('agreements-search')?.value,'Polica')
      await open()
      await press('agreements-filter-reset')
      assert.equal(request.state,undefined)
      assert.equal(request.role,undefined)
      assert.equal(request.query,'Polica')
      await press('Obrišite pretragu')
      assert.equal(focusCalls,1)
      assert.equal(mounts,1)
      assert.equal(request.query,undefined)
      assert.equal(controls.get('agreements-search')?.value,'')
      await act(async()=>controls.get('agreements-search')!.onBlur!())
      assert.ok(!controls.has('agreements-search'))
    })
    await t.test('period is a draft until applied, stays during a search and clears when the meaning changes',async()=>{
      items=[{id:'one'}]
      await render()
      const open=()=>press('agreements-filters')
      const apply=()=>press('agreements-filter-apply')
      const dates=async()=>{await press('agreements-dates');await press('pick-range')}
      assert.equal(controls.get('agreements-schedule')?.area,'agreements-tools')
      await open()
      await dates()
      await press('sheet-close')
      assert.equal(request.fromDate,undefined)
      await open()
      assert.ok(!controls.has('pick-range'))
      await dates()
      await press('agreements-filter-role-WORKER')
      await press('agreements-filter-state-DONE')
      items=[]
      await apply()
      assert.equal(request.active,false)
      assert.equal(request.fromDate,'2026-11-30')
      assert.equal(request.toDate,'2026-12-20')
      assert.equal(controls.get('agreements-filters')?.badge,3)
      assert.match(controls.get('agreements-filters')!.label!,/Datum završetka ili prekida/)
      await act(async()=>controls.get('agreements-search')!.onChangeText!('Ime'))
      assert.equal(request.toDate,'2026-12-20')
      await press('agreements-current')
      assert.equal(request.active,true)
      assert.equal(request.toDate,undefined)
      assert.equal(request.fromDate,undefined)
      assert.equal(request.query,'Ime')
      assert.equal(request.role,'WORKER')
      await open()
      await dates()
      await apply()
      assert.match(controls.get('agreements-filters')!.label!,/Datum sklapanja/)
      await open()
      await press('agreements-dates')
      await press('agreements-clear-dates')
      await apply()
      assert.equal(controls.get('agreements-filters')?.badge,1)
      assert.equal(request.role,'WORKER')
      assert.equal(request.query,'Ime')
      assert.equal(request.fromDate,undefined)
      assert.equal(request.toDate,undefined)
    })
    await t.test('one task hides a useless search but keeps the editor on a miss, error and retry',async()=>{
      const show=()=>act(async()=>root.render(h(AgreementList,{taskId:'demo'})))
      const id='task-agreements-search'
      await show()
      for (const key of [id,'agreements-schedule','agreements-filters']) assert.ok(!controls.has(key))
      items=[{id:'one'}]
      await show()
      assert.equal(controls.get(id)?.placeholder,'Traži')
      assert.equal(controls.get(id)?.accessibilityLabel,'Ime ili zadatak')
      const initial=mounts
      items=[]
      await act(async()=>controls.get(id)!.onChangeText!('Primer'))
      assert.equal(request.taskId,'demo')
      assert.equal(request.query,'Primer')
      assert.equal(controls.get(id)?.value,'Primer')
      for (const key of ['failed','loading'] as const) {
        state[key]=true
        await show()
        assert.equal(controls.get(id)?.value,'Primer')
        state[key]=false
      }
      await press('Obrišite pretragu')
      assert.equal(request.query,undefined)
      assert.equal(controls.get(id)?.value,'')
      assert.equal(mounts,initial)
      await act(async()=>controls.get(id)!.onBlur!())
      assert.ok(!controls.has(id))
    })
  } finally { await act(async()=>root.unmount()) }
})
