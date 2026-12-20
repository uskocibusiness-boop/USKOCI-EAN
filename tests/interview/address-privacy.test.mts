import assert from 'node:assert/strict'
import test from 'node:test'
import { privacyReason, scrubInterviewText, scrubPublicText } from '../../supabase/functions/_shared/moderation/privacy.ts'
import { checkPublicText } from '../../supabase/functions/_shared/moderation/policy.ts'

const enabled = { role:'NEED', locationAllowed:true } as const
const address = 'Ulica Izmišljena 123'
const task = 'Treba mi moler u Novom Sadu'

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
  assert.equal(scrubInterviewText(task+' u Ulici Izmišljenoj 123',enabled).text,task+', Ulici Izmišljenoj 123')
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
