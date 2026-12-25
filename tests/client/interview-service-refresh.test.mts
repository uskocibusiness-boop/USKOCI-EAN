import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { PostgrestClient } from '@supabase/postgrest-js'
import ts from 'typescript'
import * as account from '../../src/data/account-action.ts'
import * as errors from '../../src/data/errors.ts'
import * as message from '../../src/data/message-send.ts'
import * as identity from '../../src/data/session-identity.ts'
import * as stream from '../../src/data/interview-stream.ts'
import { streamTurn } from '../../supabase/functions/_shared/interview/reply-stream.ts'
import { createDraftController } from '../../src/interview/controller.ts'
import * as submit from '../../src/interview/submit.ts'
import * as receipt from '../../src/interview/receipt.ts'
import { createEntries } from '../../src/interview/entries.ts'
import type { Draft, Role } from '../../src/interview/models.ts'

// Keep the real session wiring, journal, controller, Edge and PostgREST error
// paths. No React effects, native storage or network requests in this fixture.
function loader(file:string) {
  const source=readFileSync(new URL('../../src/'+file,import.meta.url),'utf8')
  const js=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText
  const run=new Function('exports','require',js)
  return (imports:Record<string,unknown>)=>{
    const api={}
    run(api,(name:string)=>{assert.ok(Object.hasOwn(imports,name),name);return imports[name]})
    return api
  }
}
const rpcModule=loader('data/rpc.ts')
const edgeModule=loader('data/edge.ts')
const sessionModule=loader('interview/session.ts')
const {issue}=loader('jobs/problem.ts')({'../data/errors':errors,'../../supabase/functions/_shared/moderation/messages.ts':{}}) as
  typeof import('../../src/jobs/problem.ts')
