import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as archive from '../../src/account/archive.ts'
import * as account from '../../src/data/account-action.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
type Widget={testID?:string;keyboard?:boolean;scrollFooterOnShortScreen?:boolean;label?:string;text?:string;visible?:boolean;disabled?:boolean
  selectable?:boolean;value?:string;error?:string
  children?:React.ReactNode;footer?:React.ReactNode;onPress?():Promise<void>|void
  onChange?(value:boolean):void;onChangeText?(value:string):void}
const source=ts.transpileModule(readFileSync(new URL('../../src/account/rights-actions.tsx',import.meta.url),'utf8'),{
  fileName:'rights-actions.tsx',compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
}).outputText
class Failure extends Error {
  code:string
  uncertain:boolean
  constructor(code:string,uncertain=false) {super(code);this.code=code;this.uncertain=uncertain}
}
const owner='synthetic'
const first='00000000-0000-4000-8000-000000000001'
const second='00000000-0000-4000-8000-000000000002'
function login(session=first,id=owner,seconds=3600) {
  const exp=Math.floor(Date.now()/1000)+seconds
  const payload=Buffer.from(JSON.stringify({session_id:session,sub:id,exp})).toString('base64url')
  return {user:{id},access_token:'sample.'+payload+'.sample'}
}
type Auth=ReturnType<typeof login>|null

async function fixture(action:'ExportAction'|'ClosureAction',access:'RS'|'OTHER'|'FULL'|'PENDING'='RS',
  ownerEmail='test@example.invalid') {
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const widgets=new Map<string,Widget>()
  const state={auth:login() as Auth,commits:[] as string[],pages:[] as string[],files:[] as string[],
    listener:((_event:string,_value:Auth)=>{}) as (event:string,value:Auth)=>void,
    disconnect:true,removed:0,locked:false,rejectPicker:'',closed:0,checks:0,logouts:0,closing:false,
    commitError:'',pageError:'',setup:undefined as unknown,completed:false,marked:false,refreshes:0,
    acknowledged:false,logoutError:false}
  function Control(p:Widget) {
    React.useLayoutEffect(()=>{
      const key=p.testID||p.text||p.label
      if(!key)return
      widgets.set(key,p)
      return ()=>{widgets.delete(key)}
    })
    return null
  }
  const Screen=(p:Widget)=>{
    if(p.testID==='account-export'||p.testID==='account-close')assert.equal(p.scrollFooterOnShortScreen,true)
    return p.visible===false?null:h(React.Fragment,null,p.children,p.footer)
  }
  const Sheet=(p:Widget)=>{
    if(p.visible)assert.equal(p.keyboard,true,'the confirmation field must stay in view above the keyboard')
    return Screen(p)
  }
  const directory={createFile(){
    const i=state.files.push('')-1
    return {
      open:()=>({writeBytes:async (data:Uint8Array)=>{state.files[i]+=new TextDecoder().decode(data)},close:()=>{state.closed++}}),
      delete(){if(state.locked)throw Error('provider refused');state.files[i]='';state.removed++},
    }
  }}
  const auth={
    getSession:async()=>({data:{session:state.auth}}),
    signOut:async()=>{state.logouts++;return state.logoutError?{error:new Failure('NETWORK')}:{}},
    onAuthStateChange:(fn:typeof state.listener)=>{
      state.listener=fn
      fn('INITIAL_SESSION',state.auth)
      return {data:{subscription:{unsubscribe:noop}}}
    },
  }
  const rpc={
    Failure,
    commitForAccount:async(op:string,intent:{unfinished?:unknown})=>{
      state.setup=intent.unfinished
      state.commits.push(op)
      if(state.commitError)throw new Failure(state.commitError)
      if(op==='account.close' && !state.acknowledged)throw new Failure('NETWORK',true)
      return {id:'snapshot-'+state.commits.length}
    },
    read:async(op:string,body:{id:string;cursor?:number})=>{
      if(op==='account.self'){
        state.checks++
        if(state.disconnect)throw new Failure('NETWORK',true)
        if(access==='PENDING' && !state.closing && !state.completed)
          return {userId:owner,ready:false,profile:null,preferences:null}
        return {userId:owner,ready:false,profile:{id:owner,status:state.closing?'CLOSING':'ACTIVE'}}
      }
      state.pages.push(body.id+':'+(body.cursor??0))
      if(state.pageError)throw new Failure(state.pageError)
      if(body.cursor && state.disconnect)throw new Failure('NETWORK',true)
      return {rows:[{kind:'SAMPLE',data:body.cursor?'Тест':'Čaša'}],next:body.cursor?null:1}
    },
  }
  let key=0
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'react-native':{View:Screen,StyleSheet:{create:(s:unknown)=>s}},
    'expo-file-system':{Directory:{pickDirectoryAsync:async()=>{
      if(state.rejectPicker)throw {code:state.rejectPicker}
      return directory
    }},FileMode:{WriteOnly:'w'}},
    'expo-crypto':{randomUUID:()=>String(++key)},'@tanstack/react-query':{useQueryClient:()=>({invalidateQueries:async()=>{state.refreshes++}})},
    '@/data/client':{backend:()=>({auth})},'@/data/rpc':rpc,'@/data/account-action.ts':account,
    '@/data/errors':{explain:(_:unknown,error?:Failure)=>error?.code},'@/i18n':{useT:()=>String},
    '@/ui/art':{Art:noop},'@/ui/page':{Screen,Sheet},
    '@/ui/controls':{Button:Control,LinkButton:Control,Notice:Control,Check:Control,Field:Control,T:Control},
    './archive.ts':archive,'./closure.ts':{markClosing:(_:unknown,_owner:string,setup:boolean)=>{state.marked=setup}},
  }
  const components:Record<string,React.ComponentType<Record<string,unknown>>>={}
  new Function('exports','require',source)(components,(name:string)=>modules[name])
  const draw=(focused=true)=>act(async()=>root.render(h(components[action],{
    userId:owner,email:ownerEmail,focused,restricted:access!=='FULL',back:noop,openExport:noop,
    unfinished:access==='PENDING'?{market:'RS',language:'sr-Cyrl'}:undefined,
    blockedContact:access==='RS'?h(Control,{testID:'privacy-contact'}):undefined,
    openAgreements:access==='FULL'?noop:undefined,openSupport:access==='FULL'?noop:undefined,
  })))
  const get=(id:string)=>{const w=widgets.get(id);assert.ok(w,id);return w}
  const press=(id:string)=>act(async()=>{const w=get(id);assert.ok(!w.disabled);await w.onPress!()})
  const authChange=(value:Auth)=>act(async()=>{
    state.auth=value
    state.listener(value?'SIGNED_IN':'SIGNED_OUT',value)
  })
  const close=async()=>{
    await act(async()=>root.unmount())
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT'])Reflect.deleteProperty(globalThis,key)
  }
  await draw()
  return {state,get,press,widgets,authChange,draw,close}
}

