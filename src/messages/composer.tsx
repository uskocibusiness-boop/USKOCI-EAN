import { useRef, useState } from 'react'
import { Keyboard, StyleSheet, TextInput, View } from 'react-native'
import { ArrowUpIcon, XIcon } from 'phosphor-react-native'
import { useQueryClient } from '@tanstack/react-query'
import { useLocale } from '@/i18n'
import { useVisit } from '@/account/shared'
import { useCommand } from '@/data/requests'
import { issue } from '@/jobs/problem'
import { discardMedia, MediaPhoto, PhotoButton, VoicePlayer, VoiceRecorder } from '@/media'
import { IconButton, Notice, T } from '@/ui/controls'
import { color, type } from '@/ui/theme'
import type { Outgoing } from './models'

type Attachment = Exclude<Outgoing,{kind:'TEXT'}>

export function Composer({ id,sent }: { id:string; sent:()=>void }) {
  const { t,language }=useLocale()
  const visit=useVisit()
  const [text,change]=useState('')
  const [file,attach]=useState<Attachment>()
  const [recording,voice]=useState(false)
  const [choosing,upload]=useState(false)
  const guard=useRef(false)
  const {run,pending,error,clear}=useCommand()
  const cache=useQueryClient()
  const canSend=!!text.trim() || !!file
  const disabled=pending || choosing || recording
  const remove=() => {
    if (file && !guard.current) {
      void discardMedia(file.mediaId).catch(() => {})
      attach(undefined)
      clear()
    }
  }
  async function send() {
    if (guard.current || disabled || !canSend) return
    const stillHere=visit()
    const outgoing:Outgoing=file ?? {kind:'TEXT',text:text.trim()}
    guard.current=true
    try {
      const result=await run('messages.send',{id,...outgoing})
      if (!result) return
      void cache.invalidateQueries({ queryKey:['messages.list'],refetchType:'none' })
      if (file) attach(undefined)
      else change('')
      if (stillHere()) {
        sent()
        void cache.invalidateQueries({queryKey:['messages.thread',{id}]})
      }
    } finally { guard.current=false }
  }
  const hint=t('Napišite poruku')
  return <View style={{gap:7}}>
    <Notice text={issue(error,t,language)} />
    <View style={s.composer}>
      {!recording && !file && !text && <PhotoButton kind="MESSAGE_PHOTO" compact disabled={pending}
        onBusyChange={upload} onReady={mediaId => { Keyboard.dismiss();attach({kind:'MESSAGE_PHOTO',mediaId}) }} />}
      {file ? <View style={s.preview}>
        <IconButton label={t('Uklonite prilog')} testID="remove-attachment" disabled={pending} plain size={20} icon={XIcon} onPress={remove}/>
        {file.kind==='MESSAGE_PHOTO' ? <MediaPhoto mediaId={file.mediaId} label={t('Fotografija')}
          style={{ width:72,height:72,borderRadius:12 }} /> : <VoicePlayer mediaId={file.mediaId}/>}
      </View> : !recording && <TextInput style={s.input} value={text} onChangeText={value => {change(value);if (error) clear()}}
        testID="message-input" multiline autoCapitalize="sentences" textAlignVertical="center"
        editable={!disabled} accessibilityLabel={hint} placeholder={hint}
        maxLength={4000} placeholderTextColor={color.secondary} selectionColor={color.green}/>}
      {!canSend ? <VoiceRecorder disabled={choosing||pending} onBusy={active => {
        if (active) Keyboard.dismiss()
        voice(active)
      }} onReady={mediaId => attach({kind:'MESSAGE_VOICE',mediaId})} /> :
        <IconButton testID="message-send" disabled={disabled} label={t('Pošaljite')} icon={ArrowUpIcon} ink={color.paper}
          plain onPress={() => void send()} style={s.send}/>}
    </View>
    {pending && <T tone="small" accessibilityLiveRegion="polite" muted>{t('Slanje…')}</T>}
  </View>
}
const s=StyleSheet.create({
  composer:{ flexDirection:'row',alignItems:'center',gap:6,paddingVertical:2,justifyContent:'center' },
  preview:{ flex:1,flexDirection:'row',gap:7,alignItems:'center',flexWrap:'wrap' },
  input:{ ...type.body,borderWidth:1,borderColor:color.line,paddingHorizontal:14,paddingVertical:10,
    minHeight:46,maxHeight:128,borderRadius:22,flex:1,backgroundColor:color.wash },
  send:{ backgroundColor:color.green,borderRadius:23 },
})
