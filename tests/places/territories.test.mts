import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { territoryName } from '../../src/places/territories.ts'
import { runInterview, validFocus } from '../../supabase/functions/_shared/interview/index.ts'
import { coverageIssues } from '../../supabase/functions/_shared/interview/coverage.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import {
  allTerritories, resolveTerritory, territoryById, territoryChoices, territoryContains,
} from '../../supabase/functions/_shared/places/territories.ts'
import { marketCodes, type Language } from '../../supabase/functions/_shared/region/markets.ts'
import { context, conversation } from '../interview/dialogue.mts'

const rs = context('sr-Latn','WORKER')
const province = 'gn:784272'
const newTown = 'gn:3194360'
const municipality = 'rs:o:89010'
const futog = 'rs:n:802883'

test('SQL and the interpreter share every stable ID, label, market and parent, without cycles', () => {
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

test('an area can come first, survive a service declaration and be replaced by a list without pins', async () => {
  const chat = conversation('sr-Latn','WORKER')
  const initial = await chat.say('Radim na celoj teritoriji Vojvodine.')
  assert.deepEqual(initial.missing,['worker'])
  assert.deepEqual(initial.facts.territoryIds,[province])
  const ready = await chat.say('Krečenje privatno.')
  assert.equal(ready.status,'READY')
  assert.equal(ready.facts.radiusKm,undefined)
  const country = await chat.say('U celoj Srbiji.')
  assert.deepEqual(country.facts.territoryIds,['country:RS'])
  const places = await chat.say('Beograd, Novi Sad, Kikinda i Prokuplje.')
  assert.equal(places.status,'READY')
  assert.deepEqual(places.facts.areas,['Beograd','Novi Sad','Kikinda','Prokuplje'])
  assert.deepEqual(places.facts.territoryIds,['gn:792680',newTown,'gn:789518','gn:786690'])
  assert.deepEqual((await chat.say('Radim u Beogradu, Novom Sadu, Kikindi i Prokuplju.')).facts,places.facts)
  assert.deepEqual((await chat.say('Dodaj Sombor i Beograd.')).facts.areas,[...places.facts.areas!,'Sombor'])
  assert.deepEqual((await chat.say('Ukloni Kikindu.')).facts.areas,['Beograd','Novi Sad','Prokuplje','Sombor'])
  assert.deepEqual((await chat.say('Umesto Sombora, Niš.')).facts.areas,['Beograd','Novi Sad','Prokuplje','Niš'])
  assert.deepEqual((await chat.say('U celoj Vojvodini, Srbija.')).facts.territoryIds,[province])
  assert.deepEqual((await chat.say('Dodaj Niš i Kikindu.')).facts.areas,['Vojvodina','Niš'])
  assert.deepEqual((await chat.say('Nisam u celoj Vojvodini, samo u Novom Sadu.')).facts.areas,['Novi Sad'])
  assert.deepEqual((await chat.say('Kikinda, ne Novi Sad.')).facts.areas,['Kikinda'])
  assert.equal(chat.calls(),0)
})

test('city, municipality, district, rural settlements and qualified homonyms are separate scopes', async () => {
  const chat = conversation('sr-Latn','WORKER')
  const first = await chat.say('Krečenje privatno u Novom Sadu.')
  assert.deepEqual(first.facts.territoryIds,[newTown])
  const large = await chat.say('Na teritoriji grada Novog Sada.')
  assert.deepEqual(large.facts.territoryIds,[municipality])
  assert.deepEqual((await chat.say('U Južnobačkom okrugu.')).facts.territoryIds,['gn:7581796'])
  const villages = await chat.say('U Veterniku, Futogu i Kaću.')
  assert.deepEqual(villages.facts.areas,['Veternik','Futog','Kać'])
  assert.equal(villages.facts.radiusKm,undefined)
  for (const text of ['Bukovac','U Bukovcu.','Ukloni Bukovac.']) {
    const result = await chat.say(text)
    assert.equal(result.missing[0],'areaClarify',text)
    assert.deepEqual(result.facts,villages.facts)
  }
  const chosen = await chat.say('U Bukovcu (Novi Sad).')
  assert.deepEqual(chosen.facts.territoryIds,['rs:n:802760'])
  assert.deepEqual(chosen.facts.areas,['Bukovac (Novi Sad)'])
  assert.equal(chat.calls(),0)
})

test('ambiguous, excluded and cross-border places never silently broaden part of a saved choice', async () => {
  const chat = conversation('sr-Latn','WORKER')
  const initial = await chat.say('Krečenje privatno u celoj Vojvodini.')
  for (const [text,issue] of [
    ['U Srbiji i Hrvatskoj.','outsideMarket'],['Novi Sad i Zagreb.','outsideMarket'],
    ['U Beogradu i na Kosovu.','outsideMarket'],['Kikinda i Prokuplje, bez Beograda.','areaClarify'],
    ['Novi Sad i nepoznato mesto.','areaClarify'],['Novi Sad i Ostrvska.','areaClarify'],
    ['U celoj Srbiji osim u Beogradu.','areaClarify'],['Ukloni Kikindu.','areaClarify'],
    ['U celoj Vojvodini, do 25 km.','areaScope'],['Do 25 km.','areaScope'],
  ] as const) {
    const result = await chat.say(text)
    assert.equal(result.missing[0],issue,text)
    assert.deepEqual(result.facts,initial.facts,text)
  }
  assert.equal(chat.calls(),0)
  for (const invalid of [
    { areas:['Srbija'],territoryIds:['country:HR'] },
    { areas:['Srbija'],territoryIds:[province] },
    { areas:['Vojvodina','Novi Sad'],territoryIds:[province,newTown] },
    { areas:['Vojvodina'],territoryIds:[province],radiusKm:25 },
  ]) assert.deepEqual(coverageIssues({...rs,text:''},{services:[],...invalid}),['areaClarify'])
})

test('explicit distances remain editable and online-only offers carry no onsite scope', async () => {
  const chat = conversation('sr-Latn','WORKER')
  const radius = await chat.say('Časovi matematike uživo privatno u Novom Sadu do 15 km.')
  assert.equal(radius.status,'READY')
  assert.equal(radius.facts.radiusKm,15)
  assert.equal(radius.facts.territoryIds,undefined)
  assert.deepEqual((await chat.say('Dodaj Vojvodinu.')).facts,radius.facts)
  const named = await chat.say('Bez radijusa.')
  assert.deepEqual(named.facts.territoryIds,[newTown])
  assert.equal(named.facts.radiusKm,undefined)
  const remote = await chat.say('Samo na daljinu.')
  assert.equal(remote.status,'READY')
  assert.equal(remote.facts.territoryIds,undefined)
  assert.equal(remote.facts.areas,undefined)
  assert.equal(remote.facts.radiusKm,undefined)
  assert.equal(chat.calls(),0)
})

test('a long list supports focused edits beyond the pin limit and never relaxes the NEED limit', async () => {
  const chat = conversation('sr-Latn','WORKER')
  await chat.say('Krečenje privatno.')
  const {facts} = await chat.say('Beograd, Novi Sad, Kikinda, Prokuplje, Užice, Zaječar, Zrenjanin, Bor, Kraljevo, Niš, Vranje, Subotica, Šabac')
  assert.equal(facts.areas?.length,13)
  const focus = {field:'places',placeIndex:12} as const
  assert.ok(validFocus(focus,'WORKER',facts))
  assert.ok(!validFocus(focus,'NEED'))
  assert.ok(!validFocus(focus,'WORKER',{...facts,territoryIds:undefined}))
  const updated = await runInterview({...rs,text:'Futog',facts,focus})
  assert.equal(updated.status,'READY')
  assert.deepEqual(updated.facts.territoryIds,[...facts.territoryIds!.slice(0,12),futog])
  const removed = await runInterview({...rs,text:'Ukloni',facts:updated.facts,focus})
  assert.deepEqual(removed.facts.territoryIds,facts.territoryIds!.slice(0,12))
  const bad = await runInterview({...rs,text:'Vojvodina',facts,focus:{field:'radius'}})
  assert.equal(bad.missing[0],'radius')
  assert.deepEqual(bad.facts,facts)
})

test('a request for a different field receives only the count of stored places', () => {
  const selected = allTerritories().filter(t => t.id.startsWith('rs:n:'))
  const facts = { services:[],areas:selected.map(t => t.name),territoryIds:selected.map(t => t.id) }
  const {request} = modelRequest({...rs,text:'Mogu da popravljam dronove.',facts},facts,['specify'])
  const prompt = request.contents[0]!.parts[0]!.text
  assert.ok(prompt.includes('"placeCount":' + selected.length))
  assert.ok(!prompt.includes('rs:n:'))
  assert.ok(!prompt.includes('Bukovac (Novi Sad)'))
  assert.ok(!prompt.includes('territoryIds'))
})

test('each language can specify an entire domestic market without a service or a model', async () => {
  const examples: Record<Language,string> = {
    'sr-Latn':'Radim u celoj Srbiji.', 'sr-Cyrl':'Радим у целој Србији.',
    hr:'Radim u cijeloj Hrvatskoj.', bs:'Radim u cijeloj Bosni i Hercegovini.',
    mk:'Работам во цела Северна Македонија.', sl:'Delam v vsej Sloveniji.',
    sq:'Punoj në të gjithë Shqipërinë.', en:'I work throughout Serbia.',
  }
  for (const [language,text] of Object.entries(examples) as [Language,string][]) {
    const chat = conversation(language,'WORKER')
    const result = await chat.say(text)
    assert.deepEqual(result.facts.territoryIds,['country:' + context(language,'WORKER').market],text)
    assert.deepEqual(result.missing,['worker'],text)
    assert.equal(chat.calls(),0,text)
  }
  const me = await runInterview({...rs,market:'ME',currency:'EUR',timeZone:'Europe/Podgorica',text:'U cijeloj Crnoj Gori.'})
  assert.deepEqual(me.facts.territoryIds,['country:ME'])
  assert.equal(territoryName(territoryById('country:RS')!,'en'),'Serbia')
  assert.equal(territoryName(territoryById(province)!,'sr-Cyrl'),'Војводина')
  assert.equal(territoryName(territoryById(municipality)!,'sr-Cyrl'),'Нови Сад (подручје)')
  assert.equal(territoryName(territoryById('gn:792680')!,'en'),'Belgrade')
})