test('a user retry after losing a later page restarts that export without another snapshot or partial file',async()=>{
  const {state,press,authChange,close}=await fixture('ExportAction')
  try{
    await press('export-start')
    assert.equal(state.removed,1)
    assert.deepEqual(state.files,[''])
    await authChange(login(first,owner,7200))
    state.disconnect=false
    await press('export-start')
    assert.deepEqual(state.commits,['account.export'])
    assert.deepEqual(state.pages,['snapshot-1:0','snapshot-1:1','snapshot-1:0','snapshot-1:1'])
    assert.deepEqual(JSON.parse(state.files[1]).rows.map((r:{data:string})=>r.data),['Čaša','Тест'])
    await press('export-start')
    assert.equal(state.commits.length,2)
  }finally{await close()}
})

test('cancel removes the partial file while the transport still has the next page, even if it ignores abort',async()=>{
  const job=new AbortController()
  const held=Promise.withResolvers<archive.ExportPage>()
  const reached=Promise.withResolvers<void>()
  let writes=0,removed=0,closed=0
  const result=archive.writeExport({signal:job.signal,
    page:async cursor=>{
      if(!cursor)return {rows:[{kind:'TEST',data:1}],next:1}
      reached.resolve()
      return held.promise
    },
    create:()=>({write:async()=>{writes++},close(){closed++},remove(){removed++}}),
  })
  const cancelled=assert.rejects(result,/CANCELLED/)
  await reached.promise
  job.abort()
  await new Promise(resolve=>setImmediate(resolve))
  const early={closed,removed}
  held.resolve({rows:[{kind:'TEST',data:2}],next:null})
  await cancelled
  assert.deepEqual(early,{closed:1,removed:1})
  assert.deepEqual({writes,removed,closed},{writes:1,removed:1,closed:1})
})

