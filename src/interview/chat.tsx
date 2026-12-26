import { type ComponentRef, useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { AppState, BackHandler, Keyboard, Platform, ScrollView, StyleSheet, TextInput, useWindowDimensions, View,
  type NativeScrollEvent, type NativeSyntheticEvent } from 'react-native'
import { router, useFocusEffect } from 'expo-router'
import Animated, { Easing, FadeIn, type SharedValue, useReducedMotion } from 'react-native-reanimated'
import { PlusIcon, MicrophoneIcon, ArrowUpIcon, CheckCircleIcon, ClockCounterClockwiseIcon, DotsThreeIcon, FlagIcon, XIcon } from '@/ui/icons'
import * as Haptics from 'expo-haptics'
import { useLocale } from '@/i18n'
import { back } from '@/account/shared'
import { Dictation } from '@/dictation'
import { useAiChoice } from '@/privacy/ai'
import { Art } from '@/ui/art'
import { Assistant, AssistantFace } from '@/ui/assistant'
import { Button, Check, IconButton, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Header, Screen, Sheet } from '@/ui/page'
import { ListLoading, Reveal } from '@/ui/loading'
import { color, type } from '@/ui/theme'
import { issue } from '@/jobs/problem'
import { useMapChoice } from './map-choice'
import { offerSearch } from './map-disclosure'
import { InlinePoint } from './inline-point'
import { inlinePointTurn, mapQuestionAt, routeOffer, shouldPresentPoint, visibleAfterMap } from './point-flow'
import { AddPhotos, ChatPhotosComposer, PrivateChatPhoto, useDraftPhotos } from './photos'
import { outdatedProfile, type Confirmed, type Draft, type InterviewFocus, type Role } from './models'
import { ChooseCentres, DraftCard } from './draft-card'
import { firstArrival, reviewStep, type PointSubmission } from './draft-summary'
import { interruptedEdit, visibleTurns } from './recovery'
import { unconfirmedFirstTurn, type Journal } from './entries'
import { DraftReview, fieldName } from './review'
import { AnswerFace, PendingAnswer } from './pending'
import { useDraftSession } from './session'
import { fault } from './submit'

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
  return <Screen testID="published" onBack={back} title={work ? t('Radni profil') : ''}
    style={{ justifyContent:'center' }} footer={<>
      <Button label={work ? t('Pogledajte profil') : t('Pogledajte zadatak')} testID="visit-result" onPress={visit}/>
      <LinkButton label={t('Početna')} onPress={() => router.dismissTo('/')} style={{alignSelf:'center'}}/>
    </>}>
    <Animated.View entering={!fresh || reduced ? undefined : successEntry} style={s.celebrate}>
      {work ? <CheckCircleIcon weight="fill" color={color.green} size={74}/> :
        <Art name={draft?.points.length ? 'selected' : 'remote'} size={85} />}
      <T tone="title" style={s.center} accessibilityRole="header" accessibilityLiveRegion="polite">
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

function AnotherConversation({pending,start}:{pending:Journal;start:()=>void}) {
  const t=useLocale().t
  const [confirm,show]=useState(false)
  const first=unconfirmedFirstTurn(pending)
  const stay=()=>show(false)
  return <>
    <LinkButton testID="interview-new" label={t('Započnite drugi razgovor')}
      onPress={()=>first?show(true):start()}/>
    {first && <Sheet visible={confirm} onClose={stay} title={t('Novi razgovor?')} testID="interview-new-choice"
      footer={<View style={{gap:8}}>
        <Button testID="interview-stay" label={t('Ostanite ovde')} onPress={stay}/>
        <Button testID="interview-confirm-new" variant="secondary" label={t('Započnite drugi razgovor')}
          onPress={()=>{stay();start()}}/>
      </View>}>
      <T>{t('Ako otvorite novi razgovor, možda nećete moći da se vratite na ovu poruku.')}</T>
      {!!first.chatMediaIds?.length && <T>{t('Fotografije se ne prenose u novi razgovor.')}</T>}
      {!!first.text && <View style={s.user}><T selectable>{first.text}</T></View>}
    </Sheet>}
  </>
}

export function Interview({ role, draftId }: { role:Role; draftId?:string }) {
  const { t,language } = useLocale()
  const ai=useAiChoice()
  const mapChoice = useMapChoice(role)
  const session = useDraftSession(role,draftId,ai.canSend,mapChoice.canSearch,ai.pendingAssistant)
  const { draft:d, progress, pending } = session
  const work = role === 'WORKER'
  const previousProfile = outdatedProfile(d) && !session.loadFailed &&
    (!pending || (pending.kind==='interview' && !!session.issue && progress==='idle'))
  const {text,write,focus,correct} = session
  const [view,review] = useState<false | {id:string;turnId?:string}>(false)
  const [menu,open] = useState<'info'>()
  const [panning,pan] = useState(false)
  const [locationEditing,editLocation] = useState(false)
  const [speech,listening] = useState(false)
  const hasInput = !!text.trim() || (!work && (!!session.heldPhotos || !!session.chatMediaIds?.length))
  const editing=locationEditing || !!focus || hasInput || speech
  const proposal=useMemo(()=>reviewStep(d),[d])
  // A newer turn may itself be READY. Reopen its summary before allowing a
  // decision. Saving photos or pins here advances the version but not the turn.
  const viewing=view && !editing && view.id===d?.id && view.turnId===d.turns.at(-1)?.requestId &&
    pending?.kind!=='interview' && proposal==='ready' &&
    !session.loadFailed && !session.removed && !session.published && !session.heldPhotos
  useEffect(()=>{ if (view && !viewing) review(false) },[view,viewing])
  const photos = useDraftPhotos(session,viewing)
  const placeTurn = useMemo(() => inlinePointTurn(d),[d])
  const [level,meter]=useState<SharedValue<number>>()
  const [keyboard,showKeyboard]=useState(false)
  const input = useRef<ComponentRef<typeof TextInput>>(null)
  const focusPending=useRef(false)
  const focusFrame=useRef<number|undefined>(undefined)
  const cancelFocus=useCallback(()=>{
    focusPending.current=false
    if (focusFrame.current!==undefined) cancelAnimationFrame(focusFrame.current)
    focusFrame.current=undefined
  },[])
  const openKeyboard=()=>{
    cancelFocus()
    showKeyboard(true)
    focusPending.current=!input.current
    input.current?.focus()
  }
  const editorLayout=()=>{
    const editor=input.current
    if (!focusPending.current || !editor) return
    focusPending.current=false
    if (Platform.OS!=='android') return editor.focus()
    // Wait for the new field's layout, then let Android present it before
    // the first focus. RN ignores a second focus on an already focused field.
    focusFrame.current=requestAnimationFrame(()=>{
      focusFrame.current=undefined
      if (input.current===editor) editor.focus()
    })
  }
  const list = useRef<ComponentRef<typeof ScrollView>>(null)
  const reduced = useReducedMotion()
  const [saving,saveInput] = useState(false)
  const lastPoint = useRef<string | undefined>(undefined)
  const offerMap = shouldPresentPoint(lastPoint.current,placeTurn,d?.turns.at(-1)?.requestId,session.sentId)
  useEffect(() => { lastPoint.current = placeTurn }, [placeTurn])
  const shownRoute=useRef<string|undefined>(undefined)
  const route=d && placeTurn ? routeOffer(d,placeTurn,offerMap) : undefined
  const showLocation=useCallback((visible:boolean)=>{
    if (visible && route) shownRoute.current=route
    editLocation(visible)
  },[route])
  const previous = useRef(d?.version)
  const fresh = previous.current != null && d?.version !== previous.current
  useEffect(()=>{ previous.current=d?.version ?? 0 },[d?.version])
  const sending = pending?.kind === 'interview'
  const messages=useMemo(()=>d && visibleTurns(d,pending?.kind==='interview' ? pending.packet : undefined),[d,pending])
  const {width,height,fontScale=1} = useWindowDimensions()
  // The body includes the footer, so adapting the composer cannot change the
  // measurement. Window height alone misses keyboards that overlay the app.
  const [room,measure]=useState<number>()
  const space=room ?? height-114
  const narrow=width/fontScale<240
  const compact=space<600 || narrow
  const short=space < 180+90*fontScale
  const heroSize=Math.max(88,Math.min(240,width*.62,height*.29,space-148-145*fontScale))
  const faceSize=Math.max(32,Math.min(114,space-128))
  const inputHeight=fontScale>1.2 ? Math.max(46,Math.ceil((type.body?.lineHeight ?? 23)*fontScale)+10) : 58
  const writing=!speech && (keyboard || !!text || !!focus)
  const composed=speech || hasInput || writing
  const completed = d?.stage === 'PUBLISHED'
  const initial = !previousProfile && !d?.turns.length && !sending && !saving && progress!=='sending' && d?.stage !== 'READY'
  const locked = photos.busy || speech || saving || session.busy || !!mapChoice.saving
  const code=fault(session.issue) ? session.issue.code : undefined
  const staleInput=code==='STALE' && session.loadFailed && !!text.trim()
  const error = code==='MODEL_TIMEOUT' ? t('Odgovor nije stigao. Možete ponovo poslati poruku.') :
    code==='INTERVIEW_POINT_STORAGE' ? t('Mesto nije sačuvano. Potvrdite ga ponovo.') :
    staleInput ? t('Nacrt je izmenjen. Kopirajte poruku pre osvežavanja.') :
    code==='INTERVIEW_SWITCH' ? t('Novi razgovor nije otvoren. Poruka je i dalje ovde.') :
    issue(session.issue ?? (previousProfile ? {code:'PROFILE_CHANGED'} : undefined),t,language,pending?.kind)
  const automatic = sending && session.recovery==='network' && session.online!==false
  const offline = sending && session.online===false && !session.unreceived &&
    (!!session.recovery || (!session.issue && progress==='idle'))
  const checking = pending && !automatic && progress==='idle' && (session.issue != null || session.unreceived)
  const retryMap=sending && session.unreceived && pending.packet.locationAllowed===true
  const [reportLink,selectReport] = useState<string>()
  // Only the native editor can start a glance. Restoring a draft, attaching
  // a photo or receiving a transcript must not simulate a keystroke.
  const [typing,markTyping]=useState(false)
  const pause=useRef<ReturnType<typeof setTimeout> | undefined>(undefined)
  const stopTyping=useCallback(()=>{
    clearTimeout(pause.current)
    pause.current=undefined
    markTyping(false)
  },[])
  const inputActive=!!text.trim() && !locked && !view && !menu && !reportLink && !ai.dialog && !locationEditing && !pending
  useEffect(()=>{if (!inputActive) stopTyping()},[inputActive,stopTyping])
  useFocusEffect(useCallback(()=>{
    const leave=()=>{cancelFocus();stopTyping()}
    const listener=AppState.addEventListener('change',state=>{if(state!=='active') leave()})
    return ()=>{listener.remove();leave()}
  },[cancelFocus,stopTyping,write]))
  const changeText=(value:string)=>{
    write(value)
    if (!value.trim()) return stopTyping()
    clearTimeout(pause.current)
    markTyping(true)
    pause.current=setTimeout(stopTyping,1400)
  }
  const looking=!sending && !saving && ((typing && inputActive) || (speech && !!level))
  const shown=useRef<string|undefined>(undefined)
  const pins=useRef<PointSubmission|undefined>(undefined)
  const follow=useRef(true)
  const manualScroll=useRef(false)
  const movingFromEnd=useRef<{y:number;height:number}|undefined>(undefined)
  const step=!view && !editing && !saving && !pending && !session.loadFailed &&
    !session.removed && !session.published &&
    (progress==='idle' || (progress==='loading' && shown.current===d?.id)) ? proposal : undefined
  const arriving=!!d && step==='ready' && firstArrival(d,shown.current,session.sentId,pins.current)
  useEffect(()=>{
    if (step==='ready') shown.current=d?.id
  },[step,d?.id])
  const savePoints=(points:Confirmed[])=>{
    if (!d || locked) return
    pins.current={id:d.id,version:d.version}
    follow.current=true
    void session.mutate('drafts.points',{points},undefined,d)
  }
  const close = () => { open(undefined);selectReport(undefined) }
  const reportAnswer = (id:string,second=false) => {
    if (!d) return
    Keyboard.dismiss()
    selectReport('/podrska?draftId='+encodeURIComponent(d.id)+'&turnId='+encodeURIComponent(id)+
      (second?'&segment=afterMap':''))
  }
  const frame=useRef<number|undefined>(undefined)
  const cancelScroll=useCallback(()=>{
    if (frame.current!==undefined) cancelAnimationFrame(frame.current)
    frame.current=undefined
  },[])
  useEffect(()=>cancelScroll,[cancelScroll])
  const toBottom = useCallback((animated = false) => {
    cancelScroll()
    frame.current=requestAnimationFrame(() => {
      frame.current=undefined
      if (follow.current) {
        manualScroll.current=false
        list.current?.scrollToEnd({animated:animated && !reduced})
      }
    })
  }, [cancelScroll,reduced])
  const trackEnd=useCallback(({nativeEvent:e}:NativeSyntheticEvent<NativeScrollEvent>)=>{
    // A programmatic scroll may end at the old height while the recovered
    // card is mounting. Only a reader's gesture can opt out of following.
    if (!manualScroll.current) return
    // A visible line above the end is still a deliberate reading position.
    // Allow only the rounding of native scroll coordinates.
    follow.current=e.contentSize.height-e.layoutMeasurement.height-e.contentOffset.y<=1
  }, [])
  useFocusEffect(useCallback(() => {
    if (!viewing) return
    const key = BackHandler.addEventListener('hardwareBackPress',() => {review(false);return true})
    return () => key.remove()
  },[viewing]))
  useEffect(() => {
    if (session.removed) back()
  }, [session.removed])
  // Settle the final answer and its card together. A refocus, a status poll
  // or a re-render must not rewind the conversation while reading history.
  const endSeen=useRef<string|undefined>(undefined)
  const awaitingHistory=useRef(true)
  const settled=progress==='idle' && !pending && !saving && !speech && !locationEditing
  const historyReady=settled && !!d?.turns.length && !session.loadFailed && !session.sentId
  const previewed=useRef<string|undefined>(undefined)
  const preview=sending && !checking && session.preview ? session.preview : undefined
  useEffect(()=>{ if (sending && preview) previewed.current=pending.packet.requestId },[pending,preview,sending])
  const last=d?.turns.at(-1)
  const saved=sending && d && d.id===pending.packet.draftId && d.version===pending.packet.version+1 &&
    last && last.requestId===pending.packet.requestId && last.state==='DONE'
  const end=saved ? [d.id,d.version,undefined].join('/') :
    sending ? pending.packet.requestId : d && !initial && settled && !hasInput
    ? [d.id,d.version,step].join('/') : undefined
  useEffect(() => {
    if (view) { endSeen.current=undefined;cancelScroll();return }
    // The first layout can precede both the history and the restored input.
    // Only that initial fill may follow the last answer with a nonempty editor.
    if (historyReady && awaitingHistory.current) {
      awaitingHistory.current=false
      if (hasInput && follow.current) toBottom()
    }
    if (!end && (hasInput || speech)) endSeen.current=undefined
    if (!end || endSeen.current===end) return
    endSeen.current=end
    if (follow.current) toBottom(sending || arriving || fresh)
  },[end,historyReady,view,sending,arriving,fresh,hasInput,speech,toBottom,cancelScroll])
  const edit = (field?: InterviewFocus) => {
    review(false)
    session.dismiss()
    correct(field)
    openKeyboard()
  }
  // A late choice may authorize only the same visible input or receipt.
  // In particular, never include a photo that was added while deciding.
  const turn=useMemo(()=>({}),[session.send,d?.id,d?.version,text,focus,session.chatMediaIds,
    pending,session.unreceived,session.busy,photos.busy,viewing,mapChoice.visit])
  const latest=useRef(turn)
  latest.current=turn
  // Voice consent and the map setting have independent lifetimes.
  const undecided=!work && (mapChoice.state==='choose' || !!mapChoice.failed)
  const offer=useMemo(()=>undecided && !pending && !speech && offerSearch(text,d,focus),
    [undecided,pending,speech,text,d,focus])
  const searchOption=offer ? {label:t('Želim predlog mesta na mapi'),
    detail:t('LocationIQ dobija naziv mesta, adresu ili pin.')} : undefined
  // An inline check belongs to the visible message, never to a different draft or account.
  const [checkedTurn,checkSearch]=useState<typeof turn>()
  const inlineSearch=searchOption && ai.isAllowed('assistant') && !ai.dialog
  const checked=!!inlineSearch && checkedTurn===turn
  const rememberMap=async(enabled:boolean,proceed?:()=>void)=>{
    if (latest.current!==turn || mapChoice.saving) return
    const stored=await mapChoice.select(enabled)
    if (!stored || !proceed || latest.current!==turn || AppState.currentState!=='active'
      || mapChoice.enabled!==enabled || !ai.isAllowed('assistant')) return
    proceed()
  }
  const withAssistant=(action:(selected?:boolean)=>void,location=false)=>{
    if (!ai.ready || latest.current!==turn) return
    Keyboard.dismiss()
    ai.request('assistant',selected=>{
      if (latest.current!==turn) return
      const choice=selected ?? (location && inlineSearch ? checked : undefined)
      if (choice===undefined) action()
      else void rememberMap(choice,()=>action(choice))
    },location ? searchOption : undefined)
  }
  const retry=()=>{
    // Status polling, reloading and non-AI mutations do not call Gemini.
    if (pending?.kind==='change' && session.unreceived) return void session.retry(false,ai.serviceApproval())
    if (!sending || !session.unreceived) return void session.retry()
    if (retryMap && mapChoice.state==='loading') return
    // Never ask for a revoked search again. The controller narrows the
    // original packet on retry and keeps the same receipt identifier.
    withAssistant(()=>void session.retry(!!retryMap && mapChoice.enabled))
  }
  const submit = (content:string,allow?:boolean) => {
    const result = session.send(content,focus,allow ?? mapChoice.enabled,
      allow===undefined && mapChoice.state==='choose',session)
    if (!result) return false
    cancelFocus()
    showKeyboard(false)
    follow.current=true
    saveInput(true)
    photos.reportChatError(undefined)
    void result.finally(()=>saveInput(false))
    return true
  }
  const send = () => {
    const content = text.trim()
    if (photos.busy || saving || session.busy || session.heldPhotos || mapChoice.saving || speech
      || (!content && !hasInput) || mapChoice.state==='loading') return
    stopTyping()
    // Ask only at the first relevant turn, alongside AI consent if needed.
    withAssistant(allow=>submit(content,allow),offer)
  }
  // A finished recording is a new message only from a clean, unchanged
  // composer. The controller journals the packet before posting it, just
  // as for typing. Never add a pending attachment or decide map consent.
  const directVoice=ai.ready && ai.isAllowed('assistant') && !ai.dialog && !menu && !reportLink &&
    !view && !pending && !session.issue && session.online!==false && progress==='idle' &&
    !hasInput && !text && !focus && !placeTurn && !locationEditing && proposal!=='points' &&
    !photos.busy && !saving && !session.busy && !mapChoice.saving && !mapChoice.failed && mapChoice.state!=='loading'
  const transcribed = (phrase:string,sendNow:boolean) => {
    if (latest.current!==turn || AppState.currentState!=='active') return
    const content=phrase.trim()
    if (!content) return
    if (sendNow && directVoice && content.length<=8192 && ai.isAllowed('assistant') &&
        !(undecided && offerSearch(content,d,focus))) {
      let sent=false
      withAssistant(allow=>{sent=submit(content,allow)})
      if (sent) return
    }
    if (write(content.slice(0,8192),undefined,session)===false) return
    openKeyboard()
  }
  if (session.published && !completed) return <Published id={session.published} fresh draft={d} role={role}/>
  if (progress === 'loading' && !d && draftId)
    return <Screen header={<Header title="" back={back}/>}><ListLoading variant="chat" count={1}/></Screen>
  if (viewing && d)
    return <DraftReview assist={mapChoice.enabled} draft={d} session={session} photos={photos} onBack={() => review(false)} change={edit} />
  const reply = d?.turns.at(-1)
  // Subscribe before the compact row expands. The map can finish laying
  // out after the first scroll, while the draft is still waiting for a pin.
  const afterMap=visibleAfterMap(d,locationEditing,pending)
  // A side question can keep the map in an earlier row while the reply
  // to the confirmed point arrives in the latest row, on the same revision.
  const tailMap=!!placeTurn && !!reply && !panning && !speech && !hasInput &&
    (placeTurn===reply.requestId || (!locationEditing && !!d?.points.length &&
      (d.facts.mapNext?.turnId===reply.requestId || afterMap?.turnId===reply.requestId)))
  const interrupted = !previousProfile && !focus && !hasInput && !text && !pending && !locationEditing
    ? interruptedEdit(d) : undefined
  // This is a transport status, never a generated assistant sentence. Keep
  // it next to the message, without a duplicate error in the composer.
  const receiptNote=offline ? t('Čim se veza vrati, proverićemo da li je poruka stigla.') :
    automatic ? t('Proveravamo da li je poruka stigla…') :
    checking && sending && (code==='INTERVIEW_UNKNOWN' || code==='NETWORK') ? error : undefined
  const timedOut=code==='MODEL_TIMEOUT' && reply?.state==='FAILED' && !pending && !session.loadFailed
  // An unchanged restored message lives in the composer. Its status belongs
  // there too, otherwise it appears to describe the last successful reply.
  const restoredTurn=reply?.state==='FAILED' && reply.requestId===session.restoredRequestId &&
    !speech && hasInput && text===reply.text && !reply.chatMediaIds?.length && !pending && !previousProfile
    ? reply : undefined
  const failedLoad = session.loadFailed
  const intent = d?.stage==='ASK' ? d.facts.intent : undefined
  const redirect = intent==='FIND' ? {to:'/zadaci',label:t('Zadaci')} as const :
    !work && intent==='OFFER' ? {to:'/radni-profil',label:t('Otvorite radni profil')} as const :
    work && intent==='REQUEST' ? {to:'/nova',label:t('Objavi zadatak')} as const : undefined
  const hint = d?.stage==='READY' ? t('Unesite izmenu') : work ? t('Opišite čime se bavite') : t('Opišite zadatak')
  const brief=(width-(work || focus ? 110 : 160))/fontScale < (work ? 170 : 132)
  const placeholder=brief ? t('Poruka') : focus ? t('Unesite izmenu') : hint
  const attach=!work && !focus && <AddPhotos photos={photos} chat compact disabled={locked}/>
  const sendButton=hasInput && !speech && <IconButton label={t('Pošaljite')} testID="interview-send" icon={ArrowUpIcon}
    style={s.go} ink={color.paper} plain disabled={locked || !ai.ready || mapChoice.state==='loading'} onPress={() => send()} />
  // On a short keyboard viewport, let the message and photo controls scroll
  // with the conversation. Keep the same native editor and send target mounted.
  const warning=receiptNote || timedOut ? undefined : error ?? (!work && mapChoice.failed && mapChoice.failed!=='read'
    ? t('Izbor nije sačuvan. Pokušajte ponovo.') : undefined)
  const restored=restoredTurn && !receiptNote && (!error || timedOut)
  // A failed receipt may arrive before the first transcript can be read.
  const noTranscript=!reply && !!session.restoredRequestId && !!warning
  // A missing reply has no answer to report. Open an empty technical
  // support form without linking the conversation or any of its contents.
  const reportInterruption=!pending && !failedLoad && !previousProfile && !completed && !locationEditing &&
    progress==='idle' && <LinkButton testID="interview-report-interruption" disabled={locked}
      label={t('Prijavite problem podršci')} onPress={()=>{
        Keyboard.dismiss()
        router.push('/podrska?topic=TECHNICAL')
      }}/>
  const compose=!failedLoad && !previousProfile && !completed && !(checking && sending)
  const details=compose && !speech && (!!focus || (!work && (!!session.heldPhotos || !!session.chatMediaIds?.length || !!photos.chatError)))
  const notes=(warning || restored || details || (compose && inlineSearch)) ? <>
    <Notice text={warning}/>
    {restored && <T muted tone="detail" accessibilityLiveRegion="polite" testID="interview-restored">
      {t('Odgovor nije stigao. Možete ponovo poslati poruku.')}
    </T>}
    {(restoredTurn || noTranscript) && reportInterruption}
    {details && focus && <View style={s.focus}>
      <T tone="detail" ink={color.green} style={{flex:1}}>{fieldName(focus.field,t)}</T>
      <IconButton icon={XIcon} label={t('Odustanite')} onPress={() => {correct(undefined);write('')}} plain />
    </View>}
    {details && !work && <ChatPhotosComposer photos={photos} disabled={locked} addMore={!writing}/>}
    {compose && inlineSearch && searchOption && <>
      <Check label={searchOption.label} testID="interview-map-option" checked={checked} disabled={locked}
        onChange={enabled=>checkSearch(enabled?turn:undefined)}/>
      {checked && <T tone="detail" muted testID="interview-map-disclosure">
        {searchOption.detail} {t('Izbor možete promeniti u podešavanjima privatnosti.')}
      </T>}
    </>}
  </> : null
  const scrollNotes=short && !!notes
  // An offered, unconfirmed location must not trap the user in this chat.
  // A deliberate edit of a saved pin still finishes or closes first.
  const lockNew=locked || panning || (locationEditing && !!d?.points.length)
  const newChat={
    testID:'interview-new-chat',label:t('Novi razgovor'),
    disabled:lockNew || !session.newConversation,
    onPress:async ()=>{
      if (lockNew || !session.newConversation) return
      Keyboard.dismiss()
      if (!await session.newConversation()) return
      photos.reportChatError(undefined)
      cancelFocus()
      showKeyboard(false)
      follow.current=true
      manualScroll.current=false
    }
  }
  return <Screen keyboard testID="interview" scroll={false} onBodyLayout={measure}
    header={<Header title="" back={back} end={<View style={s.actions}>
      <IconButton icon={ClockCounterClockwiseIcon} plain label={t('AI razgovori')} disabled={locked}
        testID="interview-history" onPress={() => {Keyboard.dismiss();router.push('/nacrti')}} />
      {(width-134)/fontScale < 164 ? <IconButton {...newChat} icon={PlusIcon} ink={color.green} plain/> :
        <LinkButton {...newChat}/>}
    </View>} />}
    footer={<>
      {!scrollNotes && notes}
      {checking && <Button variant="secondary" testID="interview-retry"
        label={session.unreceived ? sending ? t('Pošaljite ponovo') : t('Pokušajte ponovo') : t('Proverite ishod')}
        disabled={(sending && session.unreceived && !ai.ready) || (retryMap && (mapChoice.state==='loading' || !!mapChoice.saving))}
        onPress={() => retry()} />}
      {checking && session.checkAgain && <LinkButton label={t('Proverite ishod')} onPress={()=>void session.checkAgain?.()}/>}
      {checking && sending && !previousProfile && session.startNew && <AnotherConversation key={pending.packet.requestId}
        pending={pending} start={session.startNew}/>}
      {failedLoad ? <Button variant="secondary" label={staleInput ? t('Osvežite prikaz') : t('Pokušajte ponovo')} onPress={() => retry()}/> :
        previousProfile ? <Button testID="open-current-profile" label={t('Otvorite radni profil')}
          disabled={progress!=='idle'} onPress={() => router.dismissTo('/radni-profil')} /> :
        completed && d.resultId ? <Button label={work ? t('Pogledajte profil') : t('Pogledajte zadatak')}
          onPress={() => router.push(work ? '/radni-profil' : '/zadatak/'+d.resultId)} /> :
        compose && <>
          {session.heldPhotos ? null : writing ? <View style={s.composer}>
            {attach}
            <TextInput ref={input} style={[s.input,short && {maxHeight:inputHeight,paddingVertical:5}]} testID="interview-input" value={text} onChangeText={changeText}
              onLayout={editorLayout} onBlur={stopTyping} maxLength={8192} multiline textAlignVertical="center"
              editable={!locked && mapChoice.state!=='loading'} accessibilityLabel={hint}
              selectionColor={color.green} placeholderTextColor={color.secondary}
              onFocus={() => {cancelFocus();showKeyboard(true);follow.current=true;if (!initial || scrollNotes) toBottom()}} placeholder={placeholder} />
            {sendButton || (!focus && <IconButton icon={MicrophoneIcon} label={t('Diktirajte tekst')} plain
              testID="interview-voice-mode" style={s.go} ink={color.paper} disabled={locked} onPress={()=>{
                if (write('',undefined,session)===false) return
                cancelFocus()
                Keyboard.dismiss();stopTyping();showKeyboard(false)
              }}/>)}
          </View> : <Dictation key="voice" work={work} conversationKey={d?.id ?? draftId ?? 'new'}
            leading={sendButton || attach} onKeyboard={openKeyboard} onLevel={meter}
            disabled={!ai.ready || photos.busy || saving || session.busy || mapChoice.state==='loading' || !!mapChoice.saving}
            voiceAllowed={()=>ai.isAllowed('voice')} requestVoice={authorized=>ai.request('voice',()=>authorized?.())}
            onBusy={active=>{
              if (active) Keyboard.dismiss()
              else meter(undefined)
              listening(active)
            }}
            turnKey={turn} canSend={directVoice} onText={transcribed} />}
        </>}
    </>}>
    <ScrollView ref={list} scrollEnabled={!panning} style={{flex:1}} contentContainerStyle={[s.conversation,initial && compact && s.intro]}
      keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
      onLayout={() => {if (tailMap || ((!initial || scrollNotes) && !locationEditing && !speech)) toBottom()}}
      onContentSizeChange={step==='ready' || tailMap || scrollNotes ? ()=>{if (follow.current) toBottom(arriving || fresh || locationEditing)} : undefined}
      onScrollBeginDrag={()=>{
        awaitingHistory.current=false
        movingFromEnd.current=undefined
        manualScroll.current=true
        follow.current=false
        cancelScroll()
      }}
      onScrollEndDrag={trackEnd}
      onMomentumScrollBegin={e=>{
        if (!manualScroll.current || !follow.current) return
        // The finger can lift near the end before the fling reaches history.
        movingFromEnd.current={y:e.nativeEvent.contentOffset.y,height:e.nativeEvent.contentSize.height}
        follow.current=false
        cancelScroll()
      }}
      onMomentumScrollEnd={e=>{
        const start=movingFromEnd.current
        movingFromEnd.current=undefined
        trackEnd(e)
        // If only the answer grew and the reader never moved toward older rows,
        // keep following after the native scroll has stopped.
        if (manualScroll.current && start && Math.abs(e.nativeEvent.contentOffset.y-start.y)<=1 &&
            e.nativeEvent.contentSize.height>start.height) {
          follow.current=true
          toBottom()
        }
        manualScroll.current=false
      }}>
      {staleInput && <T selectable testID="stale-map-input">{text}</T>}
      {initial && !failedLoad ? <Reveal style={[s.greeting,compact && s.compactGreeting]}>
        {speech && level ? <Assistant work={work} height={faceSize} level={level}/> :
          composed ? <AssistantFace work={work} size={faceSize} pose={looking?'attention':'normal'}/> :
          <Assistant work={work} height={heroSize} paused={speech || !!menu || photos.busy}/>}
        {!composed && <T tone={narrow?'section':'title'} accessibilityRole="header" style={s.center}>
          {work?t('Čime se bavite?'):t('Šta vam treba?')}
        </T>}
        {!composed && <T muted tone="detail" style={s.center}>{work ?
          t('Napišite koje usluge nudite i gde možete da radite.') :
          t('Recite šta vam treba, gde i kada. Detalje možete dodati kasnije.')}</T>}
        {!composed && <Touch testID="about-ai" accessibilityHint={t('USKOČI · AI pomoćnik')} style={[s.transparent,compact && {padding:2}]} onPress={() => open('info')}>
          <T tone="small" style={s.center} ink={color.green}>{t('Kako radi AI pomoćnik?')}</T>
        </Touch>}
      </Reveal> : null}
      {!failedLoad && <>
        {work && d?.role==='WORKER' && !d.turns.length && (d.baseProfileVersion ?? 0)>0 &&
          proposal==='ready' && !pending && progress==='idle' && !saving && !session.removed &&
          editing && !!d.facts.bio && <View style={{gap:6}}>
            <T tone="label" muted>{t('O meni')}</T>
            <T selectable>{d.facts.bio}</T>
          </View>}
        {d && messages?.map(turn => {
          const streamed=previewed.current===turn.requestId
          const question=mapQuestionAt(d,turn,afterMap)
          const current=afterMap?.turnId===turn.requestId && !afterMap.answered
          if (turn===restoredTurn || (turn.state==='FAILED' && pending?.kind==='interview' &&
              pending.restoredRequestId===turn.requestId)) return null
          return <View key={turn.requestId} style={{gap:16}}>
            <UserTurn text={turn.text} chatMediaIds={turn.chatMediaIds ?? (
              pending?.kind==='interview' && turn.requestId===pending.packet.requestId &&
              (turn.state==='SENT' || turn.state==='STARTED') ? pending.packet.chatMediaIds : undefined)}/>
            {turn.state === 'DONE' && turn.reply ? <Animated.View style={s.answer} entering={!reduced && fresh && turn === reply && !streamed ? answerEntry : undefined}>
              <AnswerFace work={work} typing={reply===turn && looking && !question}
                fresh={!streamed && reply===turn && session.sentId===turn.requestId && !error}/>
              <T selectable style={{ flex:1,lineHeight:24 }} accessibilityLiveRegion={turn===reply?'polite':'none'}>{turn.reply}</T>
              <IconButton icon={DotsThreeIcon} size={21} plain ink={color.secondary}
                testID={'answer-options-'+turn.requestId} label={t('Prijavite odgovor pomoćnika')}
                style={s.replyMenu} disabled={speech} onPress={() => reportAnswer(turn.requestId)}/>
            </Animated.View> : turn.state==='FAILED' && <View style={s.noReply}>
              <T tone="detail" muted style={s.explanation}>
                {(!work && !turn.text && !turn.chatMediaIds?.length ? t('Fotografija')+' · ' : '') +
                  (turn===reply && timedOut && error ? error : t('Bez odgovora'))}
              </T>
              {interrupted?.requestId === turn.requestId && <LinkButton testID="recover-edit"
                disabled={locked} label={interrupted.focus ? t('Nastavite izmenu') : t('Vratite tekst')}
                onPress={() => {
                  if (!write(interrupted.text,interrupted.requestId)) return
                  session.dismiss()
                  openKeyboard()
                }}/>}
              {turn===reply && reportInterruption}
            </View>}
            {d && !previousProfile && placeTurn === turn.requestId && !redirect && <InlinePoint draft={d} disabled={locked || !!session.heldPhotos || mapChoice.state==='loading'}
              suggestMap={!!route && shownRoute.current!==route} assist={mapChoice.enabled} onPan={pan}
              active={!view && !menu && !reportLink && !ai.dialog && !speech && (!hasInput || locationEditing) && !saving && !session.busy}
              onEditing={showLocation} onDiscardEdit={session.dismiss} onSave={savePoints}/>}
            {!question && (session.askingMap===turn.requestId ||
              (!pending && !locationEditing && !hasInput && session.online && session.mapRead?.turnId===turn.requestId)) &&
              <PendingAnswer work={false} fresh={false}/>}
            {!question && !pending && !locationEditing && !session.askingMap && turn===reply &&
              (!session.mapRead || !session.online) && d.facts.mapNext?.turnId===turn.requestId &&
              <>
                {session.mapNoReply===turn.requestId && <T tone="detail" muted testID="map-no-reply" accessibilityLiveRegion="polite">
                  {t('Izbor na mapi je sačuvan. Odgovor nije stigao. Nastavite porukom.')}
                </T>}
                {/* A reopened map-only reply can have no failure receipt.
                    Offer help without declaring a timeout or starting a follow-up. */}
                {(session.mapNoReply===turn.requestId || (turn.mapAck && !turn.reply && d.stage==='ASK' &&
                  d.points.length>0 && !session.mapRead && ai.ready)) && reportInterruption}
              </>}
            {!!question && <View style={s.answer} testID={current?'after-map':'after-map-'+turn.requestId}>
              <AssistantFace work={work} size={34} pose={reply===turn && looking?'attention':'normal'}/>
              <T selectable style={{flex:1,lineHeight:24}} accessibilityLiveRegion={current?'polite':'none'}>{question}</T>
              <IconButton icon={DotsThreeIcon} size={21} plain ink={color.secondary}
                testID={(turn.reply?'after-map-options-':'answer-options-')+turn.requestId} label={t('Prijavite odgovor pomoćnika')}
                style={s.replyMenu} disabled={speech} onPress={() => reportAnswer(turn.requestId,!!turn.reply)}/>
            </View>}
            {!previousProfile && !!redirect && reply===turn && !hasInput && !speech && !saving && !sending &&
              <Button testID="interview-redirect" variant="soft" label={redirect.label} disabled={locked}
                onPress={()=>router.push(redirect.to)}/>}
          </View>
        })}
        {pending?.kind==='interview' && reply?.requestId!==pending.packet.requestId &&
          <UserTurn text={pending.packet.text} chatMediaIds={pending.packet.chatMediaIds}/>}
        {receiptNote && <T muted tone="detail" accessibilityLiveRegion="polite" testID="interview-receipt">{receiptNote}</T>}
        {sending && !checking && !receiptNote && !(reply?.requestId===pending.packet.requestId && reply.state==='DONE') &&
          <PendingAnswer key={pending.packet.requestId} work={work} preview={preview} onGrow={toBottom} fresh={pending.packet.requestId===session.sentId && !session.issue}/>}
        {previousProfile && !!text.trim() && <View style={s.user}>
          <T tone="small" muted>{t('Nacrt')}</T>
          <T selectable testID="previous-profile-input">{text}</T>
        </View>}
        {d?.stage==='REVIEW' && <LinkButton label={t('Pomoć i podrška')} onPress={() => router.push('/podrska')} />}
        {d && step==='points' && !placeTurn && <ChooseCentres key={d.id+'-'+d.version}
          draft={d} disabled={locked} assist={mapChoice.enabled} save={savePoints}/>}
        {d && step==='ready' && <DraftCard key={d.id} draft={d} enter={arriving} disabled={locked}
          unchanged={session.unchangedDraft} changedFields={session.changedFields}
          open={()=>{Keyboard.dismiss();follow.current=true;review({id:d.id,turnId:d.turns.at(-1)?.requestId})}}/>}
      </>}
      {scrollNotes && <View style={{gap:5}}>{notes}</View>}
    </ScrollView>
    <Sheet title={t('Odgovor pomoćnika')} visible={!!reportLink} onClose={close}>
      <Row icon={FlagIcon} label={t('Prijavite odgovor pomoćnika')} onPress={() => {
        if (!reportLink) return
        close()
        router.push(reportLink)
      }}/>
    </Sheet>
    <Sheet title={t('Kako radi AI pomoćnik?')} visible={!!menu} onClose={close}>
        <T>{work ? t('Pomoćnik može da pogreši. Pre aktivacije profila proverite šta nudite, gde i u kom svojstvu.') :
          t('Pomoćnik sastavlja predlog iz vaših poruka. Može da pogreši. Pregledajte podatke i sami potvrdite objavu.')}</T>
        <T>{t('Pre objave proverite da u tekstu nema kontakta, tačne adrese ili podataka za ulazak.')}</T>
        <T>{t('Držite mikrofon dok govorite, pa pustite. Možete i da dodirnete dugme jednom za početak i još jednom za kraj. Strelica šalje tekst, a kvačica i tastatura otvaraju ga za izmenu.')}</T>
    </Sheet>
    {ai.dialog}
  </Screen>
}

const s = StyleSheet.create({
  conversation:{ flexGrow:1,gap:20,paddingHorizontal:20,paddingTop:18,paddingBottom:24,
    width:'100%',maxWidth:720,alignSelf:'center' },
  greeting:{ flexGrow:1, justifyContent:'center', alignItems:'center', gap:14,paddingHorizontal:13,paddingBottom:22 },
  intro:{paddingHorizontal:16,paddingTop:6,paddingBottom:6,gap:6},
  compactGreeting:{gap:6,paddingHorizontal:0,paddingBottom:0},
  center:{ textAlign:'center',maxWidth:340 },
  transparent:{ padding:12, minHeight:46, alignItems:'center', justifyContent:'center' },
  userPhotos:{ flexDirection:'row',gap:6,flexWrap:'wrap',justifyContent:'flex-end',alignSelf:'flex-end',maxWidth:'94%' },
  user:{ paddingHorizontal:15,paddingVertical:12,backgroundColor:color.tint,borderRadius:19,borderBottomRightRadius:6,
    alignSelf:'flex-end',maxWidth:'88%' },
  replyMenu:{ marginTop:-9,marginRight:-11 },
  answer:{ flexDirection:'row',gap:10,alignItems:'flex-start' },
  noReply:{ flexDirection:'row',alignItems:'center',justifyContent:'space-between',flexWrap:'wrap',columnGap:10 },
  explanation:{flexShrink:1},
  actions:{ flexDirection:'row',alignItems:'center' },
  composer:{ flexDirection:'row',alignItems:'flex-end',gap:2,borderRadius:26,padding:3,
    borderWidth:1,borderColor:color.line,backgroundColor:color.wash },
  input:{ ...type.body, flex:1,minHeight:46,maxHeight:144,paddingHorizontal:10,paddingVertical:10 },
  go:{ backgroundColor:color.green, borderRadius:24 },
  focus:{ flexDirection:'row',alignItems:'center',paddingLeft:5 },
  celebrate:{ alignItems:'center',gap:18 },
})
