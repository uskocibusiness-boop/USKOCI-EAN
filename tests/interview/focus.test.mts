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

test('repeating a recognized answer keeps the proposal unchanged without another model call', async () => {
  const {say,calls} = dialogue('NEED')
  const base = await say('Krečenje u Nišu sutra od 9 do 12, dve osobe, 3 sata, 5000 RSD ukupno.')
  assert.equal(base.status,'READY')
  for (const [text,field] of [
    ['Sutra od 9 do 12','time'],['3 sata','duration'],['2','people'],['Dve osobe','people'],
    ['Krečenje','service'],['5000 ukupno','price'],['Niš','places'],
    ['Ipak 3 sata.'],['Ipak u Nišu.'],['2 osobe'],['Cena ostaje 5000 RSD ukupno.'],
    ['5000 RSD ukupno.'],['Ostaje krečenje.'],['Ostaje u Nišu.'],['I dalje 2 osobe.'],
    ['Ipak sutra od 9 do 12.'],['Ne menjam ništa.'],['Neka bude isto.'],['U redu, hvala.'],
  ] as const) {
    const repeated = await say(text,field ? {field} : undefined)
    assert.deepEqual(repeated.facts,base.facts,text)
    assert.equal(repeated.status,'READY',text)
  }
  for (const ambiguous of ['2 ili 3 osobe','dve do tri osobe','2–3 osobe','51 osoba','ne znam']) {
    const result = await say(ambiguous,{field:'people'})
    assert.deepEqual(result.facts,base.facts,ambiguous)
    assert.equal(result.missing[0],'people',ambiguous)
  }
  assert.equal(calls(),0)
  for (const unknown of ['2500', 'Šta ako bude kiše?', '3 sata uz dodatan uslov koji tek stiže?']) {
    assert.equal((await say(unknown)).status,'ASK',unknown)
  }
  assert.equal(calls(),3)
})

test('alternative values and monetary ranges require one choice and preserve a saved proposal', async () => {
  const {say,calls} = dialogue('NEED')
  const original = await say('Krečenje u Nišu sutra od 9 do 12, dve osobe, 3 sata, 5000 RSD ukupno.')
  for (const [field,text] of [
    ['people','2 osobe ili 3 osobe'],['people','dvoje ili troje'],['people','Između 2 i 4 osobe'],
    ['price','od 1000 do 2000 po osobi'],['price','5.000–7.000 dinara'],['price','5000 ili 7000 ukupno'],
    ['time','od 10 do 11 ili od 15 do 16'],['time','sutra ili u petak'],
    ['duration','2 sata ili 3 sata'],['duration','2 do 3 sata'],
  ] as const) {
    const answer = await say(text,{field})
    assert.equal(answer.missing[0],field,text)
    assert.deepEqual(answer.facts,original.facts,text)
  }
  const moved = await say('10 do 14',{field:'time'})
  assert.deepEqual(moved.facts.schedule,{
    kind:'FIXED_WINDOW',startsAt:'2026-12-21T09:00:00.000Z',endsAt:'2026-12-21T13:00:00.000Z',
  })
  assert.equal((await say('dva i po sata',{field:'duration'})).facts.durationMinutes,150)
  assert.equal((await say('2h45min',{field:'duration'})).facts.durationMinutes,165)
  assert.equal((await say('ne dve osobe nego tri',{field:'people'})).facts.people,3)
  assert.equal(calls(),0)
})

test('repeated worker choices preserve per-service attributes and newly proposed services', async () => {
  const {say,calls} = dialogue('WORKER')
  const text = 'Nudim molerske radove privatno u Beogradu do 15km.'
  const base = await say(text)
  for (const answer of ['Molerski radovi','Beograd','15 km','Privatno','Na terenu','Kao fizičko lice','Samo molerski radovi']) {
    const repeated = await say(answer)
    assert.equal(repeated.status,'READY',answer)
    assert.deepEqual(repeated.facts,base.facts,answer)
  }
  const again = await runInterview({ ...context,role:'WORKER',facts:base.facts,text,
    history:[{ role:'user', text },{ role:'assistant',text:base.reply }] },async () => {
      assert.fail('no model call for unchanged last message')
  })
  assert.equal(again.source,'LOCAL')
  assert.equal(again.status,'READY')
  assert.equal(calls(),0)
  await say('Dodaj dizajn logotipa online poslovno.')
  assert.deepEqual((await say('Samo molerski radovi')).facts,base.facts)
  await say('Dodaj popravku dronova privatno.')
  const withNew = await say('Na terenu.')
  const before = calls()
  const same = await say('Popravka dronova',{field:'service',serviceIndex:1})
  assert.deepEqual(same.facts,withNew.facts)
  assert.equal(calls(),before)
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
