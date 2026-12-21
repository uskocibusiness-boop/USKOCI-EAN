import assert from 'node:assert/strict'
import test from 'node:test'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { base, contextOf } from './dialogue.mts'
import { privacyReason, scrubInterviewText, scrubPublicText } from '../../supabase/functions/_shared/moderation/privacy.ts'
import { checkPublicText } from '../../supabase/functions/_shared/moderation/policy.ts'

const enabled = { role:'NEED', locationAllowed:true } as const
const address = 'Ulica Izmišljena 123'
const task = 'Treba mi moler u Novom Sadu'

test('floor and lift conditions survive a direct answer with or without map consent', () => {
  for (const text of [
    '4. sprat bez lifta.', 'Četvrti sprat, nema lifta.', 'Treba mi selidba na 4. sprat bez lifta.',
    'На четвртом спрату са лифтом.', '3. спрат, лифт не ради.', 'Sprat 4 bez lifta.',
  ]) {
    for (const policy of [enabled,{role:'NEED',locationAllowed:false},undefined] as const) {
      assert.deepEqual(scrubInterviewText(text,policy),{text,removed:[]},text)
    }
  }
  const complete = 'Treba mi selidba u Novom Sadu, četvrti sprat bez lifta, dve fotelje i krevet.'
  assert.deepEqual(scrubInterviewText(complete,enabled),{text:complete,removed:[]})
})

test('the carrying detail does not authorize private information about the person or the entry', () => {
  const floor = '4. спрат без лифта'
  for (const detail of ['stan 14', 'улаз Б', 'код за лифт 1234', 'шифра за улаз 3322',
    'име на вратима Пример', 'позовите 060 123 4567', 'primer@example.invalid']) {
    const input = [address,floor,detail].join(', ')
    assert.equal(scrubInterviewText(input,enabled).text,address+', '+floor,detail)
    assert.equal(scrubInterviewText(input).text,floor,detail)
  }
  assert.equal(scrubInterviewText('Stan 4. sprat bez lifta.',enabled).text,'')
})

test('a generic task address question is private to the assistant context', () => {
  for (const text of ['Koja je tačna adresa?', 'Na kojoj tačnoj adresi se radi?',
    'На којој тачној адреси се ради?', 'Која је тачна адреса задатка?',
    'Na kojoj adresi je utovar? Ako ne znate tačnu adresu, dovoljan je obližnji orijentir.',
    'Možete li mi reći tačnu adresu ili bliži orijentir u Novom Sadu?',
    'Navedite tačnu adresu održavanja časa, ako je već znate.',
    'Коју тачну адресу или оријентир можемо да користимо за место утовара?',
    'Na kojoj ulici je zgrada? Odgovara li Vam da unesete tačnu adresu?']) {
    assert.equal(privacyReason(text,'assistant'),undefined,text)
    assert.equal(privacyReason(text),'PRIVATE_ADDRESS',text)
    assert.equal(checkPublicText(text).decision,'BLOCK')
  }
})

test('a generic question cannot include an actual address or pin coordinates', () => {
  for (const value of [address,'Улица Измишљена 123', 'Bulevar Evrope 48','45.12345, 20.12345']) {
    assert.equal(privacyReason('Koja je tačna adresa? Da li je to '+value+'?','assistant'),'PRIVATE_ADDRESS')
  }
})

test('map wording cannot authorize door credentials, entrance details or off-platform contact', () => {
  for (const text of ['Koja je šifra za ulaz na mapi?', 'Koji je ulaz?', 'Који је код за лифт?',
    'Koja je tačna adresa i broj stana?', 'Koja je tačna adresa? Pošaljite broj telefona.',
    'Na kojoj tačnoj adresi se radi? Koji je vaš kontakt?', 'Na mapi pogledajte primer@example.invalid.',
    'Tačna adresa je Ulica Izmišljena 123.', 'Možete li navesti tačnu adresu i šifru interfona?',
    'Pošaljite mi telefon i tačnu adresu.', 'Koja je tačna adresa? Kod za vrata?']) {
    assert.ok(privacyReason(text,'assistant'),text)
  }
})

