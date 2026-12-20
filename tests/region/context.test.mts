import assert from 'node:assert/strict'
import test from 'node:test'
import {
  createTranslator, isCurrencyCode, isLanguage, isMarketCode, languageNames, languages,
  marketCodes, marketName, markets, normalizePhone, selectLanguage, selectMarket, t,
} from '../../src/region/index.ts'

test('a local format is not an active market or permission to move a saved job', () => {
  assert.equal(selectMarket([]), null)
  assert.equal(selectMarket(['BA']), 'BA')
  assert.equal(selectMarket(['BA', 'BA']), 'BA')
  assert.equal(selectMarket(['RS', 'BA']), null)
  assert.equal(selectMarket(['RS', 'BA'], 'BA'), 'BA')
  assert.equal(selectMarket(['RS'], 'BA'), null)
  assert.equal(isMarketCode('rs'), false)
  assert.equal(isMarketCode('ZZ'), false)
  assert.equal(isMarketCode('toString'), false)
  assert.equal(isCurrencyCode('€'), false)
  assert.equal(isLanguage('sr'), false)
  for (const code of marketCodes) {
    assert.equal(isMarketCode(code), true)
    assert.equal(isCurrencyCode(markets[code].currency), true)
    assert.equal(isLanguage(markets[code].defaultLanguage), true)
    assert.ok(markets[code].phonePrefix.startsWith('+'))
  }
})

test('UI language, display script, work location and telephone country are separate', () => {
  assert.equal(selectLanguage(['hr-HR'], 'sr-Cyrl'), 'sr-Cyrl')
  assert.equal(selectLanguage(['de-DE', 'sr_Cyrl_BA', 'hr']), 'sr-Cyrl')
  assert.equal(selectLanguage(['sr-Latn-ME-u-nu-latn']), 'sr-Latn')
  assert.equal(selectLanguage(['sr-RS']), 'sr-Latn')
  assert.equal(selectLanguage(['bs-Latn-BA']), 'bs')
  assert.equal(selectLanguage(['mk-Cyrl-MK']), 'mk')
  assert.equal(selectLanguage(['sq-Latn-MK']), 'sq')
  assert.equal(selectLanguage(['sl-SI']), 'sl')
  assert.equal(selectLanguage(['en_US']), 'en')
  assert.equal(selectLanguage(['bs-Cyrl-BA', 'hr-BA']), 'hr')
  assert.equal(selectLanguage(['fr-BE'], null, 'sl'), 'sl')
  assert.equal(selectLanguage([]), 'sr-Latn')

  const job = selectMarket(['RS', 'BA'], 'BA')!
  const language = selectLanguage(['hr-HR'])
  assert.equal(marketName(job, language), 'Bosna i Hercegovina')
  assert.equal(markets[job].currency, 'BAM')
  assert.equal(markets[job].timeZone, 'Europe/Sarajevo')
  assert.equal(normalizePhone('+381 60 000 0000', job), '+381600000000')
})

test('all market names have explicit translations in all eight languages', () => {
  for (const language of languages) {
    assert.ok(languageNames[language])
    assert.deepEqual(t.missing(language), [])
    assert.equal(new Set(marketCodes.map(code => marketName(code, language))).size, marketCodes.length)
  }
  assert.equal(marketName('HR', 'sl'), 'Hrvaška')
  assert.equal(marketName('MK', 'sr-Cyrl'), 'Северна Македонија')
  assert.equal(marketName('AL', 'sq'), 'Shqipëria')
  assert.equal(marketName('ME', 'mk'), 'Црна Гора')
  assert.equal(t('sr-Cyrl', 'Ukupno {iznos}', { iznos: '30 BAM' }), 'Укупно 30 BAM')
})

test('a feature catalog can reorder placeholders without interpreting user text or removing its script', () => {
  const ui = createTranslator({
    'Za {ime} · {iznos}': {
      en: '{iznos} for {ime}',
      'sr-Cyrl': 'За {ime} · {iznos}',
    },
    'Mesto': { en: 'Place', bs: 'Mjesto' },
  })
  const values = { ime: 'Ѓорче {iznos} $&', iznos: '10 €' }
  assert.equal(ui('en', 'Za {ime} · {iznos}', values), '10 € for Ѓорче {iznos} $&')
  assert.equal(ui('sr-Cyrl', 'Za {ime} · {iznos}', values), 'За Ѓорче {iznos} $& · 10 €')
  assert.equal(ui('hr', 'Za {ime} · {iznos}', values), 'Za Ѓорче {iznos} $& · 10 €')
  assert.equal(ui('bs', 'Mesto'), 'Mjesto')
  assert.deepEqual(ui.missing('bs'), ['Za {ime} · {iznos}'])
  assert.deepEqual(ui.missing('sr-Latn'), [])
  assert.throws(() => createTranslator({ 'Za {ime}': { en: 'For {name}' } }), TypeError)
  assert.throws(() => createTranslator({ 'Za {ime}': { en: 'For' } }), TypeError)
  assert.throws(() => createTranslator({ 'Za {ime': {} }), TypeError)
  assert.throws(() => createTranslator({ 'Za {ime}': { hr: '' } }), TypeError)
  // @ts-expect-error The catalog has no such source key.
  assert.throws(() => ui('en', 'Grad'), TypeError)
  // @ts-expect-error Both placeholders must be supplied.
  assert.throws(() => ui('en', 'Za {ime} · {iznos}', { ime: 'Ime' }), TypeError)
})

test('local input, international notation and the optional trunk prefix normalize consistently', () => {
  for (const code of marketCodes) {
    const prefix = markets[code].phonePrefix
    const expected = prefix + '61000000'
    assert.equal(normalizePhone('061 000-000', code), expected)
    assert.equal(normalizePhone('61 000 000', code), expected)
    assert.equal(normalizePhone(prefix + ' (0)61 000 000'), expected)
    assert.equal(normalizePhone('00' + prefix.slice(1) + ' 61.000.000', 'SI'), expected)
    assert.equal(normalizePhone(expected, 'AL'), expected)
  }
  assert.equal(normalizePhone('(064) 000 0000', 'RS'), '+381640000000')
  assert.equal(normalizePhone(' +386\u00a041\u202f000-000 ', 'HR'), '+38641000000')
  assert.equal(normalizePhone('+44 7700 900000', 'MK'), '+447700900000')
  assert.equal(normalizePhone('+39 06 0000 0000', 'RS'), '+390600000000')
})

test('ambiguous phone context, extensions and malformed input fail without contacting a provider', () => {
  assert.equal(normalizePhone('061 000 000'), null)
  for (const input of [
    '', '  ', '112', '060', '+381', '+0 555 123456', '381600000000', '00000000000', '++381640000000',
    '06+00000000', '+381(0', '(064))0000000', '061--000000', '061000000 ext 99', '\n061000000',
    '061000000#', '061000000;43', '+1234567890123456', '9'.repeat(47) + '!',
  ]) assert.equal(normalizePhone(input, 'RS'), null, input)
})
