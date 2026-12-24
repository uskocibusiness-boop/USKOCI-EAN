import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React from 'react'
import ts from 'typescript'
import {catalog} from '../../src/i18n/catalog.ts'
import {pageState,type PageState} from '../../src/messages/refresh.ts'

const require=createRequire(import.meta.url)
const {renderToStaticMarkup}=require('react-dom/server')
const source=readFileSync(new URL('../../src/agreements/list.tsx',import.meta.url),'utf8')
const code=ts.transpileModule(source,{fileName:'list.tsx',compilerOptions:{
  module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX,
}}).outputText
type Props={taskId?:string;role?:'OWNER'|'WORKER';text?:string;active?:boolean}
type List={data:object[];ListEmptyComponent:React.ReactNode;renderItem:(row:{item:object})=>React.ReactNode}

function render(props:Props,state:'empty'|'loading'|'typing'|'failed'|'populated'='empty',language?:'sr-Cyrl'|'en') {
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:({children}:{children:React.ReactNode})=>children,StyleSheet:{create:(s:object)=>s},useWindowDimensions:()=>({width:320}),
      FlatList:({data,ListEmptyComponent,renderItem}:List)=>data.length?renderItem({item:data[0]!}):ListEmptyComponent},
    '@/i18n':{useT:()=>(s:string)=>language?catalog[s]?.[language]:s},
    '@/data/pages':{useTerm:(s:string)=>state==='typing'?'':s.trim(),
      usePages:()=>({items:state==='populated'?[{id:'demo'}]:[],isPending:state==='loading',isError:state==='failed'})},
    '@/messages/use-results':{useResults:(q:PageState,_key:string,n:number,settling:boolean)=>pageState(q,n,settling)},
    '@/ui/loading':{Reveal:({children}:{children:React.ReactNode})=>children,ListLoading:()=>'loading'},
    '@/account/shared':{Retry:()=>'retry'},
    '@/ui/search':{SearchBar:()=>null},
    '@/ui/theme':{color:{}},
    '@/ui/page':{Empty:({title,detail}:{title:string;detail?:string})=>[title,detail].filter(Boolean).join('\n')},
    './card':{AgreementCard:({sameJob}:{sameJob:boolean})=>sameJob?'task row':'overview row'},
  }
  const out={} as {AgreementList:React.ComponentType<Props>}
  new Function('exports','require',code)(out,(key:string)=>mocks[key]??{})
  return renderToStaticMarkup(React.createElement(out.AgreementList,props))
}

test('only the owner confirms the choice in a task application',()=>{
  const task={taskId:'demo'}
  assert.equal(render(task),'Još nema dogovora za ovaj zadatak.\nDogovor nastaje kad u prijavi potvrdite izbor osobe.')
  assert.equal(render(task,'empty','sr-Cyrl'),'Још нема договора за овај задатак.\nДоговор настаје кад у пријави потврдите избор особе.')
  assert.match(render(task,'empty','en'),/when you confirm your choice on the application/)
  assert.equal(render(task,'populated'),'task row')
})

test('empty states distinguish both roles and never explain a new agreement in past or search results',()=>{
  assert.equal(render({text:'  '}),'Nemate aktivnih dogovora.\nDogovor nastaje kad autor zadatka potvrdi izbor osobe koja se prijavila.')
  assert.match(render({role:'WORKER'},'empty','en'),/when the person who posted the task accepts your application/)
  assert.equal(render({active:false}),'Još nema prethodnih dogovora')
  assert.equal(render({},'populated'),'overview row')
  for (const active of [true,false]) {
    assert.equal(render({active,text:'polica'}),'Nema dogovora za ovu pretragu.')
    for (const role of ['OWNER','WORKER'] as const) {
      const detail=role==='OWNER'?'Dogovor nastaje kad u prijavi potvrdite izbor osobe.':
        'Dogovor nastaje kad autor zadatka prihvati vašu prijavu.'
      assert.equal(render({active,role}),'Nema dogovora u ovoj ulozi.'+(active?'\n'+detail:''))
      assert.equal(render({active,role,text:'polica'}),'Nema dogovora za ovu pretragu.')
    }
  }
})

test('a pending search or a failed read never claims the list is empty',()=>{
  assert.equal(render({text:'polica'},'typing'),'loading')
  assert.equal(render({taskId:'demo'},'loading'),'loading')
  assert.equal(render({taskId:'demo'},'failed'),'retry')
})
