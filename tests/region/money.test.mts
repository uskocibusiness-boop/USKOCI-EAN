import assert from 'node:assert/strict'
import test from 'node:test'
import {
  currencyCodes, formatAmount, formatMoney, isPriceMinor, languages, MAX_PEOPLE, MAX_PRICE_MINOR,
  multiplyMoney, parseMoney, splitMoney, totalsByCurrency, type CurrencyCode, type Money,
} from '../../src/region/index.ts'
import { parseMoney as serverParse } from '../../supabase/functions/_shared/region/money.ts'

const price = (minor: number, currency: CurrencyCode = 'RSD'): Money => ({ minor, currency })

test('the app and server share an exact decimal parser', () => {
  assert.equal(parseMoney, serverParse)
  assert.deepEqual(parseMoney('12.345,67', 'RSD', 'sr-Latn'), price(1_234_567))
  assert.deepEqual(parseMoney('12\u00a0345,67 RSD', 'RSD', 'sr-Cyrl'), price(1_234_567))
  assert.deepEqual(parseMoney('30 KM', 'BAM', 'bs'), price(3000, 'BAM'))
  assert.deepEqual(parseMoney('30,6 BAM', 'BAM', 'bs'), price(3060, 'BAM'))
  assert.deepEqual(parseMoney('10,05 €', 'EUR', 'hr'), price(1005, 'EUR'))
  assert.deepEqual(parseMoney('€1,234.56', 'EUR', 'en'), price(123456, 'EUR'))
  assert.deepEqual(parseMoney('EUR 0.29', 'EUR', 'en'), price(29, 'EUR'))
  assert.deepEqual(parseMoney('1\u202f200,1 ALL', 'ALL', 'sq'), price(120010, 'ALL'))
  assert.equal(formatMoney(price(3000, 'BAM'), 'bs'), '30 KM')
  assert.equal(formatMoney(price(3000, 'BAM'), 'bs', 'code'), '30 BAM')
  assert.equal(formatMoney(price(3000, 'EUR'), 'sl'), '30 €')
  assert.equal(formatMoney(price(3000, 'EUR'), 'en'), '€30')
  assert.equal(formatAmount(price(1090, 'MKD'), 'mk'), '10,90')
})

test('every supported locale round-trips prices and the exact contract limits', () => {
  for (const language of languages) {
    for (const currency of currencyCodes) {
      for (const minor of [1, 9, 10, 29, 99, 100, 101, 1000, 19999, 100000, 10_100_999, MAX_PRICE_MINOR]) {
        const original = price(minor, currency)
        const variants = [
          formatAmount(original, language),
          formatMoney(original, language),
          formatMoney(original, language, 'code'),
        ]
        for (const input of variants) {
          assert.deepEqual(parseMoney(input, currency, language), original, `${language} ${input}`)
        }
      }
    }
  }
})

test('invalid syntax, another currency, zero and excess precision never change the offer', () => {
  for (const input of [
    '', '  ', '0', '0,00', '+3', '-0,20', '1e6', 'NaN', 'Infinity', '1.2', '12.34,56', '1,234.56',
    '1,234', '1.000,000', '1,', ',20', '2,,1', '3  456,20', '12.345 678,90', '1 00', '99\t00',
    '1.000.000.000', '0x10', '5 KM', '20 €', 'EUR 20', '12 MKD', '1 RSD RSD', 'RSD 1 RSD', '1'.repeat(100),
  ]) assert.equal(parseMoney(input, 'RSD', 'sr-Latn'), null, input)
  assert.equal(parseMoney('999,999,999.999', 'EUR', 'en'), null)
  assert.equal(parseMoney('1,000,000,000.00', 'EUR', 'en'), null)
  assert.equal(parseMoney('5 km', 'BAM', 'bs'), null)
  assert.equal(isPriceMinor('10'), false)
  assert.equal(isPriceMinor(1.5), false)
  assert.equal(isPriceMinor(MAX_PRICE_MINOR + 1), false)
  assert.equal(isPriceMinor(0), false)
  assert.equal(isPriceMinor(1), true)
  assert.equal(isPriceMinor(49, 50), false)
  assert.equal(isPriceMinor(50, 50), true)
  assert.equal(isPriceMinor(100, 51), false)
})

test('all slot shares add up, including multiple applications and a partial group', () => {
  assert.deepEqual(splitMoney(price(100), 3), [price(34), price(33), price(33)])
  const budget = price(10_001, 'BAM')
  const slots = splitMoney(budget, 3)
  assert.deepEqual(totalsByCurrency(slots.slice(0, 2)), [price(6668, 'BAM')])
  assert.deepEqual(slots[2], price(3333, 'BAM'))
  for (let people = 1; people <= MAX_PEOPLE; people++) {
    for (const minor of [people, people * 2 - 1, people * 91 + 1, MAX_PRICE_MINOR]) {
      const shares = splitMoney(price(minor), people)
      assert.equal(shares.length, people)
      assert.deepEqual(totalsByCurrency(shares), [price(minor)])
      for (const [index, share] of shares.entries()) {
        assert.equal(share.minor, Math.floor(minor / people) + Number(index < minor % people))
      }
    }
  }
  for (const people of [-1, 0, 0.5, 51, Number.POSITIVE_INFINITY]) {
    assert.throws(() => splitMoney(price(100), people), RangeError)
  }
  assert.throws(() => splitMoney(price(1), 2), RangeError)
  assert.throws(() => splitMoney(price(MAX_PRICE_MINOR + 1), 2), RangeError)
})

test('quantities keep the price currency and existing amounts are never silently converted', () => {
  const perPerson = price(1000, 'EUR')
  const total = multiplyMoney(perPerson, 3)
  assert.equal(formatMoney(total, 'hr'), '30 €')
  assert.deepEqual(totalsByCurrency([price(100_000), perPerson, price(2, 'BAM'), total]), [
    price(100_000), price(4000, 'EUR'), price(2, 'BAM'),
  ])
  assert.deepEqual(totalsByCurrency([]), [])
  assert.deepEqual(totalsByCurrency([price(MAX_PRICE_MINOR), price(1)]), [price(MAX_PRICE_MINOR + 1)])
  assert.throws(() => totalsByCurrency([price(Number.MAX_SAFE_INTEGER), price(1)]), RangeError)
  assert.throws(() => multiplyMoney(price(Number.MAX_SAFE_INTEGER), 2), RangeError)
  assert.throws(() => multiplyMoney(price(1), 0), RangeError)
  assert.throws(() => multiplyMoney(price(1), 1.5), RangeError)
  assert.throws(() => formatMoney(price(-100), 'mk'), RangeError)
  assert.throws(() => formatMoney(price(1.5), 'hr'), RangeError)
  assert.equal(formatMoney(price(Number.MAX_SAFE_INTEGER), 'en'), '90,071,992,547,409.91 RSD')
})
