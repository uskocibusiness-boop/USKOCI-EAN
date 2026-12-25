import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import * as query from '@tanstack/react-query'
import ts from 'typescript'
import * as routes from '../../src/alerts/routes.ts'
import * as model from '../../src/questions/model.ts'

const require = createRequire(import.meta.url)
const {createRoot} = require('react-dom/client')
const noop=()=>null
const id=(n:number)=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0')
const jobId=id(100)
const rows=Array.from({length:54},(_,i)=>({
  id:id(i),taskId:jobId,text:'Pitanje '+i,mine:false,canAnswer:true,
  at:'2026-12-25T08:00:00.'+String(999999-i)+'+00:00',
  answer:null,answeredAt:null,author:{name:'Private'},authorId:id(555),
}))
type Props={children?:React.ReactNode;testID?:string;onPress?:()=>void;onLayout?:()=>void;
  ref?:React.Ref<unknown>;label?:string;text?:string}

test('the task opened from a question alert finds a visible row once, even past the embedded page', async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const cache=new query.QueryClient({defaultOptions:{queries:{retry:false,gcTime:Infinity}}})
  const content={}, scroll:number[]=[], events:Props[]=[], cursors:unknown[]=[]
  const labels=()=>events.map(p=>p.text??p.label??p.children).filter(s=>typeof s==='string')
  const lookup=(key:string)=>events.find(p=>p.testID===key || p.label===key)
  const linked=()=>{
    const mark=lookup('linked-question')
    assert.ok(mark?.onLayout)
    const posts=React.Children.toArray(mark.children).filter(React.isValidElement<Props>)
    return {texts:posts.map(p=>p.props.text).filter(Boolean),place:mark.onLayout}
  }
  const scrollView={getInnerViewRef:()=>content,scrollTo:({y}:{y:number})=>scroll.push(y)}
  const node={measureLayout:(parent:object,done:(x:number,y:number)=>void)=>{
    assert.equal(parent,content)
    done(0,1460)
  }}
  function View(p:Props) {
    React.useImperativeHandle(p.ref,()=>node)
    React.useLayoutEffect(()=>{
      events.push(p)
      return ()=>{events.splice(events.indexOf(p),1)}
    })
    return React.Children.toArray(p.children).filter(React.isValidElement)
  }
  const Scroll=({ref,children}:Props)=>{
    React.useImperativeHandle(ref,()=>scrollView)
    return h(React.Fragment,null,children)
  }
  let current:unknown=id(3), focused=true, fail=false, mine=true, legacy=false
  let first:model.Question[]=rows.slice(0,4), older:model.Question[]=rows.slice(25)
  const job=()=>({id:jobId,questions:first,title:'Primer',mine,version:1,zone:'Europe/Belgrade',state:'OPEN',free:1})
  let resume!:()=>void
  const pending = new Promise<void>(resolve=>{resume=resolve})
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'@tanstack/react-query':query,
    'react-native':{View,KeyboardAvoidingView:View,ScrollView:Scroll,StyleSheet:{create:Object},useWindowDimensions:()=>({width:400,height:700,fontScale:1})},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({top:0,left:0,bottom:0,right:0})},
    'expo-router':{router:{},useIsFocused:()=>focused,useLocalSearchParams:()=>({id:jobId,tab:'overview',questionId:current})},
    '@/ui/arrival':{Arrival:()=>h(View,{testID:'arrival'})},'@/alerts/routes':routes,'@/auth/account':{useAccount:()=>({account:{userId:id(70)}})},
    './rpc':{Failure:class extends Error{},read:async(op:string,body:{id?:string;taskId:string;before:string;questionId?:string})=>{
      if(op==='tasks.get') {
        assert.deepEqual(body,{id:jobId})
        await pending
        return job()
      }
      assert.equal(op,'questions.list')
      assert.equal(body.taskId,jobId)
      cursors.push(body.questionId??body.before)
      if(fail)throw Error('offline')
      if(body.questionId) return legacy ? first : older.filter(r=>r.id===body.questionId)
      return older.filter(x=>x.at<body.before).slice(0,25)
    }},
    '@/account/shared':{Retry:noop,back:noop},
    '@/alerts/use-activity':{useActivity:()=>({byTask:new Map()})},
    '@/i18n':{useT:()=>String,useLocale:()=>({t:String,language:'sr-Latn'})},'@/i18n/quantities':{timeAgo:noop},
    '@/region':{formatDateTime:noop},'@/jobs/problem':{issue:noop},'@/ui/loading':{Reveal:View,ListLoading:noop},
    './editor':{QuestionEditor:({close}:{close:(success:boolean)=>void})=>h(View,{testID:'test-answer',onPress:()=>close(true)})},
    './controls':{IconButton:View,T:View},'@/ui/controls':{IconButton:View,T:View,LinkButton:View,Notice:View},
    './theme':{color:{}},'@/ui/theme':{color:{}},'./model':model,'./offer':{applyStatus:noop},
    './sections':{ownerTabs:['overview'],Sections:noop},'./use-deadline':{useDeadline:noop},
    './card':{JobFacts:noop,Slots:noop,PersonName:noop},'./stops':{ownerStops:noop},'./description':{Description:noop},
  }
  function load(file:string) {
    const source=readFileSync(new URL('../../src/'+file,import.meta.url),'utf8')
    const code=ts.transpileModule(source,{fileName:file,compilerOptions:{
      module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022}}).outputText
    const out:Record<string,React.ComponentType>={}
    new Function('exports','require',code)(out,(key:string)=>mocks[key]??{})
    return out
  }
  let Route:React.ComponentType
  const render=()=>act(async()=>{root.render(h(query.QueryClientProvider,{client:cache},h(Route)))})
  const wait=async(test:()=>boolean)=>{
    for(let i=0;i<60&&!test();i++)await act(()=>new Promise<void>(resolve=>setTimeout(resolve,5)))
    assert.ok(test())
  }
  try {
    mocks['@/data/rpc']=mocks['./rpc']
    mocks['@/ui/page']=load('ui/page.tsx')
    mocks['@/data/requests']=load('data/requests.ts')
    mocks['@/data/pages']=load('data/pages.ts')
    mocks['@/questions']=load('questions/index.tsx')
    mocks['@/jobs/details']=load('jobs/details.tsx')
    Route=load('app/zadatak/[id].tsx').default
    cache.setQueryData(['tasks.get',{id:jobId}],job())
    await render()
    assert.ok(!labels().includes('Pitanje 3'))
    resume()
    await wait(()=>labels().includes('Pitanje 3'))
    assert.ok(lookup('answer-question-3'))
    assert.ok(!labels().includes('Zadatak'))
    assert.ok(!labels().includes('Private'))
    const mark=linked()
    assert.deepEqual(mark.texts,['Pitanje 3'])
    mark.place()
    mark.place()
    assert.equal(scroll.length,1)
    assert.ok(scroll[0]>=1400 && scroll[0]<=1460)
    assert.deepEqual(cursors,[])
    await act(async()=>lookup('answer-question-3')!.onPress!())
    await act(async()=>lookup('test-answer')!.onPress!())
    const receipt='Odgovor je objavljen.'
    assert.equal(lookup('answer-question-3'),undefined,'a successful reply cannot be sent twice')
    assert.equal(labels().filter(t=>t===receipt).length,1)
    assert.ok(!events.some(p=>p.text===receipt),'the receipt belongs to the answer, not a separate notice')
    // A receipt precedes the refresh. Repeating layout for the receipt alone
    // must not consume the one scroll that reveals the actual answer.
    linked().place()
    assert.equal(scroll.length,1)
    first=first.map(q=>q.id===id(3)?{...q,answer:'Odgovor 3',answeredAt:rows[0].at,canAnswer:false}:q)
    await act(async()=>{cache.setQueryData(['tasks.get',{id:jobId}],job())})
    await wait(()=>labels().includes('Odgovor 3'))
    assert.equal(labels().filter(t=>t===receipt).length,1)
    assert.ok(!events.some(p=>p.text===receipt))
    linked().place()
    linked().place()
    assert.equal(scroll.length,2)
    await act(async()=>lookup('answer-question-1')!.onPress!())
    assert.ok(!labels().includes(receipt) && labels().includes('Autor zadatka'))
    linked().place()
    assert.equal(scroll.length,2,'opening another editor must not return to the earlier answer')
    current=[id(3)]
    await render()
    assert.ok(!lookup('linked-question') && !labels().includes('Pitanje 3'))
    assert.ok(lookup('more-questions'))
    first=rows.slice(0,25)
    mine=false
    current=id(52)
    older[27]={...older[27],mine:true,canAnswer:false,answer:'Odgovor 52',answeredAt:rows[0].at}
    focused=false
    await render()
    assert.deepEqual(cursors,[])
    focused=true
    fail=true
    await render()
    await wait(()=>!!lookup('Pokušajte ponovo'))
    assert.ok(!lookup('linked-question') && !lookup('arrival'))
    fail=false
    await act(async()=>lookup('Pokušajte ponovo')!.onPress!())
    await wait(()=>labels().includes('Odgovor 52'))
    assert.deepEqual(cursors,[id(52),id(52)])
    assert.ok(lookup('Nazad')?.onPress && lookup('detail-more')?.onPress)
    assert.ok(labels().includes('Primer') && !labels().includes('Zadatak'))
    assert.ok(labels().includes('Vaše pitanje') && !lookup('answer-question-0'))
    assert.ok(!labels().includes('Pitanje 22'))
    assert.ok(lookup('arrival'))
    assert.deepEqual(linked().texts,['Pitanje 52','Odgovor 52'])
    linked().place()
    assert.equal(scroll.length,3)
    await act(async()=>lookup('more-questions')!.onPress!())
    assert.ok(labels().includes('Pitanje 6'))
    assert.equal(labels().filter(t=>t==='Pitanje 52').length,1)
    first=[{...rows[0],id:id(54),taskId:id(200)}]
    current=id(54)
    await render()
    await wait(()=>labels().includes('Ovaj sadržaj više nije dostupan.'))
    assert.ok(!lookup('linked-question') && !lookup('arrival') && !labels().includes('Pitanje 0'))
    assert.equal(cursors.length,2)
    // A previously seen older question is no longer in the authorized list.
    first=rows.slice(0,25)
    older=[]
    current=id(52)
    await render()
    assert.ok(!labels().includes('Odgovor 52'))
    await wait(()=>labels().includes('Ovaj sadržaj više nije dostupan.'))
    assert.deepEqual(cursors,[id(52),id(52),id(52)])
    assert.ok(!lookup('linked-question') && !labels().includes('Odgovor 52'))
    legacy=true
    current=id(53)
    await render()
    await wait(()=>labels().includes('Ovaj sadržaj više nije dostupan.'))
    assert.ok(!lookup('linked-question') && !labels().includes('Pitanje 53'))
    assert.deepEqual(cursors,[id(52),id(52),id(52),id(53)])
    // An older request was sent before the author answered. Its late
    // completion must not count as the read opened from this notification.
    legacy=false
    for(const index of [4,51]) {
      current=id(index)
      const old={...rows[index]!,mine:true,canAnswer:false}
      const answered={...old,answer:'Svež odgovor '+index,answeredAt:rows[0]!.at}
      const deep=index>=25
      first=rows.slice(0,25).map(q=>q.id===old.id?old:q)
      const key=deep?['questions.list',{taskId:jobId,questionId:old.id}]:['tasks.get',{id:jobId}]
      const snapshot=deep?[old]:job()
      cache.setQueryData(key,snapshot)
      let finish!:()=>void
      const delayed=new Promise<void>(r=>{finish=r})
      const active=cache.fetchQuery({queryKey:key,queryFn:async()=>{await delayed;return snapshot}})
        .catch(e=>{if (!query.isCancelledError(e)) throw e})
      if (deep) older=[answered]
      else first=first.map(q=>q.id===old.id?answered:q)
      try {
        await render()
        if (deep) await wait(()=>labels().includes('Pitanje 0'))
        await act(async()=>{finish();await active})
        await wait(()=>!!lookup('linked-question'))
        assert.deepEqual(linked().texts,[old.text,answered.answer])
        assert.equal(labels().filter(s=>s===old.text).length,1)
      } finally {finish();await active}
    }
    current=id(29)
    mine=false
    first=rows.slice(0,25)
    older=[]
    const cursor=['questions.list',{taskId:jobId,before:rows[24]!.at},'pages']
    const priorRows=rows.slice(25,50).map(row=>row.id===current ? {...row,answer:'Raniji odgovor',answeredAt:rows[0]!.at,mine:true,canAnswer:false} : row)
    cache.setQueryData(cursor,{pages:[priorRows],pageParams:[{}]})
    legacy=false
    await render()
    await wait(()=>labels().includes('Ovaj sadržaj više nije dostupan.'))
    assert.ok(!labels().includes('Raniji odgovor'))
    fail=true
    for(let n=0;n<5;n++) await act(async()=>lookup('more-questions')!.onPress!())
    await wait(()=>!!lookup('Pokušajte ponovo'))
    assert.ok(!lookup('linked-question'))
    assert.ok(!labels().includes('Raniji odgovor'))
    // The first page from an older server is not an authoritative miss.
    legacy=true
    fail=false
    current=id(30)
    older=rows.slice(25)
    await render()
    await wait(()=>labels().includes('Ovaj sadržaj više nije dostupan.'))
    for(let n=0;n<5;n++) await act(async()=>lookup('more-questions')!.onPress!())
    await wait(()=>!!lookup('linked-question'))
    assert.deepEqual(linked().texts,['Pitanje 30'])
  } finally {
    await act(async()=>{root.unmount()})
    cache.clear()
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT'])Reflect.deleteProperty(globalThis,key)
  }
})