test('cancel waits for an in-flight native write, then closes and removes exactly that file',async()=>{
  const job=new AbortController()
  const writing=Promise.withResolvers<void>()
  const release=Promise.withResolvers<void>()
  const events:string[]=[]
  const result=archive.writeExport({signal:job.signal,
    page:async()=>({rows:[{kind:'TEST',data:1}],next:null}),
    create:()=>({
      async write(){events.push('writing');writing.resolve();await release.promise;events.push('written')},
      close(){events.push('closed')},remove(){events.push('removed')},
    }),
  })
  const cancelled=assert.rejects(result,/CANCELLED/)
  await writing.promise
  job.abort()
  await new Promise(resolve=>setImmediate(resolve))
  const before=[...events]
  release.resolve()
  await cancelled
  assert.deepEqual(before,['writing'])
  assert.deepEqual(events,['writing','written','closed','removed'])
})

test('cancelling either native directory picker is silent and uses no export attempt',async()=>{
  const {state,press,widgets,close}=await fixture('ExportAction')
  try{
    for(const code of ['ERR_PICKER_CANCELLED','ERR_FILE_PICKING_CANCELLED']){
      state.rejectPicker=code
      await press('export-start')
      assert.deepEqual([...widgets.keys()],['export-start'])
      assert.equal(state.commits.length,0)
    }
  }finally{await close()}
})

test('retry is restricted to one account, one visit and the original session even when the owner is unchanged',async()=>{
  for(const event of ['logout','session','owner','blur','silent','expired']){
    const {state,press,draw,authChange,widgets,close}=await fixture('ExportAction')
    try{
      await press('export-start')
      state.disconnect=false
      if(event==='logout') {await authChange(null);await authChange(login())}
      if(event==='session') await authChange(login(second))
      if(event==='owner') {await authChange(login(second,'another'));await authChange(login())}
      if(event==='blur') {await draw(false);await draw()}
      if(event==='silent') state.auth=login(second)
      if(event==='expired') state.auth=null
      assert.equal(state.commits.length,1)
      await press('export-start')
      if(event==='silent'||event==='expired'){
        assert.ok(widgets.has(event==='silent'?'ACCOUNT_CHANGED':'SESSION_EXPIRED'))
        assert.equal(state.pages.length,2)
        assert.equal(state.commits.length,1)
      }else{
        assert.equal(state.commits.length,2)
        assert.deepEqual(state.pages.slice(2),['snapshot-2:0','snapshot-2:1'])
      }
    }finally{await close()}
  }
})

test('an expired snapshot, a denied cleanup and an export limit each need distinct user action',async()=>{
  const {state,press,widgets,close}=await fixture('ExportAction')
  try{
    await press('export-start')
    state.pageError='UNAVAILABLE'
    await press('export-start')
    assert.ok(widgets.has('Pokrenite novi izvoz podataka.'))
    assert.equal(state.commits.length,1)
    state.pageError=''
    state.locked=true
    await press('export-start')
    assert.ok([...widgets.keys()].some(key=>key.startsWith('Obrišite nepotpunu datoteku')))
    state.commitError='TOO_FAST'
    await press('export-start')
    assert.ok([...widgets.keys()].some(key=>key.includes('tri izvoza')))
    assert.equal(state.files.length,2)
  }finally{await close()}
})

test('the name of a completed or incomplete export is not shown after sign-out or account change',async()=>{
  for(const incomplete of [false,true]){
    const {state,press,widgets,authChange,close}=await fixture('ExportAction')
    try{
      state.disconnect=incomplete
      state.locked=incomplete
      await press('export-start')
      assert.ok([...widgets.keys()].some(key=>key.includes('{name}')))
      await authChange(incomplete?login(second,'other'):null)
      assert.deepEqual([...widgets.keys()],['export-start'])
      assert.equal(state.commits.length,1)
    }finally{await close()}
  }
})

test('only a matching unexpired session can preserve a receipt and no token is retained',()=>{
  const current=login()
  const scope=archive.exportScope(current)!
  assert.deepEqual(Object.keys(scope).sort(),['owner','sessionId','until'])
  assert.equal(archive.exportScope(current,scope.until),undefined)
  assert.equal(archive.exportScope({...current,user:{id:'another'}}),undefined)
  assert.equal(archive.exportScope({...current,access_token:'no-session'}),undefined)
  assert.equal(archive.exportScope(login('invalid')),undefined)
})

