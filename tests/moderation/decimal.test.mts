import assert from 'node:assert/strict'
import test from 'node:test'
import { foldDecimalDigits } from '../../supabase/functions/_shared/moderation/decimal.ts'
import { privacyReason, scrubInterviewText } from '../../supabase/functions/_shared/moderation/privacy.ts'
import { checkPublicText } from '../../supabase/functions/_shared/moderation/policy.ts'

test('privacy checks recognize decimal groups without changing an allowed message', () => {
  // Include supplementary characters and recent scripts on older runtimes.
  const zeros = [0x30, 0x660, 0x966, 0x9e6, 0x116da, 0x11de0, 0x1e5f1, 0x1fbf0]
  for (const zero of zeros) {
    const convert = (s:string) => s.replace(/[0-9]/g, n => String.fromCodePoint(zero + Number(n)))
    assert.equal(foldDecimalDigits(convert('Časovi 美 0123456789 🪁')), 'Časovi 美 0123456789 🪁')
    for (const input of ['Улица Пример 24', 'Ulica Primer 24', 'Стан 24', 'Primerova 24']) {
      const value = convert(input)
      assert.equal(privacyReason(value), 'PRIVATE_ADDRESS')
      assert.equal(checkPublicText(value).decision === 'ALLOW', false)
      assert.equal(scrubInterviewText(value, {role:'NEED',locationAllowed:false}).text, '')
    }
    for (const input of ['Кутије од 14 kg', 'Početak u 16:30', 'Greška 404', 'Količina 2 kutije']) {
      const value = convert(input)
      assert.equal(privacyReason(value), undefined)
      assert.equal(checkPublicText(value).decision, 'ALLOW')
      assert.equal(scrubInterviewText(value, {role:'NEED',locationAllowed:false}).text, value)
    }
  }
})
