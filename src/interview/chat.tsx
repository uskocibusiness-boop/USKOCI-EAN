import { type ComponentRef, useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { BackHandler, Keyboard, ScrollView, StyleSheet, TextInput, useWindowDimensions, View } from 'react-native'
import { router, useFocusEffect } from 'expo-router'
import Animated, { Easing, FadeIn, useReducedMotion } from 'react-native-reanimated'
import { MapPinIcon, ArrowUpIcon, ClockCounterClockwiseIcon, DotsThreeIcon, FlagIcon, TrashIcon, XIcon } from '@/ui/icons'
import * as Haptics from 'expo-haptics'
import { useLocale } from '@/i18n'
import { back } from '@/account/shared'
import { Dictation } from '@/dictation'
import { Art } from '@/ui/art'
import { Assistant, AssistantFace } from '@/ui/assistant'
import { Button, IconButton, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Header, Screen, Sheet } from '@/ui/page'
import { ListLoading, Reveal } from '@/ui/loading'
import { color, type } from '@/ui/theme'
import { issue } from '@/jobs/problem'
import { MapChoiceButtons, MapNotice, useMapChoice } from './map-choice'
import { InlinePoint } from './inline-point'
import { inlinePointTurn, shouldPresentPoint } from './point-flow'
import { AddPhotos, ChatPhotosComposer, PrivateChatPhoto, useDraftPhotos } from './photos'
import type { Draft, InterviewFocus, Role } from './models'
import { interruptedEdit } from './recovery'
import { DraftReview, fieldName } from './review'
import { AnswerFace, PendingAnswer } from './pending'
import { useDraftSession } from './session'

const answerEntry = FadeIn.duration(170).easing(Easing.out(Easing.cubic))
const successEntry = FadeIn.duration(200).easing(Easing.bezier(.23,1,.32,1))
function Published({ id, role, fresh, draft }: { id:string; role:Role; fresh:boolean; draft?:Draft }) {
  const { t } = useLocale()
  const reduced = useReducedMotion()
  const work = role === 'WORKER'
  const visit = () => router.replace(work ? '/radni-profil' : '/zadatak/'+id)
  useEffect(() => {
    if (!reduced && fresh) void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success).catch(() => {})
  }, [fresh,reduced])
  return <Screen testID="published" onBack={back} title={work ? t('Radni profil') : t('Zadatak')}
    style={{ justifyContent:'center' }} footer={<>
      <Button label={work ? t('Pogledajte profil') : t('Pogledajte zadatak')} testID="visit-result" onPress={visit}/>
      <LinkButton label={t('Početna')} onPress={() => router.dismissTo('/')} style={{alignSelf:'center'}}/>
    </>}>
    <Animated.View entering={!fresh || reduced ? undefined : successEntry} style={s.celebrate}>
      <Art name={work ? 'tool' : draft?.points.length ? 'selected' : 'remote'} size={85} />
      <T tone="title" style={s.center} accessibilityLiveRegion="polite">
        {work ? t('Radni profil je aktiviran') : t('Zadatak je objavljen')}
      </T>
      <T muted style={s.center}>{work ? t('Pogledajte poslove koji odgovaraju vašim uslugama.') :
        t('Prijave ćete videti uz svoj zadatak.')}</T>
    </Animated.View>
    {!work && !!draft?.points.length && fresh &&
      <LinkButton style={{ alignSelf:'center' }} label={t('Prikažite na mapi')}
        onPress={() => router.replace('/zadaci?selectedId=' + encodeURIComponent(id) +
          '&placeId='+encodeURIComponent(draft.points[0].placeId))}/>}
    {work && <LinkButton style={{alignSelf:'center'}} label={t('Za mene')}
      onPress={() => router.replace('/zadaci?forMe=1')} />}
  </Screen>
}

