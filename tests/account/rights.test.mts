import assert from 'node:assert/strict'
import test from 'node:test'
import { QueryClient, QueryObserver } from '@tanstack/react-query'
import { markClosing } from '../../src/account/closure.ts'
import { authorizeAccount, closureStatus, matchesEmail } from '../../src/data/account-action.ts'

const member = { id: 'first', email: 'Name@example.invalid' }
const session = { user: member, access_token: 'synthetic-first' }
const intent = { userId: member.id, email: '  name@example.invalid ', active: () => true }

test('uncertain closure on a restricted account needs a fresh owner check before reconfirmation', () => {
  const profile = { id:member.id,status:'SUSPENDED' }
  const limited = { userId:member.id,ready:false,profile }
  assert.equal(closureStatus(member.id,limited),'UNKNOWN')
  assert.equal(closureStatus(member.id,limited,true),'ACTIVE')
  assert.equal(closureStatus(member.id,{ ...limited,profile:{ ...profile,status:'ACTIVE' } },true),'ACTIVE')
  assert.equal(closureStatus(member.id,{ ...limited,profile:{ ...profile,status:'CLOSING' } },true),'CLOSING')
  assert.equal(closureStatus(member.id,{ ...limited,profile:{ ...profile,id:'other' } },true),'UNKNOWN')
  assert.equal(closureStatus(member.id,{ ...limited,profile:null },true),'UNKNOWN')
  assert.equal(closureStatus('other',limited,true),'UNKNOWN')
})

test('the entered address must belong to the currently selected account', () => {
  assert.equal(matchesEmail(intent.email, member.email), true)
  for (const address of ['', ' ', 'name+other@example.invalid', 'other@example.invalid']) {
    assert.equal(matchesEmail(address, member.email), false)
  }
  assert.equal(matchesEmail('', undefined), false)
})

test('a dismissed confirmation, logout or account change cannot dispatch a pending request', () => {
  function create(): { setHeader(name: string, value: string): void } { throw new Error('Unexpected RPC') }
  assert.equal(authorizeAccount(null, intent, create), undefined)
  assert.equal(authorizeAccount(session, { ...intent, active: () => false }, create), undefined)
  assert.equal(authorizeAccount(session, { ...intent, userId: 'second' }, create), undefined)
  assert.equal(authorizeAccount(session, { ...intent, email: 'other@example.invalid' }, create), undefined)
  assert.equal(authorizeAccount({ ...session, access_token: '' }, intent, create), undefined)
})

test('the SDK request stays bound to the checked session during a subsequent account switch', () => {
  let current = session
  const header = new Map<string, string>()
  const request = authorizeAccount(current, intent, () => ({
    setHeader: (name: string, value: string) => header.set(name, value),
  }))
  current = { user: { id: 'second', email: 'other@example.invalid' }, access_token: 'synthetic-second' }
  assert.ok(request)
  assert.equal(header.size, 1)
  assert.equal(header.get('Authorization'), 'Bearer ' + session.access_token)
  assert.notEqual(header.get('Authorization'), 'Bearer ' + current.access_token)
  assert.equal(authorizeAccount(current, { userId: member.id, active: () => true }, () => request), undefined)
})

test('an ambiguous reply never proves another account was closed or authorizes a second write', () => {
  const closing = { userId: member.id, ready: false, profile: { status: 'CLOSING' } }
  assert.equal(closureStatus(member.id, closing), 'CLOSING')
  assert.equal(closureStatus('second', closing), 'UNKNOWN')
  assert.equal(closureStatus(member.id, { ...closing, ready: true }), 'UNKNOWN')
  assert.equal(closureStatus(member.id, { ...closing, profile: null }), 'UNKNOWN')
  assert.equal(closureStatus(member.id, { ...closing, profile: { status: 'SUSPENDED' } }), 'UNKNOWN')
  assert.equal(closureStatus(member.id, { ...closing, profile: { status: 'ACTIVE' }, ready: true }), 'ACTIVE')
})