test('only a task turn with explicit location permission can include a private address', () => {
  for (const text of [address, task+', '+address, address+', Novi Sad',
    'Треба ми молер у Новом Саду, Улица Измишљена 123, сутра.', 'Kralja Petra 15', 'Izmišljena 123']) {
    assert.deepEqual(scrubInterviewText(text,enabled),{text,removed:[]})
    for (const policy of [undefined,{role:'NEED',locationAllowed:false},{role:'WORKER',locationAllowed:true}] as const) {
      const result = scrubInterviewText(text,policy)
      assert.doesNotMatch(result.text,/Izmiš|Измиш|Petra|123|15/)
      assert.ok(result.removed.includes('PRIVATE_ADDRESS'))
    }
  }
  const inflected = task+' u Ulici Izmišljenoj 123'
  assert.deepEqual(scrubInterviewText(inflected,enabled),{text:inflected,removed:[]})
})

test('consented natural requests reach Gemini verbatim in any order', () => {
  for (const text of [
    task+', '+address+', 80 m², sutra u 17h, 30.000 din',
    'Zdravo, treba mi krečenje stana od 45 kvadrata, '+address,
    'Ulica Prva 12, do petka u 17:30. Treba obraditi oko 12,5 m² za 15.000 dinara.',
    'До 30.000 динара за 45 м², сутра од 17 до 19 ч, Улица Измишљена 123 у Новом Саду.',
    '80m2 treba srediti u Ulici Izmišljenoj 4, mogu 25/12/2026. od 9 do 13.',
    'Ulica 27. marta 4 u Beogradu, 25.12.2026. u 10:00, do 5.000 RSD.',
    'Da li neko može da popravi interfon u Ulici Prvoj 2?',
    'Treba mi majstor za kontakt na utičnici u Ulici Prvoj 12.',
    'Treba mi prevoz od Ulice Izmišljene 8 do Ulice Primerne 5 u Novom Sadu',
    'Od Ulice Prve do Bulevara drugog, 2 kutije, u 15h, 1.000 RSD.',
    'Улица Прва 12, Улица Друга 3, после 18 сати, цена по договору.',
    'Ulica Izmišljena', 'Ulica Izmišljena bez broja', 'Bulevar oslobođenja', 'Kod SPENS-a.', '12', 'broj 12',
  ]) assert.deepEqual(scrubInterviewText(text,enabled),{text,removed:[]},text)
})

test('consent to locate one or several stops never authorizes a contact, credential or flat', () => {
  const first = 'Od Ulice Prve 2 do Ulice Druge 4'
  const last = 'oko 12,5 m², do petka u 17:30, do 15.000 dinara.'
  for (const detail of [
    'stan 5, interfon Primer', 'šifra za ulaz 2233', 'lozinka, Primer123',
    'na vratima ime Primer', 'Marko Primerić', 'код за зграду 2489', 'зовем се Пример',
    'kod na interfonu 1234', '2345# šifra od vrata', 'PIN 4567', 'šifra, 1, 2, 3, 4',
    'ključ se nalazi pod saksijom', 'врата су откључана', 'na vratima je Primer Ivić',
    '060, 123, 4567', 'pozovi 060 123 4567', 'kontakt@example.invalid', '44.8192, 20.4071',
  ]) {
    const result = scrubInterviewText(first+', '+detail+', '+last,enabled)
    assert.equal(result.text,first+', '+last,detail)
    assert.ok(result.removed.length)
  }
  for (const text of ['Ulica Izmišljena', 'Bulevar oslobođenja', first]) {
    for (const policy of [undefined,{role:'NEED',locationAllowed:false},{role:'WORKER',locationAllowed:true}] as const) {
      const result = scrubInterviewText(text,policy)
      assert.doesNotMatch(result.text,/Ulic|Bulevar|Prve|Druge/)
      assert.ok(result.removed.includes('PRIVATE_ADDRESS'))
    }
  }
})

test('a separated request, town and safe time survive a private address without permission', () => {
  const input = task+', Ulica Izmisljena 9999, sutra.'
  assert.deepEqual(scrubInterviewText(input),{text:task+', sutra.',removed:['PRIVATE_ADDRESS']})
  assert.equal(scrubInterviewText('Треба ми молер у Новом Саду, Улица Измишљена 123, сутра.').text,
    'Треба ми молер у Новом Саду, сутра.')
  assert.equal(scrubInterviewText('Treba mi osoba Ime Prezime u Novom Sadu, '+address).text,'')
  assert.equal(scrubInterviewText('Treba mi pomoć kod stanara, '+address).text,'')
})

