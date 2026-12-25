import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React,{ act,createElement as h } from 'react'
import ts from 'typescript'
import * as activity from '../../src/alerts/activity.ts'
import * as entry from '../../src/alerts/entry.ts'
import * as routes from '../../src/alerts/routes.ts'
import { explain } from '../../src/data/errors.ts'
import { catalog } from '../../src/i18n/catalog.ts'
import * as refresh from '../../src/messages/refresh.ts'
import * as region from '../../src/region/index.ts'
import * as theme from '../../src/ui/theme.ts'

const require = createRequire(import.meta.url)
const noop = () => null
const translate = region.createTranslator(catalog)
const item:routes.AlertItem = {
  id:'11111111-aaaa-4444-aaaa-eeeeeeeeeeee',createdAt:'2026-12-18T13:00:00Z',
  kind:'APPLICATION',read:false,count:1,unreadCount:1,otherName:'  Željka  ',
  summary:{cue:'APPLICATION',title:'Čas engleskog',amount:600000,basis:'TOTAL',currency:'RSD',byAgreement:false,place:'Mesto'},
}
type View = { children?:React.ReactNode; accessibilityElementsHidden?:boolean; style?:object }
type Row = View & { testID:string; accessibilityLabel:string; accessibilityState:{busy:boolean}; onPress():void; disabled:boolean }
type List = { data:routes.AlertItem[]; renderItem(p:{item:routes.AlertItem}):React.ReactNode; ListHeaderComponent:React.ReactNode
  refreshing:boolean; onRefresh():void }
function deferred() {
  let release!:()=>void
  const promise=new Promise<void>(r=>{release=r})
  return {promise,release}
}