test('confirmed closure wins over an old response and a failed refetch without affecting another account',async()=>{
  const cache = new QueryClient({defaultOptions:{queries:{retry:false,networkMode:'always'}}})
  const queryKey=['account.self',{}]
  const active={userId:member.id,ready:true,profile:{id:member.id,status:'ACTIVE'},preferences:{}}
  cache.setQueryData(queryKey,active)
  const observer = new QueryObserver(cache,{queryKey,staleTime:120000,queryFn:()=>Promise.reject(new Error('offline'))})
  const unsubscribe=observer.subscribe(()=>{})
  try {
    // Invalidating alone retains stale account data while offline.
    await cache.invalidateQueries({queryKey:['account.self']})
    assert.equal(observer.getCurrentResult().isError,true)
    assert.deepEqual(cache.getQueryData(queryKey),active)
    markClosing(cache,'other')
    assert.deepEqual(cache.getQueryData(queryKey),active)
    let release!:()=>void
    const delayed=cache.fetchQuery({queryKey,queryFn:()=>new Promise(resolve=>{release=()=>resolve(active)})})
      .catch(()=>{})
    markClosing(cache,member.id)
    release()
    await delayed
    await observer.refetch()
    const expected={...active,ready:false,preferences:null,profile:{id:member.id,status:'CLOSING'}}
    assert.deepEqual(cache.getQueryData(queryKey),expected)
    assert.equal(closureStatus(member.id,expected),'CLOSING')
    cache.setQueryData(queryKey,{...active,profile:{id:'other',status:'ACTIVE'}})
    markClosing(cache,member.id)
    assert.equal(cache.getQueryData<typeof active>(queryKey)?.ready,true)
  } finally {
    unsubscribe()
    cache.clear()
  }
})

test('a first setup can only be reconfirmed after an explicit fresh null profile for this user',()=>{
  const fresh={userId:member.id,ready:false,profile:null,preferences:null}
  assert.equal(closureStatus(member.id,fresh,true,true),'UNFINISHED')
  assert.equal(closureStatus(member.id,fresh,true),'UNKNOWN')
  for (const changed of [
    {...fresh,userId:'other'},{...fresh,ready:true},{...fresh,preferences:{}},
    {...fresh,profile:{id:member.id,status:'ACTIVE'}},{...fresh,profile:{id:'other',status:'CLOSING'}},
    {...fresh,profile:{status:'CLOSING'}},
  ]) assert.equal(closureStatus(member.id,changed,true,true),'UNKNOWN')
  assert.equal(closureStatus(member.id,{...fresh,profile:{id:member.id,status:'CLOSING'}},true,true),'CLOSING')
})

test('a confirmed unfinished closure wins over an earlier read and failed sign-out without inventing a profile',async()=>{
  const cache=new QueryClient({defaultOptions:{queries:{retry:false,networkMode:'always'}}})
  const queryKey=['account.self',{}]
  const fresh={userId:member.id,ready:false,profile:null,preferences:null}
  cache.setQueryData(queryKey,fresh)
  const observer=new QueryObserver(cache,{queryKey,staleTime:120000,queryFn:()=>Promise.reject(Error('offline'))})
  const unsubscribe=observer.subscribe(()=>{})
  try {
    markClosing(cache,'other',true)
    markClosing(cache,member.id)
    assert.deepEqual(cache.getQueryData(queryKey),fresh)
    let release!:()=>void
    const slow=cache.fetchQuery({queryKey,queryFn:()=>new Promise(resolve=>{release=()=>resolve(fresh)})}).catch(()=>{})
    markClosing(cache,member.id,true)
    release()
    await slow
    await observer.refetch()
    assert.equal(observer.getCurrentResult().isError,true)
    assert.deepEqual(cache.getQueryData(queryKey),{...fresh,closureAccepted:true})
    const active={...fresh,ready:true,profile:{id:member.id,status:'ACTIVE'}}
    cache.setQueryData(queryKey,active)
    markClosing(cache,member.id,true)
    assert.deepEqual(cache.getQueryData(queryKey),active)
  } finally { unsubscribe();cache.clear() }
})
