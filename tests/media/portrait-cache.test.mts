import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { QueryClient } from '@tanstack/react-query'
import ts from 'typescript'
import { photoPool } from '../../src/media/photo-pool.ts'

test('retiring a portrait preserves other native readers and never retires a replacement', async () => {
  let serial = 0
  const disposed:number[] = []
  const pool = photoPool(async () => ++serial, n => disposed.push(n))
  const one = pool.open('face','viewer')
  const two = pool.open('face','viewer')
  const original = await one.file
  assert.equal(await two.file,original)
  pool.forget('face','viewer',original)
  one.close()
  await Promise.resolve()
  assert.deepEqual(disposed,[])
  assert.equal(pool.portrait('face','viewer'),undefined)
  const next = pool.open('face','viewer')
  assert.equal(await next.file,2)
  pool.forget('face','viewer',original)
  assert.equal(pool.portrait('face','viewer'),2)
  two.close()
  assert.deepEqual(disposed,[1])
  next.close()
  pool.releaseIdle()
  await Promise.resolve()
  assert.deepEqual(disposed,[1,2])
})

test('an abandoned queue does not block the next visible portrait', async () => {
  let finish!:()=>void
  const hold = new Promise<void>(resolve=>{finish=resolve})
  const started:string[]=[]
  const pool=photoPool(async id=>{started.push(id);await hold;return id},()=>{})
  const old=Array.from({length:12},(_,i)=>pool.open('face'+i,'viewer'))
  old.forEach(x=>x.close())
  const fresh=pool.open('other','viewer')
  const held=pool.open('face0','viewer')
  finish()
  await Promise.allSettled(old.map(x=>x.file))
  assert.equal(await fresh.file,'other')
  assert.equal(await held.file,'face0')
  assert.deepEqual(started,['face0','face1','face2','other'])
  fresh.close()
  held.close()
  pool.clear()
})

test('idle portraits obey both the count and decoded memory limits',async()=>{
  for (const [bytes, limit] of [[100,20],[320*320*4,15]] as const) {
    const disposed:string[]=[]
    const pool=photoPool(async id=>id,id=>disposed.push(id),()=>bytes)
    for(let i=0;i<36;i++) {
      const lease=pool.open(String(i),'viewer')
      await lease.file
      lease.close()
    }
    await Promise.resolve()
    assert.equal(disposed.length,36-limit)
    assert.equal(pool.portrait('35','viewer'),'35')
    assert.equal(pool.portrait('35','other'),undefined)
    pool.releaseIdle()
    await Promise.resolve()
    assert.equal(disposed.length,36)
  }
})

test('a confirmed change or removal also reaches the previous task without exposing hidden portraits',async()=>{
  const code=ts.transpileModule(readFileSync(new URL('../../src/data/requests.ts',import.meta.url),'utf8'),{
    compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022},
  }).outputText
  const exports={} as typeof import('../../src/data/requests.ts')
  new Function('exports','require',code)(exports,()=>({Failure:Error}))
  const client=new QueryClient()
  const old={id:'a',avatarId:'photo',name:'Ana'}
  const other={...old,id:'b',avatarId:'other'}
  const hidden={...old,avatarId:null}
  const taskKey=['tasks.get',{id:'task'}]
  const listKey=['messages.list',{},'pages']
  const task={owner:old,assignee:other}
  const list={pages:[[{partner:old},{partner:other},{partner:hidden}]]}
  try {
    client.setQueryData(taskKey,task,{updatedAt:4})
    client.setQueryData(listKey,list)
    await client.invalidateQueries({queryKey:listKey,refetchType:'none'})
    for(const avatarId of ['new',null]) {
      exports.reconcilePortrait(client,'a',avatarId)
      const person={...old,avatarId}
      assert.deepEqual(client.getQueryData(taskKey),{owner:person,assignee:other})
      assert.deepEqual(client.getQueryData(listKey),{pages:[[{partner:person},{partner:other},{partner:hidden}]]})
      assert.equal(client.getQueryState(taskKey)?.dataUpdatedAt,4)
      assert.equal(client.getQueryState(listKey)?.isInvalidated,true)
      assert.equal(task.owner.avatarId,'photo')
    }
  } finally {client.clear()}
})