test('in-app notification rows keep the event, visible counterpart and date distinct',async t=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=require('react-dom/client').createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop})
  const display={width:320,fontScale:2}
  const page={items:[item],unread:3}
  const opening=deferred(),loading=deferred()
  const fetched:unknown[]=[],invalidated:unknown[]=[],opened:unknown[]=[],committed:unknown[]=[]
  const query={data:{pages:[page]},isFetching:false,isRefetching:false,isPending:false,isError:false,hasNextPage:false,
    refetch:(options:unknown)=>{fetched.push(options);return loading.promise}}
  let language:region.Language='sr-Latn',focused=true
  let row:Row,list:List,all:Row|undefined,retry:Row|undefined
  const params:{status?:string;retryKey?:string}={}
  let width=0,mark='',refused=false,visible=0
  const error={code:'NETWORK'}
  let failure:unknown
  const labels:string[]=[],tones:string[]=[]
  function box(p:View) {
    if (p.accessibilityElementsHidden && Array.isArray(p.style)) width=Object.assign({},...p.style).width
    return p.children
  }
  function flat(p:List) {
    list=p
    all=undefined
    width=0
    mark=''
    labels.length=tones.length=0
    return h(React.Fragment,null,visible===0 && p.ListHeaderComponent,p.renderItem({item:p.data[visible]!}))
  }
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{FlatList:flat,View:box,useWindowDimensions:()=>display,StyleSheet:{create:(s:object)=>s},
      ActivityIndicator:()=>{mark='opening';return null}},
    '@tanstack/react-query':{useInfiniteQuery:()=>query,useQueryClient:()=>({
      invalidateQueries:(...args:unknown[])=>invalidated.push(args),
    })},
    'expo-router':{useIsFocused:()=>focused,useLocalSearchParams:()=>params},
    '@/auth/account':{useAccount:()=>({account:{userId:'sample'}})},
    '@/account/shared':{useVisit:()=>()=>()=>true},
    '@/data/errors':{explain:(...args:Parameters<typeof explain>)=>{failure=args[1];return explain(...args)}},
    '@/data/rpc':{commit:(...args:unknown[])=>committed.push(args)},
    '@/i18n':{useLocale:()=>({language,t:(s:string)=>translate(language,s)})},
    '@/ui/icons':new Proxy({},{get:(_,k)=>k==='CaretRightIcon'?()=>{mark='read';return null}:noop}),
    '@/ui/page':{Screen:box,Rule:noop,Empty:noop},
    '@/ui/loading':{Reveal:box},'@/ui/theme':theme,
    '@/ui/controls':{IconButton:noop,Notice:noop,LinkButton:(p:Row)=>{if(p.testID==='alert-retry')retry=p;else all=p;return null},
      Touch:(p:Row)=>{row=p;return p.children},
      T:(p:View & {tone:string})=>{labels.push(String(p.children));tones.push(p.tone);return null}},
    '@/region':region,'./refresh':refresh,'./activity':activity,'./entry':entry,'./routes':routes,
    './device':{DeviceAlerts:noop},
    './runtime':{refreshInbox:noop,
      retryAlert:(_:unknown,owner:string,key:string)=>owner==='sample' && key==='1'?'selected':undefined,
      openAlert:(id:string,owner:string)=>{opened.push([id,owner]);return refused ? Promise.reject(error) : opening.promise}},
  }
  for (const file of ['messages/use-results.ts','alerts/inbox.tsx']) {
    const code=ts.transpileModule(readFileSync('src/'+file,'utf8'),{
      fileName:file,compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
    }).outputText
    const out={}
    new Function('exports','require',code)(out,(id:string)=>modules[id]??{})
    modules['@/'+file.split('.')[0]]=out
  }
  const {AlertsScreen}=modules['@/alerts/inbox'] as typeof import('../../src/alerts/inbox.tsx')
  const render=(next:routes.AlertItem=item)=>act(async()=>{page.items=[next];root.render(h(AlertsScreen))})
  const title=(s:string)=>translate(language,s)
  try {
    await t.test('a new application never borrows the advertised amount or repeats the name',async()=>{
      assert.match(entry.inboxCopy(item,language).detail,/RSD/)
      for(language of Object.keys(region.localeTags) as region.Language[]) {
        await render()
        assert.equal(row.testID,'alert-APPLICATION')
        assert.equal(labels[0],title('Nova prijava')+' · Željka')
        assert.equal(labels[1],'Čas engleskog · Mesto')
        assert.equal(labels.length,3)
        assert.equal(row.accessibilityLabel.split('Željka').length,2)
        assert.doesNotMatch(row.accessibilityLabel,/RSD/)
        assert.equal(labels.join(' ').split('Željka').length,2)
        await render({...item,otherName:'   '})
        assert.equal(labels[0],title('Nova prijava'))
        assert.doesNotMatch(row.accessibilityLabel,/Željka/)
      }
      language='sr-Latn'
      await render({...item,summary:{...item.summary,title:'Ulica 123'}})
      assert.equal(labels.length,2)
      assert.doesNotMatch(row.accessibilityLabel,/Ulica|Mesto|RSD/)
      assert.equal(item.summary.amount,600000)
      const offers={...item,summary:{...item.summary,amount:undefined,byAgreement:true}}
      await render(offers)
      assert.equal(labels[1],entry.inboxCopy(offers,language).detail)
    })
    await t.test('other events retain their own text, authorized names and public prices',async()=>{
      for(const [kind,cue,price,name] of [
        ['TASK_MATCH','TASK_MATCH',true,false],['QUESTION','QUESTION',true,false],['QUESTION','ANSWER',true,false],
        ['APPLICATION','DECLINED',false,true],['APPLICATION','WITHDRAWN',false,true],['SELECTION','SELECTION',false,true],
        ['AGREEMENT','SUBMITTED',false,true],['SUPPORT','SUPPORT',false,false],['ACCOUNT','ACCOUNT',false,false],
      ] as const) {
        const next={...item,kind,summary:{...item.summary,cue}}
        await render(next)
        assert.equal(labels[0],entry.inboxCopy(next,language).title)
        assert.equal(row.accessibilityLabel.includes('RSD'),price,cue)
        assert.equal(labels.includes('Željka'),name,cue)
        assert.equal(row.accessibilityLabel.includes('Željka'),name,cue)
        assert.match(labels.at(-1)!,/\d+:\d+/)
        assert.doesNotMatch(labels.at(-1)!,/Željka/)
      }
    })
    await t.test('opening once and returning to a read row keeps the same text, type and trailing width',async()=>{
      await render()
      const text=labels.slice(),fonts=tones.slice()
      assert.equal(width,24)
      assert.match(row.accessibilityLabel,/Nepročitano/)
      await act(async()=>{row.onPress();row.onPress()})
      assert.deepEqual(opened,[[item.id,'sample']])
      assert.equal(row.disabled,true)
      assert.equal(row.accessibilityState.busy,true)
      assert.equal(mark,'opening')
      assert.equal(width,24)
      assert.deepEqual(labels,text)
      assert.deepEqual(tones,fonts)
      await act(async()=>{list.onRefresh()})
      assert.equal(fetched.length,0)
      await act(async()=>{opening.release();await opening.promise})
      await render({...item,read:true,unreadCount:0})
      assert.equal(mark,'read')
      assert.equal(width,24)
      assert.equal(row.disabled,false)
      assert.deepEqual(labels,text)
      assert.deepEqual(tones,fonts)
      assert.doesNotMatch(row.accessibilityLabel,/Nepročitano/)
      refused=true
      await render()
      await act(async()=>{row.onPress()})
      assert.equal(failure,error)
      assert.equal(row.disabled,false)
      assert.match(row.accessibilityLabel,/Nepročitano/)
      assert.equal(width,24)
      assert.deepEqual(committed,[])
      refused=false
      await act(async()=>{row.onPress()})
      assert.equal(failure,undefined)
      assert.equal(opened.length,3)
    })
    await t.test('an older alert shows its own failure when the list header is out of view',async()=>{
      const older={...item,id:'22222222-bbbb-4444-aaaa-ffffffffffff'}
      const show=(index:number)=>act(async()=>{visible=index;page.items=[item,older];root.render(h(AlertsScreen))})
      const message=title('Veza je prekinuta. Proverite mrežu pa pokušajte ponovo.')
      try {
        refused=true
        await show(1)
        await act(async()=>{row.onPress()})
        assert.ok(labels.includes(message),'show the failure alongside the selected row')
        assert.ok(row.accessibilityLabel.includes(message))
        assert.match(row.accessibilityLabel,/Nepročitano/)
        assert.equal(row.disabled,false)
        await show(0)
        assert.ok(!row.accessibilityLabel.includes(message))
        await show(1)
        refused=false
        await act(async()=>{row.onPress()})
        assert.ok(!labels.includes(message))
        assert.ok(!row.accessibilityLabel.includes(message))
        assert.deepEqual(opened.slice(-2),[[older.id,'sample'],[older.id,'sample']])
        assert.deepEqual(committed,[])
      } finally { visible=0;refused=false }
    })
    await t.test('a partially read group keeps its count and column on return',async()=>{
      const group={...item,kind:'MESSAGE' as const,count:142,unreadCount:128}
      await render(group)
      assert.equal(width,42)
      assert.equal(labels.at(-1),'99+')
      assert.match(row.accessibilityLabel,/Nepročitano 128/)
      await render({...group,read:true,unreadCount:0})
      assert.equal(width,42)
      assert.equal(mark,'read')
      assert.ok(!labels.includes('99+'))
    })
    await t.test('only a manual pull shows a spinner and also invalidates the navigation count',async()=>{
      query.isFetching=query.isRefetching=true
      await render()
      assert.equal(list.refreshing,false)
      await act(async()=>{list.onRefresh()})
      query.isFetching=query.isRefetching=focused=false
      await render()
      await act(async()=>{list.onRefresh()})
      assert.equal(fetched.length,0)
      assert.equal(invalidated.length,0)
      focused=true
      await render()
      await act(async()=>{list.onRefresh()})
      assert.equal(list.refreshing,true)
      await act(async()=>{list.onRefresh()})
      assert.deepEqual(fetched,[{cancelRefetch:false}])
      assert.deepEqual(invalidated,[[{queryKey:['alerts.unread',{navigation:true}],exact:true},{cancelRefetch:false}]])
      await act(async()=>{loading.release();await loading.promise})
      assert.equal(list.refreshing,false)
      assert.equal(all?.testID,'alerts-read-all')
      await act(async()=>{all?.onPress()})
      assert.deepEqual(committed,[['alerts.readAll',{id:item.id}]])
      page.unread=0
      await render()
      assert.equal(all,undefined)
    })
    await t.test('a push can resume the original event even with an unavailable inbox page',async()=>{
      params.status='retry'
      params.retryKey='1'
      query.isError=true
      await render()
      assert.ok(retry && !retry.disabled)
      const count=opened.length
      await act(async()=>{retry?.onPress();retry?.onPress()})
      assert.deepEqual(opened.slice(count),[['selected','sample']])
      assert.deepEqual(committed,[['alerts.readAll',{id:item.id}]])
    })
  } finally { await act(async()=>root.unmount()) }
})
