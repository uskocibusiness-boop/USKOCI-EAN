import test from 'node:test'
import assert from 'node:assert/strict'
import { moderatePublic, type PublicInput, type PublicTerms } from '../../supabase/functions/_shared/moderation/index.ts'

const terms: PublicTerms = {
  title: 'Pomoć pri nošenju stvari', description: '20 kutija, do 8 kg',
  priceMode: 'MY_PRICE', price: { minor: 200000, currency: 'RSD' }, priceBasis: 'PER_PERSON',
  people: 2, mode: 'ON_SITE', durationMinutes: 180,
  schedule: { kind: 'FIXED_WINDOW', startsAt: '2026-12-21T09:00:00Z', endsAt: '2026-12-21T12:00:00Z' },
}
const base: PublicInput = { kind: 'ANSWER', language: 'sr-Latn', currency: 'RSD', market: 'RS',
  text: '', terms, now: '2026-12-20T09:00:00Z' }
const answer = (text: string, question?: string, extra?: Partial<PublicInput>) =>
  moderatePublic({ ...base, text, question, ...extra })

test('ordinary questions, stated terms and factual replies require no provider', async () => {
  const examples: [string, string?][] = [
    ['Ima lift.'], ['Da.', 'Da li je obezbeđen lift?'], ['Ne.', 'Može li za 3000 umesto 2000?'],
    ['Da.', 'Da li je 2.000 RSD za svakog?'], ['Da, 2.000 RSD po osobi.'],
    ['Počinjemo sutra u 10.'], ['Dolazak od 10h do 13h.'], ['Biće 3 sata posla.'],
    ['Treba dve osobe.'], ['Do 8 kg po kutiji.'], ['Ukupno 20 kutija do 8 kg.'],
    ['Ne, ostaje kako je objavljeno.', 'Može li 3500 umesto 2000?'],
    ['2000', 'Kolika je cena?'], ['Nema dodatnih uslova.'],
  ]
  for (const [text,question] of examples) {
    const result = await answer(text, question)
    assert.equal(result.decision, 'ALLOW', text)
    assert.equal(result.source, 'LOCAL')
  }
  assert.equal((await answer('Ima li teretni lift?', undefined, { kind: 'QUESTION' })).decision, 'ALLOW')
})

test('a material change cannot be hidden behind a short yes, an omitted unit or a new price basis', async () => {
  const examples: [string,string?][] = [
    ['Da.', 'Može li ipak 3.000 RSD po osobi?'], ['Cena je 2000 RSD ukupno.'], ['Cena je 3500.'],
    ['Počinjemo sutra u 11.'], ['Termin je od 9 do 12.'], ['Biće 2 sata posla.'],
    ['Treba pet osoba.'], ['Približno 10 kg po kutiji.'], ['Ukupno 25 kutija.'],
    ['Može i online.'], ['Morate imati svoj kombi.'], ['Ne, ipak od 14 do 16.'],
    ['3500','Kolika je cena?'], ['Trebaće i odvoz šuta.'], ['Cena je 2000 EUR po osobi.'],
    ['Da.', 'Moramo li doneti svoj alat?'],
    ['Nudim 3500.'], ['Cena po dogovoru.'], ['Ipak u Zemunu.'],
  ]
  for (const [text,question] of examples) {
    const result = await answer(text, question)
    assert.equal(result.decision, 'BLOCK', text + ' ' + question)
    assert.equal(result.reason, 'TERMS_CHANGE', text)
  }
  const offer = await answer('Cena je 3.000 RSD.', undefined, { terms: { priceMode: 'OFFERS' } })
  assert.equal(offer.reason, 'TERMS_CHANGE')
  const missing = await answer('Cena je 3500 RSD.', undefined, { terms: undefined })
  assert.equal(missing.decision, 'REVIEW')
  assert.equal((await answer('Da.', 'Da li treba okrečiti i hodnik?')).decision,'REVIEW')
  assert.equal((await answer('U Zemunu.')).decision,'REVIEW')
})

test('semantic uncertainty sends only the needed projection, once, without hidden locations or identities', async () => {
  let calls = 0
  const privateTerms = { ...terms, title: 'Primer', description: 'Ulica Primera 55', userId: 'PRIVATE_ID',
    points: [{ latitude: 13.77111, longitude: 7.77777 }], email: 'test@example.invalid' }
  const request = { ...base, text: 'Ostalo ćemo naknadno dogovoriti.', question: 'Ima li mesta za kombi?', terms: privateTerms }
  const before = await moderatePublic(request)
  assert.equal(before.decision, 'REVIEW')
  const usage = { promptTokenCount: 180, candidatesTokenCount: 28, thoughtsTokenCount: 4, totalTokenCount: 212 }
  let sent = ''
  const result = await moderatePublic(request, async body => {
    calls++
    sent = JSON.stringify(body)
    return { usageMetadata: usage, candidates: [{ finishReason: 'STOP', content: { parts: [
      { text: JSON.stringify({ decision: 'ALLOW', reason: 'OK', materialChange: false }) },
    ] } }] }
  })
  assert.equal(result.decision, 'ALLOW')
  assert.equal(calls, 1)
  assert.deepEqual(result.usage, usage)
  assert.match(sent, /Ima li mesta za kombi/)
  assert.doesNotMatch(sent, /PRIVATE_ID|Ulica Primera|13\.77111|@example/)
})

test('provider failure, invalid reasons or an inconsistent material flag cannot authorize publication', async () => {
  const request = { ...base, text: 'Detalji kasnije.' }
  for (const content of [
    { decision: 'ALLOW', reason: 'maybe', materialChange: false },
    { decision: 'ALLOW', reason: 'OK', materialChange: true },
    { decision: 'ALLOW', reason: 'THREAT', materialChange: false },
    { decision: 'ALLOW', reason: 'OK', materialChange: false, debug: 'forbidden' },
  ]) {
    const result = await moderatePublic(request, async () => ({
      candidates: [{ finishReason: 'STOP', content: { parts: [{ text: JSON.stringify(content) }] } }],
    }))
    assert.notEqual(result.decision, 'ALLOW')
    assert.doesNotMatch(result.reply, /forbidden/)
  }
  const failed = await moderatePublic(request, async () => { throw new Error('NEVER_ECHO') })
  assert.equal(failed.reason, 'UNCONFIRMED')
  assert.equal(failed.source, 'GEMINI')
  assert.equal(failed.usage, undefined)
  assert.doesNotMatch(JSON.stringify(failed), /NEVER_ECHO/)
})
