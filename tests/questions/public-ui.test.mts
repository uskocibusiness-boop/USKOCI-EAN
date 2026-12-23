import test from 'node:test'
import assert from 'node:assert/strict'
import { normalText, prepare, questionCursor, questionRows, receiptMatches, refreshTail, writable, type Question } from '../../src/questions/model.ts'
import { parseQuestion } from '../../supabase/functions/questions/handler.ts'

const id = (n:number) => '00000000-0000-4000-8000-' + String(n).padStart(12,'0')
const uuid = /^[a-z0-9]{8}-(?:[a-z0-9]{4}-){3}[a-z0-9]{12}$/
const open = { id:id(1),version:4,mine:false,free:1,state:'OPEN' as const,closesAt:null }
const owner = { ...open,mine:true }
const entry: Question = {
  id:id(3),taskId:open.id,text:'Ima li lifta?',at:'2026-12-20T11:56:03.123456+00:00',
  mine:false,answer:null,answeredAt:null,canAnswer:true,
}

test('an embedded first page needs no second read until the list expands past the page boundary', () => {
  const first = Array.from({length:25},(_,i) => ({
    ...entry,id:id(i+100),at:'2026-12-20T11:56:03.1234'+(80-i)+'+00:00',
  }))
  assert.deepEqual(questionCursor(undefined,3),{})
  assert.equal(questionCursor([],3),null)
  assert.equal(questionCursor(first.slice(0,24),28),null)
  for (const limit of [3,8,13,18,23,25]) assert.equal(questionCursor(first,limit),null)
  assert.deepEqual(questionCursor(first,28),{before:'2026-12-20T11:56:03.123456+00:00'})
  assert.deepEqual(questionRows(open.id,first,[first[24]!,{ ...entry,taskId:id(99) },entry]),[...first,entry])
  assert.deepEqual(questionRows(open.id,undefined,[entry]),[entry])
  assert.equal(refreshTail(first),false)
  assert.equal(refreshTail(first,first[24]!.id),false)
  assert.equal(refreshTail(first,entry.id),true)
  assert.equal(refreshTail(undefined),true)
})

test('embedded and paged questions project only public fields, even for older responses',()=>{
  const legacy={...entry,authorId:id(4),author:{id:id(4),name:'Private',avatarId:id(5),rating:5,reviews:18}}
  const neutral={...entry,id:id(6),author:{name:'Pitanje',avatarId:null}}
  for(const items of [questionRows(open.id,[legacy],[neutral]),questionRows(open.id,undefined,[legacy,neutral])]) {
    assert.deepEqual(items,[entry,{...entry,id:id(6)}])
  }
})

test('public form only offers the right action on a current visible job', () => {
  assert.equal(writable(open),true)
  assert.equal(writable(owner),false)
  assert.equal(writable(open,entry),false)
  assert.equal(writable(owner,entry),true)
  assert.equal(writable({ ...open,free:0 }),false)
  assert.equal(writable({ ...open,state:'EXPIRED' }),false)
  assert.equal(writable({ ...open,closesAt:entry.at },undefined,Date.parse(entry.at)),false)
  for (const row of [{ ...entry,canAnswer:false },{ ...entry,answer:'Da.' },{ ...entry,taskId:id(2) },{ ...entry,mine:true }]) {
    assert.equal(writable(owner,row),false)
  }
})

test('only normalized public content reaches the question endpoint and a lost reply reuses the same request', () => {
  let ids = 0
  const next = () => id(++ids + 100)
  const task = { ...open,exactPlaces:[{ note:'Private entry code' }],owner:{ name:'Test' } }
  const text = '  Ima  li\n lifta?  '
  const initial = prepare(task,undefined,text,next)
  assert.ok('body' in initial)
  assert.deepEqual(initial.body,{requestId:id(101),taskId:open.id,version:4,text:'Ima li lifta?'})
  assert.deepEqual(parseQuestion(initial.body,uuid),initial.body)
  assert.deepEqual(prepare({ ...open,version:5 },undefined,normalText(text),next,initial.body),initial)
  assert.deepEqual(prepare(open,undefined,'Drugo pitanje?',next,initial.body),{code:'REQUEST_REUSED'})
  assert.deepEqual(prepare(owner,entry,text,next,initial.body),{code:'REQUEST_REUSED'})
  assert.equal(ids,1)
  const reply = prepare(owner,entry,'Da, lift radi.',next)
  assert.ok('body' in reply)
  assert.deepEqual(parseQuestion(reply.body,uuid),reply.body)
  assert.equal(receiptMatches(reply.body,{id:entry.id}),true)
  assert.equal(receiptMatches(reply.body,{id:open.id}),false)
  assert.equal(receiptMatches(reply.body,{}),false)
})

test('voluntary contacts stay intact, addresses cannot start publication and code point limits match the endpoint', () => {
  const fail = ():string => {throw Error('no new request expected')}
  for (const text of ['Kontakt osoba@example.com','Pozovite 064 123 4567','Kontakt @primer']) {
    const request = prepare(open,undefined,text,() => id(7))
    assert.ok('body' in request)
    assert.equal(request.body.text,text)
    assert.deepEqual(parseQuestion(request.body,uuid),request.body)
  }
  assert.deepEqual(prepare(owner,entry,'Ulica Primer 15',fail),{code:'PUBLIC_PRIVATE_ADDRESS'})
  assert.deepEqual(prepare(open,undefined,'a'.repeat(501),fail),{code:'INVALID_INPUT'})
  assert.deepEqual(prepare(owner,entry,'a'.repeat(1001),fail),{code:'INVALID_INPUT'})
  const max = prepare(open,undefined,'a'.repeat(499)+'😀',() => id(5))
  assert.ok('body' in max)
  assert.deepEqual(parseQuestion(max.body,uuid),max.body)
  const answer = prepare(owner,entry,'s\u030C'.repeat(1000),() => id(6))
  assert.ok('body' in answer)
  assert.deepEqual(parseQuestion(answer.body,uuid),answer.body)
})
