import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { territoryName } from '../../src/places/territories.ts'
import { bindCoverage, coverageIssues } from '../../supabase/functions/_shared/interview/coverage.ts'
import {
  allTerritories, resolveTerritory, territoryById, territoryChoices, territoryContains,
} from '../../supabase/functions/_shared/places/territories.ts'
import { languages, marketCodes } from '../../supabase/functions/_shared/region/markets.ts'
import { marketName } from '../../supabase/functions/_shared/region/translation.ts'

const rs = { market:'RS' } as const
const province = 'gn:784272'
const newTown = 'gn:3194360'
const municipality = 'rs:o:89010'
const futog = 'rs:n:802883'

test('SQL and coverage share every stable ID, label, market and parent, without cycles', () => {
  const sql = readFileSync(new URL('../../supabase/migrations/20261220104106_work_territories.sql',import.meta.url),'utf8')
  const row = /^  \('([A-Z]{2})','([A-Z]+)',(?:'([^']+)'|null),'(.+)'::jsonb\),?$/gm
  const persisted = new Map()
  for (const [,market,kind,parent,items] of sql.matchAll(row)) {
    for (const [id,name] of JSON.parse(items!.replaceAll("''","'"))) {
      assert.equal(persisted.has(id),false,id)
      persisted.set(id,{id,name,kind,market,parentId:parent ?? null})
    }
  }
  const all = allTerritories()
  assert.equal(all.length,5127)
  assert.deepEqual(persisted,new Map(all.map(t => [t.id,t])))
  assert.deepEqual(all.filter(t => t.kind === 'COUNTRY').map(t => t.market),marketCodes)
  for (const unit of all) {
    assert.deepEqual(territoryChoices(unit.name,unit.market,true),[unit],unit.id)
    assert.deepEqual(bindCoverage(unit.market,[unit.name]),{ areas:[unit.name],territoryIds:[unit.id] },unit.id)
    if (unit.kind === 'PLACE' || (unit.kind === 'MUNICIPALITY' && unit.id.startsWith('gn:'))) {
      const points = bindCoverage(unit.market,[unit.name],1)
      assert.deepEqual(points,{areas:[unit.name],radiusKm:1},unit.id)
      assert.deepEqual(coverageIssues({market:unit.market},{services:[],...points}),[],unit.id)
    }
    const seen = new Set<string>()
    let cursor = unit
    while (cursor.parentId) {
      assert.ok(!seen.has(cursor.id),cursor.id)
      seen.add(cursor.id)
      const parent = territoryById(cursor.parentId,unit.market)
      assert.ok(parent,unit.id)
      cursor = parent
    }
    assert.equal(cursor.id,'country:' + unit.market,unit.id)
  }
  const inside = all.filter(t => territoryContains(province,t.id))
  assert.equal(inside.filter(t => t.kind === 'DISTRICT').length,7)
  assert.equal(inside.filter(t => t.kind === 'MUNICIPALITY').length,45)
  assert.equal(inside.filter(t => t.kind === 'PLACE').length,467)
  assert.ok(territoryContains(municipality,newTown))
  assert.ok(territoryContains(municipality,futog))
  assert.ok(!territoryContains(newTown,futog))
  assert.ok(!territoryContains(province,'gn:792680'))
  assert.ok(!territoryContains('country:RS','country:ME'))
  assert.equal(territoryById('country:XK'),null)
})

test('reverse matches only the verified market and the narrowest supported non-conflicting unit', () => {
  const match = (address: Record<string,unknown>) => resolveTerritory('RS',{country_code:'rs',...address})
  assert.equal(match({city:'Нови Сад',suburb:'Детелинара'}),newTown)
  assert.equal(match({city:'Novi Sad',town:'Futog'}),futog)
  assert.equal(match({city:'Novi Sad',village:'Nepoznato naselje'}),municipality)
  assert.equal(match({city:'Beograd',suburb:'Vračar'}),'gn:784252')
  assert.equal(match({village:'Bukovac',municipality:'Novi Sad'}),'rs:n:802760')
  assert.equal(match({village:'Bukovac'}),'country:RS')
  assert.equal(match({city:'Novi Sad',municipality:'Subotica'}),'country:RS')
  assert.equal(match({city:'Subotica',state:'Vojvodina'}),'gn:3189595')
  assert.equal(match({state:'Vojvodina'}),province)
  assert.equal(match({country_code:undefined,city:'Beograd'}),null)
  assert.equal(match({country_code:'hr',city:'Novi Sad'}),null)
  assert.equal(match({country_code:'xk'}),null)
  assert.equal(match({state:'Kosovo'}),null)
  assert.equal(match({road:'Novi Sad',postcode:'21000'}),'country:RS')
})

