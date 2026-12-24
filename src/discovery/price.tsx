import { useState } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { useAccount } from '@/auth/account'
import { useLocale, type Translator } from '@/i18n'
import type { Basis } from '@/jobs/models'
import { formatAmount, formatMoney, markets, parseMoney, type CurrencyCode, type Language } from '@/region'
import { Chip, Field, T } from '@/ui/controls'
import { Reveal } from '@/ui/loading'
import { priceChoice, validMinimum, type Filters } from './filters.ts'

function basisName(basis: Basis | undefined, t: Translator) {
  switch (basis) {
    case 'HOURLY': return t('Po satu po osobi')
    case 'TOTAL': return t('Ukupno')
    case 'PER_PERSON': return t('Po osobi')
    default: return t('Sve vrste cena')
  }
}

export function priceLabel(f: Filters, language: Language, t: Translator) {
  if (f.offersOnly) return t('Samo ponude')
  if (!f.withPrice) return t('Sve cene i ponude')
  const text = f.basis ? basisName(f.basis, t) : t('Sa iznosom')
  if (!f.minimum || !validMinimum(f)) return text
  const amount = formatMoney({ minor: f.minimum.minAmount, currency: f.minimum.currency }, language, 'code')
  return text + ' · ' + t('Od {amount}', { amount })
}

export function PriceEditor({ filters, update }: { filters: Filters; update: (next: Filters) => void }) {
  const { account } = useAccount()
  const { t, language } = useLocale()
  const { width, fontScale } = useWindowDimensions()
  const compact = width / Math.max(1,fontScale) < 285
  const currencies = [...new Set(account.markets.map(item => item.currency))]
  const [currency, setCurrency] = useState<CurrencyCode>(
    filters.minimum?.currency ?? markets[filters.market ?? account.profile.market].currency)
  const [amount, setAmount] = useState(() => filters.minimum && validMinimum(filters) ? formatAmount({
    minor: filters.minimum.minAmount, currency: filters.minimum.currency,
  }, language) : '')
  const mode = filters.withPrice ? 'PRICE' : filters.offersOnly ? 'OFFERS' : 'ANY'
  return <View style={s.panel}>
    <View style={s.choices}>
      {([['ANY', t('Sve cene i ponude')], ['PRICE', t('Sa iznosom')], ['OFFERS', t('Samo ponude')]] as const)
        .map(([key, label]) => <Chip key={key} label={label} selected={mode === key} onPress={() => {
          if (key !== 'PRICE') setAmount('')
          update(priceChoice(filters, key))
        }} />)}
    </View>
    {filters.withPrice && <Reveal style={s.fields}>
      <View style={s.group}>
        <T tone="detail" muted accessibilityRole="header">{t('Način obračuna')}</T>
        <View style={s.choices}>
          {([undefined, 'TOTAL', 'PER_PERSON', 'HOURLY'] as const).map(basis => <Chip key={basis ?? 'all'}
            label={basisName(basis, t)} selected={filters.basis === basis}
            onPress={() => update({ ...filters, basis })} />)}
        </View>
      </View>
      {currencies.length > 1 && <View style={s.group}>
        <T tone="detail" muted accessibilityRole="header">{t('Valuta')}</T>
        <View style={s.choices}>
          {currencies.map(item => <Chip key={item} label={item} selected={item === currency}
            onPress={() => {
              if (item === currency) return
              setAmount('')
              setCurrency(item)
              update({ ...filters, minimum: undefined })
            }} />)}
        </View>
      </View>}
      <Field label={t('Najmanji iznos')} value={amount} keyboardType="decimal-pad" maxLength={24}
        accessibilityLabel={t('Najmanji iznos') + ', ' + currency} returnKeyType="done"
        testID="filter-min-amount" suffix={<T style={{ marginRight: 14 }}>{currency}</T>}
        placeholder={compact ? undefined : t('Bez ograničenja')} error={validMinimum(filters) ? undefined : t('Proverite iznos.')}
        onChangeText={text => {
          setAmount(text)
          const money = parseMoney(text, currency, language)
          update({ ...filters, minimum: text.trim() ? { minAmount: money?.minor ?? NaN, currency } : undefined })
        }} />
    </Reveal>}
  </View>
}

const s = StyleSheet.create({
  panel: { gap: 12, paddingBottom: 8 },
  fields: { gap: 12 },
  group: { gap: 6 },
  choices: { flexDirection: 'row', flexWrap: 'wrap', gap: 7 },
})
