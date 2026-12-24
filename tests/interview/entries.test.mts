import test from 'node:test'
import assert from 'node:assert/strict'
import { chunkedStorage } from '../../src/data/secure-storage.ts'
import { createEntries, type Journal } from '../../src/interview/entries.ts'

const input = {text:'Потребно је кречење. '.repeat(65),version:0,fromServer:false}
const op:Journal = {kind:'interview',packet:{requestId:'one',draftId:'first',role:'NEED',
  version:0,text:input.text,chatMediaIds:['photo1','photo2']}}
function fixture() {
  let time = 0
  const memory = new Map<string,string>()
  const vault = chunkedStorage({
    async getItem(k) {return memory.get(k) ?? null},
    async setItem(k,v) {memory.set(k,v)},
    async removeItem(k) {memory.delete(k)},
  })
  const entries = createEntries(vault,()=>time)
  return {entries,vault,memory,scope:entries.scope('a','NEED'),advance:()=>{ time+=24*3600_000 }}
}

test('device history uses the same private draft and expiry without putting its caption in the index',async()=>{
  const {scope,vault,advance}=fixture()
  await scope.compose('first',input)
  assert.ok(await scope.archive('first'))
  assert.equal((await scope.localConversations())[0].title,input.text.slice(0,100))
  assert.ok(!(await vault.getItem('draft.a.NEED.index'))?.includes('Потребно'))
  advance()
  assert.deepEqual(await scope.localConversations(),[])
  assert.equal(await scope.load('first'),undefined)
})

test('unsent input is private to the account, role and explicit draft, without an outgoing receipt',async()=>{
  const {entries,scope,vault} = fixture()
  assert.equal(await scope.compose('first',input),true)
  assert.equal(await scope.compose('second',{...input,text:'drugi'}),true)
  assert.equal((await scope.load())?.input?.text,'drugi')
  assert.equal((await scope.load('first'))?.operation,undefined)
  assert.equal((await scope.load('first'))?.input?.text,input.text)
  assert.equal((await createEntries(vault,()=>1).scope('a','NEED').load('first'))?.input?.text,input.text)
  assert.equal(await scope.load('unrelated'),undefined)
  assert.equal(await entries.scope('a','WORKER').load(),undefined)
  assert.equal(await entries.scope('b','NEED').load('first'),undefined)
  await assert.rejects(scope.load('..last'),/INTERVIEW_DRAFT/)
  await assert.rejects(scope.load('index'),/INTERVIEW_DRAFT/)
})
test('a slow vault saves only the latest waiting edit before the durable send receipt',async()=>{
  const {vault}=fixture()
  let release!:()=>void, started!:()=>void
  const wait=new Promise<void>(resolve=>{release=resolve})
  const writing=new Promise<void>(resolve=>{started=resolve})
  const saved:string[]=[]
  const scope=createEntries({...vault,async setItem(key,value) {
    if (key.endsWith('.first')) {
      const entry=JSON.parse(value)
      saved.push(entry.input?.text ?? entry.operation.packet.text)
      if (saved.length===1) { started(); await wait }
    }
    await vault.setItem(key,value)
  }}).scope('a','NEED')
  const first=scope.compose('first',{...input,text:'A'})
  await writing
  const edits=Array.from({length:32},(_,i)=>scope.compose('first',{...input,text:'A'.repeat(i+2)}))
  const receipt:Journal={kind:'interview',packet:{...op.packet,chatMediaIds:undefined,text:'A'.repeat(33)}}
  const sent=scope.begin(receipt)
  const later=scope.compose('first',input)
  release()
  assert.ok((await Promise.all([first,...edits,sent])).every(Boolean))
  assert.equal(await later,false)
  assert.deepEqual(saved,['A',receipt.packet.text,receipt.packet.text])
  assert.equal((await scope.load())?.operation?.kind,'interview')
})

