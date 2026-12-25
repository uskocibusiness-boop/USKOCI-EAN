import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React from 'react'
import ts from 'typescript'
import {menu} from '../../src/i18n/strings/menu.ts'
import {jobs} from '../../src/i18n/strings/jobs.ts'

const require=createRequire(import.meta.url)
const source=readFileSync(new URL('../../src/jobs/sections.tsx',import.meta.url),'utf8')
const code=ts.transpileModule(source,{fileName:'sections.tsx',compilerOptions:{
  module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022}}).outputText

type Node=React.ReactElement<{
  children?:React.ReactNode; accessibilityRole?:string; accessibilityLabel?:string; accessibilityState?:{selected:boolean}
  style?:unknown; size?:number; name?:string; minimumFontScale?:number; maxFontSizeMultiplier?:number; onPress?:()=>void
}>
const children=(n:Node)=>React.Children.toArray(n.props.children).filter(React.isValidElement) as Node[]
const style=(n:Node)=>Object.assign({},...[n.props.style].flat().filter(Boolean))
const strings={...menu,...jobs}
type Locale='sr-Latn'|keyof typeof menu.Dogovori

function header(width:number,fontScale:number,locale:Locale,badge:number,owner=true) {
  const t=(key:keyof typeof strings)=>locale==='sr-Latn'?key:strings[key]?.[locale]??key
  const mocks:Record<string,unknown>={
    'react/jsx-runtime':require('react/jsx-runtime'),'react-native':{View:'view',useWindowDimensions:()=>({width,fontScale}),
      StyleSheet:{create:(s:object)=>s}},'@/ui/theme':{color:{}},'@/ui/icons':{},'@/ui/art':{Art:'art'},
    '@/ui/controls':{T:'text',Touch:'touch',IconButton:'button'},'@/account/shared':{},'@/i18n':{useT:()=>t},
  }
  const api={} as typeof import('../../src/jobs/sections.tsx')
  new Function('exports','require',code)(api,(id:string)=>mocks[id])
  const selected:string[]=[]
  const tree=api.Sections({current:owner?'agreements':'overview',sections:owner?api.ownerTabs:api.workerTabs,
    select:key=>selected.push(key),counts:owner?{agreements:badge,applications:badge,messages:badge}:{},options:()=>{}})
  const rows=children(tree)
  const list=children(rows.at(-1)!).find(n=>n.props.accessibilityRole==='tablist')!
  return {tabs:children(list),wide:rows.length>1,nav:rows.length>1 ? children(rows[0]!) : [],selected,t}
}

test('task handshake is taller without moving the neighboring labels or hiding a sleeve behind the count',()=>{
  for (const count of [0,1,45,128]) {
    const {tabs,selected}=header(360,1,'sr-Latn',count)
    const frames=tabs.map(tab=>children(tab)[0]!)
    const art=frames.map(frame=>children(frame)[0]!)
    assert.deepEqual(art.map(n=>n.props.name),['overview','agreements','applications','chat'])
    assert.deepEqual(art.map(n=>n.props.size),[27,38,33,28])
    const frame=frames[1]!,tab=tabs[1]!
    for (const item of frames) assert.equal(style(item).height,28)
    assert.equal(style(frame).flexDirection,'row')
    assert.equal(style(frame).alignItems,'center')
    assert.equal(tab.props.accessibilityRole,'tab')
    assert.equal(tab.props.accessibilityState?.selected,true)
    assert.equal(tab.props.accessibilityLabel,count?'Dogovori '+count:'Dogovori')
    tab.props.onPress!()
    assert.deepEqual(selected,['agreements'])
    const counter=children(frame)[1]
    if (count) {
      assert.ok(counter)
      assert.notEqual(style(counter).position,'absolute')
      assert.equal(children(counter)[0]!.props.children,count>99?'99+':count)
    } else assert.ok(!counter)
  }
  const {tabs}=header(360,1,'sr-Latn',5,false)
  assert.deepEqual(tabs.map(n=>n.props.accessibilityLabel),['Pregled','Poruke'])
})

test('back and menu stay above the icons without repeating a generic title even in wide portrait and landscape',()=>{
  for(const width of [320,368,393,411,600,840])for(const fontScale of [1,1.6,2]) {
    const {nav,tabs}=header(width,fontScale,'sr-Latn',0)
    assert.deepEqual(nav.map(item=>item.props.accessibilityRole ?? item.type),['button','button'])
    assert.ok(!nav.some(n=>n.props.children==='Zadatak'))
    assert.equal(tabs.length,4)
    assert.equal(header(width,fontScale,'sr-Latn',0,false).wide,false)
  }
})

test('localized owner tabs leave room for the full name, touch target, handshake and a 99+ count',()=>{
  // Rounded Uskoci Sans Bold advances in em, before the negative tracking.
  const widest={'sr-Latn':4.82,'sr-Cyrl':5.41,bs:4.82,hr:4.82,sl:5.1,mk:5.41,sq:6.96,en:6.60}
  for (const locale of Object.keys(widest) as Locale[]) for (const width of [240,280,320,360,368,390,412,440,600])
    for(const fontScale of [.85,1,1.15,1.6,2]) {
      const {tabs,wide,t}=header(width,fontScale,locale,121)
      const room=(width-8-(wide?0:2*46))/4
      for(const tab of tabs.slice(1)){
        const frame=children(tab)[0]!
        const [icon,count]=children(frame)
        const badge=children(count!)[0]!
        const countWidth=Math.ceil(1.72*style(badge).fontSize*badge.props.maxFontSizeMultiplier!)+2*style(count!).paddingHorizontal
        assert.ok(room>=48 && style(tab).minHeight>=48)
        assert.notEqual(style(count!).position,'absolute')
        assert.ok(icon!.props.size!+style(frame).gap+countWidth<=room)
      }
      const label=children(tabs[1]!)[1]!
      assert.equal(label.props.children,t('Dogovori'))
      const smallest=style(label).fontSize*Math.min(fontScale,label.props.maxFontSizeMultiplier!)*label.props.minimumFontScale!
      assert.ok(smallest*widest[locale]<=room,locale+' '+width+' '+fontScale)
    }
})
