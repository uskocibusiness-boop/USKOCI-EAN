import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import { Keyboard, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { MinusIcon, PlusIcon } from '@/ui/icons'
import { useVisit } from '@/account/shared'
import { useCommand } from '@/data/requests'
import { useLocale } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { Button, Field, IconButton, Notice, T } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { JobFacts, PriceLine } from './card'
import { applicationCapacity } from './apply-capacity'
import { ApplyDeclaration, CapacityChoice } from './capacity-choice'
import { applicationBody, quotation, taskReads } from './offer'
import { deadlinePassed } from './deadline.ts'
import { issue } from './problem'
import type { Capacity, Job } from './models'

export function Apply({job,visible,paused,close,reload}: {job:Job;visible:boolean;paused?:boolean;close:()=>void;reload:()=>void}) {
  const {t,language}=useLocale()
  const {width,fontScale}=useWindowDimensions()
  const narrow=width/Math.max(fontScale,1)<384
  const {run,pending,error,clear}=useCommand()
  const visit=useVisit()
  // Bind the initial hint to this opening. A later profile refresh cannot silently
  // change the declaration while a person types a quote.
  const [chosen,choose]=useState<Capacity|undefined>(()=>applicationCapacity(job.capacities,job.capacityHint))
  const capacity=applicationCapacity(job.capacities,chosen)
  const [covers,seat]=useState(1)
  const [offer,amount]=useState('')
  const [note,write]=useState('')
  const [checked,check]=useState(false)
  const shown=useRef<Job|null>(null)
  useLayoutEffect(()=>{
    shown.current=visible?job:null
    return ()=>{shown.current=null}
  },[visible,job])
  useEffect(()=>{
    if (!visible && !paused) { write('');amount('') }
  },[visible,paused])
  const open=job.priceMode==='OFFERS'
  const expired=deadlinePassed(job.closesAt)
  const price=quotation(job,covers,offer,language)
  const body=applicationBody(job,capacity,covers,offer,note,language)
  async function submit() {
    if (!visible || shown.current!==job || !body || pending || deadlinePassed(job.closesAt)) return
    Keyboard.dismiss()
    const current=visit()
    const sent=await run('applications.apply',body,taskReads)
    if (!current()) return
    if (sent?.id) {
      close()
      router.replace('/prijava/'+sent.id)
    } else reload()
  }
  const action=expired ? <Notice kind="info" text={t('Zadatak više ne prima prijave.')}/> : <View>
    <ApplyDeclaration capacity={capacity}/>
    <Button testID="apply-send" label={open?t('Pošaljite ponudu'):t('Pošaljite prijavu')}
      disabled={!body} loading={pending} onPress={submit}/>
  </View>
  return <Sheet keyboard scrollFooterOnShortScreen testID="apply-form" title={open?t('Vaša ponuda'):t('Prijava za zadatak')} visible={visible} onClose={()=>{if (!pending) close()}}
    footer={action}>
    <View style={s.task}>
      <T tone="card" accessibilityRole="header">{job.title}</T>
      <JobFacts job={job} hidePrice/>
    </View>
    {job.people>1 && <View style={[s.people,narrow && s.stack]}>
      <T style={!narrow && s.grow}>{t('Koliko vas radi na zadatku?')}</T>
      {(job.free>1 || covers>job.free) && !expired ? <View style={s.counter}>
        <IconButton icon={MinusIcon} plain ink={color.green} label={t('Jedna osoba manje')} disabled={pending||covers<=1}
          testID="apply-minus" onPress={()=>{seat(n=>Math.max(1,n-1));clear()}}/>
        <T tone="price" style={s.total} accessibilityLiveRegion="polite"
          accessibilityLabel={countText('person',covers,language)}>{covers}</T>
        <IconButton icon={PlusIcon} plain ink={color.green} label={t('Još jedna osoba')} disabled={pending||covers>=job.free}
          testID="apply-plus" onPress={()=>{seat(n=>Math.min(job.free,n+1));clear()}}/>
      </View> : <T>{countText('person',covers,language)}</T>}
    </View>}
    {covers>job.free && <Notice kind="warning" text={t('Nedovoljno slobodnih mesta')}/>}
    {open && <Field testID="apply-offer" value={offer} editable={!pending&&!expired} maxLength={25} inputMode="decimal"
      label={covers>1?t('Ukupan iznos za celu ekipu'):t('Ukupan iznos ponude')}
      suffix={<T tone="detail" style={s.currency} muted>{job.currency}</T>}
      onChangeText={value=>{amount(value);clear()}} onBlur={()=>check(true)}
      error={checked && offer.trim() && !price ? t('Proverite iznos i valutu.') : undefined}/>}
    {price && <View style={[s.quotation,narrow && s.tightQuote]} accessibilityLiveRegion="polite">
      <PriceLine price={price} showIcon={!narrow || fontScale < 1.5} minimum={price.minimum} suffix={job.people>1?
        <T tone="detail" muted>· {countText('person',covers,language)}</T>:undefined}/>
      <T tone="detail" muted>{price.minimum<price.amount
        ? t('Zaokruživanje zavisi od redosleda izbora. Konačnu cenu i uslove usaglašavate u Dogovoru.')
        : t('Iznos je predlog. Konačnu cenu i uslove usaglašavate u Dogovoru.')}</T>
      {covers>1 && <T tone="detail" muted>{t('Jedan dogovor važi za celu ekipu. Prekid oslobađa sva mesta iz ove prijave.')}</T>}
    </View>}
    <CapacityChoice available={job.capacities} value={capacity} disabled={pending||expired} choose={key=>{choose(key);clear()}}/>
    <Field label={t('Poruka uz prijavu (opciono)')} multiline maxLength={1000} editable={!pending&&!expired}
      testID="apply-note" style={s.note} value={note} onChangeText={value=>{write(value);clear()}}/>
    <Notice text={issue(error,t,language)}/>
  </Sheet>
}
const s=StyleSheet.create({
  task:{gap:9,paddingBottom:14,borderBottomWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  note:{minHeight:78,maxHeight:154},
  people:{flexDirection:'row',alignItems:'center',gap:10},
  stack:{flexDirection:'column',alignItems:'flex-start',gap:7},
  grow:{flex:1},
  counter:{flexDirection:'row',alignItems:'center',gap:5,borderRadius:24,
    backgroundColor:color.wash,borderColor:color.line,borderWidth:1},
  total:{minWidth:34,textAlign:'center'},
  currency:{marginRight:14},
  tightQuote:{paddingHorizontal:8},
  quotation:{paddingVertical:12,paddingHorizontal:14,borderRadius:16,backgroundColor:color.tint,gap:6},
})