test('a waiting caption can only replace text for the very same attachments, focus and recovery',async()=>{
  const {scope}=fixture()
  const first={...input,chatMediaIds:['one'],focus:{field:'description' as const},restoredRequestId:'previous'}
  const second={...first,text:'Novo'}
  const changed={...second,chatMediaIds:['two']}
  const focused={...changed,focus:{field:'description' as const}}
  const edited={...focused,restoredRequestId:undefined}
  const a=scope.compose('first',first)
  const b=scope.compose('first',second)
  const c=scope.compose('first',changed)
  const d=scope.compose('first',focused)
  const e=scope.compose('first',edited)
  assert.equal(a,b)
  assert.notEqual(b,c)
  assert.notEqual(c,d)
  assert.notEqual(d,e)
  assert.ok((await Promise.all([a,b,c,d,e])).every(Boolean))
  assert.deepEqual((await scope.load())?.input,{...input,text:'Novo',chatMediaIds:['two'],focus:edited.focus})
  assert.equal(await scope.compose('first',first,second),false)
  assert.deepEqual((await scope.load())?.input?.chatMediaIds,['two'])
})

test('waiting writes keep read order, screen ownership, versions and private photo checks',async()=>{
  const {entries,scope}=fixture()
  const other=entries.scope('a','NEED')
  const a=scope.compose('first',input)
  const snapshot=scope.load('first')
  const b=scope.compose('first',{...input,text:'B'})
  const c=other.compose('first',{...input,text:'C'})
  const version={...input,version:2,fromServer:true}
  const newer=scope.compose('first',version)
  const older=scope.compose('first',{...version,version:1})
  const photo={...version,chatMediaIds:['photo']}
  const add=scope.compose('first',photo,version)
  const stale=scope.compose('first',version,version)
  assert.equal((await snapshot)?.input?.text,input.text)
  assert.notEqual(b,c)
  assert.deepEqual(await Promise.all([a,b,c,newer,older,add,stale]),[true,true,true,true,false,true,false])
  assert.deepEqual((await scope.load())?.input,photo)
})

test('one owner wins, then a delayed ACK or input from another screen cannot erase the newer request',async()=>{
  const {scope,entries} = fixture()
  const other = entries.scope('a','NEED')
  const next:Journal = {kind:'interview',packet:{...op.packet,requestId:'two',version:1}}
  assert.deepEqual(await Promise.all([scope.begin(op),other.begin(next),scope.compose('first',input)]),[true,false,false])
  assert.equal(await other.begin(op,true),true)
  assert.equal(await scope.begin({...op,packet:{...op.packet,text:'izmena'}},true),false)
  assert.equal(await scope.settle(op),true)
  assert.equal(await other.begin(next),true)
  assert.equal(await scope.settle(op,input),false)
  assert.deepEqual((await scope.load())?.operation,next)
  assert.equal(await other.settle(next,input),true)
  assert.deepEqual((await scope.load())?.input,input)
  await scope.detach('first')
  assert.equal(await scope.load(),undefined)
  assert.deepEqual((await scope.load('first'))?.input,input)
})
test('explicit deletion and account closure revoke pending writes before delayed screen cleanup',async()=>{
  const {scope,entries,vault,memory} = fixture()
  await scope.begin(op)
  await scope.compose('second',input)
  const work = entries.scope('a','WORKER')
  await work.compose('work',input)
  await vault.setItem('draft.a.WORKER.last','legacy')
  await vault.setItem('draft.a.WORKER.legacy',JSON.stringify({operation:op,at:0}))
  await scope.forget('first')
  assert.equal(await scope.settle(op,input),false)
  assert.equal(await scope.compose('first',input),false)
  assert.equal(await vault.getItem('draft.a.NEED.first'),null)
  const erased = entries.forgetAccount('a')
  assert.equal(scope.valid('second'),false)
  assert.equal(work.valid('work'),false)
  await erased
  assert.equal(await scope.compose('second',input),false)
  assert.equal(memory.size,0)
  assert.equal(await entries.scope('a','WORKER').load(),undefined)
})
test('legacy journal expires after a day and an expired pending request cannot replay',async()=>{
  const {scope,vault,advance} = fixture()
  await vault.setItem('draft.a.NEED.last','first')
  await vault.setItem('draft.a.NEED.first',JSON.stringify({operation:op,at:0}))
  assert.deepEqual((await scope.load())?.operation,op)
  await scope.compose('second',input)
  advance()
  assert.equal(await scope.begin(op,true),false)
  assert.equal(await scope.load(),undefined)
  assert.equal(await scope.load('first'),undefined)
  assert.equal(await vault.getItem('draft.a.NEED.first'),null)
})
test('expired input outside the active draft is purged without discarding recent input',async()=>{
  const {scope,vault,advance} = fixture()
  await scope.compose('first',input)
  advance()
  await scope.compose('second',input)
  assert.equal((await scope.load())?.id,'second')
  assert.equal(await vault.getItem('draft.a.NEED.first'),null)
})
test('a late failure stays in its own draft and cannot take over a different active draft',async()=>{
  const {scope}=fixture()
  await scope.begin(op)
  await scope.compose('second',{...input,text:'Aktivno'})
  await scope.settle(op,input)
  assert.equal((await scope.load())?.id,'second')
  assert.equal((await scope.load('first'))?.input?.text,input.text)
})
test('a detached legacy receipt is still erased at sign-out',async()=>{
  const {scope,vault,entries}=fixture()
  await vault.setItem('draft.a.NEED.last','first')
  await vault.setItem('draft.a.NEED.first',JSON.stringify({operation:op,at:0}))
  await scope.load()
  await scope.detach('first')
  await entries.forgetAccount('a')
  assert.equal(await vault.getItem('draft.a.NEED.first'),null)
})

