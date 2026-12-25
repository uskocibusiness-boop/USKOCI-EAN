import { useMemo, useState } from 'react'
import { Keyboard, StyleSheet, View, useWindowDimensions } from 'react-native'
import Animated, { Easing, FadeInDown, useReducedMotion } from 'react-native-reanimated'
import { useLocale, useT } from '@/i18n'
import { Art } from '@/ui/art'
import { Button, T } from '@/ui/controls'
import { CheckCircleIcon, InfoIcon } from '@/ui/icons'
import { card, color } from '@/ui/theme'
import type { ReviewField } from './recovery'
import { draftSummary, reviewFieldLabel } from './draft-summary'
import { selectedPoints, type Confirmed, type Draft } from './models'
import { PointEditor } from './point-editor'

const arrival=FadeInDown.duration(240).easing(Easing.bezier(.2,.78,.24,1))

/** Part of the scrollable transcript, above the fixed message controls. */
export function DraftCard({draft,enter,disabled,unchanged,changedFields,open}:{
  draft:Draft;enter:boolean;disabled:boolean;unchanged?:boolean;changedFields?:ReviewField[];open:()=>void
}) {
  const {t,language}=useLocale()
  const {fontScale}=useWindowDimensions()
  const reduced=useReducedMotion()
  const summary=useMemo(()=>draftSummary(draft,language,t),[draft,language,t])
  return <Animated.View testID="draft-summary" style={s.card} entering={enter && !reduced?arrival:undefined}>
    <View style={s.heading}>
      <View style={s.status}>
        {unchanged?<InfoIcon color={color.secondary} size={18}/>:<CheckCircleIcon color={color.green} weight="fill" size={18}/>}
        <T tone="label" ink={unchanged?color.secondary:color.green} style={s.shrink} accessibilityLiveRegion="polite">
          {unchanged ? t('Nacrt je ostao isti') : changedFields?.length ?
            t('Izmene')+' · '+changedFields.map(field=>reviewFieldLabel(field,t)).join(', ') : t('Spremno za pregled')}
        </T>
      </View>
      <T tone="card" accessibilityRole="header" numberOfLines={fontScale>1.25?undefined:2}>{summary.title}</T>
    </View>
    <View style={s.facts}>
      {summary.facts.map(({art,text,label},i)=><View key={art+i} style={s.row}>
        <Art name={art} size={23}/>
        <T tone={art==='money'?'action':'detail'} style={s.shrink}
          numberOfLines={draft.role==='NEED' || fontScale>1.25 ? undefined : 2}>{label ? label+' · '+text : text}</T>
      </View>)}
    </View>
    <Button testID="review-draft" label={draft.role==='WORKER'?t('Pregledajte profil'):t('Pregledajte zadatak')}
      disabled={disabled} onPress={open}/>
  </Animated.View>
}

/** A radius requires the owner's explicit selection for every centre.
 * Previous suggestions can position the map but cannot confirm any stop. */
export function ChooseCentres({draft,assist,disabled,save}:{
  draft:Draft;assist:boolean;disabled:boolean;save:(points:Confirmed[])=>void
}) {
  const t=useT()
  const [picked,change]=useState<Confirmed[]>()
  const previous=selectedPoints(draft)
  const index=picked?.length ?? 0
  const more=index<previous.length-1
  return <>
    <Button testID="choose-location" variant="secondary" disabled={disabled}
      label={draft.role==='WORKER'?t('Odaberite područje'):t('Odredite mesto na mapi')}
      onPress={()=>{Keyboard.dismiss();change([])}}/>
    {picked && <PointEditor assist={assist} draft={draft} index={index} previous={previous[index] ?? null}
      more={more} onClose={()=>change(undefined)} onSave={point=>{
        const next=[...picked,point]
        change(more?next:undefined)
        if (!more && !disabled) save(next)
      }}/>}
  </>
}

const s=StyleSheet.create({
  card:{...card,gap:14,padding:16},
  heading:{gap:6},
  status:{flexDirection:'row',gap:6,alignItems:'center'},
  facts:{gap:7},
  row:{flexDirection:'row',alignItems:'center',gap:10},
  shrink:{flexShrink:1},
})