test('an administrative city name narrows only through its verified urban or settlement labels', () => {
  const match = (address: Record<string,string>) => resolveTerritory('RS',{country_code:'rs',...address})
  for (const city of ['Grad Novi Sad','Град Нови Сад','City of Novi Sad']) {
    assert.equal(match({city}),municipality)
    assert.equal(match({city,suburb:'Nepoznato naselje'}),municipality)
    assert.equal(match({city,road:'Detelinara'}),municipality)
    assert.equal(match({city,suburb:'Детелинара'}),newTown)
    assert.equal(match({city,neighbourhood:'Liman IV'}),newTown)
    assert.equal(match({city,quarter:'Jugovićevo'}),newTown)
    assert.equal(match({city,town:'Futog',suburb:'Detelinara'}),futog)
    assert.equal(match({city,village:'Bukovac'}),'rs:n:802760')
    assert.equal(match({city,village:'Nepoznato naselje',suburb:'Detelinara'}),municipality)
    assert.equal(match({city,municipality:'Subotica',suburb:'Detelinara'}),'country:RS')
  }
  assert.equal(match({city:'Grad nepoznat',suburb:'Detelinara'}),'country:RS')
  assert.equal(match({city:'Beograd',suburb:'Detelinara'}),'gn:792680')
  assert.equal(match({city:'Grad Beograd',state:'Vojvodina'}),'country:RS')
  assert.equal(match({city:'Grad Beograd',suburb:'Vračar'}),'gn:784252')
  assert.equal(match({city:'Град Београд',city_district:'Градска општина Нови Београд'}),'gn:787607')
  assert.equal(match({city:'City of Belgrade',suburb:'Zemun'}),'gn:783920')
  assert.equal(match({city:'Grad Beograd',municipality:'Palilula'}),'gn:865964')
  assert.equal(match({city:'Град Ниш',municipality:'Градска општина Палилула'}),'rs:o:71323')
  assert.equal(match({municipality:'Gradska opština Palilula'}),'country:RS')
  assert.equal(match({city:'Grad nepoznat',municipality:'Palilula'}),'country:RS')
})

test('a named work area covers the resolved task territory, without a radius or a neighbouring market',()=>{
  const covers = (label:string,address: Record<string,string>) => {
    const target = resolveTerritory('RS',{country_code:'rs',...address})
    const [territoryId] = bindCoverage('RS',[label]).territoryIds!
    return !!target && territoryContains(territoryId!,target)
  }
  const urban = {city:'Grad Novi Sad',suburb:'Detelinara'}
  const village = {city:'Grad Novi Sad',village:'Futog'}
  const capital = {city:'Grad Beograd',suburb:'Vračar'}
  assert.equal(covers('Novi Sad',urban),true)
  assert.equal(covers('Novi Sad',village),false)
  assert.equal(covers('Novi Sad',{city:'Grad Novi Sad'}),false)
  assert.equal(covers('Vojvodina',urban),true)
  assert.equal(covers('Vojvodina',village),true)
  assert.equal(covers('Vojvodina',capital),false)
  assert.equal(covers('Beograd',capital),true)
  assert.equal(covers('Beograd',urban),false)
  assert.equal(covers('Beograd',{municipality:'Palilula'}),false)
  assert.equal(covers('Srbija',capital),true)
  assert.equal(covers('Srbija',village),true)
  assert.equal(covers('Srbija',{country_code:'hr',city:'Zagreb'}),false)
})

