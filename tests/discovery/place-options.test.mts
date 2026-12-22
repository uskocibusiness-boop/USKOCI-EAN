import test from 'node:test'
import assert from 'node:assert/strict'
import { placeOptions } from '../../src/discovery/place-options.ts'
import { chooseCity, defaults, searchBody } from '../../src/discovery/filters.ts'
import { placeById, searchPlaces } from '../../src/places/index.ts'

const options = (value:string)=>placeOptions(value,['RS'],'RS')
test('the first letter offers local cities and does not flood a prefix with unrelated Belgrade municipalities',()=>{
  assert.deepEqual(options('').items.slice(0,4).map(p=>p.name),['Beograd','Novi Sad','Niš','Kragujevac'])
  for (const query of ['B','б','Be','БЕ','Beo','Beogr','Beograd']) {
    const {items}=options(query)
    assert.equal(items[0]?.name,'Beograd')
    assert.ok(items.length<=8)
    assert.ok(items.every(item=>item.market==='RS'))
  }
  assert.deepEqual(options('beo').items.map(item=>item.name),['Beograd','Beočin','Novi Beograd'])
  assert.deepEqual(options('беог').items.map(item=>item.name),['Beograd','Novi Beograd'])
  assert.equal(options('Беоч').submit?.name,'Beočin')
  assert.equal(options('Zem BG').items[0]?.name,'Zemun')
  assert.equal(options('Врач').items[0]?.name,'Vračar')
  assert.equal(options('  Novi S  ').items[0]?.name,'Novi Sad')
})
test('keyboard selection respects scripts, common names and ambiguity',()=>{
  for (const [value,place] of [
    ['NS','Novi Sad'],['Нови С','Novi Sad'],['Kragujev','Kragujevac'],['у Крагујевцу','Kragujevac'],
    ['Beograd','Beograd'],['u Beogradu','Beograd'],['NBG','Novi Beograd'],['nis','Niš'],['vozd','Voždovac'],
    ['Vracar','Vračar'],['БГ','Beograd'],['Čuk','Čukarica'],
  ] as const) assert.equal(options(value).submit?.name,place,value)
  for (const value of ['','   ','K','Kr','Нови','Po','BG Z','Beo','Bulevar 123']) assert.equal(options(value).submit,undefined,value)
  assert.deepEqual(options('Bulevar 123').items,[])
  assert.equal(placeOptions('Beograd',[],'RS').items.length,0)
})
test('every indexed Serbian place is selectable by its official name and preserves the existing placeId filter',()=>{
  for (const place of searchPlaces('',{market:'RS',limit:1000})) {
    const {items,submit}=options(place.name)
    assert.ok(items.some(item=>item.id===place.id),place.name)
    if (submit) assert.equal(submit.id,place.id)
    assert.equal(placeById(place.id),place)
    const selected = chooseCity({...defaults,mode:'ALL',forMe:true},place)
    assert.equal(searchBody(selected).placeId,place.id)
    assert.equal(selected.forMe,true)
    assert.equal(selected.mode,'ALL')
  }
})
