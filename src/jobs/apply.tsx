import { useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { router } from 'expo-router'
import { MinusIcon, PlusIcon } from 'phosphor-react-native'
import { useVisit } from '@/account/shared'
import { useCommand } from '@/data/requests'
import { useLocale } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { Button, Chip, Field, IconButton, Notice, T } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { PriceLine } from './card'
import { applicationBody, quotation, taskReads } from './offer'
import { issue } from './problem'
import type { Capacity, Job } from './models'

export function Apply({job,close,reload}: {job:Job;close:()=>void;reload:()=>void}) {
  const {t,language}=useLocale()
  const {run,pending,error,clear}=useCommand()
  const visit=useVisit()
  const [capacity,choose]=useState<Capacity|undefined>(job.capacities.length===1?job.capacities[0]:undefined)
  const [covers,seat]=useState(1)
  const [offer,amount]=useState('')
  const [note,write]=useState('')
  const [checked,check]=useState(false)
  const open=job.priceMode==='OFFERS'
  const price=quotation(job,covers,offer,language)
  const body=applicationBody(job,capacity,covers,offer,note,language)
  async function submit() {
    if (!body || pending) return
    const current=visit()
    const sent=await run('applications.apply',body,taskReads)
    if (!current()) return
    if (sent?.id) {
      close()
      router.replace('/prijava/'+sent.id)
    } else reload()
  }
  return <Sheet testID="apply-form" title={open?t('Vaša ponuda'):t('Prijava za zadatak')} visible onClose={()=>{if (!pending) close()}}
    footer={<Button testID="apply-send" label={open?t('Pošaljite ponudu'):t('Pošaljite prijavu')}
      disabled={!body} loading={pending} onPress={submit}/>}>
    <T tone="body">{job.title}</T>
    {job.capacities.length>1 && <View style={s.line}>
      {job.capacities.map(key=><Chip key={key} label={key==='PRIVATE'?t('Privatno lice'):t('Poslovni korisnik')}
        onPress={()=>{choose(key);clear()}} disabled={pending} selected={key===capacity} testID={'apply-'+key}/>)}
    </View>}
    {job.people>1 && <View style={s.line}>
      <T style={{flex:1}}>{t('Koliko vas radi na zadatku?')}</T>
      {job.free>1 ? <View style={s.line}>
        <IconButton icon={MinusIcon} label={t('Jedna osoba manje')} disabled={pending||covers<=1}
          testID="apply-minus" onPress={()=>{seat(n=>Math.max(1,n-1));clear()}}/>
        <T tone="card" style={{minWidth:20,textAlign:'center'}} accessibilityLiveRegion="polite">{covers}</T>
        <IconButton icon={PlusIcon} label={t('Još jedna osoba')} disabled={pending||covers>=job.free}
          testID="apply-plus" onPress={()=>{seat(n=>Math.min(job.free,n+1));clear()}}/>
      </View> : <T>{countText('person',1,language)}</T>}
    </View>}
    {open && <Field testID="apply-offer" value={offer} editable={!pending} maxLength={25} inputMode="decimal"
      label={t('Ukupan iznos ponude')} suffix={<T muted>{job.currency}</T>}
      onChangeText={value=>{amount(value);clear()}} onBlur={()=>check(true)}
      error={checked && offer.trim() && !price ? t('Proverite iznos i valutu.') : undefined}/>}
    {price && <PriceLine price={price} minimum={price.minimum}/>}
    <Field label={t('Poruka uz prijavu (opciono)')} multiline maxLength={1000} editable={!pending}
      testID="apply-note" style={{minHeight:77}} value={note} onChangeText={value=>{write(value);clear()}}/>
    <Notice text={issue(error,t,language)}/>
  </Sheet>
}
const s=StyleSheet.create({line:{flexDirection:'row',flexWrap:'wrap',alignItems:'center',gap:9}})