function notice(state:ReturnType<ReturnType<typeof createDraftController>['snapshot']>) {
  return issue(state.issue,key=>key,'sr-Latn',state.pending?.kind)
}
const first='00000000-0000-4000-8000-000000000001'
const next='00000000-0000-4000-8000-000000000002'
function login(session_id=first,sub='actor',suffix='a',seconds=1200) {
  const exp=Math.floor(Date.now()/1000)+seconds
  const data=Buffer.from(JSON.stringify({sub,session_id,exp})).toString('base64url')
  return {user:{id:sub},access_token:'fixture.'+data+'.'+suffix}
}
const reply=(status:number,value:unknown)=>new Response(JSON.stringify(value),{status})
const rejected=(message='SERVICE_REFRESH',status=400,code='P0001')=>reply(status,{code,message})
const ok=()=>reply(200,{id:'result'})
const noop=()=>{}
async function open(role:Role='NEED',services:Draft['facts']['services']=[],pendingMap=false) {
  const storage=new Map<string,string>()
  const entries=createEntries({
    async getItem(key){return storage.get(key)??null},
    async setItem(key,value){storage.set(key,value)},
    async removeItem(key){storage.delete(key)},
  })
  const book=entries.scope('actor',role)
  const draft:Draft={id:'draft',version:7,market:'RS',stage:'READY',role,baseProfileVersion:3,
    updatedAt:'',resultId:null,mediaIds:[],missing:[],facts:{services},points:[],pointHints:[],turns:[]}
  if (pendingMap) {
    draft.stage='ASK'
    draft.missing=['time']
    draft.facts.mapNext={turnId:'before',topic:'time'}
    draft.facts.locations=['Novi Sad']
    draft.turns=[{requestId:'before',state:'DONE',text:'Grad',at:'',reply:'Proverite mesto.'}]
  }
  const calls:string[]=[], writes:unknown[]=[], edge:unknown[]=[], pinned:boolean[]=[]
  const op:'tasks.publish'|'work.accept'=role==='NEED'?'tasks.publish':'work.accept'
  const fields=role==='WORKER'?{profileVersion:3,confirmCapacity:true}:{}
  let sequence=0
  const config={
    current:login() as ReturnType<typeof login>|null,
    authReads:0,allowed:()=>true,search:()=>true,
    remote:():Response|Promise<Response>=>reply(200,draft),
    status:():Response=>{throw Error('Unexpected receipt read')},
    write:(index:number)=>index===1?rejected():ok(),
    stream:undefined as (()=>Response)|undefined,
    refresh:async()=>({data:{state:'CURRENT'},error:null} as {data:unknown;error:unknown}),
  }
  const db=new PostgrestClient('https://fixture.invalid',{fetch:async(_url,init)=>{
    const payload=JSON.parse(String(init?.body))
    calls.push(payload.op)
    if (payload.op==='drafts.get') return config.remote()
    if (payload.op==='drafts.turn') {
      assert.equal(payload.body.requestId,'local-1')
      return config.status()
    }
    const auth=new Headers(init?.headers).get('Authorization')
    pinned.push(auth===null?false:auth==='Bearer '+config.current?.access_token)
    return config.write(writes.push(payload))
  }})
  const client={build:{url:'https://fixture.invalid',publishableKey:'test'},backend:()=>({
    rpc:db.rpc.bind(db),
    auth:{getSession:async()=>{config.authReads++;return {data:{session:config.current},error:null}}},
    functions:{invoke:(name:string,params:{body:unknown;headers:{Authorization:string}})=>{
      calls.push(name)
      edge.push(params.body)
      pinned.push(params.headers.Authorization==='Bearer '+config.current?.access_token)
      return config.refresh()
    }},
  })}
  const crypto={randomUUID:()=> 'local-'+ ++sequence}
  const rpc=rpcModule({'expo-crypto':crypto,'./client':client,'./account-action.ts':account,'./message-send.ts':message})
  const transport={fetch:async(url:string,init:RequestInit)=>{
    assert.equal(url,client.build.url+'/functions/v1/interview')
    const headers=new Headers(init.headers)
    const payload=JSON.parse(String(init.body))
    assert.equal(payload.streamReply,true)
    calls.push('interview')
    edge.push(payload)
    pinned.push(headers.get('Authorization')==='Bearer '+config.current?.access_token)
    if (config.stream) return config.stream()
    const {data,error}=await config.refresh()
    return (error as {context:Response}|null)?.context ?? Response.json(data)
  }}
  const invoke=edgeModule({'./client':client,'./rpc':rpc,'expo/fetch':transport,'./interview-stream.ts':stream})
  let page!:ReturnType<typeof createDraftController>
  const session=sessionModule({
    react:{useEffect:noop,useMemo:(read:()=>unknown)=>read(),useRef:noop,useState:()=>[true],useSyncExternalStore:(_:unknown,get:()=>unknown)=>get()},
    '@tanstack/react-query':{useQueryClient:noop,onlineManager:{isOnline:()=>true}},'expo-crypto':crypto,'expo-router':{useIsFocused:()=>true},
    'react-native':{AppState:{currentState:'active'}},'@/auth/account':{useAccount:()=>({account:{userId:'actor'},session:config.current})},
    '@/data/rpc':rpc,'@/data/client':client,'@/data/edge':invoke,'@/data/session-identity':identity,
    './submit.ts':submit,'./receipt.ts':receipt,'./journal':{interviewJournal:()=>book},'./home-resume':{invalidateInterview:noop},
    './controller':{createDraftController:(...args:Parameters<typeof createDraftController>)=>page=createDraftController(...args)},
  }) as typeof import('../../src/interview/session.ts')
  session.useDraftSession(role,draft.id,()=>config.allowed(),()=>config.search())
  const ready=new Promise<void>(resolve=>{
    const off=page.subscribe(()=>{if(page.snapshot().progress==='idle'){off();resolve()}})
  })
  const close=page.mount()
  await ready
  const post=()=>page.mutate(op,fields,async()=>()=>true)
  const issue=()=>(page.snapshot().issue as {code:string}|undefined)?.code
  return {page,book,entries,close,post,issue,config,calls,writes,edge,pinned,draft,op,fields}
}

test('a confirmed map uses the same receipt on the authenticated interview endpoint without sending editor data',async()=>{
  for(const result of ['current','lost','skip','failed','declined','late']) {
    // A follow-up first appearing after the tap is not part of its receipt.
    const send=result!=='declined' && result!=='late'
    const app=await open('NEED',[],result!=='late')
    const {page,draft,config}=app
    const points=[{confirmed:true as const,placeId:'gn:3194360',latitude:45.26,longitude:19.82}]
    const turnId='before'
    const confirmed:Draft={...draft,points,version:8,stage:'ASK',missing:['time'],
      facts:{...draft.facts,mapNext:{turnId,topic:'time'},locations:['Novi Sad']},
      turns:[{requestId:turnId,state:'DONE',text:'Grad',at:'',reply:'Proverite mesto.'}]}
    config.current=login(first,'actor','renewed')
    config.allowed=()=>result!=='declined'
    config.write=()=>{config.remote=()=>reply(200,confirmed);return ok()}
    config.refresh=async()=>{
      if(result==='skip')return {data:{state:'SKIP'},error:null}
      if(result==='failed')return {data:{state:'SKIP',reason:'FAILED'},error:null}
      config.remote=()=>reply(200,{...confirmed,facts:{...confirmed.facts,mapNext:undefined,
        afterMap:{turnId,topic:'time',reply:'Kada?'}}})
      if(result==='lost') throw new TypeError('simulated disconnect')
      return {data:{state:'CURRENT'},error:null}
    }
    page.write('Ne slati')
    await page.mutate('drafts.points',{points})
    assert.deepEqual(app.writes,[{op:'drafts.points',request_id:'local-1',body:{id:draft.id,version:7,points}}])
    assert.deepEqual(app.edge,!send?[]:[{operation:'confirmedMap',draftId:draft.id,version:8,requestId:'local-1'}])
    assert.deepEqual(app.pinned,!send?[false]:[false,true])
    const received=result==='current'||result==='lost'
    assert.deepEqual(app.calls,['drafts.get','drafts.points','drafts.get',...(send?['interview']:[]),
      ...(received?['drafts.get']:[])])
    const state=page.snapshot()
    assert.equal(state.draft?.facts.afterMap?.reply,received?'Kada?':undefined)
    assert.equal(state.mapNoReply,result==='failed'?turnId:undefined)
    assert.deepEqual([state.text,state.draft?.version,state.issue,state.pending],['Ne slati',8,undefined,undefined])
    app.close()
  }
})

