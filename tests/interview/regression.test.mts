import test from 'node:test'
import assert from 'node:assert/strict'
import {
  runInterview, seedCatalog, type InterviewInput, type InterviewResult, type Role,
} from '../../supabase/functions/_shared/interview/index.ts'
import { markets, type MarketCode, type Language } from '../../supabase/functions/_shared/region/markets.ts'

const ctx = {
  market: 'RS', currency: 'RSD', timeZone: 'Europe/Belgrade', language: 'sr-Latn', now: '2026-12-20T09:00:00Z',
}
const code = (index: number) => 'a1300000-0000-4000-8000-000000000' + String(index).padStart(3, '0')
const ask = (role: Role, text: string, last?: InterviewResult, context?: Partial<InterviewInput>) =>
  runInterview({ ...ctx, role, text, ...context, facts: last?.facts })

test('784 complete, model-free interviews cover every original service and allowed mode for both roles', async () => {
  let completed = 0
  for (const service of seedCatalog.nodes) {
    for (const mode of service.modes) {
      for (const role of ['NEED', 'WORKER'] as const) {
        const worker = role === 'WORKER'
        const where = mode === 'REMOTE' ? ' na daljinu' : ' na terenu'
        const details = worker
          ? ' privatno' + (mode === 'REMOTE' ? '' : ' u Beogradu do 20 km')
          : (mode === 'REMOTE' ? '' : ' iz Beograda do Novog Sada') + ', 2 osobe, sutra, ponude'
        const text = (worker ? 'Nudim ' : 'Treba mi ') + service.label + where + details + '.'
        const result = await ask(role, text)
        assert.equal(result.status, 'READY', text + ' ' + result.reply)
        assert.equal(result.source, 'LOCAL')
        assert.equal(result.facts.services.length, 1, text)
        assert.equal(result.facts.services[0]?.id, service.id, text)
        assert.deepEqual(result.facts.services[0]?.modes, [mode], text)
        if (worker) assert.equal(result.facts.services[0]?.capacity, 'PRIVATE', text)
        completed++
      }
    }
  }
  assert.equal(completed, 784)
})

test('the word business in a subject never implies a provider declaration', async () => {
  const profile = await ask('WORKER', 'Nudim poslovno savetovanje na daljinu.')
  assert.equal(profile.status, 'ASK')
  assert.equal(profile.missing[0], 'capacity')
  assert.equal(profile.facts.services[0]?.capacity, undefined)
  const mixed = await ask('WORKER', 'Nudim dizajn logotipa privatno i šetanje pasa poslovno u Beogradu do 10 km.')
  assert.equal(mixed.status, 'READY')
  assert.deepEqual(mixed.facts.services.map(s => s.capacity), ['PRIVATE','BUSINESS'])
  const bio = await ask('WORKER', 'O meni: Volim i krečenje zidova.', mixed)
  assert.equal(bio.facts.bio, 'Volim i krečenje zidova.')
  assert.deepEqual(bio.facts.services, mixed.facts.services)
  const clean = await ask('WORKER', 'Ukloni biografiju.', bio)
  assert.equal(clean.facts.bio, undefined)
})

test('physical help retains item count, weight and explicit handling without inventing a fixed end from an estimate', async () => {
  const request = await ask('NEED', 'Trebaju mi dve osobe za nošenje 20 kutija do 8 kg u Beogradu, 22.12. u 17.00, oko sat vremena. Plaćam 2.000 RSD svakoj.')
  assert.equal(request.missing[0], 'timeEnd')
  assert.equal(request.facts.services[0]?.id, code(103))
  assert.equal(request.facts.schedule?.startsAt, '2026-12-22T16:00:00.000Z')
  assert.equal(request.facts.schedule?.endsAt, undefined)
  assert.equal(request.facts.durationMinutes, 60)
  assert.equal(request.facts.people, 2)
  assert.equal(request.facts.price?.minor, 200000)
  assert.equal(request.facts.priceBasis, 'PER_PERSON')
  const timed = await ask('NEED', 'Do 18h.', request)
  assert.equal(timed.status, 'READY')
  const refined = await ask('NEED', 'Kutije treba nositi uspravno.', timed)
  assert.equal(refined.status, 'READY')
  assert.equal(refined.facts.description, 'Pomoć pri nošenju stvari · 20 kutija, do 8 kg, uspravno')
  assert.deepEqual(refined.facts.services, request.facts.services)
  assert.equal(refined.facts.schedule?.endsAt, '2026-12-22T17:00:00.000Z')
  const changed = await ask('NEED', 'Ipak 24.12.', refined)
  assert.equal(changed.facts.schedule?.startsAt, '2026-12-24T16:00:00.000Z')
  assert.equal(changed.facts.schedule?.endsAt, '2026-12-24T17:00:00.000Z')
  assert.equal(changed.facts.description, refined.facts.description)
})

