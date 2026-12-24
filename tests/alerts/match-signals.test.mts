import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { QueryClient } from '@tanstack/react-query'
import ts from 'typescript'
import { Revisions } from '../../src/auth/revisions.ts'

const owner = 'recipient'
const views = [
  ['home.feed',{}], ['tasks.search','discovery',{forMe:true,map:true}],
  ['alerts.list',owner], ['alerts.unread',{navigation:true}],
]
const device = ['alerts.device',owner]

test('one task revision covers recommendations, map, inbox and counter without rechecking the device',()=>{
  const stream = new Revisions(owner,11)
  const update = {user_id:owner,topic:'tasks',ref:'task',revision:12}
  assert.ok(stream.accept(update))
  const relevant = stream.drain()!
  for (const key of views) assert.ok(relevant(key))
  assert.equal(relevant(device),false)
  assert.equal(stream.accept(update),false)
  assert.equal(stream.drain(),undefined)
})

test('an unavailable notification retires stale listings, while a network error preserves them',()=>{
  const source = readFileSync(new URL('../../src/alerts/runtime.ts',import.meta.url),'utf8')
  const js = ts.transpileModule(source,{compilerOptions:{
    target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,
  }}).outputText
  const api = {} as typeof import('../../src/alerts/runtime.ts')
  class Failure extends Error { get code() { return this.message } }
  Function('exports','require',js)(api,(name:string)=>name==='@/data/rpc'?{Failure}:{})
  const cache = new QueryClient({defaultOptions:{queries:{gcTime:Infinity,retry:false}}})
  const unrelated = [device,['alerts.list','another'],['account.self',{}]]
  for (const key of [...views,...unrelated]) cache.setQueryData(key,{})
  try {
    api.refreshInbox(cache,owner,new Failure('NETWORK'))
    for (const key of views) assert.equal(cache.getQueryState(key)?.isInvalidated,false)
    api.refreshInbox(cache,owner,new Failure('UNAVAILABLE'))
    for (const key of views) assert.equal(cache.getQueryState(key)?.isInvalidated,true)
    for (const key of unrelated) assert.equal(cache.getQueryState(key)?.isInvalidated,false)
  } finally { cache.clear() }
})