for (const role of ['NEED','WORKER'] as const) {
  test(role+' respects withdrawal after the tap and preserves the text for the next explicit send',async()=>{
    const app=await open(role)
    let granted=true
    app.config.allowed=()=>granted
    const begin=app.book.begin
    app.book.begin=async(...args)=>{
      const accepted=await begin(...args)
      granted=false
      return accepted
    }
    const body='Dopuna pre slanja'
    app.page.write(body)
    await app.page.send(body)
    assert.equal(app.issue(),'ASSISTANT_DISABLED')
    assert.equal(app.page.snapshot().text,body)
    assert.equal(app.page.snapshot().pending,undefined)
    assert.deepEqual(app.calls,['drafts.get'])
    assert.equal(app.edge.length,0)
    app.book.begin=begin
    granted=true
    app.config.refresh=async()=>({data:null,error:{context:reply(409,{error:'UNAVAILABLE'})}})
    await app.page.send(body)
    assert.equal(app.edge.length,1)
    assert.equal((app.edge[0] as {text:string}).text,body)
    app.close()
  })

  test(role+' checks live permission only for a rejected service and leaves the draft editable',async()=>{
    for (const state of ['current','missing','dismissed','withdrawn']) {
      const app=await open(role)
      if (state==='current') app.config.write=ok
      let asks=0
      const choice=async()=>{
        asks++
        if (state==='dismissed') return
        return ()=>app.config.authReads===0
      }
      app.page.write('Sačuvana dopuna')
      await app.page.mutate(app.op,app.fields,state==='missing'?undefined:choice)
      assert.deepEqual(app.calls,['drafts.get',app.op])
      assert.equal(asks,state==='current' || state==='missing'?0:1)
      assert.equal(app.config.authReads,state==='withdrawn'?1:0)
      assert.equal(app.page.snapshot().pending,undefined)
      if (state==='current') assert.equal(app.page.snapshot().published,'result')
      else {
        assert.equal(app.issue(),'SERVICE_REFRESH')
        assert.equal(app.page.snapshot().text,'Sačuvana dopuna')
        assert.equal(app.page.write('Izmena'),true)
      }
      app.close()
    }
  })

  test(role+' checks a fresh grant on explicit publication replay, never on receipt lookup',async()=>{
    const app=await open(role)
    app.config.write=n=>n===1?rejected('SERVICE_REFRESH',504):rejected()
    let asks=0
    const decline=async()=>{asks++;return undefined}
    await app.page.mutate(app.op,app.fields,decline)
    await app.page.retry(app.page.snapshot(),false,decline)
    assert.equal(app.page.snapshot().unreceived,true)
    assert.equal(asks,0)
    await app.page.retry(app.page.snapshot(),false,decline)
    assert.equal(asks,1)
    assert.equal(app.edge.length,0)
    assert.deepEqual(app.writes[0],app.writes[1])
    assert.equal(app.page.snapshot().pending,undefined)
    app.close()
  })

  test(role+' a revised service requires a new approval, without a second model request',async()=>{
    const terms={modes:['ON_SITE'] as ('ON_SITE')[],...(role==='WORKER' && {capacity:'PRIVATE' as const})}
    const previous={...terms,id:null,label:'Čišćenje izložbenih prostora'}
    const current={...terms,id:'a1300000-0000-4000-8000-000000000114',label:'Prevoz robe'}
    const app=await open(role,[previous])
    const shown=app.page.snapshot().draft!
    app.config.refresh=async()=>({data:null,error:{context:reply(409,{error:'STALE'})}})
    app.config.remote=()=>reply(200,{...app.draft,version:8,facts:{services:[current]}})
    await app.post()
    assert.deepEqual(app.calls,['drafts.get',app.op,'interview','drafts.get'])
    const updated=app.page.snapshot()
    assert.equal(app.issue(),'STALE')
    assert.equal(updated.draft?.version,8)
    assert.deepEqual(updated.draft?.facts.services,[current])
    assert.equal(updated.pending,undefined)
    assert.equal(updated.published,undefined)
    assert.equal(app.page.mutate(app.op,app.fields,undefined,shown),undefined)
    assert.equal(app.writes.length,1)
    await app.page.mutate(app.op,app.fields,undefined,updated.draft)
    assert.equal(app.page.snapshot().published,'result')
    assert.deepEqual(app.writes[1],{op:app.op,body:{...app.fields,draftId:'draft',version:8},request_id:'local-2'})
    assert.equal(app.edge.length,1)
    app.close()
  })

  test(role+' gets one service repair and reuses the complete approval and request ID across token rotation',async()=>{
    const app=await open(role)
    const {page,config,book,op,post}=app
    const receipts:unknown[]=[]
    config.refresh=async()=>{
      receipts.push((await book.load('draft'))?.operation)
      config.current=login(first,'actor','b')
      return {data:{state:'CURRENT'},error:null}
    }
    const firstAction=post()
    assert.equal(post(),undefined)
    await firstAction
    const body={...app.fields,draftId:'draft',version:7}
    const write={op,body,request_id:'local-1'}
    assert.deepEqual(app.calls,['drafts.get',op,'interview',op])
    assert.equal(config.authReads,2)
    assert.deepEqual(app.pinned,[false,true,true])
    assert.deepEqual(app.writes,[write,write])
    assert.deepEqual(receipts,[{kind:'change',op,body,draftId:'draft',requestId:'local-1'}])
    assert.deepEqual(app.edge,[{operation:'refreshService',draftId:'draft',version:7,requestId:'local-1'}])
    assert.equal(page.snapshot().published,'result')
    assert.equal(page.snapshot().issue,undefined)
    assert.equal(await book.load('draft'),undefined)
    assert.equal(post(),undefined)
    app.close()
  })

  test(role+' never loops after another catalogue change and leaves the review editable',async()=>{
    const app=await open(role)
    app.page.write('Neobjavljena dopuna')
    app.config.write=()=>rejected()
    await app.post()
    assert.deepEqual(app.calls,['drafts.get',app.op,'interview',app.op])
    assert.equal(app.issue(),'SERVICE_REFRESH')
    assert.equal(issue(app.page.snapshot().issue,key=>key,'sr-Latn'),'Promena nije sačuvana. Pokušajte ponovo.')
    assert.equal(app.page.snapshot().pending,undefined)
    assert.equal(app.page.snapshot().text,'Neobjavljena dopuna')
    assert.equal((await app.book.load('draft'))?.input?.text,'Neobjavljena dopuna')
    app.config.write=ok
    await app.post()
    assert.equal(app.page.snapshot().published,'result')
    assert.equal(app.edge.length,1)
    app.close()
  })

  test(role+' checks an uncertain retry by reading the draft, even if the first status read also times out',async()=>{
    const app=await open(role)
    app.config.write=n=>n===1?rejected():rejected('SERVICE_REFRESH',504)
    await app.post()
    assert.equal(app.issue(),'NETWORK')
    assert.equal(notice(app.page.snapshot()),'Još ne znamo da li je promena sačuvana.')
    assert.equal(app.page.snapshot().unreceived,false)
    app.config.remote=()=>rejected('UNAVAILABLE',499)
    await app.page.retry()
    assert.equal(notice(app.page.snapshot()),'Još ne znamo da li je promena sačuvana.')
    assert.equal(app.page.snapshot().unreceived,false)
    assert.ok((await app.book.load('draft'))?.operation)
    app.config.remote=()=>reply(200,{...app.draft,stage:'PUBLISHED',version:8,resultId:'result'})
    await app.page.retry()
    assert.equal(app.page.snapshot().published,'result')
    assert.equal(await app.book.load('draft'),undefined)
    assert.deepEqual(app.calls,['drafts.get',app.op,'interview',app.op,'drafts.get','drafts.get'])
    app.close()
  })

  test(role+' keeps approval locked during a conflicting status read and recovers a published result once',async()=>{
    for (const code of ['STALE','NOT_READY','ALREADY_PUBLISHED']) {
      const app=await open(role)
      app.page.write('Privremeni unos')
      let read!:()=>void, answer!:(response:Response)=>void
      const reading=new Promise<void>(resolve=>{read=resolve})
      const result=new Promise<Response>(resolve=>{answer=resolve})
      app.config.remote=()=>{read();return result}
      app.config.refresh=async()=>({data:null,error:{context:reply(409,{error:code})}})
      const run=app.post()
      await reading
      const receipt=(await app.book.load('draft'))?.operation
      assert.ok(receipt)
      assert.equal(app.page.snapshot().pending?.kind,'change')
      assert.equal(app.page.write('Izmena'),false)
      assert.equal(app.post(),undefined)
      await app.page.retry()
      answer(rejected('UNAVAILABLE',504))
      await run
      assert.equal(app.issue(),'NETWORK')
      assert.equal(app.page.snapshot().unreceived,false)
      assert.equal(app.post(),undefined)
      assert.equal(app.page.snapshot().text,'Privremeni unos')
      assert.deepEqual((await app.book.load('draft'))?.operation,receipt)
      const published={...app.draft,version:8,stage:'PUBLISHED'}
      app.config.remote=()=>reply(200,published)
      await app.page.retry()
      assert.equal(app.issue(),'INTERVIEW_DRAFT')
      assert.equal(app.page.snapshot().unreceived,false)
      assert.deepEqual((await app.book.load('draft'))?.operation,receipt)
      app.config.remote=()=>reply(200,{...published,resultId:'result'})
      await app.page.retry()
      assert.equal(app.page.snapshot().published,'result')
      assert.equal(app.page.snapshot().pending,undefined)
      assert.equal(app.issue(),undefined)
      assert.equal(app.page.snapshot().text,'')
      assert.equal(await app.book.load('draft'),undefined)
      assert.deepEqual(app.calls,['drafts.get',app.op,'interview','drafts.get','drafts.get','drafts.get'])
      app.close()
    }
  })

  test(role+' recognises a competing publication immediately and drops its old warning and editor',async()=>{
    const app=await open(role)
    app.page.write('Privremeni unos')
    app.config.write=()=>rejected('ALREADY_PUBLISHED')
    app.config.remote=()=>reply(200,{...app.draft,version:8,stage:'PUBLISHED',resultId:'result'})
    await app.post()
    assert.equal(app.page.snapshot().published,'result')
    assert.equal(app.issue(),undefined)
    assert.equal(app.page.snapshot().text,'')
    assert.equal(await app.book.load('draft'),undefined)
    assert.deepEqual(app.calls,['drafts.get',app.op,'drafts.get'])
    app.close()
  })

  test(role+' cannot apply an older approval to a newer or incomplete review on retry',async()=>{
    for (const stage of ['READY','ASK'] as const) {
      const app=await open(role)
      app.page.write('Moja dopuna')
      if (role==='NEED') app.page.addChatPhotos(['private-media'])
      app.config.write=()=>rejected('STALE')
      app.config.remote=()=>rejected('UNAVAILABLE',499)
      await app.post()
      app.config.remote=()=>reply(200,{...app.draft,stage,version:8})
      await app.page.retry()
      const state=app.page.snapshot()
      assert.equal(state.draft?.version,8)
      assert.equal(state.pending,undefined)
      assert.equal(state.unreceived,false)
      assert.equal(state.text,'Moja dopuna')
      assert.equal(state.chatMediaIds,undefined)
      assert.equal(app.issue(),stage==='READY'?'STALE':'NOT_READY')
      if (role==='NEED') {
        // A stale publish cannot silently attach, discard or overwrite the
        // private photos in the unsent message. Resolve that choice first.
        assert.deepEqual(state.heldPhotos?.ids,['private-media'])
        assert.equal(app.page.write('Nova dopuna'),false)
        await app.page.resolvePhotos(state,false)
        assert.equal(app.page.snapshot().heldPhotos,undefined)
        assert.equal(app.page.snapshot().chatMediaIds,undefined)
        assert.equal(app.page.snapshot().text,'Moja dopuna')
      }
      assert.equal(app.page.write('Nova dopuna'),true)
      assert.equal((await app.book.load('draft'))?.operation,undefined)
      assert.deepEqual(app.calls,['drafts.get',app.op,'drafts.get','drafts.get'])
      app.close()
    }
  })
}

