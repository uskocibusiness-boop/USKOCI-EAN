import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as filters from '../../src/discovery/filters.ts'
import * as places from '../../src/places/index.ts'
import * as options from '../../src/discovery/place-options.ts'

const require=createRequire(import.meta.url)
const noop=()=>null
type Item={placeholder?:string;testID?:string;children?:React.ReactNode;label?:string;value?:string;selected?:boolean;error?:string
  text?:string;onPress?():void;onChange?(checked:boolean):void;onChangeText?(text:string):void}

test('choose a centre before distance, preserve manual edits and never switch location after cancellation',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=require('react-dom/client').createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop})
  const mounted=new Set<Item>()
  function widget(p:Item) {
    React.useLayoutEffect(()=>{mounted.add(p);return ()=>{mounted.delete(p)}})
    return h(React.Fragment,null,...React.Children.toArray(p.children).filter(React.isValidElement))
  }
  const get=(id:string)=>[...mounted].find(p=>p.testID===id)
  const explains=(text:string)=>[...mounted].some(p=>p.children===text)
  const press=(id:string)=>act(async()=>get(id)!.onPress!())
  const type=(id:string,text:string)=>act(async()=>get(id)!.onChangeText!(text))
  const point={latitude:44.012345,longitude:20.901234}
  let reads=0,locations=0,typing=false,release!:(result:object)=>void
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'expo-router':{useFocusEffect:(effect:React.EffectCallback)=>React.useEffect(effect,[effect])},
    'react-native':{View:widget,useWindowDimensions:()=>({width:320,fontScale}),Keyboard:{dismiss:noop},StyleSheet:{create:(v:object)=>v}},
    '@/map':{readDeviceLocation:(purpose:string)=>{assert.equal(purpose,'nearby');reads++;return new Promise(done=>{release=done})}},
    '@/ui/controls':new Proxy({},{get:()=>widget}),'@/ui/icons':new Proxy({},{get:()=>noop}),
    '@/ui/theme':{color:{},font:{}},'@/ui/art':{Art:noop},'@/places':places,
    '@/auth/account':{useAccount:()=>({account:{profile:{market:'RS'},markets:[{id:'RS'}]}})},
    '@/i18n':{useLocale:()=>({language:'sr-Latn',t:String}),useT:()=>String},
    './filters.ts':filters,'./place-options.ts':options,
  }
  for (const fileName of ['location.tsx','area.tsx']) {
    const code=ts.transpileModule(readFileSync(new URL('../../src/discovery/'+fileName,import.meta.url),'utf8'),{
      fileName,compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
    }).outputText
    const out={}
    new Function('exports','require',code)(out,(id:string)=>modules[id]??{})
    modules['./'+fileName]=out
  }
  const {AreaEditor}=modules['./area.tsx'] as typeof import('../../src/discovery/area.tsx')
  let current=filters.defaults, fontScale=1
  const show=()=>root.render(h(AreaEditor,{filters:current,typing:value=>{typing=value},
    update:next=>{current=next;show()},remotePoint:()=>{locations++}}))
  try {
    await act(async()=>show())
    assert.ok(get('filter-place') && get('filter-near') && !get('filter-radius-10'))
    assert.equal(get('filter-place')?.placeholder,'Grad ili opština')
    fontScale=1.6
    await act(async()=>show())
    assert.equal(get('filter-place')?.placeholder,'Mesto')
    assert.equal(get('filter-place')?.label,'Grad ili opština')
    await type('filter-place','Kragujevac')
    const city=places.searchPlaces('Kragujevac')[0]
    assert.ok(typing && !get('filter-near'))
    await press('choose-'+city.id)
    assert.equal(filters.searchBody(current).placeId,city.id)
    assert.ok(!typing && !get('filter-radius-10') && !get('filter-place-options'))
    assert.equal(get('filter-surroundings')?.label,'Rad ili polazak u krugu')
    assert.ok(explains('Za prevoz se računaju sva mesta na ruti.'))
    await act(async()=>get('filter-surroundings')!.onChange!(true))
    assert.ok(explains('Za prevoz se računa samo mesto polaska.') && !explains('Za prevoz se računaju sva mesta na ruti.'))
    assert.equal(filters.searchBody(current).placeId,undefined)
    await act(async()=>get('filter-surroundings')!.onChange!(false))
    assert.equal(filters.searchBody(current).placeId,city.id)
    assert.ok(explains('Za prevoz se računaju sva mesta na ruti.') && !explains('Za prevoz se računa samo mesto polaska.'))
    await act(async()=>get('filter-surroundings')!.onChange!(true))
    assert.equal(reads,0)
    assert.ok(get('filter-radius-10')?.selected && !get('filter-radius'))
    assert.equal([...mounted].filter(p=>p.label==='10 km' || p.value==='10').length,1)
    assert.deepEqual(filters.searchBody(current).center,{latitude:city.latitude,longitude:city.longitude})
    await press('filter-radius-custom')
    for (const value of ['2','25','250','501','','500']) {
      await type('filter-radius',value)
      assert.equal(get('filter-radius')?.value,value)
      assert.equal(!!get('filter-radius')?.error,!value || value==='501')
    }
    await press('filter-radius-50')
    assert.equal(filters.searchBody(current).radiusKm,50)
    await press('filter-change-place')
    await press('filter-near')
    await act(async()=>release({status:'denied'}))
    assert.ok(get('filter-place') && [...mounted].some(p=>p.text?.includes('Dozvola')))
    await press('filter-near')
    await press('filter-change-place')
    await act(async()=>release({status:'ok',point}))
    assert.equal(locations,0)
    assert.ok(get('filter-radius-50')?.selected)
    await press('filter-change-place')
    await press('filter-near')
    await act(async()=>release({status:'ok',point}))
    assert.equal(locations,1)
    assert.equal(filters.searchBody(current).radiusKm,10)
    assert.deepEqual(filters.searchBody(current).center,filters.roundedCenter(point))
    assert.equal(filters.savedFilters(current).area,undefined)
    assert.ok(explains('Za prevoz se računa samo mesto polaska.'))
    assert.ok(!get('filter-place-options') && get('filter-all-places')?.label==='Uklonite mesto')
    await press('filter-all-places')
    assert.equal(current.area,undefined)
    assert.ok(get('filter-place') && !get('filter-radius-custom'))
    assert.ok(!explains('Za prevoz se računa samo mesto polaska.'))
    const bounds={west:19,south:44,east:21,north:46}
    current=filters.chooseArea(current,{kind:'bounds',bounds})
    await act(async()=>show())
    assert.ok(explains('Za prevoz se računa samo mesto polaska.') && !get('filter-surroundings'))
    assert.deepEqual(filters.searchBody(current).bounds,bounds)
  } finally {await act(async()=>root.unmount())}
})