test('restricted closure shows a selectable sign-in address only inside confirmation and still requires manual entry',async()=>{
  const relay='synthetic-alias@privaterelay.appleid.com'
  for(const [access,address,visible] of [
    ['RS',relay,true],['OTHER','member@example.invalid',true],['FULL',relay,false],['RS','',false],
  ] as const){
    const {state,widgets,press,get,close}=await fixture('ClosureAction',access,address)
    try {
      assert.ok(!widgets.has('close-account-email'))
      await act(async()=>get('close-check').onChange!(true))
      await press('close-request')
      assert.equal(widgets.has('close-account-email'),visible)
      assert.equal(get('close-email').value,'')
      assert.deepEqual(state.commits,[])
      assert.equal(state.checks,0)
      if(!visible)continue
      const shown=get('close-account-email')
      assert.equal(shown.children,address)
      assert.equal(shown.selectable,true)
      await act(async()=>get('close-email').onChangeText!('different@example.invalid'))
      await press('close-confirm')
      assert.ok(get('close-email').error)
      assert.equal(get('close-account-email').children,address)
      assert.deepEqual(state.commits,[])
      await press('Odustanite')
      assert.ok(!widgets.has('close-account-email'))
      await press('close-request')
      assert.equal(get('close-email').value,'')
      state.commitError='ACTIVE_AGREEMENTS'
      await act(async()=>get('close-email').onChangeText!(address))
      await press('close-confirm')
      assert.deepEqual(state.commits,['account.close'])
      assert.ok(!widgets.has('close-account-email'))
    }finally{await close()}
  }
})

test('active agreements leave a restricted RS account a contact without unlocking the regular router',async()=>{
  for(const access of ['RS','OTHER','FULL'] as const){
    const {state,widgets,press,get,close}=await fixture('ClosureAction',access)
    try {
      assert.ok(!widgets.has('privacy-contact'))
      state.commitError='ACTIVE_AGREEMENTS'
      await act(async()=>get('close-check').onChange!(true))
      await press('close-request')
      await act(async()=>get('close-email').onChangeText!('test@example.invalid'))
      await press('close-confirm')
      assert.equal(widgets.has('privacy-contact'),access==='RS')
      assert.equal(widgets.has('Dogovori'),access==='FULL')
      assert.equal(widgets.has('Privatnost i moja prava'),access==='FULL')
      assert.equal(widgets.has('Imate aktivne dogovore. Brisanje naloga nije pokrenuto.'),access==='RS')
      assert.ok(widgets.has('Izvoz podataka') && get('close-request').disabled)
      assert.ok(!widgets.has('close-confirm'))
      assert.deepEqual(state.commits,['account.close'])
      assert.equal(state.logouts,0)
    }finally{await close()}
  }
})

test('before accepting new terms a lost closure result only checks status, and an expired login cannot close',async()=>{
  for(const phase of ['expired','active','closing']){
    const {state,press,widgets,get,close}=await fixture('ClosureAction')
    try{
      if(phase==='expired')state.commitError='SESSION_EXPIRED'
      await act(async()=>get('close-check').onChange!(true))
      await press('close-request')
      await act(async()=>get('close-email').onChangeText!('test@example.invalid'))
      await press('close-confirm')
      assert.ok(!widgets.has('close-confirm'))
      if(phase==='expired'){
        assert.ok(widgets.has('SESSION_EXPIRED'))
        assert.ok(get('close-request').disabled)
        assert.equal(state.checks,0)
      }else{
        assert.ok(widgets.has('Još nemamo potvrdu o prijemu zahteva.'))
        assert.ok(!widgets.has('NETWORK'))
        state.closing=phase==='closing'
        state.disconnect=false
        await press('close-status')
        assert.equal(state.checks,2)
        if(state.closing)assert.ok(widgets.has('Zatražili ste brisanje naloga.'))
        else assert.ok(get('close-request').disabled)
      }
      assert.deepEqual(state.commits,['account.close'])
      assert.equal(state.logouts,Number(phase==='closing'))
    }finally{await close()}
  }
})