test('an ordinary approval does not check a service, request a new token or override the RPC header',async()=>{
  for (const role of ['NEED','WORKER'] as const) {
    const app=await open(role)
    app.config.write=ok
    await app.post()
    assert.deepEqual(app.calls,['drafts.get',app.op])
    assert.equal(app.config.authReads,0)
    assert.deepEqual(app.pinned,[false])
    assert.equal(app.page.snapshot().published,'result')
    app.close()
  }
})

function turn(draft:Draft,state:'DONE'|'FAILED',code?:string) {
  const done=state==='DONE'
  return {id:draft.id,state,code,draft:{...draft,version:draft.version+Number(done),
    turns:[{requestId:'local-1',version:draft.version,text:'Dopuna',state,reply:done?'Odgovor':null,at:''}]}}
}

for (const role of ['NEED','WORKER'] as const) {
  test(role+' streams a checked question and then the real receipt through the same session and transport',async()=>{
    const app=await open(role)
    let finish!:()=>void
    const waiting=new Promise<void>(resolve=>{finish=resolve})
    const question='Šta želite da dodate?'
    app.config.stream=()=>streamTurn({role},async show=>{
      const reply=JSON.stringify({intent:role==='NEED'?'REQUEST':'OFFER',status:'ASK',
        ...(role==='NEED'?{map:null}:{profile:null}),reply:question,missing:[]})
      show(reply.slice(0,reply.indexOf(question)+2))
      show(reply)
      await waiting
      return Response.json(turn(app.draft,'DONE'))
    },()=>Response.json({error:'NETWORK'},{status:503}))
    const states:string[]=[]
    const off=app.page.subscribe(()=>{
      const {preview}=app.page.snapshot()
      if(preview)states.push(preview)
    })
    const request=app.page.send('Dopuna')
    await new Promise<void>(resolve=>setImmediate(resolve))
    const interim=app.page.snapshot()
    finish()
    await request
    off()
    assert.deepEqual(states,[question])
    assert.equal(interim.preview,question)
    assert.equal(interim.pending?.kind,'interview')
    assert.equal(interim.draft?.turns.length,0)
    assert.equal(app.page.snapshot().preview,null)
    assert.equal(app.page.snapshot().draft?.turns.at(-1)?.reply,'Odgovor')
    assert.deepEqual(app.calls,['drafts.get','interview'])
    assert.deepEqual(app.pinned,[true])
    assert.equal(await app.book.load('draft'),undefined)
    app.close()
  })
}

