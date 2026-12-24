import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as region from '../../src/region/index.ts'

const require=createRequire(import.meta.url)
const code=ts.transpileModule(readFileSync(new URL('../../src/i18n/index.tsx',import.meta.url),'utf8'),{
  fileName:'index.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
}).outputText
type LocaleModule=typeof import('../../src/i18n/index.tsx')

// Keep the real locale provider and catalog. Only native reads and writes are simulated.
function boot(languageTag='sr-Latn-RS',unavailable=false) {
  const reads:PromiseWithResolvers<string|null>[]=[]
  const writes:string[]=[]
  let catalogs=0
  const storage={
    getItem(key:string){
      assert.equal(key,'uskoci-language')
      if(unavailable)throw Error('native read failed')
      const call=Promise.withResolvers<string|null>()
      reads.push(call)
      return call.promise
    },
    async setItem(key:string,value:string){
      assert.equal(key,'uskoci-language')
      writes.push(value)
    },
  }
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'@/region':region,
    'expo-localization':{getLocales:()=>[{languageTag}]},
    '@react-native-async-storage/async-storage':{__esModule:true,default:storage},
  }
  const locale={} as LocaleModule
  new Function('exports','require',code)(locale,(key:string)=>{
    if(key==='./catalog') { catalogs++;return require('../../src/i18n/catalog.ts') }
    assert.ok(key in modules,key)
    return modules[key]
  })
  return {locale,reads,writes,loads:()=>catalogs}
}

test('the first native read starts before the root, sharing one request and preserving the entire timeout',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const {locale,reads}=boot()
  assert.equal(reads.length,1)
  t.mock.timers.tick(3_000)
  const first=locale.initialLanguage(),second=locale.initialLanguage()
  assert.equal(reads.length,1)
  t.mock.timers.tick(1_499)
  reads[0].resolve('sr-Cyrl')
  assert.deepEqual(await Promise.all([first,second]),['sr-Cyrl','sr-Cyrl'])
})

test('Latin stays independent of the catalog and a script change uses all translations synchronously',async()=>{
  const {locale,reads,loads}=boot('sr-Cyrl-RS')
  reads[0].resolve('sr-Latn')
  const selected=await locale.initialLanguage()
  const key='Prijavite se putem naloga {provider}',data={provider:'Google'}
  assert.equal(locale.translate(selected,key,data),'Prijavite se putem naloga Google')
  assert.equal(loads(),0)
  assert.equal(locale.translate('sr-Cyrl',key,data),'Пријавите се путем налога Google')
  assert.equal(locale.translate('en',key,data),'Sign in with Google')
  assert.equal(locale.translate('sr-Latn',key,data),'Prijavite se putem naloga Google')
  assert.equal(locale.translate('sr-Cyrl','{missing} {n}',{n:4}),'{missing} 4')
  assert.equal(loads(),1)
})

test('a timed out read cannot overwrite a newer preference on remount',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const {locale,reads}=boot('sr-Cyrl-RS')
  const first=locale.initialLanguage()
  t.mock.timers.tick(900)
  const concurrent=locale.initialLanguage()
  t.mock.timers.tick(600)
  assert.equal(await first,'sr-Cyrl')
  const retry=locale.initialLanguage()
  assert.equal(reads.length,2)
  reads[0].resolve('en')
  reads[1].resolve('sr-Latn')
  assert.equal(await concurrent,'sr-Cyrl')
  assert.equal(await retry,'sr-Latn')
})

test('storage failure, missing and invalid choices use the device language and permit another read',async()=>{
  const {locale,reads}=boot('sr-Cyrl-RS')
  reads[0].reject(Error('read failed'))
  assert.equal(await locale.initialLanguage(),'sr-Cyrl')
  for(const value of [null,'unknown','en']) {
    const next=locale.initialLanguage()
    reads.at(-1)!.resolve(value)
    assert.equal(await next,value==='en'?'en':'sr-Cyrl')
  }
  assert.equal(await boot('sr-Latn-RS',true).locale.initialLanguage(),'sr-Latn')
})

test('a newer language chosen before or during startup wins over the previous stored value',async()=>{
  const {createRoot}=require('react-dom/client')
  const noop=()=>null
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  try{
    for(const before of [true,false]){
      const {locale,reads,writes}=boot()
      let value!:ReturnType<LocaleModule['useLocale']>
      function Probe(){value=locale.useLocale();return null}
      const waiting=before?undefined:locale.initialLanguage()
      await act(async()=>root.render(h(locale.LocaleProvider,{initial:'sr-Latn',children:h(Probe)})))
      await act(async()=>{value.setLanguage('en');value.setLanguage('sr-Cyrl')})
      assert.equal(value.t('Prijavi se'),'Пријави се')
      assert.deepEqual(writes,['en','sr-Cyrl'])
      const first=waiting??locale.initialLanguage()
      reads[0].resolve('sr-Latn')
      assert.equal(await first,'sr-Cyrl')
      await act(async()=>root.render(null))
      const reload=locale.initialLanguage()
      reads[1].resolve('hr')
      assert.equal(await reload,'hr')
    }
  } finally {
    await act(async()=>root.unmount())
    for(const name of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,name)
  }
})