function UserTurn({text,chatMediaIds}: {text:string;chatMediaIds?:readonly string[]}) {
  if (!text && !chatMediaIds?.length) return null
  return <View style={{gap:6}}>
    {!!chatMediaIds?.length && <View style={s.userPhotos}>
      {chatMediaIds.map((id,index) => <PrivateChatPhoto key={id} id={id} index={index} />)}
    </View>}
    {!!text && <View style={s.user}><T selectable>{text}</T></View>}
  </View>
}

export function Interview({ role, draftId }: { role:Role; draftId?:string }) {
  const { t,language } = useLocale()
  const session = useDraftSession(role,draftId)
  const { draft:d, progress, pending } = session
  const work = role === 'WORKER'
  const [text,write] = useState('')
  const [focus,correct] = useState<InterviewFocus>()
  const [view,review] = useState(false)
  const [menu,open] = useState<'menu'|'remove'|'info'|'map'|'sendMap'>()
  const mapChoice = useMapChoice(role)
  const [panning,pan] = useState(false)
  const photos = useDraftPhotos(session)
  const placeTurn = useMemo(() => inlinePointTurn(d),[d])
  const [speech,listening] = useState(false)
  const input = useRef<ComponentRef<typeof TextInput>>(null)
  const list = useRef<ComponentRef<typeof ScrollView>>(null)
  const reduced = useReducedMotion()
  const [saving,saveInput] = useState(false)
  const lastPoint = useRef<string | undefined>(undefined)
  const offerMap = shouldPresentPoint(lastPoint.current,placeTurn,d?.turns.at(-1)?.requestId,session.sentId)
  useEffect(() => { lastPoint.current = placeTurn }, [placeTurn])
  const previous = useRef(d?.version)
  const fresh = previous.current != null && d?.version !== previous.current
  useEffect(()=>{ previous.current=d?.version ?? 0 },[d?.version])
  const sending = pending?.kind === 'interview'
  const {width,height} = useWindowDimensions()
  const heroSize = Math.max(126,Math.min(240,width*.62,height*.29))
  const typing = !!text.trim() || (!work && photos.pendingChatIds.length > 0)
  const completed = d?.stage === 'PUBLISHED'
  const locked = photos.busy || speech || saving || session.busy
  const error = issue(session.issue,t,language)
  const checking = pending && progress==='idle' && (session.issue != null || session.unreceived)
  const [reportId,selectReport] = useState<string>()
  const close = () => { open(undefined);selectReport(undefined) }
  const reportAnswer = (id:string) => {
    Keyboard.dismiss()
    selectReport(id)
  }
  const toBottom = useCallback((animated = false) => {
    requestAnimationFrame(() => list.current?.scrollToEnd({animated:animated && !reduced}))
  }, [reduced])
  useFocusEffect(useCallback(() => {
    if (!view) return
    const key = BackHandler.addEventListener('hardwareBackPress',() => {review(false);return true})
    return () => key.remove()
  },[view]))
  useEffect(() => {
    if (session.removed) back()
  }, [session.removed])
  useEffect(() => {
    if (session.restore) {
      write(session.restore.text)
      correct(session.restore.focus)
      if (!work && session.restore.chatMediaIds?.length) photos.restoreChatPhotos(session.restore.chatMediaIds)
      session.consumeRestore()
    }
  },[session.restore])
  useEffect(() => { if (!view) toBottom(progress==='sending' || (progress==='idle' && fresh)) },[d?.version,progress,view,toBottom])
  const edit = (field: InterviewFocus) => {
    review(false)
    session.dismiss()
    correct(field)
    write('')
    requestAnimationFrame(() => input.current?.focus())
  }
  const send = async (decision?:boolean) => {
    if (locked || !typing || mapChoice.state==='loading') return
    const content = text.trim()
    if (content && decision===undefined && mapChoice.needsChoice(content)) {
      Keyboard.dismiss()
      open('sendMap')
      return
    }
    const ids = photos.pendingChatIds
    const result = session.send(content,focus,decision ?? mapChoice.enabled,
      decision===undefined && mapChoice.state==='choose',ids)
    if (!result) return
    saveInput(true)
    Keyboard.dismiss()
    write('')
    correct(undefined)
    if (ids.length) photos.finishChatPhotos(ids)
    try { await result } finally { saveInput(false) }
  }
  if (session.published && !completed) return <Published id={session.published} fresh draft={d} role={role}/>
  if (progress === 'loading' && !d && draftId)
    return <Screen header={<Header title="" back={back}/>}><ListLoading variant="chat" count={1}/></Screen>
  if (view && d && d.stage==='READY')
    return <DraftReview draft={d} session={session} photos={photos} onBack={() => review(false)} change={edit} />
  const reply = d?.turns.at(-1)
  const interrupted = !focus && !typing ? interruptedEdit(d) : undefined
  const failedLoad = !!draftId && !d && !pending
  const hint = work ? t('Opišite čime se bavite') : t('Opišite zadatak')
  const initial = !d?.turns.length && !sending && !saving && progress!=='sending' && d?.stage !== 'READY'
  return <Screen keyboard testID="interview" scroll={false}
    header={<Header title="" back={back} end={<IconButton label={t('Opcije razgovora')} icon={DotsThreeIcon} size={28} plain
      testID="draft-menu" onPress={() => {Keyboard.dismiss(); open('menu')}} />} />}
    footer={<>
      <Notice text={error} />
      {checking && <Button variant="secondary" testID="interview-retry"
        label={session.unreceived ? t('Pokušajte ponovo') : t('Proverite ishod')} onPress={() => void session.retry()} />}
      {failedLoad ? <Button variant="secondary" label={t('Pokušajte ponovo')} onPress={() => void session.retry()}/> :
        completed && d.resultId ? <Button label={work ? t('Pogledajte profil') : t('Pogledajte zadatak')}
          onPress={() => router.push(work ? '/radni-profil' : '/zadatak/'+d.resultId)} /> :
        !completed && <>
          {d?.stage==='READY' && !focus && !typing && !sending &&
            <Button label={work ? t('Pregledajte profil') : t('Pregledajte zadatak')} disabled={locked}
              testID="review-draft" onPress={() => {Keyboard.dismiss(); review(true)}} />}
          {!!focus && <View style={s.focus}>
            <T tone="detail" ink={color.green} style={{flex:1}}>{fieldName(focus.field,t)}</T>
            <IconButton icon={XIcon} label={t('Odustanite')} onPress={() => {correct(undefined);write('')}} plain />
          </View>}
          {!work && <ChatPhotosComposer photos={photos} disabled={locked}/>}
          <View style={s.composer}>
            {!work && !focus && <AddPhotos photos={photos} chat compact disabled={locked} />}
            <TextInput ref={input} style={s.input} testID="interview-input" value={text} onChangeText={write}
              maxLength={8192} multiline textAlignVertical="center" editable={!locked && mapChoice.state!=='loading'}
              accessibilityLabel={hint} selectionColor={color.green} placeholderTextColor={color.secondary}
              onFocus={() => toBottom()} placeholder={focus ? t('Unesite izmenu') : hint} />
            {!text.trim() && <Dictation disabled={photos.busy || saving || session.busy} onBusy={listening}
              onText={phrase => {write(previous => (previous.trimEnd()+' '+phrase.trim()).trim().slice(0,8192))}} />}
            {typing && <IconButton label={t('Pošaljite')} testID="interview-send" icon={ArrowUpIcon} style={s.go}
                ink={color.paper} plain disabled={locked} onPress={() => void send()} />}
          </View>
        </>}
    </>}>
    <ScrollView ref={list} scrollEnabled={!panning} style={{flex:1}} contentContainerStyle={s.conversation}
      keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" onLayout={() => toBottom()}>
      {initial && !failedLoad ? <Reveal style={s.greeting}>
        {typing ? <AssistantFace work={work} size={114} pose="attention"/> :
          <Assistant work={work} height={heroSize} paused={speech || !!menu || photos.busy}/>}
        {!typing && <T tone="title" accessibilityRole="header" style={s.center}>
          {work?t('Čime se bavite?'):t('Šta vam treba?')}
        </T>}
        {!typing && <T muted tone="detail" style={s.center}>{work ?
          t('Napišite koje usluge nudite i gde možete da radite.') :
          t('Recite šta vam treba, gde i kada. Detalje možete dodati kasnije.')}</T>}
        {!typing && <Touch testID="about-ai" accessibilityHint={t('USKOČI · AI pomoćnik')} style={s.transparent} onPress={() => open('info')}>
          <T tone="small" ink={color.green}>{t('Kako radi AI pomoćnik?')}</T>
        </Touch>}
      </Reveal> : null}
      {!failedLoad && <>
        {d?.turns.map(turn => {
          return <View key={turn.requestId} style={{gap:16}}>
            <UserTurn text={turn.text} chatMediaIds={turn.chatMediaIds ?? (
              pending?.kind==='interview' && turn.requestId===pending.packet.requestId &&
              (turn.state==='SENT' || turn.state==='STARTED') ? pending.packet.chatMediaIds : undefined)}/>
            {turn.state === 'DONE' && turn.reply ? <Animated.View style={s.answer} entering={!reduced && fresh && turn === reply ? answerEntry : undefined}>
              <AnswerFace work={work} typing={reply===turn && typing}
                fresh={reply===turn && session.sentId===turn.requestId && !error}/>
              <T selectable style={{ flex:1,lineHeight:24 }} accessibilityLiveRegion={turn===reply?'polite':'none'}>{turn.reply}</T>
              <IconButton icon={DotsThreeIcon} size={21} plain ink={color.secondary}
                testID={'answer-options-'+turn.requestId} label={t('Prijavite odgovor pomoćnika')}
                style={s.replyMenu} onPress={() => reportAnswer(turn.requestId)}/>
            </Animated.View> : turn.state==='FAILED' && <T tone="detail" muted>{t('Odgovor nije sačuvan.')}</T>}
            {d && placeTurn === turn.requestId && <InlinePoint draft={d} disabled={locked} suggestMap={fresh && offerMap &&
              (mapChoice.state==='manual' || !!d.facts.mapRequest || d.stage==='READY')} assist={mapChoice.enabled} onPan={pan}
              active={!view && !menu && !speech && !typing && !saving && !session.busy}
              onSave={points => void session.mutate('drafts.points',{points})}/>}
            {interrupted?.requestId === turn.requestId && <LinkButton testID="recover-edit"
              disabled={locked} label={t('Nastavite izmenu')} onPress={() => {
                edit(interrupted.focus)
                write(interrupted.text)
              }}/>}
          </View>
        })}
        {pending?.kind==='interview' && reply?.requestId!==pending.packet.requestId &&
          <UserTurn text={pending.packet.text} chatMediaIds={pending.packet.chatMediaIds}/>}
        {sending && !checking && !(reply?.requestId===pending.packet.requestId && reply.state==='DONE') &&
          <PendingAnswer work={work} fresh={pending.packet.requestId===session.sentId && !session.issue}/>}
        {d?.stage==='READY' && !sending && <Reveal>
          <Touch style={s.preview} onPress={() => review(true)} disabled={locked || typing}
            testID="draft-preview">
            <Art name={work?'tool':'document'} size={39} />
            <View style={{flex:1, gap:4}}>
              <T tone="action">{work ? d.facts.services.map(s => s.label).join(' · ') : d.facts.title}</T>
              <T tone="small" muted>{t('Nacrt · samo vi vidite ovaj predlog')}</T>
            </View>
          </Touch>
        </Reveal>}
        {d?.stage==='REVIEW' && <LinkButton label={t('Pomoć i podrška')} onPress={() => router.push('/podrska')} />}
      </>}
    </ScrollView>
    <Sheet title={t('Odgovor pomoćnika')} visible={!!reportId} onClose={close}>
      <Row icon={FlagIcon} label={t('Prijavite odgovor pomoćnika')} onPress={() => {
        if (!d || !reportId) return
        const link='/podrska?draftId='+encodeURIComponent(d.id)+'&turnId='+encodeURIComponent(reportId)
        close()
        router.push(link)
      }}/>
    </Sheet>
    <Sheet title={menu==='map' || menu==='sendMap'?t('Mesto na mapi'):menu==='info'?t('Kako radi AI pomoćnik?'):menu==='remove'?t('Obrišite razgovor?'):t('Opcije razgovora')}
      visible={!!menu} onClose={close}>
      {menu==='menu' ? <>
        <Row icon={ClockCounterClockwiseIcon} label={t('AI razgovori')} onPress={() => { close();router.push('/nacrti') }} />
        {!work && !completed && <Row icon={MapPinIcon} label={t('Mesto na mapi')} disabled={locked}
          testID="map-assist-options" onPress={() => open('map')} />}
        <Row art="symbol" label={t('Kako radi AI pomoćnik?')} onPress={() => open('info')}/>
        {d && <Row icon={TrashIcon} danger disabled={locked} label={t('Obrišite razgovor')} onPress={() => open('remove')}/>}
      </> : menu==='map' || menu==='sendMap' ? <>
        <MapNotice/>
        <MapChoiceButtons submitting={menu==='sendMap'} select={enabled=>{
          mapChoice.select(enabled)
          close()
          if (menu==='sendMap') void send(enabled)
        }}/>
      </> : menu==='remove' ? <>
        <T>{completed ? t('Objavljeni podaci ostaju nepromenjeni.') : t('Obrisaćete i sačuvani nacrt. Ova radnja je trajna.')}</T>
        <Button variant="destructive" label={t('Obrišite razgovor')} onPress={() => {close();void session.mutate('drafts.remove')}} />
        <Button variant="secondary" label={t('Odustanite')} onPress={close}/>
      </> : <>
        <T>{t('Pomoćnik sastavlja predlog iz vaših poruka. Može da pogreši. Pregledajte podatke i sami potvrdite objavu.')}</T>
        <T>{mapChoice.enabled ? t('U poruci izostavite broj telefona i podatke drugih osoba.') :
          t('Izostavite telefon, adrese i privatne podatke drugih osoba. Mesto ćete potvrditi na mapi.')}</T>
        <T>{t('Diktirani tekst možete ispraviti pre slanja. Razgovore ćete naći na svom profilu.')}</T>
      </>}
    </Sheet>
  </Screen>
}

