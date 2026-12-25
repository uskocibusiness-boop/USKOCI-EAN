import assert from 'node:assert/strict'
import test from 'node:test'
import { explain } from '../../src/data/errors.ts'
import { errors } from '../../src/i18n/strings/errors.ts'

const t = (text: string) => text

test('a rejected auth request with a missing or unknown code is not a lost connection', () => {
  for (const code of [undefined, 'unrecognized_response']) {
    const error = { name: 'AuthApiError', status: 400, message: 'server-only detail', code }
    const key = explain(t, error)
    assert.equal(key, 'Zahtev nije uspeo. Pokušajte ponovo.')
    const translations = Object.values(errors[key as keyof typeof errors])
    assert.equal(translations.length, 7)
    assert.ok(translations.every(label => label && !label.includes(error.message)))
  }
})

test('a temporary server response is not a network loss even if auth can retry it', () => {
  for (const status of [500, 502, 503, 504, 529]) {
    const failure = { name: 'AuthRetryableFetchError', status, message: 'unavailable' }
    assert.equal(explain(t, failure), 'Zahtev nije uspeo. Pokušajte ponovo.')
  }
})

test('specific auth messages still take priority and network failures keep their own advice', () => {
  const failure = (code: string) => ({ name: 'AuthApiError', status: 400, code })
  assert.equal(explain(t, failure('invalid_credentials')), 'Proverite adresu e-pošte i lozinku.')
  assert.equal(explain(t, failure('email_not_confirmed')), 'Prvo potvrdite adresu e-pošte kodom iz poruke.')
  assert.equal(explain(t, failure('over_request_rate_limit')), 'Sačekajte malo pa pokušajte ponovo.')
  const network = 'Veza je prekinuta. Proverite mrežu pa pokušajte ponovo.'
  assert.equal(explain(t, new TypeError('Network request failed')), network)
  assert.equal(explain(t, { name: 'AuthRetryableFetchError', status: 0 }), network)
  assert.equal(explain(t, undefined), undefined)
})