test('an edit in server history cannot strand the only local first turn on restart',async()=>{
  for (const saved of ['text','attachments','receipt','legacy'] as const) {
    for (const clear of [false,true]) {
      const {scope,vault}=fixture()
      if (saved==='receipt') await scope.begin(op)
      else if (saved==='legacy') {
        await vault.setItem('draft.a.NEED.last','first')
        await vault.setItem('draft.a.NEED.first',JSON.stringify({operation:op,at:0}))
      } else await scope.compose('first',saved==='text' ? input : {...input,text:'',chatMediaIds:['photo1']})
      const history={text:'Edited',version:3,fromServer:true}
      await scope.compose('named',history)
      if (clear) await scope.compose('named')
      const reopened=createEntries(vault,()=>1).scope('a','NEED')
      const first=await reopened.load()
      assert.equal(first?.id,'first')
      if (saved==='receipt'||saved==='legacy') assert.deepEqual(first?.operation,op)
      if (saved==='attachments') assert.deepEqual(first?.input?.chatMediaIds,['photo1'])
      if (saved==='text') assert.equal(first?.input?.text,input.text)
      assert.deepEqual((await reopened.load('named'))?.input,clear ? undefined : history)
    }
  }
})

test('a local first turn yields to a later edit after detach, expiry or acknowledgement',async()=>{
  for (const release of ['detach','expiry','done','delete'] as const) {
    const {scope,vault,advance}=fixture()
    await scope.begin(op)
    if (release==='detach') await scope.detach('first',op)
    if (release==='expiry') advance()
    if (release==='done') await scope.settle(op)
    if (release==='delete') await scope.forget('first')
    await scope.compose('named',{text:'Later',version:1,fromServer:true})
    const data=createEntries(vault,()=>release==='expiry'?24*3600_000:1).scope('a','NEED')
    assert.equal((await data.load())?.id,'named')
  }
})

