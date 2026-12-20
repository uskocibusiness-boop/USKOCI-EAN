import { useLayoutEffect, useMemo, useRef, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { CheckCircleIcon, CrosshairIcon } from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { useLocale, type Translator } from '@/i18n'
import type { MapPoint } from '@/map/types'
import { placeLabel, searchPlaces } from '@/places'
import { marketName, type Language } from '@/region'
import { Button, Check, Chip, Field, LinkButton, Notice, Row, T } from '@/ui/controls'
import {
  chooseArea, chooseCity, chooseMarket, pickedCity, roundedCenter, validRadius, type Area, type Filters,
} from './filters.ts'
import { color } from '@/ui/theme'
import { LocationWarning, useLocationRequest } from './location.tsx'

export function areaLabel(area: Area | undefined, language: Language, t: Translator) {
  if (!area) return t('Sva mesta')
  if (area.kind === 'bounds') return t('Deo mape')
  const city = pickedCity(area)
  const label = city ? placeLabel(city, language) : t('U blizini')
  return label + (area.radiusKm ? ' · ' + area.radiusKm + ' km' : '')
}

export function AreaEditor({ filters, update, remotePoint }: {
  filters: Filters; update: (draft: Filters, center?: boolean) => void; remotePoint: (point: MapPoint) => void
}) {
  const { account } = useAccount()
  const { language, t } = useLocale()
  const [text, setText] = useState('')
  const request = useLocationRequest()
  const latest = useRef(filters)
  useLayoutEffect(() => { latest.current = filters }, [filters])
  const { area, market } = filters
  const selected = pickedCity(area)
  const available = useMemo(() => {
    const countries = new Set(account.markets.map(item => item.id))
    const local = market ?? (text.trim() ? undefined : account.profile.market)
    return searchPlaces(text, { market: local, limit: 100 }).filter(item => countries.has(item.market)).slice(0, 8)
  }, [text, account.markets, account.profile.market, market])
  const pick = (draft: Filters, center = false) => {
    request.clear()
    setText('')
    update(draft, center)
  }
  const radius = area?.kind === 'city' || area?.kind === 'near' ? area.radiusKm : undefined
  return <View style={s.body}>
    {account.markets.length > 1 && <View style={s.chips}>
      <Chip label={t('Sve zemlje')} selected={!market} onPress={() => pick(chooseMarket(filters))} />
      {account.markets.map(item => <Chip key={item.id} label={marketName(item.id, language)}
        selected={market === item.id} onPress={() => pick(chooseMarket(filters, item.id))} />)}
    </View>}
    {area && <LinkButton label={t('Sva mesta')} onPress={() => pick(chooseArea(filters))} />}
    {area?.kind === 'city' && <Check label={t('Uključite okolinu')} checked={radius !== undefined}
      onChange={checked => update(chooseArea(filters, { ...area, radiusKm: checked ? 10 : undefined }), true)} />}
    {area && area.kind !== 'bounds' && radius !== undefined && <>
      <Field label={t('Radijus u kilometrima')} keyboardType="number-pad" value={radius ? String(radius) : ''}
        onChangeText={value => update(chooseArea(filters, { ...area, radiusKm: Number(value.replace(/\D/g, '')) }), true)}
        error={!validRadius(radius) ? t('Unesite broj od 1 do 500.') : undefined}
        maxLength={3} testID="filter-radius" />
      <View style={s.chips}>
        {[2, 5, 10, 25, 50].map(km => <Chip key={km} label={km + ' km'} selected={radius === km}
          onPress={() => update(chooseArea(filters, { ...area, radiusKm: km }), true)} />)}
      </View>
    </>}
    <Field label={t('Grad ili opština')} value={text} onChangeText={value => {
      if (request.status) request.clear()
      setText(value)
    }} autoCorrect={false}
      maxLength={80} testID="filter-place" />
    {text.trim() === '' && <Button variant="soft" label={t('Moja blizina')} icon={CrosshairIcon} loading={request.busy}
      testID="filter-near" onPress={() => void request.locate(point => {
        const center = roundedCenter(point)
        if (!center) return
        remotePoint(point)
        pick(chooseArea(latest.current, { kind: 'near', center, radiusKm: 10 }), true)
      })} />}
    <LocationWarning request={request} />
    {area?.kind === 'near' && <T muted tone="small">
      {t('Za pretragu se koristi približan položaj. Ne čuvamo ga u sačuvanim pretragama.')}
    </T>}
    {available.length ? <View>
      {available.map(item => <Row key={item.id} art="pin" label={placeLabel(item, language)}
        trailing={selected?.id === item.id ? <CheckCircleIcon color={color.green} size={23} weight="fill"/> : undefined}
        testID={'choose-' + item.id} onPress={() => pick(chooseCity(filters, item), true)} />)}
    </View> : <Notice kind="info" text={t('Nema tog mesta na spisku. Možete izabrati područje na mapi.')} />}
  </View>
}

const s = StyleSheet.create({
  body: { gap: 9, paddingBottom: 12 },
  chips: { flexDirection: 'row', flexWrap: 'wrap', gap: 6 },
})
