import assert from 'node:assert/strict'
import test from 'node:test'
import { placeText } from '../../src/jobs/format.ts'
import { agreementStops, ownerStops, stopText } from '../../src/jobs/stops.ts'

const pin = {
  placeId:'gn:3194360', name:'Novi Sad', city:'Novi Sad', area:'Detelinara',
  latitude:45.25, longitude:19.83, privateLabel:'Ogledna ulica 27B', note:'  Bočni ulaz  ',
}
const task = { id:'job', mine:false, mode:'ON_SITE' as const, restricted:false, exactPlaces:[pin] }
const contract = {
  taskId:task.id, owner:false, restricted:false, task, state:'ACTIVE' as const, exactPlaces:[pin],
}

test('the public job caption never uses the private street, instructions or stop names from an exact view',()=>{
  const caption=placeText({places:[pin],mode:'ON_SITE'},'sr-Latn',(text:string)=>text)
  assert.equal(caption,'Detelinara, Novi Sad')
  assert.equal(ownerStops(task),null)
  assert.equal(ownerStops({...task,mine:true,restricted:true}),null)
  assert.equal(ownerStops({...task,mine:true,mode:'REMOTE'}),null)
  assert.equal(ownerStops({...task,mine:true}),task.exactPlaces)
})

test('the approved address, locality and note occupy separate lines, even with one stop',()=>{
  assert.deepEqual(stopText(pin,pin.name,'sr-Latn'),{
    title:'Ogledna ulica 27B',locality:'Detelinara, Novi Sad',note:'Bočni ulaz',
  })
  assert.deepEqual(stopText({...pin,privateLabel:null},pin.name,'sr-Latn'),{
    title:'Detelinara, Novi Sad',locality:'',note:'Bočni ulaz',
  })
  assert.deepEqual(stopText({privateLabel:'Muzej',city:'Futog',area:'Futog'},pin.name,'sr-Latn'),{
    title:'Muzej',locality:'Futog',note:'',
  })
  assert.deepEqual(stopText({},pin.name,'sr-Latn'),{title:'Novi Sad',locality:'',note:''})
})

test('both participants may see exact stops only while this agreement grants access',()=>{
  for (const owner of [false,true]) {
    const g={...contract,owner,task:{...task,mine:owner}}
    for (const state of ['ACTIVE','AWAITING','CANCEL_PENDING','PROBLEM'] as const)
      assert.equal(agreementStops({...g,state},true),contract.exactPlaces)
    for (const state of ['DONE','CANCELLED'] as const)
      assert.equal(agreementStops({...g,state},true),null)
    assert.equal(agreementStops(g,false),null)
    assert.equal(agreementStops({...g,exactPlaces:null},true),null)
    assert.equal(agreementStops({...g,restricted:true},true),null)
    assert.equal(agreementStops({...g,task:{...g.task,restricted:true}},true),null)
    assert.equal(agreementStops({...g,task:{...g.task,mode:'REMOTE'}},true),null)
    assert.equal(agreementStops({...g,taskId:'another'},true),null)
    assert.equal(agreementStops({...g,owner:!owner},true),null)
  }
})

test('a route can serve two places in the same neighborhood without naming either private address',()=>{
  const other = { ...pin, latitude:45.252, privateLabel:'Drugi primer 4' }
  const at = (next:typeof pin) => placeText({places:[pin,next],mode:'ON_SITE'},'sr-Latn',(text:string)=>text)
  assert.equal(at(other),'Detelinara, Novi Sad · 2 mesta')
  assert.equal(at({...other,area:'Grbavica'}),'Detelinara, Novi Sad → Grbavica, Novi Sad')
})
