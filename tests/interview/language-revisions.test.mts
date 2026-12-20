import assert from 'node:assert/strict'
import test from 'node:test'
import type { Language } from '../../supabase/functions/_shared/region/markets.ts'
import { conversation } from './dialogue.mts'

const corrections: Record<Language,[string,string,string]> = {
 'sr-Latn':['Pomoć pri nošenju dva ormara u Nišu sutra, dve osobe, 5000 RSD ukupno.','Ne 5000 nego 6200.','Umesto dve osobe, ipak tri.'],
 'sr-Cyrl':['Помоћ при ношењу два ормара у Нишу сутра, две особе, 5000 РСД укупно.','Не 5000 него 6200.','Уместо две особе, ипак три.'],
 bs:['Pomoć pri nošenju dva ormara u Sarajevu sutra, dvije osobe, 150 KM ukupno.','Umjesto 150 KM, 180 KM ukupno.','Umjesto dvije osobe, ipak tri.'],
 hr:['Pomoć pri nošenju dva ormara u Zagrebu sutra, dvije osobe, 100 EUR ukupno.','120 umjesto 100.','Umjesto dvije osobe trebaju tri.'],
 sl:['Čiščenje stanovanja v Ljubljani jutri, dve osebi, 100 EUR skupaj.','120 namesto 100.','Tri osebe namesto dveh.'],
 mk:['Чистење на стан во Скопје утре, две лица, 5000 денари вкупно.','6200 наместо 5000.','Три лица наместо две.'],
 sq:['Pastrim banese në Tiranë nesër, dy persona, 5000 ALL gjithsej.','6200 në vend të 5000.','Tre persona në vend të dy.'],
 en:['Moving help with two wardrobes in Belgrade tomorrow, two workers, 5000 RSD total.','6200 instead of 5000.','Three workers instead of two.'],
}

test('the current amount, crew and schedule stay separate across all eight locales', async () => {
  for (const language of Object.keys(corrections) as Language[]) {
    const [initial, update, crew] = corrections[language]
    const {say,calls} = conversation(language,'NEED')
    const first = await say(initial)
    const price = await say(update)
    const people = await say(crew)
    const amount = language === 'bs' ? 180 : ['hr','sl'].includes(language) ? 120 : 6200
    assert.equal(first.status,'READY',initial)
    assert.equal(first.facts.people,2,initial)
    assert.equal(price.status,'READY',update)
    assert.equal(price.facts.price?.minor,amount*100,update)
    assert.equal(price.facts.people,2,update)
    assert.equal(people.status,'READY',crew)
    assert.equal(people.facts.people,3,crew)
    assert.equal(people.facts.priceBasis,'TOTAL',crew)
    assert.deepEqual(people.facts.price,price.facts.price,crew)
    assert.deepEqual(people.facts.schedule,first.facts.schedule,crew)
    assert.deepEqual(people.facts.locations,first.facts.locations,crew)
    if (language === 'sr-Cyrl') assert.match(people.facts.description!,/два ормара/u)
    if (language === 'en') assert.match(people.facts.description!,/two wardrobes/)
    assert.equal(calls(),0,language)
  }
})

test('a negated crew count and a corrected inventory do not overwrite the saved crew', async () => {
  const {say,calls} = conversation('sr-Latn','NEED')
  const initial = await say('Pomoć pri nošenju dva ormara u Nišu sutra od 9 do 12, dve osobe, 5000 RSD ukupno.')
  const clarification = await say('Tri ormara, a ne tri osobe.')
  assert.equal(clarification.missing[0],'people')
  assert.equal(clarification.facts.people,2)
  assert.match(clarification.facts.description!,/tri ormara/i)
  assert.doesNotMatch(clarification.facts.description!,/dva ormara/i)
  assert.deepEqual(clarification.facts.schedule,initial.facts.schedule)
  const confirmed = await say('Četiri.')
  assert.equal(confirmed.status,'READY')
  assert.equal(confirmed.facts.people,4)
  assert.deepEqual(confirmed.facts.price,initial.facts.price)
  const estimate = await say('Ipak treba da dođu tri osobe, po dve hiljade.')
  assert.equal(estimate.facts.people,3)
  assert.equal(estimate.facts.priceBasis,'PER_PERSON')
  assert.equal(estimate.facts.price?.minor,200000)
  for (const answer of ['Cena ostaje ista.', 'Broj ljudi je ostao isti.']) {
    assert.deepEqual((await say(answer)).facts,estimate.facts)
  }
  const items = await say('Tri ormara po 2000 dinara.')
  assert.equal(items.status,'ASK')
  assert.equal(items.missing[0],'price')
  assert.deepEqual(items.facts.price,estimate.facts.price)
  const changed = await say('6500')
  assert.equal(changed.facts.price?.minor,650000)
  assert.deepEqual(changed.facts.schedule,initial.facts.schedule)
  assert.equal(calls(),0)
})

test('a bare comparison must agree with the actual prior price', async () => {
  const {say} = conversation('sr-Latn','NEED')
  const ready = await say('Krečenje u Nišu sutra, 5.000 RSD ukupno.')
  const mismatch = await say('6200 umesto 4500.')
  assert.equal(mismatch.status,'ASK')
  assert.deepEqual(mismatch.facts,ready.facts)
  const corrected = await say('Ne 5000 dinara nego 6200.')
  assert.equal(corrected.status,'READY')
  assert.equal(corrected.facts.price?.minor,620000)
  const unknown = await say('2500')
  assert.equal(unknown.status,'ASK')
  assert.deepEqual(unknown.facts,corrected.facts)
})

test('an explicit group total survives a second person, while an implicit total needs clarification', async () => {
  for (const explicit of [true,false]) {
    const {say,calls} = conversation('sr-Latn','NEED')
    await say('Krečenje u Nišu sutra, 5000 RSD' + (explicit ? ' ukupno.' : '.'))
    const revised = await say('Ipak dve osobe.')
    assert.equal(revised.status,explicit ? 'READY' : 'ASK')
    if (explicit) assert.equal(revised.facts.priceBasis,'TOTAL')
    else assert.equal(revised.missing[0],'priceBasis')
    assert.equal(calls(),0)
  }
})

test('the selected time range may come before or after the old one', async () => {
  const {say,calls} = conversation('sr-Latn','NEED')
  await say('Krečenje u Nišu sutra od 9 do 12, 5000 din.')
  const newer = await say('Ne od 9 do 12, nego od 10 do 13.')
  assert.deepEqual(newer.facts.schedule,{
    kind:'FIXED_WINDOW', startsAt:'2026-12-21T09:00:00.000Z',endsAt:'2026-12-21T12:00:00.000Z',
  })
  const reverse = await say('Od 11 do 14 umesto od 10 do 13.')
  assert.deepEqual(reverse.facts.schedule,{
    kind:'FIXED_WINDOW', startsAt:'2026-12-21T10:00:00.000Z',endsAt:'2026-12-21T13:00:00.000Z',
  })
  assert.equal(calls(),0)
})
