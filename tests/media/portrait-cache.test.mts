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

function portraitApi(){
  const code=ts.transpileModule(readFileSync(new URL('../../src/data/requests.ts',import.meta.url),'utf8'),{
    compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022},
  }).outputText
  const exports={} as typeof import('../../src/data/requests.ts')
  new Function('exports','require',code)(exports,()=>({Failure:Error}))
  return exports
}

test('a confirmed change or removal also reaches the previous task without exposing hidden portraits',async()=>{
  const exports=portraitApi()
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

test('only exact old portrait previews are cleared and refreshed, without granting replacements',async()=>{
  const api=portraitApi()
  for(const next of ['new',null]){
    const client=new QueryClient()
    const pages=(item:unknown)=>({pages:[[item]],pageParams:[{}]})
    const faces=(avatarId:string|null)=>[{initial:'A',avatarId},{initial:'A',avatarId:'other'},{initial:null,avatarId:null}]
    const task=(id:string|null)=>({id:'task',pendingApplicants:faces(id)})
    const group=(id:string|null)=>({id:'card',ownerSummary:{people:faces(id)}})
    const day=(id:string|null)=>({id:'agreement',person:'Ana',avatarId:id})
    const list=['agreements.list',{byTask:true},'pages']
    const feed=['home.feed',{byTask:true}]
    const mine=['tasks.mine',{active:true},'pages']
    const schedule=['schedule.list',{scope:'DAY'},'pages']
    const detail=['applications.get',{id:'app'}]
    const untouched=['agreements.list',{byTask:true,active:false},'pages']
    const old=pages(group('photo'))
    try{
      // The previews precede any direct evidence of an owner's identity.
      client.setQueryData(list,old,{updatedAt:7})
      client.setQueryData(feed,{tasks:[task('photo')],agreements:[group('photo')]})
      client.setQueryData(mine,pages(task('photo')))
      client.setQueryData(schedule,pages(day('photo')))
      client.setQueryData(untouched,pages(group('other')))
      api.reconcilePortrait(client,'a',next)
      assert.equal(client.getQueryData(list),old)
      assert.equal(client.getQueryState(list)?.isInvalidated,false)
      client.setQueryData(detail,{worker:{id:'a',avatarId:'photo'}})
      api.reconcilePortrait(client,'a',next)
      assert.deepEqual(client.getQueryData(detail),{worker:{id:'a',avatarId:next}})
      assert.deepEqual(client.getQueryData(list),pages(group(null)))
      assert.deepEqual(client.getQueryData(feed),{tasks:[task(null)],agreements:[group(null)]})
      assert.deepEqual(client.getQueryData(mine),pages(task(null)))
      assert.deepEqual(client.getQueryData(schedule),pages(day(null)))
      assert.equal(client.getQueryState(list)?.dataUpdatedAt,7)
      assert.deepEqual(old,pages(group('photo')))
      assert.deepEqual(client.getQueryData(untouched),pages(group('other')))
      assert.deepEqual(client.getQueryCache().findAll({predicate:q=>q.state.isInvalidated}).map(q=>q.queryKey),
        [list,feed,mine,schedule])
    }finally{client.clear()}
  }
})