test('the send journal reads each native pointer once and older clients still resume and erase it',async()=>{
  const data=new Map<string,string>()
  const reads:string[]=[]
  const raw={
    async getItem(key:string) { reads.push(key); return data.get(key)??null },
    async setItem(key:string,value:string) { data.set(key,value) },
    async removeItem(key:string) { data.delete(key) },
  }
  const vault=chunkedStorage(raw,k=>k.startsWith('draft.'))
  const book=createEntries(vault).scope('a','NEED')
  const packet:Journal={kind:'interview',packet:{draftId:'first',requestId:'one',role:'NEED',version:0,text:'Dopuna'}}
  const keys=['first','index','last'].map(k=>'draft.a.NEED.'+k)
  assert.equal(await book.begin(packet),true)
  assert.deepEqual(reads.sort(),keys)
  const older=createEntries(chunkedStorage(raw))
  assert.deepEqual((await older.scope('a','NEED').load())?.operation,packet)
  assert.equal(await book.settle(packet),true)
  assert.equal(data.size,2) // The empty index and its one part remain until sign-out.
  assert.equal(await book.compose('first',{...input,text:packet.packet.text}),true)
  reads.length=0
  assert.equal(await book.begin(packet),true)
  assert.deepEqual(reads.filter(k=>keys.includes(k)).sort(),keys)
  assert.equal(await book.begin(packet,true),true)
  await older.forgetAccount('a')
  assert.equal(data.size,0)
})

test('a failed multi-part receipt preserves the last complete editor across a vault restart',async()=>{
  const data=new Map<string,string>()
  let blocked=false
  const raw={
    async getItem(key:string) { return data.get(key)??null },
    async setItem(key:string,value:string) {
      if (blocked && key==='draft.a.NEED.first.1.1') throw Error('SUSPENDED')
      data.set(key,value)
    },
    async removeItem(key:string) { data.delete(key) },
  }
  const book=()=>createEntries(chunkedStorage(raw,k=>k.startsWith('draft.'))).scope('a','NEED')
  const current=book()
  const editor={...input,text:'a'.repeat(400)}
  const send:Journal={kind:'interview',packet:{...op.packet,text:editor.text}}
  assert.equal(await current.compose('first',editor),true)
  blocked=true
  await assert.rejects(current.begin(send),/SUSPENDED/)
  const old=await book().load()
  assert.equal(old?.operation,undefined)
  assert.deepEqual(old?.input,editor)
  blocked=false
  assert.equal(await current.begin(send),true)
  assert.deepEqual((await book().load())?.operation,send)
})

test('each editor snapshot reads each draft header once and forgets it before the next edit',async()=>{
  const data=new Map<string,string>()
  const reads:string[]=[]
  const vault=chunkedStorage({
    async getItem(key){reads.push(key);return data.get(key)??null},
    async setItem(key,value){data.set(key,value)},
    async removeItem(key){data.delete(key)},
  },key=>key.startsWith('draft.'))
  const book=createEntries(vault).scope('a','NEED')
  const keys=['first','index','last'].map(k=>'draft.a.NEED.'+k)
  for (const text of ['Prvo','Drugo',input.text,'Kratko']) {
    reads.length=0
    assert.equal(await book.compose('first',{...input,text}),true)
    assert.deepEqual(reads.filter(key=>keys.includes(key)).sort(),keys)
    assert.equal((await book.load())?.input?.text,text)
  }
})

test('a failed index check cannot race its pending pointer read with erasure or another edit',async()=>{
  const data=new Map<string,string>()
  const gate=Promise.withResolvers<void>()
  let fail=false, reading=false, progressed=false
  const vault=chunkedStorage({
    async getItem(key){
      if (fail && key==='draft.a.NEED.index') throw Error('index unavailable')
      if (fail && key==='draft.a.NEED.last') {
        reading=true
        await gate.promise
        reading=false
      } else if (!fail && reading) progressed=true
      return data.get(key)??null
    },
    async setItem(key,value){if (reading) progressed=true;data.set(key,value)},
    async removeItem(key){if (reading) progressed=true;data.delete(key)},
  },key=>key.startsWith('draft.'))
  const entries=createEntries(vault), book=entries.scope('a','NEED')
  await book.compose('first',input)
  fail=true
  try {
    await assert.rejects(book.begin(op),/index unavailable/)
    assert.equal(reading,true)
    fail=false
    const erase=entries.forgetAccount('a')
    assert.equal(book.valid('first'),false)
    await new Promise<void>(resolve=>setImmediate(resolve))
    assert.equal(progressed,false)
    gate.resolve()
    await erase
    assert.equal(await book.compose('first',input),false)
    assert.equal(data.size,0)
  } finally {gate.resolve()}
})