const s = StyleSheet.create({
  conversation:{ flexGrow:1,gap:20,paddingHorizontal:20,paddingTop:18,paddingBottom:24,
    width:'100%',maxWidth:720,alignSelf:'center' },
  greeting:{ flexGrow:1, justifyContent:'center', alignItems:'center', gap:14,paddingHorizontal:13,paddingBottom:22 },
  center:{ textAlign:'center',maxWidth:340 },
  transparent:{ padding:12, minHeight:46, alignItems:'center' },
  userPhotos:{ flexDirection:'row',gap:6,flexWrap:'wrap',justifyContent:'flex-end',alignSelf:'flex-end',maxWidth:'94%' },
  user:{ paddingHorizontal:15,paddingVertical:12,backgroundColor:color.tint,borderRadius:19,borderBottomRightRadius:6,
    alignSelf:'flex-end',maxWidth:'88%' },
  replyMenu:{ marginTop:-9,marginRight:-11 },
  answer:{ flexDirection:'row',gap:10,alignItems:'flex-start' },
  composer:{ flexDirection:'row',alignItems:'flex-end',gap:2,borderRadius:26,padding:3,
    borderWidth:1,borderColor:color.line,backgroundColor:color.wash },
  input:{ ...type.body, flex:1,minHeight:46,maxHeight:144,paddingHorizontal:10,paddingVertical:10 },
  go:{ backgroundColor:color.green, borderRadius:24 },
  focus:{ flexDirection:'row',alignItems:'center',paddingLeft:5 },
  preview:{ flexDirection:'row',alignItems:'center',borderRadius:19,borderWidth:1,borderColor:color.line,
    padding:15,gap:14,backgroundColor:color.paper },
  celebrate:{ alignItems:'center',gap:18 },
})
