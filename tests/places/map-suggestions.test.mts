import assert from 'node:assert/strict'
import test from 'node:test'
import { mapLookups, suggestedCity } from '../../src/interview/map-suggestions.ts'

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
})
