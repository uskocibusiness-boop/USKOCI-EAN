import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React, {act, createElement as h} from 'react'
import ts from 'typescript'
import * as filters from '../../src/discovery/filters.ts'
import {applyInFrame, areaQueue, inFrame} from '../../src/discovery/focus.ts'
import * as dates from '../../src/discovery/dates.ts'
import * as navigation from '../../src/discovery/navigation.ts'
import * as region from '../../src/region/index.ts'
import * as theme from '../../src/ui/theme.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
type Control={testID?:string;placeholder?:string;style?:unknown; children?:React.ReactNode; footer?:React.ReactNode; label?:string; selected?:boolean
  accessibilityLabel?:string; accessibilityState?:{expanded?:boolean;selected?:boolean}; accessibilityRole?:string
  keyboard?:boolean; returnKeyType?:string; keyboardType?:string; disabled?:boolean
  onPress?():void; onClose?():void; onChangeText?(text:string):void}

test('filter rows expose the selection once, retain a spoken summary and submit the same price filters',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const controls=new Set<Control>()
  function widget(p:Control) {
    React.useLayoutEffect(()=>{controls.add(p);return()=>{controls.delete(p)}})
    return h(React.Fragment,null,...React.Children.toArray([p.children,p.footer]).filter(React.isValidElement))
  }
  const get=(name:string)=>[...controls].find(p=>p.testID===name || p.label===name)
  const visible=(label:string)=>[...controls].filter(p=>p.children===label || p.label===label).length
  const press=(name:string)=>act(async()=>{
    const item=get(name)
    assert.ok(item?.onPress && !item.disabled,name)
    item.onPress()
  })
  const marketList=[{currency:'RSD'}]
  const saved:filters.Filters[]=[]
  let size={width:320,fontScale:1.6}, submitted:filters.Filters|undefined
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:widget,ScrollView:widget,Keyboard:{dismiss:noop},StyleSheet:{create:(o:unknown)=>o},useWindowDimensions:()=>size},
    'react-native-reanimated':{__esModule:true,default:{View:widget},useAnimatedStyle:noop,useReducedMotion:()=>true,
      useSharedValue:()=>({set:noop}),useAnimatedReaction:noop},
    '@/ui/controls':{T:widget,Touch:widget,Field:widget,Button:widget,LinkButton:widget,IconButton:widget,Chip:widget,Notice:widget},
    '@/ui/page':{Sheet:widget,Rule:noop},'@/ui/art':{Art:noop},'@/ui/loading':{Reveal:widget},'@/ui/theme':theme,
    '@/ui/icons':new Proxy({},{get:()=>noop}),'@/region':region,
    '@/auth/account':{useAccount:()=>({account:{profile:{market:'RS'},markets:marketList}})},
    '@/i18n':{useLocale:()=>({language:'sr-Latn',t:String}),useT:()=>String},
    './queries.ts':{useSavedSearches:()=>({saved})},'./area.tsx':{areaLabel:(a?:unknown)=>a?'Moja lokacija · 10 km':undefined,AreaEditor:noop},
    './filters.ts':filters,'./dates.ts':dates,'./navigation.ts':navigation,
  }
  function load(name:string) {
    const fileName=name+'.tsx'
    const code=ts.transpileModule(readFileSync(new URL('../../src/discovery/'+fileName,import.meta.url),'utf8'),{
      fileName,compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
    }).outputText
    const out:Record<string,React.ComponentType<Record<string,unknown>>>={}
    new Function('exports','require',code)(out,(key:string)=>modules[key]??{})
    modules['./'+fileName]=out
    return out
  }
  modules['./theme']=theme
  modules['./controls']=modules['@/ui/controls']
  modules['@/ui/day-number']=load('../ui/day-number')
  for(const name of ['calendar','price','toolbar','sorting'])load(name)
  const Editor=load('editor').FilterEditor!
  const queue=areaQueue()
  const render=(initial:filters.Filters,key:string)=>{
    const close=()=>{submitted=inFrame(initial,queue.take())}
    return act(async()=>root.render(h(Editor,{key,initial,visible:true,close,refresh:close,
      apply:(next:filters.Filters,picked:boolean)=>{submitted=applyInFrame(initial,next,queue.take(),picked)}})))
  }
  try {
    await render(filters.clearedFilters,'basic')
    assert.ok(get('task-filters')?.keyboard)
    assert.equal(get('filter-query')?.placeholder,'Pretraga')
    assert.equal(get('filter-query')?.label,'Šta tražite?')
    for(const [id,summary] of [['mode','Na lokaciji i na daljinu'],['day','Bilo kada'],['order','Najnoviji'],['price','Sve cene i ponude']] as const) {
      const key='filter-'+id
      assert.equal(visible(summary),1)
      const spoken=get(key)?.accessibilityLabel
      assert.ok(spoken?.includes(summary))
      await press(key)
      assert.equal(get(key)?.accessibilityState?.expanded,true)
      assert.equal(get(key)?.accessibilityLabel,spoken)
      assert.equal(visible(summary),id==='mode'?0:1)
      if(id==='mode') for(const option of ['mode-site','mode-remote'])assert.ok(get(option)?.accessibilityState?.selected)
    }
    assert.equal(visible('Način obračuna'),0)
    await press('Sa iznosom')
    assert.equal(visible('Sa iznosom'),1)
    assert.equal(visible('Valuta'),0)
    assert.ok([...controls].some(c=>c.accessibilityRole==='header' && c.children==='Način obračuna'))
    assert.ok(get('Sve vrste cena')?.selected)
    await press('Po osobi')
    assert.ok(get('Po osobi')?.selected)
    const amount=get('filter-min-amount')!
    assert.equal(amount.placeholder,undefined)
    assert.equal(amount.accessibilityLabel,'Najmanji iznos, RSD')
    assert.deepEqual([amount.keyboardType,amount.returnKeyType],['decimal-pad','done'])
    await act(async()=>amount.onChangeText!('0'))
    assert.ok(get('filters-apply')?.disabled)
    await act(async()=>get('filter-min-amount')!.onChangeText!('1250'))
    await press('filter-price')
    assert.ok([...controls].some(c=>String(c.children).startsWith('Po osobi · ')))
    await press('filters-apply')
    assert.equal(submitted?.basis,'PER_PERSON')
    assert.deepEqual(submitted?.minimum,{currency:'RSD',minAmount:125000})
    marketList.push({currency:'EUR'})
    size={width:411,fontScale:1}
    await render({...filters.defaults,withPrice:true},'currencies')
    assert.equal(get('filter-query')?.placeholder,'Naziv ili opis zadatka')
    await press('filter-price')
    assert.equal(visible('Valuta'),1)
    assert.equal(get('filter-min-amount')?.placeholder,'Bez ograničenja')
    await press('EUR')
    assert.equal(get('filter-min-amount')?.accessibilityLabel,'Najmanji iznos, EUR')
    await press('Samo ponude')
    assert.equal(visible('Način obračuna'),0)
    assert.equal(get('filter-min-amount'),undefined)
    await render({...filters.defaults, dates:dates.span('2036-01-10')},'dates')
    await press('filter-day')
    assert.equal(get('calendar-2036-01-10')?.accessibilityState?.selected,true)
    const discs=()=>[...controls].filter(c=>Array.isArray(c.style) && c.style[0]?.aspectRatio===1)
    assert.equal(discs().length,31)
    assert.equal(discs().filter(c=>Array.isArray(c.style)&&c.style[2]?.backgroundColor===theme.color.green).length,1)
    await press('calendar-2036-01-31')
    await press('Sledeći mesec')
    await press('calendar-2036-02-02')
    assert.equal(get('calendar-2036-02-01')?.accessibilityState?.selected,true)
    assert.equal(get('calendar-2036-02-02')?.accessibilityState?.selected,true)
    assert.equal(get('calendar-2036-02-03')?.accessibilityState?.selected,false)
    await press('filters-apply')
    assert.deepEqual(submitted?.dates,dates.span('2036-01-31','2036-02-02'))
    await render({...filters.defaults,area:{kind:'near',center:{latitude:45,longitude:20},radiusKm:10}},'near')
    assert.equal(visible('Moja lokacija · 10 km'),1)
    await press('filter-area')
    assert.equal(visible('Moja lokacija · 10 km'),0)
    assert.ok(get('filter-area')?.accessibilityLabel?.includes('10 km'))
    await press('filter-saved')
    assert.ok([...controls].some(c=>String(c.children).includes('bez položaja telefona')))
    assert.ok(get('filter-save'))
    saved.push(filters.defaults)
    await render(filters.defaults,'already-saved')
    await press('filter-saved')
    assert.equal(visible('Pretraga je sačuvana'),1)
    assert.equal(get('filter-save'),undefined)
    assert.ok(get('Uklonite sačuvanu pretragu'))

    // A pan can settle after the filter editor has opened, even on the first visit.
    const bounds={west:19,south:44,east:21,north:46}
    await render(filters.defaults,'late-reset')
    queue.settle(bounds)
    await press('filters-reset')
    await press('filters-apply')
    assert.deepEqual(submitted,filters.clearedFilters)
    await render(filters.clearedFilters,'late-same')
    queue.settle(bounds)
    await act(async()=>get('filter-query')!.onChangeText!('test'))
    await press('filters-reset')
    await press('filters-apply')
    assert.deepEqual(submitted,filters.clearedFilters)
    await render(filters.defaults,'late-dismiss')
    queue.settle(bounds)
    await press('filters-reset')
    await act(async()=>get('task-filters')!.onClose!())
    assert.deepEqual(submitted,inFrame(filters.defaults,bounds))
    await render(filters.defaults,'late-price')
    queue.settle(bounds)
    await press('filter-price')
    await press('Sa iznosom')
    await press('filters-apply')
    assert.deepEqual(submitted?.area,{kind:'bounds',bounds})

    // The low layout puts modes and chips in a single horizontal strip.
    // All actions, including the separate filter button, remain available.
    const Toolbar=(modules['./toolbar.tsx'] as {Toolbar: React.ComponentType<Record<string,unknown>>}).Toolbar
    let opened=0
    const current={...filters.defaults,query:'probni upit'}
    for(const width of [640,280,960,390]) {
      size={width,fontScale:2}
      await act(async()=>root.render(h(Toolbar,{width,compact:width<=640 && width!==390,
        constrained:width===280,filters:current,search:()=>{opened++},apply:(next:filters.Filters)=>{submitted=next}})))
      for(const id of ['open-filters','mode-site','mode-remote','chip-for-me','chip-all','chip-today','chip-weekend','chip-query','chip-priced']) {
        assert.equal([...controls].filter(item=>item.testID===id).length,1,id)
      }
      await press('chip-query')
      assert.deepEqual(submitted,{...current,query:''})
      await press('mode-remote')
      assert.deepEqual(submitted,filters.chooseMode(current,'ALL'))
      await press('chip-for-me')
      assert.deepEqual(submitted,filters.chooseAudience(current,true))
      await press('open-filters')
    }
    assert.equal(opened,4)
  } finally {await act(async()=>root.unmount())}
})
