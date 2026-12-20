import assert from 'node:assert/strict'
import test from 'node:test'
import { ownerSummary } from '../../src/jobs/format.ts'

const listing = { state: 'OPEN' as const, people: 3, pending: 0, free: 2 }
const translate = (source: string, args?: Record<string, number | string>) =>
  source.replace('{places}', String(args?.places))

test('the owner never sees an empty application claim after a partial hire', () => {
  assert.equal(ownerSummary(listing, 'sr-Latn', translate), 'Još 2 mesta')
  assert.equal(ownerSummary({ ...listing, free: 1 }, 'sr-Latn', translate), 'Još 1 mesto')
  assert.equal(ownerSummary({ ...listing, free: 3 }, 'sr-Latn', translate), 'Nema novih prijava')
  assert.equal(ownerSummary({ ...listing, pending: 2 }, 'sr-Latn', translate), '2 prijave')
  assert.equal(ownerSummary({ ...listing, free: 0 }, 'sr-Latn', translate), 'Popunjeno')
  assert.equal(ownerSummary({ ...listing, state: 'EXPIRED' }, 'sr-Latn', translate), 'Istekao rok')
})
