import assert from 'node:assert/strict'
import test from 'node:test'
import { privacyReason, scrubInterviewText, scrubPublicText } from '../../supabase/functions/_shared/moderation/privacy.ts'
import { checkPublicText } from '../../supabase/functions/_shared/moderation/policy.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { base, contextOf } from '../interview/dialogue.mts'

const allowed = { role:'NEED', locationAllowed:true } as const
const manual = { role:'NEED', locationAllowed:false } as const
const worker = { role:'WORKER', locationAllowed:true } as const
const withheld = [undefined, manual, worker] as const

test('owner dialogue is complete in manual mode, while prior withheld map actions cannot be replayed', () => {
  const text='Novi Sad, Bulevar primera 18. Čekanje je 15 minuta.'
  const prepared = modelRequest({...base, text, locationAllowed:false, requestId:'turn', history:[
    {role:'user',text:'Trg izmišljeni 53, cena 6.000 dinara'},
    {role:'assistant',text:'Koliko je potrebno čekati?'},
    {role:'user',text:'Ulica Privatna 41'},
    {role:'assistant',text:'Ulica Privatna 41',privateMap:true},
  ]}).request
  const turn=contextOf(prepared)
  assert.match(turn.text,/Novi Sad.+Čekanje je 15 minuta/)
  assert.equal(turn.text,text)
  assert.equal(turn.history[0]?.text,'Trg izmišljeni 53, cena 6.000 dinara')
  assert.equal(turn.history.length,2)
  assert.doesNotMatch(JSON.stringify(prepared.contents),/Privatna 41/iu)
  const withPermission = modelRequest({...base,text,requestId:'turn',locationAllowed:true}).request
  assert.equal(contextOf(withPermission).text,text)
  const workerTurn = modelRequest({...base,...worker,text,requestId:'turn'}).request
  assert.equal(contextOf(workerTurn).text,text)
  assert.equal(checkPublicText(text).decision,'BLOCK')
})

test('a private address leaves the town and independently stated waiting time in manual input and history', () => {
  for (const [text,town,wait] of [
    ['Novi Sad, Bulevar primera 18. Čekanje je 15 minuta.', 'Novi Sad', 'Čekanje je 15 minuta'],
    ['Нови Сад, Булевар примера 18. Чекање је 15 минута.', 'Нови Сад', 'Чекање је 15 минута'],
    ['Novi Sad Bulevar primera 18 čekanje je 15 minuta', 'Novi Sad', 'čekanje je 15 minuta'],
  ] as const) {
    assert.deepEqual(scrubInterviewText(text,allowed),{text,removed:[]})
    for (const policy of withheld) {
      const result = scrubInterviewText(text,policy)
      assert.deepEqual(result.removed,['PRIVATE_ADDRESS'])
      assert.ok(result.text.startsWith(town) && result.text.includes(wait),result.text)
      assert.doesNotMatch(result.text,/bulevar|булевар|primera|примера|18/iu)
    }
  }
})

test('spoken conditions keep their order, currency, return trip and units on either side of a withheld street', () => {
  for (const text of [
    'Ulica Primera 18 sačekajte me 15 minuta i vratite me ukupno 6.000 dinara',
    'sačekajte me 15 minuta i vratite me ukupno 6.000 dinara Ulica Primera 18',
    'Ulica Primera 18. Sačekajte me 15 minuta i vratite me. Ukupno 6.000 dinara.',
    'Ulica Primera 18, sačekajte me 15 minuta i vratite me, ukupno 6.000 dinara.',
  ]) {
    const result = scrubInterviewText(text,manual)
    assert.match(result.text,/sačekajte me 15 minuta i vratite me.+ukupno 6\.000 dinara/iu,text)
    assert.doesNotMatch(result.text,/ulica|primera|18/iu)
    assert.deepEqual(result.removed,['PRIVATE_ADDRESS'])
    assert.deepEqual(scrubInterviewText(text,allowed),{text,removed:[]})
  }
  const result = scrubInterviewText('Улица Примера 18. Утовар 2 кутије. Цена 6.000 динара.',manual)
  assert.match(result.text,/Утовар 2 кутије.+Цена 6\.000 динара/u)
  assert.doesNotMatch(result.text,/Улица|Примера|18/u)
  assert.equal(scrubInterviewText('Улица Његошева 14 чекање је 15 минута укупно 6.000 РСД',manual).text,
    'чекање је 15 минута укупно 6.000 РСД')
})

test('private telephone or email never suppresses independent cost and time, even in dictated input', () => {
  for (const policy of [...withheld,allowed]) {
    for (const [text,condition] of [
      ['Broj telefona je 060 000 0000. Cena je 6000 dinara.', 'Cena je 6000 dinara'],
      ['Broj telefona je 060 000 0000 cena je 6000 dinara', 'cena je 6000 dinara'],
      ['Телефон је 060 000 0000 чекање је 15 минута цена 6.000 динара', 'чекање је 15 минута цена 6.000 динара'],
      ['Ukupno 6.000 dinara telefon 060 000 0000', 'Ukupno 6.000 dinara'],
      ['Kontakt: test@primer.invalid čekanje 15 minuta', 'čekanje 15 minuta'],
      ['Sačekajte me 15 minuta i vratite me test@primer.invalid', 'Sačekajte me 15 minuta i vratite me'],
      ['Čekanje 15 minuta, cena 6.000 dinara, Javite mi se na 060 000 0000', 'Čekanje 15 minuta, cena 6.000 dinara'],
    ] as const) {
      const result = scrubInterviewText(text,policy)
      assert.ok(result.text.includes(condition),text)
      assert.doesNotMatch(result.text,/060|0000|telefon|телефон|kontakt|test|primer|@/iu)
      assert.deepEqual(result.removed,['CONTACT'],text)
    }
  }
})