test('stream loss or an ambiguous terminal checks the same id once, a known rejection restores the input',async()=>{
  for(const terminal of ['', '{"type":"error","status":504,"value":{"error":"NETWORK"}}',
    '{"type":"result","value":{"id":"other","state":"DONE"}}',
    '{"type":"error","status":429,"value":{"error":"TOO_FAST"}}']) {
    const app=await open()
    app.config.stream=()=>new Response('{"type":"preview","text":"Pitanje"}\n'+terminal,
      {headers:{'content-type':'application/x-ndjson'}})
    app.config.status=()=>reply(200,turn(app.draft,'DONE'))
    await app.page.send('Dopuna')
    assert.equal(app.page.snapshot().preview,null)
    if(terminal.includes('TOO_FAST')){
      assert.equal(app.issue(),'TOO_FAST')
      assert.equal(app.page.snapshot().text,'Dopuna')
      assert.deepEqual(app.calls,['drafts.get','interview'])
    }else{
      assert.equal(app.page.snapshot().draft?.turns.at(-1)?.reply,'Odgovor')
      assert.deepEqual(app.calls,['drafts.get','interview','drafts.turn'])
    }
    app.close()
  }
})

test('confirmed model failures restore input without blaming the user, inventing a reply or repeating a turn',async()=>{
  for (const code of ['INVALID_MODEL_RESPONSE','INVALID_REPLY','PRIVATE_REPLY','INCOMPLETE_FIELDS',
    'CONFLICTING_STATUS','INCOMPLETE_RESPONSE','INVALID_COVERAGE','untrusted detail']) {
    const app=await open('WORKER')
    app.config.refresh=async()=>({data:turn(app.draft,'FAILED',code),error:null})
    await app.page.send('Dopuna')
    const state=app.page.snapshot()
    const status=notice(state)
    assert.equal(status,code==='INVALID_COVERAGE' ? 'Nismo uspeli da odredimo područje rada. Pokušajte ponovo.'
      : code==='untrusted detail' ? 'Obrada poruke je prekinuta. Možete je ponovo poslati.'
      : 'Nismo uspeli da pripremimo odgovor. Možete ponovo poslati poruku.')
    assert.equal(state.text,'Dopuna')
    assert.equal(state.pending,undefined)
    assert.equal(state.draft?.turns.at(-1)?.reply,null)
    assert.equal((await app.book.load('draft'))?.input?.text,'Dopuna')
    assert.equal(app.page.write('Izmena'),true)
    assert.deepEqual(app.calls,['drafts.get','interview'])
    app.close()
  }
})