test('moving help, a moving company and post-move cleaning are distinct intents', async () => {
  const help = await ask('WORKER', 'Mogu da pomažem oko selidbe i nosim stvari, ali ne vozim. Beograd i okolina do 20 km, privatno.')
  assert.deepEqual(help.facts.services.map(s => s.id), [code(103)])
  const company = await ask('WORKER', 'Nudim selidbe poslovno u Beogradu, do 30 km.')
  assert.deepEqual(company.facts.services.map(s => s.id), [code(111)])
  const cleanup = await ask('WORKER', 'Privatno radim čišćenje stana posle selidbe na teritoriji Beograda do 25 km.')
  assert.deepEqual(cleanup.facts.services.map(s => s.id), [code(81)])
  const exclusion = await ask('WORKER', 'Molerski radovi, osim gletovanja, ne radim ni tapete. Novi Sad, privatno, do 20 km.')
  assert.deepEqual(exclusion.facts.excludedServiceIds, [code(6), code(7)])
})

test('partial workshop handoff can be finished by naming countries or a city', async () => {
  const profile = await ask('WORKER', 'Nudim 3D štampu privatno na daljinu.')
  const incomplete = await ask('WORKER', 'Šaljem poštom.', profile)
  assert.equal(incomplete.missing[0], 'handoff')
  const shipping = await ask('WORKER', 'Srbija i Hrvatska.', incomplete)
  assert.equal(shipping.status, 'READY')
  assert.deepEqual(shipping.facts.services[0]?.handoff?.shippingCountries, ['RS','HR'])
  const pickup = await ask('WORKER', 'Novi Sad.', profile)
  assert.equal(pickup.status, 'READY')
  assert.deepEqual(pickup.facts.services[0]?.handoff?.localExchange, { countryCode: 'RS', city: 'Novi Sad' })
})

test('a stale proposal is rebound to the accepted canonical service even if another conversation chose a different parent', async () => {
  const profile = await ask('WORKER', 'Nudim servis dronova privatno u Nišu, 15 km.')
  const added = { id: 'concurrent', parentId: code(305), kind: 'SERVICE' as const, label: 'Сервис дронова',
    modes: ['ON_SITE' as const], discovered: true }
  const catalog = { version: 2, nodes: [...seedCatalog.nodes, added] }
  const recovered = await ask('WORKER', 'Ipak 20 km.', profile, { catalog })
  assert.deepEqual(recovered.facts.services[0], { id: added.id, label: added.label, modes: ['ON_SITE'], capacity: 'PRIVATE' })
  assert.equal(recovered.status, 'READY')
})

test('worker declarations in all launch languages support single-turn and multi-turn completion', async () => {
  const samples: [MarketCode, Language, string, string][] = [
    ['RS','sr-Latn','Nudim šetanje pasa u Beogradu, 15 km.', 'Privatno.'],
    ['RS','sr-Cyrl','Приватно шетам псе у Београду до 15 км.', ''],
    ['ME','sr-Latn','Šetam pse u Podgorici do 15 km privatno.', ''],
    ['BA','bs','Šetanje pasa u Sarajevu do 15 km.', 'Privatno.'],
    ['HR','hr','Nudim šetanje pasa u Zagrebu do 15 km.', 'Privatno.'],
    ['SI','sl','Sprehajanje psov v Ljubljani do 15 km.', 'Zasebno.'],
    ['MK','mk','Нудам шетање кучиња во Скопје до 15 км.', 'Приватно.'],
    ['AL','sq','Ofroj shëtitje qensh në Tiranë, 15 km.', 'Si individ.'],
    ['RS','en','Dog walking in Belgrade, 15 km.', 'As an individual.'],
  ]
  for (const [market, language, text, declaration] of samples) {
    const { currency, timeZone } = markets[market]
    const options = { market, language, currency, timeZone }
    let response = await ask('WORKER', text, undefined, options)
    if (declaration) {
      assert.equal(response.missing[0], 'capacity', text)
      response = await ask('WORKER', declaration, response, options)
    }
    assert.equal(response.status, 'READY', JSON.stringify(response))
    assert.equal(response.facts.services[0]?.id, code(290))
    assert.equal(response.facts.services[0]?.capacity, 'PRIVATE')
    assert.equal(response.facts.radiusKm, 15)
    assert.equal(response.facts.areas?.length, 1)
  }
})

