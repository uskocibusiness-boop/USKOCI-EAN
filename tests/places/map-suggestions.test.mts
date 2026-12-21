import assert from 'node:assert/strict'
import test from 'node:test'
import { deadlineAlarm, mapLookups, pastDeadline, suggestedCity } from '../../src/interview/map-suggestions.ts'

const wait = (ms:number) => new Promise<void>(ok=>setTimeout(ok,ms))
const point = {latitude:45.25,longitude:19.84}

test('only the most recent confirmed gesture can change the displayed location',async()=>{
  const queue=mapLookups()
  const seen:string[]=[]
  let late:(val:string)=>void=()=>{}
  const first=new Promise<string>(ok=>{late=ok})
  const accept=(s:string)=>seen.push(s)
  queue.schedule('first',()=>first,accept,err=>{throw err},0)
  await wait(15)
  queue.schedule(point,async()=> 'wrong',accept,err=>{throw err},1000)
  queue.schedule({...point,longitude:19.86},async()=> 'Grbavica',accept,err=>{throw err},0)
  await wait(15)
  late('Detelinara')
  await wait(10)
  assert.deepEqual(seen,['Grbavica'])
  queue.schedule(point,async()=> 'removed',accept,err=>{throw err},1)
  queue.cancel()
  await wait(12)
  assert.deepEqual(seen,['Grbavica'])
})

test('an unlisted landmark may center its city without pretending to know the building',()=>{
  assert.equal(suggestedCity('SPENS, Novi Sad'),'Novi Sad')
  assert.equal(suggestedCity('Novi'),'')
  assert.equal(suggestedCity('Ulica Primer 12'),'')
  assert.equal(suggestedCity('Beograd, Novi Sad'),'')
  assert.equal(suggestedCity('Futog, Beograd'),'')
  assert.equal(suggestedCity('Vračar, Novi Sad'),'')
  assert.equal(suggestedCity('Novi Sad, Zemun, Beograd'),'')
})

test('only absent legacy deadlines are optional and the exact expiry instant is excluded', () => {
  assert.equal(pastDeadline(undefined, 100), false)
  assert.equal(pastDeadline(101, 100), false)
  assert.equal(pastDeadline(100, 100), true)
  assert.equal(pastDeadline(99, 100), true)
  assert.equal(pastDeadline(NaN, 100), true)
  assert.equal(pastDeadline(Infinity, 100), true)
})

test('a single route alarm expires once and is disposed on unmount or a new proposal', t => {
  t.mock.timers.enable({ apis: ['Date', 'setTimeout'], now: 100_000 })
  let count = 0
  const removed = deadlineAlarm(100_050, () => count++)
  removed.stop()
  const live = deadlineAlarm(100_100, () => count++)
  t.mock.timers.tick(99)
  assert.equal(count, 0)
  t.mock.timers.tick(1)
  live.check()
  t.mock.timers.tick(1_000)
  assert.equal(count, 1)
})

test('a foreground clock check expires a suspended alarm without waiting for its timer', t => {
  t.mock.timers.enable({ apis: ['Date', 'setTimeout'], now: 100_000 })
  let count = 0
  const alarm = deadlineAlarm(110_000, () => count++)
  t.mock.timers.setTime(120_000)
  assert.equal(count, 0)
  alarm.check()
  assert.equal(count, 1)
  alarm.check()
  t.mock.timers.tick(10_000)
  assert.equal(count, 1)
  deadlineAlarm(110_000, () => count++).stop()
  assert.equal(count, 2)
})