test('an unknown turn offers a receipt check, even when a later read finds no receipt yet',async()=>{
  const app=await open('WORKER')
  app.config.refresh=async()=>({data:null,error:{context:reply(504,{})}})
  app.config.status=()=>reply(504,{})
  await app.page.send('Dopuna')
  const state=app.page.snapshot()
  assert.equal(notice(state),'Još ne znamo da li je poruka obrađena.')
  assert.equal(state.unreceived,false)
  assert.equal(state.pending?.kind,'interview')
  assert.equal(app.page.send('Dopuna'),undefined)
  app.config.status=()=>reply(200,{state:'UNKNOWN'})
  await app.page.retry(state)
  assert.equal(app.page.snapshot().unreceived,true)
  assert.equal(notice(app.page.snapshot()),notice(state))
  assert.ok((await app.book.load('draft'))?.operation)
  app.config.status=()=>reply(200,turn(app.draft,'DONE'))
  await app.page.checkAgain()
  assert.equal(notice(app.page.snapshot()),undefined)
  assert.equal(app.page.snapshot().draft?.turns.at(-1)?.reply,'Odgovor')
  assert.deepEqual(app.calls,['drafts.get','interview','drafts.turn','drafts.turn','drafts.turn'])
  app.close()
})

test('losing a local receipt after sending does not claim that the message was never sent',async()=>{
  const app=await open('WORKER')
  const settle=app.book.settle
  app.book.settle=async()=>{throw Error('local storage')}
  app.config.refresh=async()=>({data:turn(app.draft,'DONE'),error:null})
  await app.page.send('Dopuna')
  assert.equal(notice(app.page.snapshot()),'Nismo uspeli da sačuvamo potvrdu na ovom uređaju.')
  assert.equal(issue(app.page.snapshot().issue,key=>key,'sr-Latn'),
    'Poruka nije poslata. Nismo mogli da sačuvamo unos na ovom uređaju.')
  app.book.settle=settle
  app.config.status=()=>reply(200,turn(app.draft,'DONE'))
  await app.page.retry()
  assert.equal(notice(app.page.snapshot()),undefined)
  assert.deepEqual(app.calls,['drafts.get','interview','drafts.turn'])
  app.close()
})