test('Albanian location prepositions are distinct from exclusions and a declaration is not a shipping country', async () => {
  const al = { market: 'AL', currency: 'ALL', language: 'sq', timeZone: 'Europe/Tirane' }
  const job = await ask('NEED','Në Tiranë më duhet pastrim banese nesër, 3000 lekë.',undefined,al)
  assert.equal(job.status,'READY')
  assert.deepEqual(job.facts.locations,['Tiranë'])
  assert.equal(job.facts.services[0]?.id,code(81))
  const work = await ask('WORKER','Ne Tirane ofroj lyerje muresh si individ, 12 km.',undefined,al)
  assert.equal(work.status,'READY')
  assert.deepEqual(work.facts.services.map(s => s.id),[code(5)])
  const exclude = await ask('WORKER','Në Tiranë nuk ofroj lyerje muresh, vetëm shëtitje qensh si individ, 12 km.',work,al)
  assert.deepEqual(exclude.facts.excludedServiceIds,[code(5)])
  assert.deepEqual(exclude.facts.services.map(s => s.id),[code(290)])
  const shipping = await ask('WORKER','Ofroj printim 3D online me postë si biznes.',undefined,al)
  assert.equal(shipping.missing[0],'handoff')
  assert.equal(shipping.facts.services[0]?.handoff?.shippingCountries,undefined)
  const country = await ask('WORKER','Shqipëri.',shipping,al)
  assert.deepEqual(country.facts.services[0]?.handoff?.shippingCountries,['AL'])
})

test('English dinar amounts after a time window are distinct from a telephone number', async () => {
  const text = 'I need someone to paint the walls in Belgrade tomorrow from 9 to 12. 5000 dinars total.'
  const job = await ask('NEED',text,undefined,{ language:'en' })
  assert.equal(job.status,'READY')
  assert.equal(job.facts.price?.minor,500000)
  assert.equal(job.facts.services[0]?.id,code(5))
  const withPhone = await ask('NEED',text + ' 061 000 0000',undefined,{ language:'en' })
  assert.equal(withPhone.missing[0],'contact')
})

test('spoken quantities describe the work without silently setting crew size', async () => {
  const boxes = await ask('NEED','Neko da prenese dve kutije od 25 kg iz Beograda do Novog Sada, sutra, 5000 din ukupno.')
  assert.equal(boxes.missing[0],'people')
  assert.equal(boxes.facts.people,undefined)
  assert.match(boxes.facts.description!,/dve kutije/)
  assert.match(boxes.facts.description!,/25 kg/)
  const job = await ask('NEED','Sutra pomoć pri nošenju dva ormara u Beogradu, 2 sata, jedna osoba, 1500 din/h.')
  assert.equal(job.status,'READY')
  assert.match(job.facts.description!,/dva ormara/)
  assert.equal(job.facts.people,1)
  assert.equal(job.facts.durationMinutes,120)
  const walk = await ask('NEED','Neko da mi izvede psa sutra od 9 do 10 u Novom Sadu, 1000 din.')
  assert.equal(walk.facts.services[0]?.id,code(290))
  const house = await ask('NEED','Stan od 50m2 treba očistiti u Nišu, sutra od 9 do 12, 4000 dinara.')
  assert.equal(house.facts.services[0]?.id,code(81))
  assert.match(house.facts.description!,/50m2/)
})

