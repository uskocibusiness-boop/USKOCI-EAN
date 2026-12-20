import test from 'node:test'
import assert from 'node:assert/strict'
import { normalText, prepare, receiptMatches, writable, type Question } from '../../src/questions/model.ts'
import { parseQuestion } from '../../supabase/functions/questions/handler.ts'

const id = (n:number) => '00000000-0000-4000-8000-' + String(n).padStart(12,'0')
const uuid = /^[a-z0-9]{8}-(?:[a-z0-9]{4}-){3}[a-z0-9]{12}$/
const open = { id:id(1),version:4,mine:false,free:1,state:'OPEN' as const,closesAt:null }
const owner = { ...open,mine:true }
const entry: Question = {
  id:id(3),taskId:open.id,text:'Ima li lifta?',at:'2026-12-20T11:56:03.123456+00:00',
  author:{id:id(4),name:'Test',avatarId:null,rating:null,reviews:0},mine:false,answer:null,answeredAt:null,canAnswer:true,
}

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

test('private details cannot start publication and code point limits match the endpoint', () => {
  const fail = ():string => {throw Error('no new request expected')}
  assert.deepEqual(prepare(open,undefined,'Kontakt osoba@example.com',fail),{code:'PUBLIC_CONTACT'})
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