test('a complete selection is bound in order without an inferred radius or implied parent area', () => {
  assert.deepEqual(bindCoverage('RS',[]),{})
  assert.deepEqual(bindCoverage('RS',[],20),{})
  const selected = ['Beograd','Novi Sad','Kikinda','Prokuplje']
  const choice = bindCoverage('RS',[...selected,'Београд'])
  assert.deepEqual(choice,{ areas:selected,territoryIds:['gn:792680',newTown,'gn:789518','gn:786690'] })
  assert.deepEqual(coverageIssues(rs,{services:[],...choice}),[])
  assert.deepEqual(bindCoverage('RS',['Vojvodina','Niš','Kikinda','Futog']),
    { areas:['Vojvodina','Niš'],territoryIds:[province,'gn:787657'] })
  assert.deepEqual(bindCoverage('RS',['Futog','Novi Sad','Novi Sad (područje)']),
    { areas:['Novi Sad (područje)'],territoryIds:[municipality] })
  assert.deepEqual(bindCoverage('RS',['Novi Sad','Vojvodina','Srbija','Niš']),
    { areas:['Srbija'],territoryIds:['country:RS'] })
  assert.deepEqual(bindCoverage('RS',['Novi Sad','Futog']).territoryIds,[newTown,futog])
  assert.deepEqual(bindCoverage('RS',['Kikinda','Novi Sad']).areas,['Kikinda','Novi Sad'])
})

test('cities, municipalities, districts, villages and qualified homonyms retain their identities', () => {
  assert.deepEqual(bindCoverage('RS',['Нови Сад']).territoryIds,[newTown])
  assert.deepEqual(bindCoverage('RS',['Нови Сад (подручје)']).territoryIds,[municipality])
  assert.deepEqual(bindCoverage('RS',['Južnobački okrug']).territoryIds,['gn:7581796'])
  assert.deepEqual(bindCoverage('RS',['Veternik','Futog','Kać']),{
    areas:['Veternik','Futog','Kać'],territoryIds:['rs:n:802778',futog,'rs:n:802786'],
  })
  assert.deepEqual(bindCoverage('RS',['Bukovac (Novi Sad)','Буковац, Деспотовац']),{
    areas:['Bukovac (Novi Sad)','Bukovac (Despotovac)'],territoryIds:['rs:n:802760','rs:n:713864'],
  })
  assert.deepEqual(bindCoverage('RS',['Subotica','Subotica (Svilajnac)']).territoryIds,['gn:3189595','rs:n:738689'])
  assert.deepEqual(bindCoverage('RS',['Lalinac (Palilula (Niš))']).areas,['Lalinac (Palilula (Niš))'])
})

test('a single invalid, ambiguous or foreign area rejects the entire selection', () => {
  for (const label of ['Bukovac','Bukovac (Subotica)','Trnava','Hrvatska','Zagreb','Kosovo','XK','Detelinara',
    'Nepoznato mesto','country:RS','gn:3194360','Novi Sad i Kikinda','Novi Sad 17','', ' '.repeat(161)]) {
    assert.throws(() => bindCoverage('RS',['Vojvodina',label]),{message:'INVALID_COVERAGE'},label)
  }
  for (const labels of [null,'Novi Sad',[null],[123],[{}],Array(1)]) {
    assert.throws(() => bindCoverage('RS',labels as string[]),{message:'INVALID_COVERAGE'})
  }
  assert.throws(() => bindCoverage('HR',['Novi Sad']),{message:'INVALID_COVERAGE'})
})

test('stored named areas must agree with the registry in scope, identity, order and market', () => {
  for (const invalid of [
    { areas:['Srbija'],territoryIds:['country:HR'] },
    { areas:['Srbija'],territoryIds:[province] },
    { areas:['Novi Sad'],territoryIds:[] },
    { areas:['Novi Sad'],territoryIds:['unknown'] },
    { areas:['Novi Sad','Futog'],territoryIds:[futog,newTown] },
    { areas:['Novi Sad','Novi Sad'],territoryIds:[newTown,newTown] },
    { areas:['Vojvodina','Novi Sad'],territoryIds:[province,newTown] },
    { areas:['Vojvodina'],territoryIds:[province],radiusKm:25 },
  ]) assert.deepEqual(coverageIssues(rs,{services:[],...invalid}),['areaClarify'])
  assert.deepEqual(coverageIssues(rs,{services:[]}),['areas'])
  assert.deepEqual(coverageIssues({market:'XK'},{services:[],areas:['Srbija'],territoryIds:['country:RS']}),['areas'])
})