test('one hourly rate is per worker, while a single total covers the whole group', async () => {
  const task = 'Pomoć pri nošenju stvari u Nišu, sutra, '
  for (const [payment, basis] of [
    ['1500 na sat po osobi','HOURLY'], ['1500 RSD/h po osobi','HOURLY'],
    ['1500 dinara po satu i po osobi','HOURLY'], ['1500 za sve ljude','TOTAL'],
    ['1500 za oboje','TOTAL'], ['1500 dinara za njih dvoje','TOTAL'],
    ['1500 RSD po čoveku','PER_PERSON'], ['1500 svakome','PER_PERSON'],
  ]) {
    const job = await ask('NEED',task + 'dve osobe, 3 sata, ' + payment)
    assert.equal(job.status,'READY',payment)
    assert.equal(job.facts.people,2,payment)
    assert.equal(job.facts.durationMinutes,180,payment)
    assert.equal(job.facts.price?.minor,150000,payment)
    assert.equal(job.facts.priceBasis,basis,payment)
  }
  const both = await ask('NEED',task + 'dve osobe, 3 sata, 1500 RSD po satu za sve ljude.')
  assert.ok(both.missing.includes('priceBasis'))
  assert.equal(both.facts.priceBasis,undefined)
  for (const item of ['dvoje vrata','3 kg','dva ormara','5 kutija','kod nas tri sata','od 10 do 13']) {
    const unknown = await ask('NEED',task + item + ', 5000 RSD ukupno.')
    assert.equal(unknown.facts.people,undefined,item)
    assert.ok(unknown.missing.includes('people'),item)
  }
})

test('a trade prompts for scope in every language and cannot authorise work by itself', async () => {
  const samples: [MarketCode,Language,string,string,number][] = [
    ['RS','sr-Latn','Ja sam moler iz Kragujevca, privatno do 20 km.','Samo krečenje.',5],
    ['RS','sr-Cyrl','Ја сам водоинсталатер у Нишу, приватно, 20 km.','Све.',28],
    ['BA','bs','Krojačica sam u Sarajevu, privatno, 20 km.','Samo skraćivanje odjeće.',330],
    ['HR','hr','Radim kao soboslikar u Zagrebu, privatno, 20 km.','Bojanje zidova.',5],
    ['SI','sl','Sem vodovodar v Ljubljani, zasebno, 20 km.','Popravilo pipe.',29],
    ['MK','mk','Јас сум молер во Скопје, приватно, 20 км.','Бојадисување ѕидови.',5],
    ['AL','sq','Jam hidraulik në Tiranë, si individ, 20 km.','Riparim rubineti.',29],
    ['RS','en','I am a house painter in Belgrade, as an individual, 20 km.','Wall painting.',5],
  ]
  let calls = 0
  const transport = async () => { calls++; throw Error('offline') }
  for (const [market,language,text,reply,id] of samples) {
    const { currency,timeZone } = markets[market]
    const input = { ...ctx,role:'WORKER' as const,market,language,currency,timeZone,text }
    const first = await runInterview(input,transport)
    assert.equal(first.status,'ASK',text)
    assert.equal(first.missing[0],'specify',text)
    assert.deepEqual(first.facts.services,[],text)
    const history: InterviewInput['history'] = [{ role:'user',text },{ role:'assistant',text:first.reply }]
    const result = await runInterview({ ...input,history,facts:first.facts,text:reply },transport)
    assert.equal(result.facts.services[0]?.id,code(id),text)
    assert.equal(result.facts.services[0]?.capacity,'PRIVATE')
    assert.deepEqual(result.facts.areas,first.facts.areas)
    assert.equal(result.facts.radiusKm,20)
    if (id === 330) assert.equal(result.missing[0],'mode')
    else assert.equal(result.status,'READY',text)
  }
  assert.equal(calls,0)
})

test('a bare yes or a different service never inherits permission for the suggested trade', async () => {
  const text = 'Ja sam moler iz Kragujevca, privatno do 20 km.'
  const first = await ask('WORKER',text)
  const history: InterviewInput['history'] = [{ role:'user',text },{ role:'assistant',text:first.reply }]
  assert.deepEqual((await ask('WORKER','Da.',first,{history})).facts.services,[])
  assert.deepEqual((await ask('WORKER','Sve.',first)).facts.services,[])
  const other = await ask('WORKER','Dizajn logotipa na daljinu.',first,{history})
  assert.equal(other.facts.services[0]?.capacity,undefined)
  assert.equal(other.missing[0],'capacity')
  const broad = await ask('WORKER','Sve.',first,{history})
  assert.equal(broad.facts.services[0]?.id,code(4))
  const revision = await ask('WORKER','Samo krečenje, ali poslovno.',first,{history})
  assert.equal(revision.facts.services[0]?.capacity,'BUSINESS')
})
