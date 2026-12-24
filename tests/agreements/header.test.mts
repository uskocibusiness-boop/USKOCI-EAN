import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'

const require=createRequire(import.meta.url)
const noop=()=>null
type Props={testID?:string;label?:string;placeholder?:string;header?:React.ReactNode;children?:React.ReactNode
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
  let request:{taskId?:string;active?:boolean;role?:string;query?:string}={}
  let items:{id:string}[]=[],focusCalls=0,mounts=0
  const state={loading:false,failed:false}
  function view(p:Props) {
    const parent=React.useContext(area)
    const region=p.testID || p.accessibilityRole || parent
    return p.visible===false ? null : h(area.Provider,{value:region},p.header,p.children)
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
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:view,TextInput:Input,Keyboard:{dismiss:noop},FlatList:noop,useWindowDimensions:()=>display,StyleSheet:{create:(s:object)=>s}},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({left:0,right:0})},
    'react-native-reanimated':{__esModule:true,default:{View:noop},useReducedMotion:()=>true,useAnimatedStyle:noop,
      useSharedValue:()=>({set:noop})},
    'expo-router':{useLocalSearchParams:()=>({}),router:{push:(route:string)=>routes.push(route)}},
    '@/i18n':{useT:()=>String},'@/ui/controls':{Touch:control,IconButton:control,Row:control},'./controls':{T:noop,Touch:control,IconButton:control},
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
    await t.test('calendar stays above the search and its role filter even on a narrow screen',async()=>{
      await render()
      assert.ok(!controls.has('open-search'))
      assert.equal(controls.get('agreements-schedule')?.area,'section-header')
      assert.equal(controls.get('agreements-role')?.area,'agreements-tools')
      assert.equal(controls.get('agreements-search')?.area,'agreements-tools')
      for (const id of ['agreements-schedule','agreements-role']) {
        assert.equal(controls.get(id)?.style?.width,48)
        assert.equal(controls.get(id)?.style?.height,48)
      }
      for (const id of ['agreements-current','agreements-previous']) assert.equal(controls.get(id)?.area,'tablist')
      await press('agreements-schedule')
      assert.deepEqual(routes,['/raspored'])
      await press('agreements-role')
      await press('Vi ste objavili')
      assert.ok(controls.get('agreements-role')?.accessibilityState?.selected)
      assert.equal(controls.get('agreements-role')?.accessibilityLabel,'Uloga u dogovoru, Vi ste objavili')
      assert.equal(request.role,'OWNER')
      assert.equal(controls.get('agreements-search')?.placeholder,'Traži')
      assert.equal(controls.get('agreements-search')?.accessibilityLabel,'Ime ili zadatak')
      assert.equal(controls.get('agreements-search')?.maxLength,100)
      await act(async()=>controls.get('agreements-search')!.onChangeText!('Polica'))
      await press('agreements-role')
      await press('Vi uskačete')
      await press('agreements-previous')
      assert.equal(request.active,false)
      assert.equal(request.role,'WORKER')
      assert.equal(request.query,'Polica')
      await press('agreements-schedule')
      assert.deepEqual(routes,['/raspored','/raspored'])
      Object.assign(display,{width:390,fontScale:1})
      await render()
      assert.equal(controls.get('agreements-search')?.placeholder,'Ime ili zadatak')
      assert.equal(controls.get('agreements-search')?.value,'Polica')
      await press('Obrišite pretragu')
      assert.equal(focusCalls,1)
      assert.equal(mounts,1)
      assert.equal(request.query,undefined)
      assert.equal(request.role,'WORKER')
      assert.equal(controls.get('agreements-schedule')?.area,'section-header')
      await press('agreements-role')
      await press('Svi dogovori')
      assert.equal(request.role,undefined)
      assert.equal(controls.get('agreements-role')?.accessibilityState?.selected,false)
    })
    await t.test('one task hides a useless search but keeps the editor on a miss, error and retry',async()=>{
      const show=()=>act(async()=>root.render(h(AgreementList,{taskId:'demo'})))
      const id='task-agreements-search'
      await show()
      for (const key of [id,'agreements-schedule','agreements-role']) assert.ok(!controls.has(key))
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