test('a location grant never authorizes a contact, nor does a measurement authorize an address or entry note', () => {
  const mixed = 'Novi Sad Bulevar primera 18 pozovi 060 000 0000 čekanje je 15 minuta'
  for (const policy of [...withheld,allowed]) {
    const result = scrubInterviewText(mixed,policy)
    assert.ok(result.removed.includes('CONTACT'))
    assert.ok(result.text.includes('čekanje je 15 minuta'))
    assert.doesNotMatch(result.text,/060|0000|pozovi/u)
    assert.equal(result.text.includes('Bulevar primera 18'),policy===allowed)
    for (const detail of [
      'šifra za ulaz 6219', 'стан 27', 'interfon Primer', 'moje ime je Primer',
      'ključ je ispod otirača', '44.91234, 20.51234', '060, 000, 0000', 'test@primer.invalid',
    ]) {
      const reduced=scrubInterviewText('Bulevar testa 18, '+detail+', čekanje je 15 minuta',policy)
      assert.ok(reduced.removed.length,detail)
      assert.doesNotMatch(reduced.text,/6219|27|primer|otirač|91234|51234|060|000|@/iu,detail)
      if (policy!==allowed) assert.doesNotMatch(reduced.text,/bulevar|testa|18/iu,detail)
    }
  }
  for (const text of ['Ulica Primera 15 minuta', 'Bulevar Primera 18 kutija', 'Trg Primera 3D štampa',
    'Ulica 27. marta 18 čekanje 15 minuta', 'Gagarina 24 sutra', 'Ulaz 12 šifra je 6000 dinara',
    'Bulevar primera 18 stan 25 čekanje 15 minuta', 'Trg primera 3D šifra za ulaz 1234 cena 6000 dinara']) {
    assert.doesNotMatch(scrubInterviewText(text,manual).text,/ulica|trg|primera|bulevar|gagarina|stan|ulaz|šifra|1234|18|25|3D|24|27|marta/iu,text)
  }
})

test('an ambiguous street date, house suffix or code continuation is not an independent quantity', () => {
  for (const policy of withheld) {
    for (const text of [
      'Ulica 25 maja 3D štampa', 'Ulica 1. maja 3 m²', 'Булевар 12. фебруара 3Д штампа',
      'Ulica Primera, 15 minuta', 'Trg Primera, 3D štampa', 'Na Trgu Primera, 3d štampa',
      'Gagarina 27. marta 14 m2', 'Ime na vratima. Milan 15 minuta', 'Šifra. 12. 34 dinara.',
      'Šifra. 1234 dinara', 'Šifra za ulaz je, 1234 dinara', 'Број стана. 1234 динара',
      'Bulevar Primera 18. Šifra. 1234 dinara. Čekanje 15 minuta.',
    ]) {
      const result=scrubInterviewText(text,policy)
      assert.ok(result.removed.length,text)
      assert.doesNotMatch(result.text,/maja|фебруара|marta|3D|3Д|1234|34|Milan|Primera|18/iu,text)
      if (text==='Ulica Primera, 15 minuta') assert.equal(result.text,'')
    }
  }
  assert.equal(scrubInterviewText('Ulica prva 18 čekanje 15 minuta pozovi 0600000000',manual).text,
    'čekanje 15 minuta')
})

test('trader and 3D work are legitimate in a profile and public description; real square names stay private', () => {
  for (const text of [
    'Kao trgovac radim 3D štampu.', 'Као трговац радим 3Д штампу.',
    'Trgovac sam i izrađujem predmete 3D štampom.', 'Kao trgovac nudim 2 usluge.',
  ]) {
    assert.deepEqual(scrubInterviewText(text,worker),{text,removed:[]})
    assert.deepEqual(scrubPublicText(text),{text,removed:[]})
    assert.equal(privacyReason(text,'assistant'),undefined)
    assert.equal(checkPublicText(text).reason,'OK')
  }
  for (const detail of [
    'Trg primera 3D', 'На Тргу примера 3Д', 'УЛИЦА ПРИМЕРА 18', 'Od Trga primera br. 3D', 'Trgovačka 18',
    'Trgu primera, 3D', 'Ulica Trgovac 3D', 'Trg primera 3/4', 'Bulevar primera 18',
  ]) {
    for (const text of [detail,'Kao trgovac radim 3D štampu. '+detail]) {
      assert.equal(privacyReason(text),'PRIVATE_ADDRESS',text)
      assert.equal(checkPublicText(text).reason,'PRIVATE_ADDRESS',text)
      assert.ok(scrubInterviewText(text,worker).removed.includes('PRIVATE_ADDRESS'),text)
    }
  }
  for (const detail of ['060 000 0000','test@primer.invalid','ЗОВИТЕ НА 060 000 0000']) {
    const text='Kao trgovac radim 3D štampu. '+detail
    assert.equal(checkPublicText(text).reason,'CONTACT')
    assert.deepEqual(scrubInterviewText(text,worker),{text:'Kao trgovac radim 3D štampu.',removed:['CONTACT']})
  }
})