test('explicit radii allow only physical locations, never a province, country or ambiguous place', () => {
  for (const km of [1,500]) {
    const selection = bindCoverage('RS',['Novi Sad','Futog','Bukovac (Novi Sad)'],km)
    assert.deepEqual(selection,{areas:['Novi Sad','Futog','Bukovac (Novi Sad)'],radiusKm:km})
    assert.deepEqual(coverageIssues(rs,{services:[],...selection}),[])
  }
  for (const km of [0,-1,501,2.5,NaN,Infinity]) {
    assert.throws(() => bindCoverage('RS',['Novi Sad'],km),{message:'INVALID_COVERAGE'})
    assert.deepEqual(coverageIssues(rs,{services:[],areas:['Novi Sad'],radiusKm:km}),['radius'])
  }
  for (const label of ['Vojvodina','Srbija','Južnobački okrug','Novi Sad (područje)','Bukovac','Zagreb']) {
    assert.throws(() => bindCoverage('RS',['Novi Sad',label],20),{message:'INVALID_COVERAGE'},label)
    assert.deepEqual(coverageIssues(rs,{services:[],areas:[label],radiusKm:20}),['areas'])
  }
  assert.deepEqual(coverageIssues(rs,{services:[],areas:['Novi Sad']}),['radius'])
})

const cities = ['Beograd','Novi Sad','Kikinda','Prokuplje','Užice','Zaječar','Zrenjanin','Bor',
  'Kraljevo','Niš','Vranje','Subotica','Šabac']

test('the 12-pin limit applies to physical points, not to named working territories', () => {
  const facts = {services:[],...bindCoverage('RS',cities)}
  assert.deepEqual(facts.areas,cities)
  assert.deepEqual(coverageIssues(rs,facts),[])
  assert.deepEqual(bindCoverage('RS',cities.slice(0,12),25),{areas:cities.slice(0,12),radiusKm:25})
  assert.throws(() => bindCoverage('RS',cities,25),{message:'INVALID_COVERAGE'})
  assert.deepEqual(coverageIssues(rs,{services:[],areas:cities,radiusKm:25}),['areas'])
})

test('review focus beyond the twelfth position is valid only for existing named worker areas', async () => {
  const { validFocus } = await import('../../supabase/functions/_shared/interview/focus.ts')
  const facts = {services:[],...bindCoverage('RS',cities)}
  const focus = {field:'places',placeIndex:12} as const
  assert.equal(validFocus(focus,'WORKER',facts),true)
  assert.equal(validFocus(focus,'NEED'),false)
  assert.equal(validFocus(focus,'WORKER',{...facts,territoryIds:undefined}),false)
  assert.equal(validFocus({field:'places',placeIndex:13},'WORKER',facts),false)
})

test('an entire settlement list is validated without creating a single pin or a wider territory', () => {
  const selected = allTerritories().filter(t => t.id.startsWith('rs:n:'))
  const labels = selected.map(t => t.name)
  const areas = bindCoverage('RS',labels)
  assert.deepEqual(areas,{areas:labels,territoryIds:selected.map(t => t.id)})
  assert.deepEqual(coverageIssues(rs,{services:[],...areas}),[])
})

test('published translations bind to the same domestic country and canonical labels', () => {
  for (const market of marketCodes) {
    const country = territoryById('country:' + market)!
    for (const language of languages) {
      assert.deepEqual(bindCoverage(market,[marketName(market,language)]),{
        areas:[country.name],territoryIds:[country.id],
      })
    }
  }
  assert.equal(territoryName(territoryById('country:RS')!,'en'),'Serbia')
  assert.equal(territoryName(territoryById(province)!,'sr-Cyrl'),'Војводина')
  assert.equal(territoryName(territoryById(municipality)!,'sr-Cyrl'),'Нови Сад (подручје)')
  assert.equal(territoryName(territoryById('gn:792680')!,'en'),'Belgrade')
})
