import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as model from '../../src/questions/model.ts'
import {reportTarget} from '../../src/support/model.ts'
import type {Job} from '../../src/jobs/models.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
const id=(n:number)=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0')

test('public questions hide the author from everyone and keep reports bound to the question',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const actions=new Map<string,()=>void>()
  const button=({label,onPress}:{label:string;onPress:()=>void})=>{actions.set(label,onPress);return null}
  const labels:string[]=[], routes:string[]=[], portraits:unknown[]=[], edited:unknown[]=[]
  let items:unknown[]=[]
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:({children}:React.PropsWithChildren)=>children,StyleSheet:{create:Object}},
    'expo-router':{router:{push:(path:string)=>routes.push(path)},useIsFocused:()=>true},
    '@/ui/icons':{FlagIcon:noop},'@/ui/theme':{color:{}},'@/ui/page':{Rule:noop},
    '@/account/shared':{Portrait:(props:unknown)=>{portraits.push(props);return null}},
    '@/data/requests':{useRead:(_op:string,_body:unknown,enabled:boolean)=>{assert.equal(enabled,false);return {}}},
    '@/data/pages':{usePages:()=>({items})},'@/data/rpc':{Failure:class extends Error{}},
    '@/i18n':{useLocale:()=>({t:String,language:'sr-Latn'})},'@/jobs/problem':{issue:noop},
    '@/region':{formatDateTime:()=> '12:15'},'@/ui/loading':{ListLoading:noop},
    '@/ui/controls':{T:({children}:React.PropsWithChildren)=>{labels.push(String(children));return null},
      IconButton:button,LinkButton:button,Notice:noop},
    './editor':{QuestionEditor:({question}:{question:unknown})=>{edited.push(question);return null}},'./model':model,
  }
  const code=ts.transpileModule(readFileSync(new URL('../../src/questions/index.tsx',import.meta.url),'utf8'),{
    fileName:'index.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  const out={} as {PublicQuestions:React.ComponentType<{job:Job}>}
  new Function('exports','require',code)(out,(name:string)=>modules[name])
  const legacy={authorId:id(4),author:{id:id(4),name:'Hidden',avatarId:id(5)}}
  const at='2026-12-20T11:56:03Z'
  try {
    for(const extra of [legacy,{author:{name:'Pitanje',avatarId:null}},{}]) {
      for(const role of ['owner','reader','self']) for(const embedded of [true,false]) {
        const owner=role==='owner',mine=role==='self'
        const question={...extra,id:id(3),taskId:id(1),text:'Ima li lifta?',at,mine,canAnswer:owner,
          answer:owner ? null : 'Ima.',answeredAt:owner ? null : at}
        const job={id:id(1),mine:owner,version:1,state:'OPEN',free:1,closesAt:null,zone:'Europe/Belgrade',
          owner:{name:'Owner'},questions:embedded ? [question] : undefined} as unknown as Job
        items=embedded ? [] : [question]
        labels.length=routes.length=portraits.length=edited.length=0
        actions.clear()
        await act(async()=>{root.render(h(out.PublicQuestions,{job,key:role+String(embedded)}))})
        assert.deepEqual(portraits,[])
        assert.ok(!labels.includes('Hidden'))
        assert.ok(labels.includes(mine?'Vaše pitanje':'Javno pitanje'))
        assert.ok(labels.includes(question.text))
        assert.equal(actions.has('Prijavite pitanje'),!mine)
        if(!mine) {
          actions.get('Prijavite pitanje')!()
          assert.equal(routes.pop(),'/podrska?questionId='+question.id)
        }
        assert.equal(actions.has('Odgovorite'),owner)
        if(owner) {
          await act(async()=>{actions.get('Odgovorite')!()})
          assert.deepEqual(edited,[model.questionRows(job.id,[question],[])[0]])
          assert.doesNotMatch(JSON.stringify(edited),/author|Hidden|avatarId/)
        } else {
          assert.ok(labels.includes('Autor zadatka'))
          actions.get('Prijavite odgovor')!()
          assert.equal(routes.pop(),'/podrska?answerId='+question.id)
        }
      }
    }
    assert.deepEqual(reportTarget({questionId:id(3)}),{kind:'QUESTION',fields:{questionId:id(3)},topic:'REPORT'})
    assert.equal(reportTarget({questionId:id(3),authorId:id(4)}),null)
  } finally {
    await act(async()=>{root.unmount()})
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,key)
  }
})
