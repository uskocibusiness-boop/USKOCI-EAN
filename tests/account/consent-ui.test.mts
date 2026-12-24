import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as policy from '../../src/auth/document-policy.ts'
import * as preview from '../../src/auth/document-preview.ts'
import * as links from '../../src/auth/document-links.ts'
import * as region from '../../src/region/index.ts'
import { catalog } from '../../src/i18n/catalog.ts'
import type { MarketPolicy } from '../../src/data/models.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const translate=region.createTranslator(catalog)
const noop=()=>null
type Item={
  testID?:string; children?:React.ReactNode; accessibilityRole?:string; accessibilityLabel?:string
  accessibilityState?:{checked:boolean}; accessible?:boolean; disabled?:boolean; checked?:boolean
  selectable?:boolean; numberOfLines?:number; adjustsFontSizeToFit?:boolean; style?:{textDecorationLine?:string;maxWidth?:string}
  onPress?():void; onClose?():void; onChange?(v:boolean):void; onLayout?():void
}

test('both documents open independently of age and acceptance, including a locked or unavailable form',async()=>{
  const env={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  env.defaultView={document:env,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:env.defaultView,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:env,addEventListener:noop,removeEventListener:noop})
  const items=new Map<string,Item>()
  const get=(id:string)=>{const p=items.get(id);assert.ok(p,id);return p}
  const press=async(id:string)=>act(async()=>get(id).onPress!())
  const capture=(p:Item)=>{
    const id=p.testID??(p.accessibilityRole==='alert'?'alert':undefined)
    React.useLayoutEffect(()=>{
      if (!id) return
      assert.ok(!items.has(id),'duplicate control '+id)
      items.set(id,p)
      return ()=>{items.delete(id)}
    })
    return null
  }
  const view=(p:Item)=>h(React.Fragment,null,h(capture,p),p.children)
  const addresses:string[]=[]
  const trial:MarketPolicy={id:'RS',currency:'RSD',zone:'Europe/Belgrade',state:'TRIAL',businessEnabled:false,
    termsVersion:'trial.1',privacyVersion:'trial.1'}
  const live:MarketPolicy={...trial,state:'LIVE',documentLanguages:['sr-Latn'],termsVersion:'1.6',privacyVersion:'1.6'}
  const pair:policy.DocumentPair={...policy.currentRef(live,'sr-Latn')!,notice:'Obaveštenje',terms:'A',privacy:'B',
    termsHash:'1'.repeat(64),privacyHash:'2'.repeat(64)}
  let language:region.Language='sr-Latn',market=trial,locked=false,available=true
  const previewState=()=>available ? {data:{language:preview.previewLanguage(language),notice:'Kratko obaveštenje',
    version:'1.6',pages:{privacy:{title:'Politika',paragraphs:['Privatnost']},terms:{title:'Uslovi',paragraphs:['Uslovi']}}}} : {isError:true}
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:view,Text:capture,useWindowDimensions:()=>({width:320,height:568,fontScale:1.6}),
      StyleSheet:{create:(v:unknown)=>v},Linking:{openURL:async(url:string)=>{
      addresses.push(url)
      throw new Error('No email app')
    }}},
    '@/ui/controls':{T:capture,Check:capture,Touch:view,Button:noop,Notice:noop,LinkButton:noop},
    '@/ui/theme':{color:{}},'@/ui/icons':{CheckIcon:noop},
    '@/ui/page':{Loading:noop,Sheet:(p:Item & {visible:boolean})=>p.visible?view(p):null},
    '@/region':region,'@/i18n':{useLocale:()=>({language,t:(key:string)=>translate(language,key)})},
    './document-policy':policy,'./document-preview':preview,'./document-links':links,
    './document-service':{useDocuments:()=>({data:pair}),useDocumentPreview:previewState},
  }
  const code=ts.transpileModule(readFileSync(new URL('../../src/auth/consent.tsx',import.meta.url),'utf8'),{
    fileName:'consent.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  const form={} as typeof import('../../src/auth/consent.tsx')
  new Function('exports','require',code)(form,(name:string)=>modules[name])
  let value=form.emptyConsent
  const show=async()=>act(async()=>{
    const stamp=market===trial && available?'a'.repeat(64):undefined
    const docs={docs:{data:pair},preview:previewState(),draft:market===trial?previewState().data:undefined,...policy.consentState(value,market,language,market===live?pair:undefined,stamp)}
    const onChange:React.Dispatch<React.SetStateAction<policy.ConsentValue>>=next=>{value=typeof next==='function'?next(value):next}
    root.render(h(React.Fragment,null,
      h(form.Consent,{value,markets:[market],onChange,locked,documents:docs as ReturnType<typeof import('../../src/auth/document-service.ts').useConsentDocuments>}),
      h(form.PrivacyContact)))
  })
  try {
    for (language of region.languages) {
      value=form.emptyConsent
      await show()
      assert.ok(!items.has('trial-notice'))
      const box=get('confirm-terms')
      assert.equal(box.accessibilityRole,'checkbox')
      const target=Object.assign({width:0,minHeight:0},...[box.style].flat())
      assert.ok(target.width>=48 && target.minHeight>=48,'the checkbox has its own 48 dp touch target')
      assert.equal(box.accessibilityState?.checked,false)
      assert.equal(get('confirm-adult').checked,false)
      if(language==='sr-Latn') assert.equal(box.accessibilityLabel,
        'Prihvatam Uslove korišćenja i potvrđujem da sam pročitao/la Politiku privatnosti.')
      for (const kind of ['terms','privacy']) {
        const link=get('open-'+kind)
        assert.equal(link.accessibilityRole,'link')
        assert.equal(link.accessible,true)
        assert.equal(link.accessibilityLabel,translate(language,kind==='terms'?'Uslovi korišćenja':'Politika privatnosti'))
        assert.equal(link.style?.maxWidth,'100%')
        const span=(React.Children.toArray(link.children)[0] as React.ReactElement<Item>).props
        assert.equal(span.style?.textDecorationLine,'underline')
        assert.ok(box.accessibilityLabel?.includes(String(span.children)))
        await press('open-'+kind)
        assert.equal(items.has('trial-notice'),kind==='privacy')
        if(kind==='privacy')assert.equal(get('trial-notice').children,'Kratko obaveštenje')
        assert.equal(value,form.emptyConsent)
        await act(async()=>get('document-'+kind).onClose!())
        assert.ok(!items.has('document-'+kind))
        assert.ok(!items.has('trial-notice'))
      }
      const email=get('pending-rights-email')
      assert.equal(email.children,links.privacyEmail)
      assert.equal(email.accessibilityRole,'link')
      assert.ok(email.selectable && email.numberOfLines===1 && email.adjustsFontSizeToFit)
      await press('confirm-terms')
      await show()
      assert.ok(value.agreed && !value.adult && value.previewKey===language+':'+'a'.repeat(64))
      assert.equal(policy.acceptance(value,language,trial),undefined)
      await press('open-privacy')
      await act(async()=>get('document-privacy').onClose!())
      assert.ok(value.agreed)
      await press('confirm-terms')
      assert.ok(!value.agreed && !value.previewKey)
    }
    assert.deepEqual(addresses,[])
    await press('pending-rights-email')
    assert.deepEqual(addresses,['mailto:privatnost@uskoci.rs'])
    assert.ok(get('alert') && get('pending-rights-email').selectable)
    locked=true
    await show()
    for (const id of ['confirm-terms','open-terms','open-privacy']) assert.equal(get(id).onPress,undefined)
    locked=false
    available=false
    await show()
    assert.equal(get('confirm-terms').onPress,undefined)
    assert.ok(get('open-terms').onPress && get('open-privacy').onPress)
    language='sr-Latn'
    market=live
    await show()
    assert.equal(get('confirm-terms').onPress,undefined)
    get('privacy-notice').onLayout!()
    await show()
    assert.equal(value.proof?.privacySeen,true)
    assert.ok(!value.agreed && get('confirm-terms').accessibilityLabel?.includes('1.6'))
    await press('confirm-terms')
    await show()
    get('confirm-adult').onChange!(true)
    assert.deepEqual(policy.acceptance(value,language,live),{name:'',adult:true,agreed:true,privacySeen:true,
      ...policy.currentRef(live,language),termsHash:pair.termsHash,privacyHash:pair.privacyHash})
  } finally {
    await act(async()=>root.unmount())
    for(const key of ['window','IS_REACT_ACT_ENVIRONMENT'])Reflect.deleteProperty(globalThis,key)
  }
})
