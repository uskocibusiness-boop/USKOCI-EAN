import { useEffect, useRef, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { StyleSheet, View } from 'react-native'
import { StarIcon } from '@/ui/icons'
import { Portrait, useVisit } from '@/account/shared'
import { PersonDialog } from '@/account/person-dialog'
import { useCommand } from '@/data/requests'
import { useLocale, type Translator } from '@/i18n'
import { formatDateTime } from '@/region'
import { Art } from '@/ui/art'
import { agreementReads } from '@/jobs/offer'
import { issue } from '@/jobs/problem'
import { Button, Check, Field, Notice, T, Touch } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { actions, agreementBody, type AgreementAction, type AgreementDetail } from './models'
import { needsAgreementRead, refreshAgreement, type AgreementReceipt } from './refresh'

export function actionLabel(action:AgreementAction,g:AgreementDetail,t:Translator) {
  switch(action) {
    case 'submit': return g.submittedAt ? t('Ponovo prijavite završetak') : t('Prijavite završetak')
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
      if (g.problemAt) return t('Posle primedbe završetak mora da potvrdi autor zadatka.')
      return t('Autor ima 48 sati za proveru od prijave završetka, ali najranije od početka navedenog u zadatku. Bez primedbe, aplikacija označava dogovor kao završen.')
    case 'confirm': return g.restricted ? t('Potvrdite samo ako je posao završen.') :
      t('Potvrdite samo ako je posao završen. Nakon potvrde možete oceniti saradnju.')
    case 'object': return g.submittedAt
      ? t('Dogovor ostaje otvoren. Kad dobijete novu prijavu završetka, proverite posao i potvrdite ga.')
      : t('Posle primedbe završetak mora da potvrdi autor zadatka.')
    case 'propose': return t('Druga strana ima 48 sati za odgovor. Dogovor ostaje otvoren ako ne prihvati predlog.')
    case 'cancel': return t('Odmah prekidate ovaj dogovor bez saglasnosti druge strane. Nema ocenjivanja.')
    case 'accept': return t('Zajedno zatvarate ovaj dogovor u aplikaciji bez ocenjivanja.')
    case 'decline':
    case 'retract': return t('Predlog se zatvara. Dogovor ostaje otvoren.')
    case 'review': return t('Vaša ocena postaje javna kad obe strane pošalju ocene ili 14 dana po završetku posla. Poslatu ocenu ne možete menjati.')
  }
}

export function ActionSheet({g,action,close,reload}:{
  g:AgreementDetail;action:AgreementAction;close:()=>void;reload:()=>void
}) {
  const {t,language}=useLocale()
  const visit=useVisit()
  const cache=useQueryClient()
  const {run,error,pending:sending,clear}=useCommand()
  const [syncing,sync]=useState(false)
  const pending=sending||syncing
  const handled=useRef<unknown>(undefined)
  useEffect(()=>{
    if (handled.current===error) return
    handled.current=error
    if (needsAgreementRead(error)) reload()
  },[error,reload])
  const [detail,write]=useState('')
  const [shareDetail,share]=useState(false)
  useEffect(()=>{if (g.restricted) share(false)},[g.restricted])
  const [score,rate]=useState(0)
  const label=actionLabel(action,g,t)
  const review=action==='review'
  const expired=review && !actions(g).includes('review')
  const responding=action==='accept'||action==='decline'||action==='retract'
  const ending=action==='cancel'||action==='accept'
  const last=g.events.at(-1)
  const proposal=responding && !g.restricted && last?.kind==='CANCEL_PROPOSED'?last.detail:null
  const person=g.restricted?null:g.person
  const title=g.task.title==='…' ? '' : g.task.title
  const required=action==='object'||action==='cancel'
  const edit=(value:string)=>{write(value);if (!value.trim()) share(false);clear()}
  const toggle=(value:boolean)=>{share(value);clear()}
  const send=review?t('Pošaljite ocenu'):action==='object'?t('Pošaljite primedbu'):label
  const allowed=(!required||!!detail.trim()) && (!review||score>0)
  const submit=async()=>{
    if (!allowed || pending || !actions(g).includes(action)) return
    const current=visit()
    const result=await run<AgreementReceipt>('agreements.'+action,agreementBody(g,action,detail,score,shareDetail))
    if (!result) return
    sync(true)
    try { await refreshAgreement(cache,result,agreementReads) }
    finally { sync(false) }
    if (current()) close()
  }
  if (!review) {
    const editor=responding||action==='confirm'?undefined:<View style={s.edit}>
      <Field testID="agreement-note" label={action==='object'?t('Šta još treba uraditi?'):
        action==='cancel'?t('Razlog prekida (obavezno)'):t('Beleška (opciono)')}
        multiline textAlignVertical="top" maxLength={1500} editable={!pending} value={detail} onChangeText={edit} style={s.field}/>
      {g.restricted ? <T>{t('Druga strana neće videti ovu belešku.')}</T> :
        <>
          {!detail.trim() && <T muted tone="detail">{t('Beleška ostaje privatna ako ne izaberete deljenje.')}</T>}
          {!!detail.trim() && <>
            <Check testID="agreement-share-note" checked={shareDetail} disabled={pending}
              label={t('Podelite belešku sa drugom stranom')} onChange={toggle}/>
            {!shareDetail && <T muted tone="detail" accessibilityLiveRegion="polite">{t('Druga strana neće videti ovu belešku.')}</T>}
          </>}
        </>}
    </View>
    return <PersonDialog person={person} heading={label} subtitle={title} testID="agreement-form" label={send} submitID="agreement-submit"
      pending={pending} disabled={!allowed} destructive={ending} onClose={close} onSubmit={submit}
      editor={editor} error={issue(error,t,language)}>
      <View style={s.edit}>
        {responding && g.cancelUntil && <T tone="action">{t('Rok za odgovor je {date}',{date:formatDateTime(g.cancelUntil,g.task.zone,language)})}</T>}
        <T>{details(action,g,t)}</T>
        {(ending || (action==='propose' && g.covers>1)) && g.task.people>1 && <T tone="detail">{g.covers>1
          ? t('Prekid obuhvata celu ekipu. Ostali dogovori ostaju isti.')
          : t('Ostali dogovori na ovom zadatku ostaju isti.')}</T>}
      </View>
      {!!proposal && <View style={s.proposal}>
        <T tone="action" ink={color.green}>{t('Poruka uz predlog')}</T>
        <T selectable>{proposal}</T>
      </View>}
      {ending && <T muted tone="detail">{t('Ako ste ugovorili uslugu, pitanja rada i plaćanja rešavate međusobno.')}</T>}
    </PersonDialog>
  }
  return <Sheet keyboard visible unmountOnClose={!pending} testID="agreement-form" title={label} onClose={()=>{if (!pending) close()}}
    footer={expired?<Notice kind="info" text={t('Rok za ocenjivanje je istekao.')}/>:
      <Button testID="agreement-submit" loading={pending} disabled={!allowed} label={send} onPress={submit}/>}>
    <View style={s.context}>
      {person?.name ? <Portrait flat name={person.name} avatarId={person.avatarId} size={58}/> :
        <Art name="agreements" size={54}/>}
      <View style={s.identity}>
        <T tone="card">{person?.name || t('Kontakt nije dostupan')}</T>
        {!!title && title!==person?.name && <T muted tone="detail">{title}</T>}
      </View>
    </View>
    <View style={s.rating}>
      <View style={s.ratingTitle}>
        <T tone="action" style={s.shrink}>{t('Vaša ocena')}</T>
        {!!score && <T tone="action" ink={color.green} accessibilityLiveRegion="polite">{score} / 5</T>}
      </View>
      <View style={s.stars} accessibilityRole="radiogroup" accessibilityLabel={t('Vaša ocena')}>
        {[1,2,3,4,5].map(n=><Touch key={n} disabled={pending||expired} testID={'rate-'+n} accessibilityRole="radio"
          accessibilityLabel={n+' / 5'} accessibilityState={{checked:n===score}} style={[s.star,n===score&&s.chosen]}
          onPress={()=>{rate(n);clear()}}>
          {n<=score ? <Art name="rating" size={34}/> : <StarIcon size={34} color={color.strongLine}/>}
        </Touch>)}
      </View>
    </View>
    <Field testID="agreement-note" label={t('Komentar (opciono)')}
      multiline maxLength={800} editable={!pending&&!expired} value={detail}
      onChangeText={edit} style={s.field}/>
    <T tone="detail" muted>{details(action,g,t)}</T>
    <Notice text={issue(error,t,language)}/>
  </Sheet>
}

const s=StyleSheet.create({
  context:{flexDirection:'row',alignItems:'center',gap:12,paddingBottom:12,
    borderBottomWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  identity:{flex:1,gap:2},
  proposal:{backgroundColor:color.tint,gap:4,borderRadius:16,padding:14},
  edit:{gap:8},
  rating:{gap:5},
  ratingTitle:{flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:8},
  shrink:{flexShrink:1},
  stars:{flexDirection:'row',justifyContent:'center',gap:3},
  star:{minHeight:52,maxWidth:58,flex:1,alignItems:'center',justifyContent:'center',borderRadius:14},
  chosen:{backgroundColor:color.warm},
  field:{minHeight:82,maxHeight:160},
})
