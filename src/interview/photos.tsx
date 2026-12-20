import { useCallback, useRef, useState } from 'react'
import { Keyboard, ScrollView, StyleSheet, View } from 'react-native'
import { CaretRightIcon, CheckCircleIcon, CircleIcon, LockSimpleIcon, XIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { discardMedia, MediaPhoto, PhotoButton } from '@/media'
import { blocked, chosenPhotos, messagePhotoBudget, pendingPhotos, photoPayload, selectionPlan, type Checks } from '@/media/photo-decisions'
import { PhotoNotice, useRetryTime } from '@/media/photo-notice'
import { usePhotoCheck } from '@/media/use-photo-check'
import { Art } from '@/ui/art'
import { Button, Check, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import type { SessionState } from './session'

const sameIds = (a: string[], b: string[]) => a.length === b.length && a.every((id,i) => b[i] === id)

/** Private message photos never enter drafts.photos, the review or its selection. */
export function useDraftPhotos(session: SessionState) {
  const d = session.draft
  const ids = d?.mediaIds ?? []
  const saved = d?.publicMediaIds ?? []
  const checks = usePhotoCheck(ids,d?.photoStates,false)
  const [pendingChatIds,setPending] = useState<string[]>([])
  const [sizes,setSizes] = useState<Record<string,number>>({})
  const [chatError,reportChatError] = useState<string>()
  const restoreChatPhotos = useCallback((ids:readonly string[]) => {
    reportChatError(undefined)
    setPending(current => pendingPhotos(current,ids))
  },[])
  const finishChatPhotos = useCallback((ids:readonly string[]) => {
    reportChatError(undefined)
    setPending(current => current.filter(id => !ids.includes(id)))
  },[])
  const [upload,uploading] = useState(false)
  const [panel,show] = useState<string>()
  const attached = chosenPhotos(ids,saved,checks.known)
  const needsSelection = !sameIds(saved,attached)
  const busy = session.busy || upload || checks.busy
  const open = (id = 'choose') => {
    if (busy) return
    Keyboard.dismiss()
    checks.reset()
    show(id)
  }
  function save(next: string[], chosen: string[], known: Checks) {
    if (session.busy || d?.role === 'WORKER' || d?.stage === 'PUBLISHED') return
    const body = photoPayload(next,chosen,known)
    if (!sameIds(ids,next) || !sameIds(saved,body.publicMediaIds)) void session.mutate('drafts.photos',body)
  }
  function remove(id: string) {
    if (busy) return
    save(ids.filter(value => value !== id),attached,checks.known)
    show(undefined)
  }
  return {
    ids, attached, needsSelection, checks, busy, panel, uploading, remove,
    pendingChatIds, finishChatPhotos, restoreChatPhotos, chatError, reportChatError,
    remainingBytes: messagePhotoBudget(pendingChatIds,sizes),
    addPending(batch:string[], bytes:Record<string,number>) {
      // Preserve sizes across an uncertain send, then forget the previous turn.
      const nextSizes = { ...bytes }
      for (const id of pendingChatIds) if (sizes[id]) nextSizes[id] = sizes[id]
      setSizes(nextSizes)
      restoreChatPhotos(batch)
    },
    removePending(id:string) {
      if (busy || !pendingChatIds.includes(id)) return
      finishChatPhotos([id])
      void discardMedia(id).catch(() => {})
    },
    add: (batch: string[]) => save([...ids,...batch],attached,checks.known),
    choose: () => open(), preview: (id:string) => open(id), close: () => show(undefined),
    apply: (selection: string[], known: Checks) => save(ids,selection,known),
  }
}

export type DraftPhotos = ReturnType<typeof useDraftPhotos>
type Props = { photos: DraftPhotos; disabled?: boolean }

export function AddPhotos({ photos, disabled, compact, chat }: Props & { compact?: boolean; chat?:boolean }) {
  const count = chat ? photos.pendingChatIds.length : photos.ids.length
  if (count >= 6) return null
  return <PhotoButton kind="TASK_PHOTO" compact={compact} limit={6-count}
    maxBytes={chat ? photos.remainingBytes : undefined}
    onPhotoError={chat ? photos.reportChatError : undefined}
    onReady={chat ? photos.addPending : photos.add} onBusyChange={photos.uploading} disabled={disabled || photos.busy} />
}

export function ChatPhotosComposer({ photos, disabled }: Props) {
  const t = useT()
  if (!photos.pendingChatIds.length) return photos.chatError ? <Notice text={photos.chatError}/> : null
  return <View style={s.note}>
    <Notice text={photos.chatError}/>
    <ScrollView horizontal keyboardShouldPersistTaps="handled" showsHorizontalScrollIndicator={false}
      style={s.pending} contentContainerStyle={s.strip}>
      {photos.pendingChatIds.map((id,index) => {
        const label = t('Fotografija {n}',{n:index+1})
        return <View key={id} style={s.pendingThumb}>
          <MediaPhoto mediaId={id} label={label} style={s.pendingThumb} />
          <Touch quiet accessibilityLabel={t('Uklonite fotografiju')+', '+label}
            disabled={disabled || photos.busy} style={s.remove} testID={'chat-remove-pending-'+index}
            onPress={() => photos.removePending(id)}>
            <View style={s.cross}><XIcon size={15} weight="bold" color={color.ink}/></View>
          </Touch>
        </View>
      })}
    </ScrollView>
    <T muted tone="small">{t('Fotografije šaljete Geminiju. Ne ulaze u objavu.')}</T>
  </View>
}

export function PrivateChatPhoto({ id, index = 0 }: {id:string; index?:number}) {
  const t = useT()
  const [open,show] = useState(false)
  const label = t('Fotografija {n}',{n:index+1})
  return <>
    <Touch quiet onPress={() => show(true)} accessibilityLabel={label} testID={'chat-photo-'+index}
      style={s.asset}>
      <MediaPhoto mediaId={id} label={label} style={s.photo} />
    </Touch>
    {open && <Sheet visible unmountOnClose title={label} testID="chat-photo-preview" onClose={() => show(false)}>
      <MediaPhoto mediaId={id} label={label} fit="contain" style={s.large}/>
    </Sheet>}
  </>
}

function Status({ attached }: { attached:boolean }) {
  const t = useT()
  return <View style={s.status}>
    {attached ? <CheckCircleIcon weight="fill" size={17} color={color.green}/> :
      <LockSimpleIcon size={15} color={color.secondary}/>}
    <T tone="small" style={s.shrink} ink={attached ? color.green : color.secondary}>
      {attached ? t('Uz objavu') : t('Samo u nacrtu')}
    </T>
  </View>
}

function PhotoChoice({ photos, disabled }: Props) {
  const t = useT()
  const { ids, attached } = photos
  if (!ids.length) return null
  const label = attached.length ? t('Izmenite izbor') : t('Izaberite fotografije')
  return <View style={s.summary}>
    <Touch quiet style={s.choice} onPress={photos.choose} disabled={disabled || photos.busy} testID="choose-photos"
      accessibilityLabel={label+', '+t('Uz zadatak će biti priloženo {n} od {total}.',{n:attached.length,total:ids.length})}>
      <Art name="camera" size={34}/>
      <View style={s.grow}>
        <T tone="action" ink={color.green}>{label}</T>
        <T muted tone="small" accessibilityLiveRegion="polite">
          {t('Uz zadatak će biti priloženo {n} od {total}.',{n:attached.length,total:ids.length})}
        </T>
      </View>
      <CaretRightIcon size={17} color={color.green} />
    </Touch>
  </View>
}

export function ReviewPhotos({ photos, disabled }: Props) {
  const t = useT()
  if (!photos.ids.length) return <AddPhotos photos={photos} disabled={disabled} />
  return <>
    <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={s.strip}>
      {photos.ids.map((id,index) => {
        const attached = photos.attached.includes(id)
        const label = t('Fotografija {n}',{ n:index+1 })
        return <Touch key={id} onPress={() => photos.preview(id)} disabled={disabled}
          accessibilityLabel={label+', '+(attached?t('Uz objavu'):t('Samo u nacrtu'))}
          testID={'review-photo-'+index}>
          <MediaPhoto mediaId={id} label={label} style={s.thumb} />
          <View style={s.badge}>
            {attached ? <CheckCircleIcon size={20} color={color.green} weight="fill"/> :
              <LockSimpleIcon size={16} color={color.secondary}/>}
          </View>
        </Touch>
      })}
      <AddPhotos photos={photos} compact disabled={disabled} />
    </ScrollView>
    {photos.ids.map((id,index) => {
      const value = photos.checks.known[id]
      if (!value || ['ALLOW','UNREVIEWED'].includes(value.result.state)) return null
      return <View key={id} style={s.note}>
        <T tone="label">{t('Fotografija {n}', { n:index+1 })}</T>
        <PhotoNotice value={value} />
      </View>
    })}
    <PhotoChoice photos={photos} disabled={disabled}/>
  </>
}

function Choose({ photos }: Props) {
  const t = useT()
  const { ids, attached, checks, busy } = photos
  const [marked,mark] = useState(attached)
  const [expanded,expand] = useState<string>()
  const [consent,agree] = useState(false)
  const submitted = useRef(false)
  const available = ids.filter(id => !blocked(checks.known[id]?.result))
  const chosen = available.filter(id => marked.includes(id))
  const plan = selectionPlan(chosen,checks.known,Date.now())
  const delay = useRetryTime(plan.retryAt)
  const needsConsent = plan.action === 'review'
  const statusOnly = plan.action === 'status'
  const unchanged = plan.action === 'save' && !photos.needsSelection && sameIds(chosen,attached)
  const disabled = busy || unchanged || plan.action === 'wait' || (needsConsent && !consent)
  const label = statusOnly ? t('Proverite ishod') : needsConsent || plan.action === 'wait' ?
    t('Proverite i dodajte') : t('Sačuvajte izbor')
  function select(next: string[]) {
    if (busy) return
    agree(false)
    checks.reset()
    mark(next)
  }
  async function confirm() {
    if (disabled || submitted.current) return
    submitted.current = true
    try {
      // Only the visible, confirmed batch can leave for moderation.
      // A separate status tap must never submit bytes or change the selection.
      if (statusOnly) {
        await checks.check(plan.status,false)
        return
      }
      const known = needsConsent ? await checks.check([...plan.review,...plan.status],consent) : checks.known
      agree(false)
      if (!known) return
      const allowed = chosenPhotos(ids,chosen,known)
      if (!photos.needsSelection && sameIds(allowed,attached) && allowed.length < chosen.length) return
      photos.apply(allowed,known)
      photos.close()
    } finally { submitted.current = false }
  }
  return <Sheet visible unmountOnClose={!busy} title={t('Fotografije za objavu')} testID="photo-selection"
    onClose={() => { if (!busy) photos.close() }}
    footer={<Button testID="photos-confirm" label={label} onPress={() => void confirm()}
      disabled={disabled} loading={checks.busy} />}>
    {available.length > 1 && chosen.length < available.length && <LinkButton label={t('Izaberite sve')}
      onPress={() => select(available)} disabled={busy} style={s.start} testID="photos-all" />}
    {ids.map((id,index) => {
      const value = checks.known[id]
      const denied = blocked(value?.result)
      const selected = chosen.includes(id)
      const name = t('Fotografija {n}',{ n:index+1 })
      return <View key={id} style={s.note}>
        <View style={s.choiceRow}>
          <Touch quiet style={s.thumb} testID={'photo-preview-'+index}
            accessibilityLabel={name} accessibilityState={{expanded:expanded===id}} disabled={busy}
            onPress={() => expand(expanded===id ? undefined : id)}>
            <MediaPhoto mediaId={id} label={name} style={s.thumb} />
          </Touch>
          <View style={s.grow}>
            {denied ? <T tone="label">{name}</T> :
              <Touch accessibilityRole="checkbox" accessibilityState={{checked:selected}} accessibilityLabel={name}
                quiet onPress={() => select(selected ? chosen.filter(other => other !== id) : [...chosen,id])}
                disabled={busy} testID={'photo-toggle-'+index} style={s.check}>
                <T tone="action" style={s.shrink}>{name}</T>
                {selected ? <CheckCircleIcon weight="fill" color={color.green} size={27}/> :
                  <CircleIcon color={color.secondary} size={27}/>}
              </Touch>}
            <PhotoNotice value={value} brief={!denied}/>
          </View>
        </View>
        {expanded === id && <Touch quiet onPress={() => expand(undefined)} accessibilityLabel={name}>
          <MediaPhoto mediaId={id} label={name} fit="contain" style={s.large}/>
        </Touch>}
      </View>
    })}
    {needsConsent && !checks.busy && <>
      <T tone="detail" muted>{t('Izabrane slike šaljemo servisu Google Gemini da proveri da li su prikladne za objavu.')}</T>
      <Check checked={consent} onChange={agree} label={t('Dozvoljavam proveru')} testID="photos-consent"/>
    </>}
    {delay > 0 && <T tone="detail" muted>{t('Pokušajte ponovo za {n} s.',{n:delay})}</T>}
    {checks.failure && <Notice text={t('Provera fotografije nije završena. Pokušajte ponovo.')} kind="warning"/>}
    <LinkButton label={t('Nastavite bez fotografija')} onPress={() => {
      photos.apply([],checks.known)
      photos.close()
    }} disabled={busy} testID="photos-none" />
  </Sheet>
}

export function PhotoDialog({ photos, readOnly }: Props & {readOnly?:boolean}) {
  const t = useT()
  const id = photos.panel
  if (!id) return null
  if (id === 'choose') return readOnly ? null : <Choose photos={photos}/>
  const index = photos.ids.indexOf(id)
  if (index < 0) return null
  const label = t('Fotografija {n}',{ n:index + 1 })
  return <Sheet visible unmountOnClose title={label} testID="draft-photo-preview" onClose={photos.close}>
    <MediaPhoto mediaId={id} label={label} fit="contain" style={s.large} />
    <Status attached={photos.attached.includes(id)}/>
    <PhotoNotice value={photos.checks.known[id]} />
    {!readOnly && <>
      <Button variant="soft" label={t('Izaberite fotografije')} onPress={photos.choose} disabled={photos.busy}/>
      <LinkButton danger label={t('Uklonite fotografiju')} onPress={() => photos.remove(id)}
        disabled={photos.busy} testID="draft-photo-remove"/>
    </>}
  </Sheet>
}

const s = StyleSheet.create({
  start:{ alignSelf:'flex-start' },
  note:{ gap:5 },
  grow:{ flex:1, gap:3 },
  shrink:{ flexShrink:1 },
  summary:{ gap:7 },
  strip:{ gap:10, alignItems:'center',paddingVertical:3 },
  choice:{ flexDirection:'row', alignItems:'center',gap:12,borderRadius:18,
    paddingVertical:13,paddingHorizontal:14,backgroundColor:color.wash },
  choiceRow:{ flexDirection:'row', gap:13,alignItems:'center',minHeight:82 },
  check:{ flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:8,minHeight:48 },
  thumb:{ width:78,height:78,borderRadius:14,backgroundColor:color.wash },
  large:{ width:'100%',aspectRatio:1,borderRadius:17,backgroundColor:color.wash },
  badge:{ position:'absolute',bottom:4,right:4,borderRadius:18,alignItems:'center',
    justifyContent:'center',width:24,height:24,backgroundColor:color.paper },
  pending:{ flexGrow:0,maxHeight:70 },
  pendingThumb:{ width:64,height:64,borderRadius:12,backgroundColor:color.wash },
  remove:{ position:'absolute',top:0,right:0,width:44,height:44,padding:3,alignItems:'flex-end' },
  cross:{ backgroundColor:color.paper,width:23,height:23,borderRadius:12,alignItems:'center',justifyContent:'center' },
  asset:{ alignSelf:'flex-end',maxWidth:'100%' },
  status:{ flexDirection:'row',gap:5,alignItems:'center',flexShrink:1 },
  photo:{ width:188,maxWidth:'100%',height:153,borderRadius:18,backgroundColor:color.wash },
})
