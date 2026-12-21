import assert from 'node:assert/strict'
import test from 'node:test'
import { privacyReason, scrubInterviewText } from '../../supabase/functions/_shared/moderation/privacy.ts'
import { checkPublicText } from '../../supabase/functions/_shared/moderation/policy.ts'
import { ref, respond } from '../interview/dialogue.mts'

const notice = 'Stranica ne radi (greška 404).'

test('a quoted technical code keeps the original wording in the turn and public description', async () => {
  for (const text of [
    'Ne radi kontakt stranica na sajtu (greška 404).',
    'Potrebno je otkloniti „grešku 404“ i omogućiti pristup kontakt stranici.',
    'Страница пријављује „Грешка 500”.',
    'Prikazuje se poruka "greška 404".',
    'Ne radi stranica „Kontakt“ (poruka „greška 404“).',
    'Server trenutno prijavljuje [greška 503].',
    'Sajt prikazuje grešku br. 404.',
    'Otkloniti grešku broj 500.',
    'Код грешке 403…',
    'Problem sa pristupom (greška 401), potom „greška 403“.',
  ]) {
    assert.equal(checkPublicText(text).reason,'OK',text)
    assert.equal(privacyReason(text,'assistant'),undefined,text)
    assert.deepEqual(scrubInterviewText(text),{text,removed:[]},text)
    const result = await respond({
      status:'READY',reply:'Pregledajte svoj zadatak.',title:'Popravka kontakt stranice',description:text,
      services:[{ref:ref('Održavanje veb-sajtova'),modes:['REMOTE']}],
      people:1,time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'},
    },{text})
    assert.equal(result.facts.description,text)
  }
})

test('a technical label does not excuse addresses, credentials or number suffixes', () => {
  for (const detail of [
    'Ulica Izmišljena 17',
    'Улица Измишљена 404',
    'Adresa Greška br. 500',
    'Ulica Greška broj 404',
    '(Ulica Greška 404).',
    'Primerova 24',
    'Stan 404',
    'Ulaz 503',
    'Greška 404a',
    'Greška br. 404a',
    'Greška 404/3',
    'Greška 404-1',
    'Greška 404/500',
    '45.12345, 20.12345',
  ]) {
    for (const text of [detail,notice+' '+detail,detail+'; '+notice]) {
      assert.equal(privacyReason(text),'PRIVATE_ADDRESS',text)
      assert.equal(checkPublicText(text).reason,'PRIVATE_ADDRESS',text)
    }
  }
  for (const detail of ['primer@example.invalid','060 000 0000']) {
    assert.equal(privacyReason(notice+' '+detail),'CONTACT')
  }
})
