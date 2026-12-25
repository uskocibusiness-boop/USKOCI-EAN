import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {runInNewContext} from 'node:vm'

const source=readFileSync(new URL('../../web/rights/portal.mjs',import.meta.url),'utf8')
function part(from:string,to:string) {
  const a=source.indexOf(from), b=source.indexOf(to,a)
  assert(a>=0 && b>a)
  return source.slice(a,b)
}
const code=part('async function inbox(','function selectTopic(')+part('function detail(','function contacts(')
const id='A', draft='Odgovor na prethodnu poruku'
const messages=Array.from({length:27},(_,i)=>({position:i+1,text:'',kind:i===0?'OPEN':i===1?'CLAIM':'COMMENT'}))
function page(status='IN_REVIEW', before=Infinity,event?:string) {
  const list=event ? [...messages,{kind:event,position:28,text:'NOVO'}] : messages
  return {id,status,version:list.at(-1)!.position,topic:'SERVICE',appealable:status==='DECIDED',
    canReply:['IN_REVIEW','WAITING'].includes(status),
    events:list.filter(e=>e.position<before && e.kind!=='CLAIM').slice(-25)}
}
// Only the DOM and network are stand-ins. Exercise the shipped view,
// version comparison, retry and submit together in the same context.
function setup(...responses:(ReturnType<typeof page>|Error)[]) {
  const reads:unknown[]=[],writes:unknown[]=[]
  type Fixture={
    openCase:(key:string,before?:number)=>Promise<void>
    detail:()=>void
    send:()=>Promise<void>
    t:{retry:string}
    retry:()=>void
    pending:Promise<void>
    current:ReturnType<typeof page>
    form?:boolean
    message:string
    writeKey?:string
    lastPayload?:string
    listing?:unknown[]
    older:()=>Promise<void>
    review:()=>Promise<void>
    writeError?:Error
  }
  const ctx={selected:'predmeti',listing:[],current:page(),message:draft,lastPayload:'prior',writeKey:'prior',
    delivered:null,crypto:{randomUUID:()=>'new-key'},show(){},render(){},
    t:{stale:'STALE',retry:'RETRY'},panel:{append(){}},node:()=>({append(){}}),stamp(){},
    decisionLines:()=>[],caseStatus(){},eventTitle(){},compose(){ctx.form=true},
    button(label:string,fn:()=>void){if(label===ctx.t.retry) ctx.retry=fn},run(fn:()=>Promise<void>){ctx.pending=fn()},
    async rpc(op:string,body:Record<string,unknown>,key?:string){
      if(op!=='read'){if(ctx.writeError) throw ctx.writeError; writes.push([op,body.version,body.text,key]); return {id}}
      reads.push([body.caseId,body.before])
      assert(responses.length)
      const next=responses.shift()
      if(next instanceof Error) throw next
      return next
    }} as unknown as Fixture
  runInNewContext(code,ctx,{timeout:250})
  ctx.older=()=>ctx.openCase(id,3)
  ctx.review=async()=>{
    assert.equal(ctx.message,'')
    assert.equal(ctx.writeKey,undefined)
    assert.equal(ctx.lastPayload,undefined)
    ctx.detail()
    assert(!ctx.form && ctx.retry)
    await ctx.send()
    assert.equal(writes.length,0)
    ctx.retry()
    await ctx.pending
    assert.deepEqual(reads,[[id,3],[id,undefined]])
    assert.equal(writes.length,0)
  }
  return Object.assign(ctx,{reads,writes})
}
test('same case and version keep draft, text and write key',async()=>{
  const c=setup(page('IN_REVIEW',3))
  await c.older()
  assert.equal(c.current.events.length,26)
  assert.equal(c.current.events.at(-1)!.position,27)
  assert.equal(c.message,draft)
  assert.equal(c.writeKey,'prior')
  assert.equal(c.writes.length,0)
})
for(const [status,event] of [['WAITING','REQUEST'],['DECIDED','DECIDE'],['IN_REVIEW','COMMENT']] as const){
  test('fresh review before '+event,async()=>{
    const c=setup(page(status,3,event),page(status,Infinity,event))
    await c.older()
    await c.review()
    assert.equal(c.current.events.at(-1)!.text,'NOVO')
    if(event==='DECIDE'){
      assert.equal(c.message,'')
      c.message='Poseban tekst žalbe'
    } else assert.equal(c.message,draft)
    await c.send()
    assert.deepEqual(c.writes,[[event==='DECIDE'?'appeal':'reply',28,event==='DECIDE'?'Poseban tekst žalbe':draft,'new-key']])
  })
}
test('new case via normal navigation never receives old draft',async()=>{
  const c=setup({...page('DECIDED'),id:'B'})
  await c.openCase('B')
  assert.equal(c.current.id,'B')
  assert.equal(c.message,'')
  assert.equal(c.writeKey,undefined)
})
test('mismatched id from older read never renders',async()=>{
  const c=setup({...page('IN_REVIEW',3),id:'B'})
  await assert.rejects(c.older(),/UNAVAILABLE/)
  assert(!c.current && !c.listing && !c.message)
  assert.equal(c.writes.length,0)
})
test('permission withdrawn without a version change',async()=>{
  const revoked={...page('DECIDED'),appealable:false}
  const c=setup({...revoked,events:[{position:1,kind:'OPEN',text:''}]},revoked)
  c.current=page('DECIDED')
  await c.older()
  await c.review()
  assert(!c.current.appealable && !c.message)
  c.message=draft
  await c.send()
  assert.equal(c.writes.length,0)
})
test('decision during explicit reload also clears old reply',async()=>{
  const c=setup(page('WAITING',3,'REQUEST'),page('DECIDED',Infinity,'DECIDE'))
  await c.older()
  await c.review()
  assert(!c.message && c.current.appealable)
})
test('denied read removes history and draft',async()=>{
  const c=setup(Object.assign(new Error('UNAVAILABLE'),{known:true}))
  await assert.rejects(c.older(),/UNAVAILABLE/)
  assert(!c.current && !c.listing && !c.message && !c.writeKey && !c.lastPayload)
})
test('temporary failure keeps the original case and pending key',async()=>{
  const c=setup(new Error('UNAVAILABLE')), old=c.current
  await assert.rejects(c.older(),/UNAVAILABLE/)
  assert.equal(c.current,old)
  assert.equal(c.message,draft)
  assert.equal(c.writeKey,'prior')
})
test('result arriving after a switch cannot replace a newer case',async()=>{
  const c=setup(page('WAITING',3,'REQUEST'))
  const p=c.older(), next={...page(),id:'B'}
  c.current=next
  c.message='NEW'
  await p
  assert.equal(c.current,next)
  assert.equal(c.message,'NEW')
})
test('revocation on explicit reload clears the held draft',async()=>{
  const c=setup(page('WAITING',3,'REQUEST'),Object.assign(new Error('UNAVAILABLE'),{known:true}))
  await c.older()
  await assert.rejects(c.review(),/UNAVAILABLE/)
  assert(!c.current && !c.listing && !c.message && !c.writeKey && !c.lastPayload)
  assert.equal(c.writes.length,0)
})

test('a stale send requires review and cannot turn the reply into an appeal',async()=>{
  const c=setup(page('DECIDED',Infinity,'DECIDE'))
  c.writeError=Object.assign(new Error('STALE'),{known:true})
  await assert.rejects(c.send(),/STALE/)
  assert(!c.writeKey && !c.message)
  c.detail()
  assert(!c.form && c.retry)
  c.writeError=undefined
  await c.send()
  assert.equal(c.writes.length,0)
  c.retry()
  await c.pending
  assert(!c.message && c.current.appealable)
  assert.equal(c.writes.length,0)
})