test('a street never authorizes access details, identities, contacts or unrelated numbers', () => {
  for (const detail of [
    'ulaz 4, stan 8, interfon Primer', 'šifra 4321, sprat 2', 'zvono Primer, ključ je ispod otirača',
    'код за улаз 0012, стан 9', 'Ime Prezime, pozovi 060 111 2233', 'kontakt@example.invalid',
    'https://example.invalid', 'Instagram @primer', 'telefon 06, 123, 45, 678',
    'lozinka je probna', 'JMBG 0000000000000', '44.000123, 20.000456',
  ]) {
    const result = scrubInterviewText(task+', '+address+', '+detail+', sutra.',enabled)
    assert.equal(result.text,task+', '+address+', sutra.')
    assert.ok(result.removed.length > 0)
  }
  assert.equal(scrubInterviewText(address+' ulaz 4, interfon Primer',enabled).text,address)
  for (const text of ['Ulica Izmišljena 0601234567','Ulica Izmišljena 123 4567','Ulica Izmišljena 123/4',
    'Ulaz 8, stan 2', 'Ključ je ispod otirača', 'Ulica šifra 123', 'Lozinka je '+address]) {
    assert.equal(scrubInterviewText(text,enabled).text,'')
  }
})

test('ordinary text stays intact and the private exception cannot approve a public address', () => {
  for (const text of ['Treba mi pomoć u Nišu.', 'Dve sobe, cena je 125000 RSD.', 'Radim na daljinu.']) {
    assert.deepEqual(scrubInterviewText(text,enabled),{text,removed:[]})
  }
  assert.deepEqual(scrubInterviewText('Imam dvorište. Javite se na kontakt@example.invalid.',enabled),
    {text:'Imam dvorište.',removed:['CONTACT']})
  const value = task+', '+address
  assert.equal(privacyReason(value),'PRIVATE_ADDRESS')
  assert.equal(checkPublicText(value).decision,'BLOCK')
  assert.deepEqual(scrubPublicText(value),{text:'',removed:['PRIVATE_ADDRESS']})
})

test('a visit without a street keeps the actual worker statement and its exceptions in current and past input',()=>{
  for (const text of [
    'Bavim se samo gletovanjem u Novom Sadu. Dolazim na adresu, radim kao fizičko lice privatno.',
    'Kao preduzetnik radim sve molerske poslove na teritoriji cele Srbije, dolazim na adresu. Izuzetak je gletovanje, to ne prihvatam.',
    'Долазим на адресу клијента, радим приватно.',
    'Dolazimo na dogovorenu adresu.',
    'Čistim kancelarije na adresi klijenta. Radim privatno.',
  ]) {
    const request=modelRequest({...base,text,role:'WORKER',history:[{role:'user',text}]}).request
    const ctx=contextOf(request)
    assert.equal(ctx.text,text)
    assert.deepEqual(ctx.redacted,[])
    assert.equal(ctx.history[0]?.text,text)
    assert.equal(ctx.locationAllowed,false)
  }
})

test('a generic visit never opens a profile exception for an actual street, contact or access detail',()=>{
  for(const suffix of [
    ' Ulica Izmišljena 17.', ', Izmišljena 17.', ', Kralja Petra.', ', ulaz 3, stan 12.',
    '. Šifra ulaza je 3456.', ', radim privatno, Ulica Izmišljena.', ', radim privatno, tel. 0601234567',
    ' klijenta: Izmišljena 17.', ', radim privatno. Interfon Test.',
  ]) {
    const text='Dolazim na adresu'+suffix
    for(const context of [undefined,{role:'NEED',locationAllowed:false} as const,{role:'WORKER',locationAllowed:true} as const]) {
      const safe=scrubInterviewText(text,context)
      assert.ok(safe.removed.length,text)
      assert.doesNotMatch(safe.text,/Izmišljena|Kralja|stan 12|ulaz 3|3456|0601234567|Interfon Test/)
    }
  }
})