test('a request for clarification returns to the editable draft without sending a turn',async()=>{
  const app=await open('WORKER')
  app.config.refresh=async()=>({data:null,error:{context:reply(409,{error:'SERVICE_CLARIFY'})}})
  await app.post()
  const state=app.page.snapshot()
  assert.equal(app.issue(),'SERVICE_CLARIFY')
  assert.equal(issue(state.issue,key=>key,'sr-Latn'),'Dopunite podatke u razgovoru i ponovo pregledajte predlog.')
  assert.equal(state.draft?.version,7)
  assert.equal(state.pending,undefined)
  assert.equal(app.page.write('Ispravka'),true)
  assert.deepEqual(app.calls,['drafts.get',app.op,'interview'])
  assert.equal(await app.book.load('draft'),undefined)
  app.close()
})

test('the explicit SQL reason is mandatory, including when a proxy returns the same text',async()=>{
  for (const status of [401,408,499,500,504,403]) {
    const app=await open()
    app.config.write=()=>rejected('SERVICE_REFRESH',status,status===403?'42501':'P0001')
    await app.post()
    assert.deepEqual(app.calls,['drafts.get',app.op])
    assert.equal(app.issue(),status===401?'SESSION_EXPIRED':status===403?'UNAVAILABLE':'NETWORK')
    assert.equal(!!app.page.snapshot().pending,status!==401 && status!==403)
    app.close()
  }
  for (const code of ['CAPACITY_REQUIRED','INVALID_MEDIA']) {
    const app=await open()
    app.config.write=()=>rejected(code)
    await app.post()
    assert.equal(app.issue(),code)
    assert.deepEqual(app.calls,['drafts.get',app.op])
    app.close()
  }
  for (const op of ['drafts.remove','drafts.points','drafts.photos','work.accept'] as const) {
    const app=await open()
    await app.page.mutate(op)
    assert.deepEqual(app.calls,['drafts.get',op])
    app.close()
  }
})

test('a lost or malformed Edge reply does not publish and a later manual retry keeps the receipt',async()=>{
  for (const lost of [false,true]) {
    const app=await open()
    app.config.refresh=async()=>lost?
      {data:null,error:{context:rejected('SERVICE_REFRESH',408)}}:{data:{state:'DONE'},error:null}
    await app.post()
    assert.equal(app.issue(),'NETWORK')
    assert.deepEqual(app.calls,['drafts.get',app.op,'interview'])
    await app.page.retry()
    assert.equal(app.page.snapshot().unreceived,true)
    assert.equal(app.writes.length,1)
    await app.page.retry()
    assert.deepEqual(app.writes[0],app.writes[1])
    assert.equal(app.edge.length,1)
    assert.equal(app.page.snapshot().published,'result')
    app.close()
  }
})

test('a closed screen or revoked login cannot approve a later publication',async()=>{
  for (const phase of ['before','after']) for (const change of ['revoked','other','expired','session','close','forget']) {
    const app=await open()
    const stop=async()=>{
      if (change==='close') app.close()
      if (change==='forget') await app.book.forget('draft')
      if (change==='revoked') app.config.current=null
      if (change==='other') app.config.current=login(first,'other')
      if (change==='expired') app.config.current=login(first,'actor','a',-1)
      if (change==='session') app.config.current=login(next)
    }
    if (phase==='before') await stop()
    else app.config.refresh=async()=>{await stop();return {data:{state:'CURRENT'},error:null}}
    await app.post()
    assert.equal(app.edge.length,phase==='before'?0:1)
    assert.ok(app.writes.length<=1)
    assert.equal(app.page.snapshot().published,undefined)
    app.close()
  }
})

