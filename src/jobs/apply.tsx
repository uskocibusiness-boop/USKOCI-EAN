import { useEffect, useState } from 'react'
import { Keyboard, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { MinusIcon, PlusIcon } from 'phosphor-react-native'
import { useVisit } from '@/account/shared'
import { useCommand } from '@/data/requests'
import { useLocale } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { Button, Chip, Field, IconButton, Notice, T } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { Fact, PriceLine } from './card'
import { applicationCapacity } from './apply-capacity'
import { applicationBody, quotation, taskReads } from './offer'
import { issue } from './problem'
import type { Capacity, Job } from './models'

export function Apply({job,visible,close,reload}: {job:Job;visible:boolean;close:()=>void;reload:()=>void}) {
  const {t,language}=useLocale()
  const {width,fontScale}=useWindowDimensions()
  const narrow=width/Math.max(fontScale,1)<384
  const {run,pending,error,clear}=useCommand()
  const visit=useVisit()
  const [chosen,choose]=useState<Capacity>()
  const capacity=applicationCapacity(job.capacities,chosen)
  const [covers,seat]=useState(1)
  const [offer,amount]=useState('')
  const [note,write]=useState('')
  const [checked,check]=useState(false)
  useEffect(()=>{
    if (!visible) { write('');amount('') }
  },[visible])
  const open=job.priceMode==='OFFERS'
  const price=quotation(job,covers,offer,language)
  const body=applicationBody(job,capacity,covers,offer,note,language)
  async function submit() {
    if (!visible || !body || pending) return
    Keyboard.dismiss()
    const current=visit()
    const sent=await run('applications.apply',body,taskReads)
    if (!current()) return
    if (sent?.id) {
      close()
      router.replace('/prijava/'+sent.id)
    } else reload()
  }
  return <Sheet testID="apply-form" title={open?t('Vaša ponuda'):t('Prijava za zadatak')} visible={visible} onClose={()=>{if (!pending) close()}}
    footer={<Button testID="apply-send" label={open?t('Pošaljite ponudu'):t('Pošaljite prijavu')}
      disabled={!body} loading={pending} onPress={submit}/>}>
    <Fact art="applications"><T tone="action">{job.title}</T></Fact>
    {job.capacities.length===1 && capacity && <T tone="detail" testID="apply-capacity" accessibilityLiveRegion="polite">
      {capacity==='PRIVATE'?t('Prijavljujete se kao privatno lice.'):t('Prijavljujete se kao poslovni korisnik.')}
    </T>}
    {(job.capacities.length>1 || !capacity) && <View style={s.line}>
      {job.capacities.map(key=><Chip key={key} label={key==='PRIVATE'?t('Privatno lice'):t('Poslovni korisnik')}
        onPress={()=>{choose(key);clear()}} disabled={pending} selected={key===capacity} testID={'apply-'+key}/>)}
    </View>}
    {job.people>1 && <View style={[s.people,narrow && s.stack]}>
      <T style={!narrow && s.grow}>{t('Koliko vas radi na zadatku?')}</T>
      {job.free>1 ? <View style={s.counter}>
        <IconButton icon={MinusIcon} plain ink={color.green} label={t('Jedna osoba manje')} disabled={pending||covers<=1}
          testID="apply-minus" onPress={()=>{seat(n=>Math.max(1,n-1));clear()}}/>
        <T tone="price" style={s.total} accessibilityLiveRegion="polite"
          accessibilityLabel={countText('person',covers,language)}>{covers}</T>
        <IconButton icon={PlusIcon} plain ink={color.green} label={t('Još jedna osoba')} disabled={pending||covers>=job.free}
          testID="apply-plus" onPress={()=>{seat(n=>Math.min(job.free,n+1));clear()}}/>
      </View> : <T>{countText('person',1,language)}</T>}
    </View>}
    {open && <Field testID="apply-offer" value={offer} editable={!pending} maxLength={25} inputMode="decimal"
      label={t('Ukupan iznos ponude')} suffix={<T tone="detail" style={s.currency} muted>{job.currency}</T>}
      onChangeText={value=>{amount(value);clear()}} onBlur={()=>check(true)}
      error={checked && offer.trim() && !price ? t('Proverite iznos i valutu.') : undefined}/>}
    {price && <View style={s.quotation} accessibilityLiveRegion="polite">
      <PriceLine price={price} minimum={price.minimum}/>
    </View>}
    <Field label={t('Poruka uz prijavu (opciono)')} multiline maxLength={1000} editable={!pending}
      testID="apply-note" style={{minHeight:77}} value={note} onChangeText={value=>{write(value);clear()}}/>
    <Notice text={issue(error,t,language)}/>
  </Sheet>
}
const s=StyleSheet.create({
  line:{flexDirection:'row',flexWrap:'wrap',alignItems:'center',gap:8},
  people:{flexDirection:'row',alignItems:'center',gap:10},
  stack:{flexDirection:'column',alignItems:'flex-start',gap:7},
  grow:{flex:1},
  counter:{flexDirection:'row',alignItems:'center',gap:5,borderRadius:24,
    backgroundColor:color.wash,borderColor:color.line,borderWidth:1},
  total:{minWidth:34,textAlign:'center'},
  currency:{marginRight:14},
  quotation:{paddingVertical:12,paddingHorizontal:14,borderRadius:16,backgroundColor:color.tint},
})
