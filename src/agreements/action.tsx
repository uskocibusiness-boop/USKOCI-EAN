import { useState } from 'react'
import { View } from 'react-native'
import { StarIcon } from 'phosphor-react-native'
import { useVisit } from '@/account/shared'
import { useCommand } from '@/data/requests'
import { useLocale, type Translator } from '@/i18n'
import { PersonName } from '@/jobs/card'
import { agreementReads } from '@/jobs/offer'
import { issue } from '@/jobs/problem'
import { Button, Field, Notice, T, Touch } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import type { AgreementAction, AgreementDetail } from './models'

export function actionLabel(action:AgreementAction,g:AgreementDetail,t:Translator) {
  switch(action) {
    case 'submit': return g.problemAt ? t('Ponovo prijavite završetak') : t('Prijavite završetak')
    case 'confirm': return t('Potvrdite završetak')
    case 'object': return g.state==='AWAITING' ? t('Nije završeno') : t('Postoji problem')
    case 'propose': return t('Predložite prekid')
    case 'accept': return t('Prihvatite prekid')
    case 'decline': return t('Odbijte prekid')
    case 'retract': return t('Povucite predlog')
    case 'cancel': return t('Prekinite saradnju')
    case 'review': return t('Ocenite saradnju')
  }
}

function details(action:AgreementAction,g:AgreementDetail,t:Translator) {
  switch (action) {
    case 'submit':
      if (g.problemAt) return t('Posle primedbe posao se završava tek kada autor zadatka to potvrdi.')
      return t('Autor zadatka ima 48 sati za proveru. Rok teče od prijave završetka, ali ne pre dogovorenog početka rada. Ako nema primedbe, posao se automatski završava.')
    case 'confirm': return g.restricted ? t('Potvrdite samo ako je posao završen.') :
      t('Potvrdite samo ako je posao završen. Nakon potvrde možete oceniti saradnju.')
    case 'object': return t('Dogovor ostaje otvoren. Izvršilac ponovo prijavljuje završetak, a autor zadatka ga potvrđuje.')
    case 'propose': return t('Druga strana ima 48 sati da odgovori. Do tada dogovor ostaje na snazi.')
    case 'cancel': return t('Ovaj dogovor se odmah prekida. Ostali dogovori ostaju na snazi.')
    case 'accept': return t('Oboje pristajete da se ovaj dogovor završi bez ocenjivanja.')
    case 'decline':
    case 'retract': return t('Predlog se zatvara. Dogovor ostaje na snazi.')
    case 'review': return t('Vaša ocena postaje javna kad obe strane pošalju ocene ili 14 dana po završetku posla. Poslatu ocenu ne možete menjati.')
  }
}

export function ActionSheet({g,action,close,reload}:{
  g:AgreementDetail;action:AgreementAction;close:()=>void;reload:()=>void
}) {
  const {t,language}=useLocale()
  const visit=useVisit()
  const {run,error,pending,clear}=useCommand()
  const [detail,write]=useState('')
  const [score,rate]=useState(0)
  const label=actionLabel(action,g,t)
  const review=action==='review'
  const required=action==='object'||action==='cancel'
  const note=required || review || action==='propose' || action==='submit'
  const send=review?t('Pošaljite ocenu'):action==='object'?t('Pošaljite primedbu'):label
  const allowed=(!required||!!detail.trim()) && (!review||score>0)
  const submit=async()=>{
    if (!allowed) return
    const current=visit()
    const result=await run('agreements.'+action,{id:g.id,version:g.version,confirm:true,
      detail:note?detail.trim()||undefined:undefined,score:review?score:undefined},agreementReads)
    if (!current()) return
    if (result) close()
    else reload()
  }
  return <Sheet visible testID="agreement-form" title={label} onClose={()=>{if (!pending) close()}}
    footer={<Button testID="agreement-submit" loading={pending} disabled={!allowed} label={send} onPress={submit}
      variant={action==='cancel'||action==='accept'?'destructive':'primary'}/>}>
    {g.person && <PersonName person={g.person} small/>}
    <T muted tone="detail">{details(action,g,t)}</T>
    {review && <View style={{flexDirection:'row',justifyContent:'center'}} accessibilityRole="radiogroup">
      {[1,2,3,4,5].map(n=><Touch key={n} disabled={pending} testID={'rate-'+n} accessibilityRole="radio"
        accessibilityLabel={n+' / 5'} accessibilityState={{checked:n===score}} style={{minHeight:52,maxWidth:57,flex:1,
          alignItems:'center',justifyContent:'center'}} onPress={()=>{rate(n);clear()}}>
        <StarIcon size={34} weight={n<=score?'fill':'regular'} color={n<=score?color.orange:color.strongLine}/>
      </Touch>)}
    </View>}
    {note && <Field testID="agreement-note" label={review?t('Komentar (opciono)'):
      action==='object'?t('Šta još treba uraditi?'):action==='cancel'?t('Razlog prekida'):t('Poruka (opciono)')}
      multiline maxLength={review?800:1500} editable={!pending} value={detail}
      onChangeText={value=>{write(value);clear()}} style={{minHeight:82}}/>}
    {g.restricted && note && !review && <T muted tone="small">{t('Druga strana neće videti ovu belešku.')}</T>}
    <Notice text={issue(error,t,language)}/>
  </Sheet>
}
