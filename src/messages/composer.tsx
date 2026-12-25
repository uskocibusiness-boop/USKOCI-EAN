import { useEffect, useLayoutEffect, useRef, useState, type ComponentRef, type RefObject } from 'react'
import { ActivityIndicator, AppState, Keyboard, Platform, StyleSheet, TextInput, View } from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { PaperPlaneTiltIcon, XIcon } from '@/ui/icons'
import { useQueryClient } from '@tanstack/react-query'
import { useLocale } from '@/i18n'
import { useVisit } from '@/account/shared'
import { useAccount } from '@/auth/account'
import { Failure } from '@/data/rpc'
import { useCommand } from '@/data/requests'
import { issue } from '@/jobs/problem'
import { discardMedia, MediaPhoto, PhotoButton, VoicePlayer, VoiceRecorder } from '@/media'
import { IconButton, Notice } from '@/ui/controls'
import { color, type } from '@/ui/theme'
import type { Outgoing } from './models'
import { Quote } from './quote'
import { replyPayload, type Reply } from './reply'

type Attachment = Exclude<Outgoing,{kind:'TEXT'}>

type ComposerProps = {
  id:string; sent:(position:number)=>void; input:RefObject<ComponentRef<typeof TextInput>|null>; ready:(value:boolean)=>void
  reply?:Reply; partner:string|null; clearReply:()=>void; short?:boolean; low?:boolean; wide?:boolean
}

function useDraft() {
  const [text,change]=useState('')
  const edits=useRef(0)
  const [file,attach]=useState<Attachment>()
  const [duration,setDuration]=useState<number>()
  const command=useCommand()
  return {text,change,edits,file,attach,command,duration,setDuration}
}

// Keep only the draft and its original request ID through a failed refresh.
// Unmount the controls so capture, playback and any delayed send stop.
export function Composer({paused,...props}:ComposerProps & {paused:boolean}) {
  const draft=useDraft()
  return paused ? null : <ActiveComposer {...props} draft={draft}/>
}

