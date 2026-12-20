import assert from 'node:assert/strict'
import test from 'node:test'
import {
  runInterview, validFocus, serviceMatches, seedCatalog,
  type InterviewFacts, type InterviewFocus, type InterviewResult, type Role,
} from '../../supabase/functions/_shared/interview/index.ts'

const context = {
  market: 'RS', currency: 'RSD', language: 'sr-Latn', timeZone: 'Europe/Belgrade', now: '2026-12-20T09:00:00Z',
}
function dialogue(role: Role) {
  let prior: InterviewResult | undefined
  let sent = 0
  async function say(text: string, focus?: InterviewFocus) {
    const old = prior && structuredClone(prior.facts)
    const result = await runInterview({
      ...context, role, text, focus, facts: prior?.facts,
      history: prior ? [{ role: 'assistant', text: prior.reply }] : [],
    }, async () => { sent++; throw Error('no service') })
    assert.deepEqual(prior?.facts,old)
    prior = result
    return result
  }
  return { say, calls: () => sent }
}

test('natural corrections keep unstated terms, scope and time without a provider call', async () => {
  const { say, calls } = dialogue('NEED')
  const original = await say('Treba mi krečenje dve sobe u Novom Sadu sutra od 9 do 13, 5000 RSD ukupno. Ja obezbeđujem boju.')
  assert.equal(original.status,'READY')
  assert.match(original.facts.description!,/dve sobe/)
  assert.match(original.facts.description!,/Ja obezbeđujem boju/)
  const city = await say('Ipak u Subotici umesto Novog Sada.')
  assert.deepEqual(city.facts.locations,['Subotica'])
  const when = await say('Ipak u sredu umesto utorka.')
  assert.deepEqual(when.facts.schedule,{
    kind: 'FIXED_WINDOW',startsAt: '2026-12-23T08:00:00.000Z',endsAt: '2026-12-23T12:00:00.000Z',
  })
  const unchanged = await say('Ostaje isti termin.')
  assert.deepEqual(unchanged.facts,when.facts)
  await say('Neka bude 1500 po osobi.')
  const more = await say('Ipak 3 umesto 2 osobe.')
  assert.equal(more.facts.people,3)
  assert.equal(more.facts.priceBasis,'PER_PERSON')
  assert.equal(more.facts.price?.minor,150000)
  const corrected = await say('3500 RSD umesto 1500 RSD ukupno.')
  assert.equal(corrected.facts.price?.minor,350000)
  assert.equal(corrected.facts.priceBasis,'TOTAL')
  const offers = await say('Sada želim ponude.')
  assert.equal(offers.facts.priceMode,'OFFERS')
  assert.equal(offers.facts.price,undefined)
  assert.equal(offers.facts.priceBasis,undefined)
  await say('Materijal obezbeđuje izvođač.')
  const materials = await say('Ipak materijal obezbeđuje naručilac.')
  assert.match(materials.facts.description!,/materijal obezbeđuje naručilac/)
  assert.doesNotMatch(materials.facts.description!,/izvođač|Novi Sad|Subotica|RSD/)
  await say('Površina je oko 50 m².')
  const size = await say('60 kvadrata.')
  assert.match(size.facts.description!,/60 kvadrata/)
  assert.doesNotMatch(size.facts.description!,/50 m/)
  assert.equal(calls(),0)
})

test('a short answer to the ending-time question never replaces the starting time', async () => {
  for (const ending of ['13:00', 'Do 13:00.', '13', 'do 13.00']) {
    const { say, calls } = dialogue('NEED')
    const start = await say('Treba mi krečenje u Novom Sadu sutra od 10, 5000 RSD.')
    assert.equal(start.missing[0],'timeEnd')
    const answer = await say(ending)
    assert.equal(answer.status,'READY',ending)
    assert.deepEqual(answer.facts.schedule,{
      kind: 'FIXED_WINDOW',startsAt: '2026-12-21T09:00:00.000Z',endsAt: '2026-12-21T12:00:00.000Z',
    })
    assert.equal(calls(),0)
  }
})

test('everyday modifiers do not create extra cities or turn a measurement into a time', async () => {
  const { say, calls } = dialogue('NEED')
  const first = await say('Krečenje stana od 60 kvadrata, nisu potrebne merdevine, bar dve osobe, sutra, ukupan budžet 7000 dinara.')
  assert.equal(first.missing[0],'locations')
  assert.equal(first.facts.locations,undefined)
  assert.equal(first.facts.people,2)
  assert.equal(first.facts.priceBasis,'TOTAL')
  assert.equal(first.facts.schedule?.kind,'FLEXIBLE')
  assert.match(first.facts.description!,/60 kvadrata/)
  const done = await say('U Nišu.')
  assert.deepEqual(done.facts.locations,['Niš'])
  assert.equal(done.status,'READY')
  assert.equal(calls(),0)
})

