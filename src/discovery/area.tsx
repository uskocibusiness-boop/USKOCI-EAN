import { useLayoutEffect, useMemo, useRef, useState, type ComponentRef } from 'react'
import { Keyboard, StyleSheet, View, useWindowDimensions } from 'react-native'
import { CheckCircleIcon, CrosshairIcon, MagnifyingGlassIcon, XIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useLocale, type Translator } from '@/i18n'
import type { MapPoint } from '@/map/types'
import { placeById, placeLabel, placeName, type Place } from '@/places'
import { Art } from '@/ui/art'
import { marketName, type Language } from '@/region'
import { Button, Check, Chip, Field, IconButton, LinkButton, Notice, T, Touch } from '@/ui/controls'
import {
  chooseArea, chooseCity, chooseMarket, pickedCity, roundedCenter, validRadius, type Area, type Filters,
} from './filters.ts'
import { color, font } from '@/ui/theme'
import { placeOptions } from './place-options.ts'
import { LocationWarning, useLocationRequest } from './location.tsx'

export function areaLabel(area: Area | undefined, language: Language, t: Translator) {
  if (!area) return t('Sva mesta')
  if (area.kind === 'bounds') return t('Deo mape')
  const city = pickedCity(area)
  const label = city ? placeLabel(city, language) : t('Moja lokacija')
  return label + (area.radiusKm ? ' · ' + area.radiusKm + ' km' : '')
}

const distances=[2,5,10,25,50]

function Distance({ radius, change, nearby }: {radius:number;change:(km:number)=>void;nearby:boolean}) {
  const {t}=useLocale()
  const field=useRef<ComponentRef<typeof Field>>(null)
  const [editing,edit]=useState(false)
  // Typing 25 must not close the editor on the first digit, even when
  // starting from a previously saved custom distance.
  const custom=editing || !distances.includes(radius)
  return <>
    <T tone="detail" muted>{nearby?t('Udaljenost od moje lokacije'):t('Udaljenost od centra mesta')}</T>
    <View style={s.chips}>
      {distances.map(km => <Chip key={km} testID={'filter-radius-'+km} label={km+' km'}
        selected={!custom && radius===km} onPress={()=>{Keyboard.dismiss();edit(false);change(km)}} />)}
      <Chip label={t('Ručni unos')} testID="filter-radius-custom" selected={custom}
        onPress={()=>{edit(true);field.current?.focus()}} />
    </View>
    {custom && <Field ref={field} label={t('Radijus u kilometrima')} keyboardType="number-pad"
      autoFocus={editing} selectTextOnFocus value={radius?String(radius):''}
      onChangeText={value=>{edit(true);change(Number(value.replace(/\D/g,'')))}}
      error={!validRadius(radius)?t('Unesite broj od 1 do 500.'):undefined} maxLength={3} testID="filter-radius" />}
  </>
}

