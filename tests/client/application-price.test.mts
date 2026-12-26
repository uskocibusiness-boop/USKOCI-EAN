import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import { amountText, applicationBadge, applicationPrice } from '../../src/jobs/format.ts'
import * as theme from '../../src/ui/theme.ts'
import * as capacity from '../../src/account/capacity.ts'
import type { Price } from '../../src/jobs/models.ts'

test('a hidden task keeps the selected amount, not the range offered before selection',()=>{
  const source=readFileSync(new URL('../../src/jobs/application-card.tsx',import.meta.url),'utf8')
  const js=ts.transpileModule(source,{fileName:'application-card.tsx',compilerOptions:{
    module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX,
  }}).outputText
  const amounts:string[]=[]
  const limits:unknown[]=[]
  const jsx=(kind:unknown,props:{price:Price;minimum?:number})=>{
    if (kind==='PriceLine') amounts.push(amountText(props.price,'sr-Latn',text=>text,props.minimum))
  }
  const modules:Record<string,unknown>={
    'react/jsx-runtime':{jsx,jsxs:jsx},react:{memo:(render:unknown)=>render},
    'react-native':{useWindowDimensions:()=>({fontScale:1})},
    '@/i18n':{useLocale:()=>({language:'sr-Latn',t:(text:string)=>text})},
    './use-deadline':{useDeadline:(until:unknown)=>{limits.push(until);return false}},
    '@/ui/home-layout':{cardTitleLayout:()=>({})},'./card':{PriceLine:'PriceLine'},
    '@/ui/theme':theme,'@/account/service-capacity':capacity,'./format':{applicationBadge,applicationPrice,submittedLabel:()=>''},
  }
  const output={} as {ApplicationCard:(props:unknown)=>void}
  Function('exports','require',js)(output,(name:string)=>modules[name]??{})
  // 1,000.00 RSD split over three places. Only the first gets the extra para.
  const item={id:'a',mine:true,task:null,blocked:true,currency:'RSD',basis:'TOTAL',amount:33334,minimum:33333}
  output.ApplicationCard({item:{...item,state:'SELECTED',agreementId:'g',selectionAmount:33334}})
  output.ApplicationCard({item:{...item,state:'EXPIRED',agreementId:null,selectionAmount:null}})
  assert.deepEqual(amounts,['333,34 RSD','333,33 – 333,34 RSD'])
  assert.deepEqual(limits,[null,null])

  // Only a pending, available application needs a wake-up. The hidden
  // task above and final decisions remain independent of the closing time.
  const closesAt='2030-01-02T11:00:00Z'
  const pending={...item,state:'PENDING',blocked:false,task:{closesAt,people:1},selectionStatus:'ELIGIBLE'}
  for(const change of [{},{blocked:true},{selectionStatus:'CLOSED'},{state:'WITHDRAWN'},{state:'SELECTED'}]){
    output.ApplicationCard({item:{...pending,...change}})
  }
  assert.deepEqual(limits.slice(2),[closesAt,null,null,null,null])
  const same={...pending,agreementId:null,task:null,amount:333334,minimum:333333}
  output.ApplicationCard({item:{...same,selectionAmount:333334}})
  output.ApplicationCard({item:{...same,selectionAmount:333333}})
  output.ApplicationCard({item:{...same,agreementId:'g',state:'SELECTED',selectionAmount:333334}})
  assert.deepEqual(amounts.slice(-3),['3.333,33 – 3.333,34 RSD','3.333,33 RSD','3.333,34 RSD'])
})