function ActiveComposer({ id,sent,input,ready,reply,partner,clearReply,draft,short,low,wide }:ComposerProps & {
  draft:ReturnType<typeof useDraft>
}) {
  const { t,language }=useLocale()
  const {bottom}=useSafeAreaInsets()
  const {account}=useAccount()
  const visit=useVisit()
  const {text,change,file,attach,command}=draft
  const [recording,voice]=useState(false)
  const [choosing,upload]=useState(false)
  const guard=useRef(false)
  const revision=useRef(0)
  const {run,pending,error,clear}=command
  const cache=useQueryClient()
  const canSend=!!text.trim() || !!file
  const reviewVoice=file?.kind==='MESSAGE_VOICE'
  const disabled=pending || choosing || recording
  const uncertain=error instanceof Failure && error.uncertain
  const rejected=error instanceof Failure && error.code==='REPLY_UNAVAILABLE'
  const blocked=!!reply && (!reply.available || rejected)
  const quote=reply?.available?reply.id:undefined
  useLayoutEffect(()=>()=>{revision.current++},[id,account.userId,quote,blocked])
  useEffect(() => ready(!disabled && !blocked && !uncertain),[blocked,disabled,ready,uncertain])
  const cancelReply=()=>{
    if (guard.current) return
    clearReply()
    clear()
  }
  const remove=() => {
    if (file && !guard.current) {
      void discardMedia(file.mediaId).catch(() => {})
      attach(undefined)
      if (!rejected) clear()
    }
  }
  async function send() {
    if (guard.current || disabled || blocked || !canSend) return
    const stillHere=visit()
    const outgoing:Outgoing=file ?? {kind:'TEXT',text:text.trim()}
    const payload=replyPayload(id,outgoing,reply)
    if (!payload) return
    guard.current=true
    const start=revision.current
    const submitted=draft.edits.current
    const revoke=()=>{revision.current++}
    const state=AppState.addEventListener('change',next=>{if (next!=='active') revoke()})
    const blur=Platform.OS==='android'?AppState.addEventListener('blur',revoke):null
    try {
      const result=await run<{id:string;position:number}>('messages.send',payload,[],{
        userId:account.userId,threadId:id,
        active:()=>stillHere() && revision.current===start && AppState.currentState==='active',
      })
      if (!result) {
        if (short && stillHere() && revision.current===start && AppState.currentState==='active') Keyboard.dismiss()
        return
      }
      if (reply) clearReply()
      void cache.invalidateQueries({ queryKey:['messages.list'],refetchType:'none' })
      if (file) attach(value=>value===file ? undefined : value)
      // The user can retype identical text before a late acknowledgement.
      else if (submitted===draft.edits.current) change(value=>value===text ? '' : value)
      if (stillHere()) sent(result.position)
      else void cache.invalidateQueries({queryKey:['messages.thread',{id}],refetchType:'none'})
    } finally {
      state.remove()
      blur?.remove()
      guard.current=false
    }
  }
  const hint=t('Napišite poruku')
  const compact=short||low
  const beside=wide && !!reply && !error && !file && !recording && !choosing
  // Only the open keyboard covers the navigation inset.
  return <View style={[compact ? {gap:3,marginTop:-4,marginBottom:short?-bottom:0} : {gap:7},beside&&s.pair]}>
    {!rejected && <Notice text={uncertain ? t('Slanje nije potvrđeno. Pokušajte ponovo sa istom porukom.') : issue(error,t,language)} />}
    {reply && <View style={[s.response,beside&&s.half]}>
      <View style={s.grow}><Quote testID="reply-preview" partner={partner} short={compact}
        reply={blocked?{available:false}:reply}/></View>
      <IconButton label={t('Uklonite citat')} testID="cancel-reply" plain icon={XIcon} size={20}
        disabled={pending} onPress={cancelReply}/>
    </View>}
    <View style={[s.composer,reviewVoice && s.review,beside&&s.half]}>
      {!recording && !file && !text.trim() && <PhotoButton kind="MESSAGE_PHOTO" compact disabled={pending}
        onBusyChange={upload} onReady={mediaId => { Keyboard.dismiss();attach({kind:'MESSAGE_PHOTO',mediaId}) }} />}
      {file ? <View style={reviewVoice?s.voicePreview:s.preview}>
        <IconButton label={t('Uklonite prilog')} testID="remove-attachment" disabled={pending} plain size={20} icon={XIcon} onPress={remove}/>
        {file.kind==='MESSAGE_PHOTO' ? <MediaPhoto mediaId={file.mediaId} label={t('Fotografija')}
          style={{ width:72,height:72,borderRadius:12 }} /> : <VoicePlayer mediaId={file.mediaId} durationMs={draft.duration}/>}
      </View> : !recording && <TextInput ref={input} style={[s.input,compact && {maxHeight:58,paddingVertical:5}]} value={text} onChangeText={value => {revision.current++;draft.edits.current++;change(value);if (error && !rejected) clear()}}
        testID="message-input" multiline autoCapitalize="sentences" textAlignVertical="center"
        editable={!choosing && !recording} accessibilityLabel={hint} placeholder={short||beside?t('Poruka'):hint}
        maxLength={4000} placeholderTextColor={color.secondary} selectionColor={color.green}/>}
      {pending ? <View style={s.spinner} accessible accessibilityLabel={t('Slanje…')}
        accessibilityRole="progressbar" accessibilityState={{busy:true}}>
        <ActivityIndicator color={color.green}/>
      </View> : !canSend ? <VoiceRecorder disabled={choosing||pending} onBusy={active => {
        if (active) Keyboard.dismiss()
        voice(active)
      }} onReady={(mediaId,duration) => {
        if (!mediaId || !Number.isFinite(duration) || duration<=0) return
        draft.setDuration(duration)
        attach({kind:'MESSAGE_VOICE',mediaId})
      }} /> : <IconButton testID="message-send" disabled={disabled||blocked}
          label={uncertain?t('Pošaljite ponovo'):reviewVoice?t('Pošaljite glasovnu poruku'):t('Pošaljite')}
          icon={PaperPlaneTiltIcon} ink={color.paper}
          plain onPress={() => void send()} style={s.send}/>}
    </View>
  </View>
}
const s=StyleSheet.create({
  pair:{flexDirection:'row',alignItems:'center',gap:8},
  half:{flex:1,marginHorizontal:0},
  response:{flexDirection:'row',alignItems:'center',gap:6,marginHorizontal:-6},
  grow:{flex:1},
  composer:{ flexDirection:'row',alignItems:'flex-end',gap:7,justifyContent:'center',marginHorizontal:-7 },
  review:{alignItems:'center',gap:8},
  voicePreview:{flex:1,flexDirection:'row',gap:2,alignItems:'center',borderRadius:28,backgroundColor:color.tint,
    paddingVertical:5,paddingRight:13},
  spinner:{width:46,height:46,alignItems:'center',justifyContent:'center',alignSelf:'center'},
  preview:{ flex:1,flexDirection:'row',gap:7,alignItems:'center',flexWrap:'wrap' },
  input:{ ...type.body,borderWidth:1,borderColor:color.line,paddingHorizontal:14,paddingVertical:10,
    minHeight:46,maxHeight:128,borderRadius:22,flex:1,backgroundColor:color.wash },
  send:{ backgroundColor:color.green,borderRadius:23 },
})
