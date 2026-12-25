import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import {fixture} from '../interview/session-fixture.mts'
import type {Conversation} from '../../src/interview/local-history.ts'

const require=createRequire(import.meta.url)
const noop=()=>null
type Props={testID?:string;visible?:boolean;children?:React.ReactNode;footer?:React.ReactNode
  accessibilityLabel?:string;onPress?():void|Promise<void>}

test('AI history reopens offline first turns, merges server rows once, and keeps local deletion off the network',async()=>{
  const app=fixture()
  const page=await app.open()
  page.write('Kratka poruka')
  await page.newConversation()
  const [local]=await page.book.localConversations()
  const work=await app.open('WORKER')
  await work.send('Slikam')
  await work.startNew()
  const [waiting]=await work.book.localConversations()
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=require('react-dom/client').createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop})
  const nodes=new Map<string,Props>(), routes:string[]=[]
  function widget(p:Props) {
    React.useLayoutEffect(()=>{
      if (p.testID) nodes.set(p.testID,p)
      return ()=>{if (p.testID) nodes.delete(p.testID)}
    })
    return p.visible===false?null:h(React.Fragment,null,React.Children.toArray(p.children).filter(React.isValidElement),p.footer)
  }
  let userId='user', focused=true
  let items:Conversation[]=[]
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:widget,StyleSheet:{create:(s:unknown)=>s},
      FlatList:({data,renderItem}:{data:Conversation[];renderItem:(p:{item:Conversation})=>React.ReactElement})=>{
        assert.equal(new Set(data.map(item=>item.id)).size,data.length)
        return data.map(item=>h(React.Fragment,{key:item.id},renderItem({item})))
      }},
    'expo-router':{useIsFocused:()=>focused,router:{push:(path:string)=>routes.push(path)}},
    '@tanstack/react-query':{useQueryClient:noop},'@/auth/account':{useAccount:()=>({account:{userId}})},
    '@/data/pages':{usePages:()=>({items,isError:!items.length,error:{code:'NETWORK'}})},
    '@/data/requests':{useCommand:()=>({clear:noop,run:()=>assert.fail('no server deletion')})},
    '@/interview/journal':{interviewJournal:app.entries.scope},'./journal':{interviewJournal:app.entries.scope},
    '@/ui/controls':{IconButton:widget,Button:widget,Notice:noop,T:widget,Touch:widget},'@/ui/art':{Art:noop},
    '@/ui/page':{Screen:widget,Sheet:widget},'@/ui/loading':{Reveal:widget},
    '@/account/shared':{useVisit:()=>()=>()=>true,Retry:noop},
    '@/i18n':{useLocale:()=>({t:String,language:'sr-Latn'})},'@/region':{markets:{RS:{}}},
    '@/i18n/quantities':{timeAgo:()=>''},'./problem':{issue:noop},
  }
  const load=(fileName:string)=>{
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+fileName,import.meta.url),'utf8'),{
      fileName,compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
    }).outputText
    const out:Record<string,unknown>={}
    new Function('exports','require',code)(out,(id:string)=>mocks[id]??{})
    return out
  }
  mocks['@/interview/local-history']=load('interview/local-history.ts')
  const {Drafts}=load('jobs/drafts.tsx') as typeof import('../../src/jobs/drafts.tsx')
  const show=()=>act(async()=>root.render(h(Drafts)))
  const press=(id:string)=>act(async()=>{await nodes.get(id)!.onPress!()})
  try {
    await show()
    assert.match(nodes.get('draft-'+local.id)!.accessibilityLabel!,/Kratka poruka, Nacrt na uređaju/)
    assert.match(nodes.get('draft-'+waiting.id)!.accessibilityLabel!,/Proverite ishod/)
    assert.ok(!nodes.has('remove-'+waiting.id))
    await press('draft-'+local.id)
    await press('draft-'+waiting.id)
    assert.deepEqual(routes,['/nova?role=NEED&draftId='+local.id,'/nova?role=WORKER&draftId='+waiting.id])
    focused=false
    await show()
    assert.ok(!nodes.has('draft-'+local.id))
    userId='other'
    focused=true
    await show()
    assert.ok(!nodes.has('draft-'+local.id))
    userId='user'
    items=[{id:waiting.id,role:'WORKER',market:'RS',stage:'PUBLISHED',title:'Sačuvan profil',resultId:'active',
      version:2,updatedAt:new Date().toISOString()}]
    await show()
    assert.match(nodes.get('draft-'+waiting.id)!.accessibilityLabel!,/Sačuvan profil, Potvrđeno/)
    const scenarios=[
      ['EMPTY','FAILED','Slanje nije uspelo'],['EMPTY','PENDING','Proverite ishod'],
      ['EMPTY',undefined,'Bez odgovora'],['ASK',null,'Nacrt'],['ASK','POINTS','Čeka potvrdu mesta'],
      ['ASK','NO_REPLY','Bez odgovora'],['READY','POINTS','Čeka potvrdu mesta'],
      ['READY','READY','Spremno za pregled'],['READY','FAILED','Slanje nije uspelo'],
      ['READY',undefined,'Nacrt'],['PUBLISHED',null,'Objavljen'],
    ] as const
    for (const role of ['NEED','WORKER'] as const) {
      items=scenarios.map(([stage,historyStatus],i)=>({id:'saved-'+i,role,stage,historyStatus,market:'RS',
        title:'Primer',updatedAt:new Date().toISOString(),resultId:null,version:1}))
      await show()
      for (const [i,[stage,,label]] of scenarios.entries()) {
        const status=role==='WORKER' && stage==='PUBLISHED'?'Potvrđeno':label
        assert.ok(nodes.get('draft-saved-'+i)!.accessibilityLabel!.startsWith('Primer, '+status+', '),status)
      }
      await press('draft-saved-0')
      assert.equal(routes.pop(),'/nova?role='+role+'&draftId=saved-0')
    }
    await press('remove-'+local.id)
    await press('confirm-remove')
    assert.ok(!nodes.has('draft-'+local.id))
    assert.deepEqual(await page.book.localConversations(),[])
    assert.equal((await work.book.localConversations()).length,1)
    assert.equal(app.sent.length,1)
  } finally {
    await act(async()=>root.unmount())
    page.close()
    work.close()
  }
})