test('another screen settling the receipt during a refresh prevents replay over a newer edit',async()=>{
  const app=await open()
  const other=app.entries.scope('actor','NEED')
  const replacement={text:'Novija poruka',version:7,fromServer:true}
  app.config.refresh=async()=>{
    const old=await other.load('draft')
    if (old?.operation) await other.settle(old.operation,replacement)
    return {data:{state:'CURRENT'},error:null}
  }
  await app.post()
  assert.deepEqual(app.calls,['drafts.get',app.op,'interview'])
  assert.deepEqual((await other.load('draft'))?.input,replacement)
  assert.equal(app.page.snapshot().published,undefined)
  app.close()
})

test('mixed worker capacities are preserved through the real refresh in original offer order',async()=>{
  const {refreshServices}=await import('../../supabase/functions/_shared/interview/refresh-services.ts')
  const {InterviewCatalog,catalogRef}=await import('../../supabase/functions/_shared/interview/catalog.ts')
  const {seedCatalog}=await import('../interview/seed.mts')
  const {envelope}=await import('../interview/dialogue.mts')
  const parent=seedCatalog.nodes.find(n=>n.label==='Krojačke usluge')!
  const fixed=seedCatalog.nodes.find(n=>n.label==='Molerski radovi')!
  const leaf={...parent,id:'6ca08c5f-bfa6-4058-a643-0a64a3697b16',label:'Krpanje farmerki',aliases:[],parentId:parent.id}
  const catalog={version:seedCatalog.version+1,nodes:[...seedCatalog.nodes,leaf]}
  const plan={id:null,label:leaf.label,parentId:parent.parentId!,path:[{kind:'SERVICE' as const,label:leaf.label}],proposedAt:seedCatalog.version}
  const services:Draft['facts']['services']=[
    {...plan,modes:['ON_SITE'],capacity:'PRIVATE'},
    {id:fixed.id,label:fixed.label,modes:['ON_SITE'],capacity:'BUSINESS'},
    {...plan,modes:['REMOTE'],capacity:'BUSINESS',handoff:{required:true,localExchange:{countryCode:'RS',city:'Novi Sad'}}},
  ]
  const app=await open('WORKER',services)
  const old=structuredClone(services)
  const phases:string[]=[]
  let saved:unknown
  app.config.refresh=async()=>{
    const state=await refreshServices(new InterviewCatalog(),async(phase,data)=>{
      phases.push(phase)
      if (phase==='service.read') return {state:'REVIEW',role:'WORKER',pending:[0,2],services,catalog,catalogVersion:catalog.version}
      if (phase==='service.reserve') return {state:'RESERVED',claim:'fixture'}
      saved=data.services
      return {state:data.state as string}
    },reserve=>async request=>{
      assert.ok(await reserve('fixture',20000))
      assert.doesNotMatch(JSON.stringify(request.contents),/Novi Sad|PRIVATE|BUSINESS/)
      return envelope({choices:[2,0].map(index=>({index,decision:'SAME',ref:catalogRef(leaf)}))})
    })
    return {data:{state},error:null}
  }
  await app.post()
  assert.deepEqual(saved,[
    {id:leaf.id,label:leaf.label,modes:['ON_SITE'],capacity:'PRIVATE'},
    old[1],
    {id:leaf.id,label:leaf.label,modes:['REMOTE'],capacity:'BUSINESS',handoff:old[2]!.handoff},
  ])
  assert.deepEqual(services,old)
  assert.deepEqual(phases,['service.read','service.reserve','service.finish'])
  assert.deepEqual(app.calls,['drafts.get',app.op,'interview',app.op])
  const write={op:'work.accept',request_id:'local-1',body:{draftId:'draft',version:7,profileVersion:3,confirmCapacity:true}}
  assert.deepEqual(app.writes,[write,write])
  assert.equal(app.page.snapshot().published,'result')
  app.close()
})

test('the last check can narrow map permission without losing a turn or adding a new permission',async()=>{
  for (const selected of [true,false]) for (const current of [true,false]) {
    const app=await open()
    let live=selected
    app.config.search=()=>live
    const begin=app.book.begin
    app.book.begin=async(...args)=>{
      const accepted=await begin(...args)
      live=current
      return accepted
    }
    app.config.refresh=async()=>({data:null,error:{context:reply(409,{error:'UNAVAILABLE'})}})
    await app.page.send('Dopuna',undefined,selected)
    assert.equal(app.edge.length,1)
    const expected=selected && current ? {locationAllowed:true,inlineLookup:true,mapAck:true} : {}
    assert.deepEqual(app.edge[0],{role:'NEED',draftId:'draft',version:7,requestId:'local-1',text:'Dopuna',streamReply:true,...expected})
    app.close()
  }
})