export function AreaEditor({ filters, update, remotePoint, typing }: {
  typing: (active:boolean)=>void
  filters: Filters; update: (draft: Filters, center?: boolean) => void; remotePoint: (point: MapPoint) => void
}) {
  const { account } = useAccount()
  const { language, t } = useLocale()
  const { width, fontScale } = useWindowDimensions()
  const [text, setText] = useState('')
  const [changing,changePlace] = useState(false)
  const request = useLocationRequest()
  const latest = useRef(filters)
  useLayoutEffect(() => { latest.current = filters }, [filters])
  const { area, market } = filters
  const selected = pickedCity(area)
  const chosenLabel=selected ? placeLabel(selected,language) : area?.kind==='near' ? t('Moja lokacija') : undefined
  const choosing=!chosenLabel || changing
  const searching = !!text.trim()
  const markets = useMemo(()=>account.markets.map(item=>item.id),[account.markets])
  const available = useMemo(()=>choosing ? placeOptions(text,markets,account.profile.market,market) : undefined,
    [choosing,text,markets,account.profile.market,market])
  const edit = (value:string) => {
    request.clear()
    setText(value)
    typing(!!value.trim())
  }
  const pick = (draft: Filters, center = false) => {
    Keyboard.dismiss()
    edit('')
    changePlace(false)
    update(draft, center)
  }
  const city = (place:Place) => pick(selected?.id===place.id ? filters : chooseCity(filters, place), true)
  const radius = area?.kind === 'city' || area?.kind === 'near' ? area.radiusKm : undefined
  const choices = !available ? null : available.items.length ? <View testID="filter-place-options">
    {available.items.map(item => {
      const checked = selected?.id===item.id
      const parent = item.parent ? placeById(item.parent) : null
      const detail = [parent && placeName(parent,language),
        account.markets.length>1 && marketName(item.market,language)].filter(Boolean).join(', ')
      return <Touch quiet key={item.id} testID={'choose-' + item.id} accessibilityState={{selected:checked}}
        accessibilityLabel={placeLabel(item,language)} onPress={()=>city(item)} style={[s.option,checked && s.checked]}>
        <Art name="pin" size={25} />
        <View style={s.name}>
          <T ink={checked ? color.green : color.ink} style={s.place}>{placeName(item,language)}</T>
          {!!detail && <T tone="small" muted>{detail}</T>}
        </View>
        {checked && <CheckCircleIcon color={color.green} size={22} weight="fill"/>}
      </Touch>
    })}
  </View> : <Notice kind="info" text={t('Nema tog mesta na spisku. Možete izabrati područje na mapi.')} />
  const adjust=changing?t('Odustanite'):t('Promenite mesto')
  const clear=()=>pick(chooseArea(filters))
  const route=<T muted tone="small">
    {area?.kind==='city' && radius===undefined
      ? t('Za prevoz se računaju sva mesta na ruti.') : t('Za prevoz se računa samo mesto polaska.')}
  </T>
  const privacy=<T muted tone="small">
    {t('Za pretragu se koristi približan položaj. Ne čuvamo ga u sačuvanim pretragama.')}
  </T>
  return <View style={s.body}>
    {chosenLabel && <View style={[s.center,s.checked]}>
      <Touch quiet testID="filter-change-place" style={[s.option,s.name]} accessibilityState={{expanded:changing}}
        accessibilityLabel={chosenLabel+', '+adjust} onPress={()=>{Keyboard.dismiss();edit('');changePlace(!changing)}}>
        {selected ? <Art name="pin" size={25}/> : <CrosshairIcon size={24} color={color.green}/>}
        <View style={s.name}>
          <T style={s.place}>{chosenLabel}</T>
          <T tone="small" ink={color.green}>{adjust}</T>
        </View>
      </Touch>
      <IconButton testID="filter-all-places" icon={XIcon} plain label={t('Uklonite mesto')} onPress={clear}/>
    </View>}
    {available ? <>
      {account.markets.length > 1 && <View style={s.chips}>
        <Chip label={t('Sve zemlje')} selected={!market} onPress={() => pick(chooseMarket(filters))} />
        {account.markets.map(item => <Chip key={item.id} label={marketName(item.id, language)}
          selected={market === item.id} onPress={() => pick(chooseMarket(filters, item.id))} />)}
      </View>}
      <Field label={t('Grad ili opština')} hideLabel value={text} onChangeText={edit}
        placeholder={width / Math.max(1,fontScale) < 250 ? t('Mesto') : t('Grad ili opština')} autoCapitalize="words" submitBehavior="submit"
        autoCorrect={false} autoComplete="off" returnKeyType="search" maxLength={80} testID="filter-place"
        onSubmitEditing={event=>{
          const value = event.nativeEvent.text
          const choice = value===text ? available : placeOptions(value,markets,account.profile.market,market)
          if (choice.submit) city(choice.submit)
        }}
        suffix={text ? <IconButton plain testID="filter-clear-place" label={t('Obrišite pretragu')}
          icon={XIcon} onPress={()=>edit('')}/> : <MagnifyingGlassIcon style={s.search} size={21} color={color.secondary}/>} />
      {!searching && <>
        <Button variant="soft" label={t('Koristite moju lokaciju')} icon={CrosshairIcon} loading={request.busy}
          testID="filter-near" onPress={() => void request.locate(point => {
            const center = roundedCenter(point)
            if (!center) return
            remotePoint(point)
            pick(chooseArea(latest.current, { kind: 'near', center, radiusKm: 10 }), true)
          })} />
        <LocationWarning request={request} />
        {privacy}
        {area?.kind==='bounds' && route}
        {area?.kind==='bounds' && <LinkButton label={t('Uklonite ograničenje sa mape')}
          testID="filter-all-places" onPress={clear}/>}
      </>}
      {choices}
    </> : <>
      {area?.kind === 'city' && <Check label={t('Rad ili polazak u krugu')} checked={radius !== undefined}
        testID="filter-surroundings"
        onChange={checked => update(chooseArea(filters, { ...area, radiusKm: checked ? 10 : undefined }), true)} />}
      {area && area.kind!=='bounds' && radius!==undefined &&
        <Distance radius={radius} nearby={area.kind==='near'}
          change={km=>update(chooseArea(filters,{...area,radiusKm:km}),true)} />}
      {route}
      {area?.kind === 'near' && privacy}
    </>}
  </View>
}

const s = StyleSheet.create({
  body: { gap: 9, paddingBottom: 12 },
  center:{flexDirection:'row',alignItems:'center',borderRadius:14,paddingRight:4},
  search:{marginRight:14},
  option:{flexDirection:'row',alignItems:'center',gap:12,minHeight:48,paddingHorizontal:10,paddingVertical:8,borderRadius:14},
  checked:{backgroundColor:color.tint},
  name:{flex:1,minWidth:0},
  place:{fontFamily:font.semibold},
  chips: { flexDirection: 'row', flexWrap: 'wrap', gap: 6 },
})