test('one route endpoint or one reviewed field changes independently, protected data stays out of public prose', async () => {
  const { say, calls } = dialogue('NEED')
  const first = await say('Prevoz nameštaja iz Beograda do Novog Sada, sutra, želim ponude.')
  assert.deepEqual(first.facts.locations,['Beograd','Novi Sad'])
  const south = await say('Iz Niša.')
  assert.deepEqual(south.facts.locations,['Niš','Novi Sad'])
  assert.deepEqual((await say('Do Subotice umesto Novog Sada.')).facts.locations,['Niš','Subotica'])
  const changed = await say('Pančevo',{ field: 'places', placeIndex: 0 })
  assert.deepEqual(changed.facts.locations,['Pančevo','Subotica'])
  const custom = await say('Prevoz dve vitrine',{ field: 'title' })
  assert.equal(custom.facts.title,'Prevoz dve vitrine')
  const details = await say('Staklene police prevoziti uspravno, umotane u foliju.',{ field: 'description' })
  assert.equal(details.facts.title,custom.facts.title)
  const blocked = await say('Ulica Kralja Petra 22, stan 7',{ field: 'description' })
  assert.equal(blocked.missing[0],'privateAddress')
  assert.deepEqual(blocked.facts,details.facts)
  const two = await say('2',{ field: 'people' })
  assert.equal(two.facts.people,2)
  const price = await say('6.500 ukupno',{ field: 'price' })
  assert.equal(price.facts.price?.minor,650000)
  assert.equal(price.facts.priceBasis,'TOTAL')
  assert.equal((await say('6.500 ukupno',{ field: 'price' })).status,'READY')
  const when = await say('Po dogovoru',{ field: 'time' })
  assert.deepEqual(when.facts.schedule,{ kind: 'FLEXIBLE' })
  const duration = await say('2 sata',{ field: 'duration' })
  assert.equal(duration.facts.durationMinutes,120)
  assert.deepEqual(duration.facts.schedule,when.facts.schedule)
  assert.equal(duration.facts.description,details.facts.description)
  assert.equal(calls(),0)
})

test('working profiles keep per-service declarations, exclusions, removals and geographic corrections independent', async () => {
  const { say, calls } = dialogue('WORKER')
  const worker = await say('Nudim molerske radove privatno u Novom Sadu, do 15 km.')
  const broad = worker.facts.services[0]!.id!
  const mixed = await say('Dodaj dizajn logotipa online.')
  assert.equal(mixed.missing[0],'capacity')
  assert.equal(mixed.facts.services[0]?.capacity,'PRIVATE')
  assert.equal(mixed.facts.services[1]?.capacity,undefined)
  const declared = await say('Poslovno.',{ field: 'capacity', serviceIndex: 1 })
  assert.equal(declared.facts.services[1]?.capacity,'BUSINESS')
  const omitted = await say('Obriši dizajn logotipa.')
  assert.deepEqual(omitted.facts,worker.facts)
  await say('Dodaj Beograd i Zemun.')
  const fewer = await say('Izbaci Zemun.')
  assert.deepEqual(fewer.facts.areas,['Novi Sad','Beograd'])
  const excluded = await say('Bez krečenja.')
  const paint = excluded.facts.excludedServiceIds![0]!
  assert.equal(serviceMatches(seedCatalog,paint,broad,'ON_SITE',excluded.facts.excludedServiceIds),false)
  const included = await say('Krečenje ipak radim privatno.')
  assert.equal(included.facts.excludedServiceIds,undefined)
  const deleteChild = await say('Uklonite',{ field: 'service', serviceIndex: 1 })
  assert.deepEqual(deleteChild.facts.excludedServiceIds,[paint])
  const more = await say('Dodaj gletovanje i tapetiranje privatno.')
  assert.deepEqual(more.facts.services.map(s => s.label),['Molerski radovi','Gletovanje zidova','Postavljanje tapeta'])
  const biography = await say('Imam sopstvene merdevine i alat.',{ field: 'bio' })
  assert.equal(biography.facts.bio,'Imam sopstvene merdevine i alat.')
  const radius = await say('25',{ field: 'radius' })
  assert.equal(radius.facts.radiusKm,25)
  const remove = await say('Obriši',{ field: 'bio' })
  assert.equal(remove.facts.bio,undefined)
  assert.equal(calls(),0)
})

test('newly proposed services can be removed before receiving a durable identifier', async () => {
  const { say, calls } = dialogue('WORKER')
  const original = await say('Nudim molerske radove u Novom Sadu, privatno, 20 km.')
  const added = await say('Dodaj popravku dronova privatno.')
  assert.equal(added.facts.services[1]?.id,null)
  assert.equal(added.facts.services[1]?.label,'Popravka dronova')
  assert.equal((await say('Na terenu.')).status,'READY')
  const prior = calls()
  assert.deepEqual((await say('Ukloni popravku dronova.')).facts,original.facts)
  assert.equal(calls(),prior)
})

test('focused edits validate role, allowed selectors and exact bounds from server facts', async () => {
  const facts: InterviewFacts = { services: [], locations: ['Novi Sad'] }
  for (const bad of [
    { field: 'bio' }, { field: 'radius' }, { field: 'capacity' }, { field: 'missing' },
    { field: 'title', serviceIndex: 0 }, { field: 'service', serviceIndex: 0 },
    { field: 'description', placeIndex: 0 }, { field: 'places', placeIndex: 1 },
    { field: 'places', placeIndex: -1 }, { field: 'time', extra: 'hidden' },
  ]) assert.equal(validFocus(bad,'NEED',facts),false)
  assert.equal(validFocus({ field: 'places',placeIndex: 0 },'NEED',facts),true)
  assert.equal(validFocus({ field: 'price' },'WORKER'),false)
  await assert.rejects(runInterview({ ...context, role: 'NEED', text: 'Niš', facts,
    focus: { field: 'places', placeIndex: 4 } }),/INVALID_INTERVIEW_FOCUS/)
})