test('unfinished sign-in never exports or activates and a lost receipt only polls the same account',async()=>{
  for(const outcome of ['unfinished','closing','completed','changed']) {
    const alias='pending-alias@example.invalid'
    const {state,widgets,get,press,close}=await fixture('ClosureAction','PENDING',alias)
    try {
      assert.ok(!widgets.has('Izvoz podataka') && !widgets.has('Dogovori'))
      assert.equal(get('close-request').disabled,true)
      await act(async()=>get('close-check').onChange!(true))
      await press('close-request')
      assert.equal(get('close-account-email').children,alias)
      assert.equal(get('close-email').value,'')
      await press('close-confirm')
      assert.ok(get('close-email').error)
      assert.deepEqual(state.commits,[])
      if(outcome==='changed')state.commitError='ACCOUNT_CHANGED'
      await act(async()=>get('close-email').onChangeText!(alias))
      await press('close-confirm')
      assert.ok(widgets.has('close-status') && !widgets.has('close-confirm'))
      if(outcome!=='changed') {
        state.disconnect=false
        state.closing=outcome==='closing'
        state.completed=outcome==='completed'
        await press('close-status')
        assert.equal(state.checks,2)
      }
      assert.deepEqual(state.setup,{market:'RS',language:'sr-Cyrl'})
      assert.deepEqual(state.commits,['account.close'])
      assert.equal(state.logouts,Number(outcome==='closing'))
      assert.equal(state.marked,outcome==='closing')
      assert.equal(state.refreshes,Number(outcome==='completed'||outcome==='changed'))
      if(outcome==='unfinished') assert.equal(get('close-request').disabled,true)
      else assert.ok(!widgets.has('close-request'))
    }finally{await close()}
  }
})

test('receipt followed by failed logout only offers logout, never another closure or setup',async()=>{
  const {state,get,press,widgets,close}=await fixture('ClosureAction','PENDING')
  try {
    state.acknowledged=true
    state.logoutError=true
    await act(async()=>get('close-check').onChange!(true))
    await press('close-request')
    await act(async()=>get('close-email').onChangeText!('test@example.invalid'))
    await press('close-confirm')
    assert.ok(state.marked && widgets.has('Zatražili ste brisanje naloga.'))
    assert.ok(!widgets.has('close-request') && !widgets.has('Izvoz podataka'))
    state.logoutError=false
    await press('Odjavite se')
    assert.deepEqual(state.commits,['account.close'])
    assert.equal(state.logouts,2)
    assert.equal(state.checks,0)
  }finally{await close()}
})

test('only a manual unfinished closure submits the four setup fields, never the email or an owner id',async()=>{
  const source=ts.transpileModule(readFileSync(new URL('../../src/data/rpc.ts',import.meta.url),'utf8'),{
    compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
  }).outputText
  const calls:unknown[]=[]
  const me={...login(),user:{id:owner,email:'pending@example.invalid'}}
  const backend=()=>({
    auth:{getSession:async()=>({data:{session:me}})},
    rpc:(name:string,request:unknown)=>{
      assert.equal(name,'uskoci_commit')
      calls.push(request)
      return Object.assign(Promise.resolve({data:{id:'receipt',status:'CLOSING'},status:200}),{setHeader:noop})
    },
  })
  const modules:Record<string,unknown>={'./client':{backend},'./account-action.ts':account}
  const api={} as typeof import('../../src/data/rpc.ts')
  new Function('exports','require',source)(api,(name:string)=>modules[name]??{})
  const intent={userId:owner,email:me.user.email,active:()=>true}
  const setup={...intent,unfinished:{market:'RS',language:'sr-Cyrl',extra:'must stay local'} as const}
  await assert.rejects(api.commitForAccount('account.close',{...setup,email:''},'skip'))
  await assert.rejects(api.commitForAccount('account.close',{...setup,userId:'other'},'skip'))
  await api.commitForAccount('account.close',setup,'new')
  await api.commitForAccount('account.close',intent,'existing')
  await api.commitForAccount('account.export',intent,'export')
  assert.deepEqual(calls,[
    {op:'account.close',body:{confirm:true,unfinished:true,market:'RS',language:'sr-Cyrl'},request_id:'new'},
    {op:'account.close',body:{confirm:true},request_id:'existing'},
    {op:'account.export',body:{confirm:true},request_id:'export'},
  ])
})
