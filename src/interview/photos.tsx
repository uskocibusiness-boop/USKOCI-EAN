import { useEffect, useRef, useState, type ComponentRef } from 'react'
import { ActivityIndicator, ScrollView, StyleSheet, View } from 'react-native'
import { CheckCircleIcon, XIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { discardMedia, MediaPhoto, PhotoButton } from '@/media'
import { blocked, chosenPhotos, messagePhotoBudget, photoPayload, publicationBatch, selectionPlan, type Checks } from '@/media/photo-decisions'
import { PhotoNotice, useRetryTime } from '@/media/photo-notice'
import { usePhotoCheck } from '@/media/use-photo-check'
import { LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import type { SessionState } from './session'

const sameIds = (a: string[], b: string[]) => a.length === b.length && a.every((id,i) => b[i] === id)

/** Private message photos never enter drafts.photos, the review or its selection. */
export function useDraftPhotos(session: SessionState, reviewing:boolean) {
  const d = session.draft
  const ids = d?.mediaIds ?? []
  const saved = d?.publicMediaIds ?? []
  const checks = usePhotoCheck(ids,d?.photoStates,false,reviewing)
  const pendingChatIds=session.chatMediaIds ?? []
  const [sizes,setSizes] = useState<Record<string,number>>({})
  const [chatError,reportChatError] = useState<string>()
  const [upload,uploading] = useState(false)
  const attached = chosenPhotos(ids,saved,checks.known)
  const [recent,setRecent] = useState<{draftId:string;ids:string[]}>()
  const [jump,highlight] = useState<{id:string}>()
  const active = useRef({id:d?.id,version:d?.version,reviewing})
  useEffect(()=>{
    active.current={id:d?.id,version:d?.version,reviewing}
  },[d?.id,d?.version,reviewing])
  const checking = session.busy || upload || checks.busy
  const batch = publicationBatch(ids,recent,d?.id)
  const busy = checking || (reviewing && !!batch.length)
  const unresolved = ids.filter(id=>!attached.includes(id))
  function save(next:string[],chosen:string[],known:Checks) {
    if (session.busy || d?.role!=='NEED' || d.stage!=='READY') return
    const body=photoPayload(next,chosen,known)
    if (!sameIds(ids,next) || !sameIds(saved,body.publicMediaIds)) void session.mutate('drafts.photos',body)
  }
  function remove(id:string) {
    if (busy || !ids.includes(id)) return
    checks.reset()
    save(ids.filter(value=>value!==id),attached,checks.known)
  }
  async function inspect(targets:string[],consent:boolean) {
    if (!reviewing || checking || !targets.length || !d || d.stage!=='READY' || d.role!=='NEED') return
    // Never send a different set after reopening, changing a draft or a lost response.
    const known = await checks.check(targets,consent)
    const current = active.current
    if (!known || !current.reviewing || current.id!==d.id || current.version!==d.version) return
    const allowed = chosenPhotos(ids,[...attached,...targets],known)
    const incomplete = targets.find(id=>!allowed.includes(id))
    if (incomplete) highlight({id:incomplete})
    save(ids,allowed,known)
  }
  useEffect(()=>{
    // Consume the one-shot picker event only when the private draft owns
    // the entire batch. Restored files alone never authorize a model call.
    if (!recent) return
    if (!reviewing || d?.id!==recent.draftId || d?.stage!=='READY') {
      setRecent(undefined)
      return
    }
    if (checking) return
    setRecent(undefined)
    if (batch.length) void inspect(batch,true)
  },[recent,reviewing,d?.id,d?.stage,checking,batch])
  return {
    ids, attached, unresolved, checks, busy, jump, uploading, remove,
    retry:(id:string)=>{
      if (busy || !unresolved.includes(id) || blocked(checks.known[id]?.result)) return
      const plan=selectionPlan([id],checks.known,Date.now())
      if (plan.action==='save') save(ids,[...attached,id],checks.known)
      else if (plan.action!=='wait') void inspect([id],plan.action==='review')
    },
    pendingChatIds, chatError, reportChatError,
    remainingBytes: messagePhotoBudget(pendingChatIds,sizes),
    addPending(batch:string[], bytes:Record<string,number>) {
      if (!session.addChatPhotos(batch)) return
      reportChatError(undefined)
      // Preserve sizes across an uncertain send, then forget the previous turn.
      const nextSizes = { ...bytes }
      for (const id of pendingChatIds) if (sizes[id]) nextSizes[id] = sizes[id]
      setSizes(nextSizes)
    },
    removePending(id:string) {
      if (busy || !session.removeChatPhoto(id)) return
      reportChatError(undefined)
      void discardMedia(id).catch(() => {})
    },
    add: (batch: string[]) => {
      if (!d || !batch.length || d.role!=='NEED' || d.stage!=='READY') return
      checks.reset()
      highlight({id:batch[0]})
      setRecent({draftId:d.id,ids:batch})
      save([...ids,...batch],attached,checks.known)
    },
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
      <MediaPhoto mediaId={id} label={label} fit="contain" style={s.large} retryDownload/>
    </Sheet>}
  </>
}

/** Page in place, with a remove control outside the image's touch target. */
export function ReviewPhotos({ photos, disabled }: Props) {
  const t=useT()
  const {ids,checks,busy,attached,jump}=photos
  const list=useRef<ComponentRef<typeof ScrollView>>(null)
  const [width,measure]=useState(0)
  const [selected,select]=useState(0)
  const index=Math.max(0,Math.min(selected,ids.length-1))
  const current=ids[index]
  const value=checks.known[current]
  const accepted=attached.includes(current)
  const denied=blocked(value?.result)
  const plan=selectionPlan(current?[current]:[],checks.known,Date.now())
  const delay=useRetryTime(plan.retryAt)
  const lastJump=useRef<typeof jump>(undefined)
  useEffect(()=>{
    if (!width || !ids.length) { select(0);return }
    const next=jump && jump!==lastJump.current ? ids.indexOf(jump.id) : -1
    if (next>=0) lastJump.current=jump
    const page=next>=0?next:Math.min(selected,ids.length-1)
    select(page)
    list.current?.scrollTo({x:width*page,animated:false})
  },[width,ids.length,jump])
  const retry=plan.action==='status' ? t('Proverite ishod') : plan.action==='save' ?
    t('Dodajte uz objavu') : t('Proverite i dodajte')
  return <View style={s.gallery} testID="review-photos"
    onLayout={e=>measure(e.nativeEvent.layout.width)}>
    {ids.length>0 && width>0 && <>
      <ScrollView horizontal pagingEnabled ref={list} directionalLockEnabled style={s.pager}
        onMomentumScrollEnd={e=>select(Math.round(e.nativeEvent.contentOffset.x/width))}
        showsHorizontalScrollIndicator={false} testID="review-photo-strip">
        {ids.map((id,i)=>{
          const name=t('Fotografija {n}',{n:i+1})
          return <View key={id} style={{width}} testID={'review-photo-'+i}>
            <MediaPhoto mediaId={id} fit="contain" label={name} retryDownload style={[s.frame,{height:Math.min(width*.72,300)}]}/>
            <Touch quiet onPress={()=>photos.remove(id)} disabled={disabled || busy}
              testID={'draft-photo-remove-'+i} accessibilityLabel={t('Uklonite fotografiju')+', '+name}
              style={s.delete}>
              <View style={s.close}><XIcon size={18} weight="bold" color={color.ink}/></View>
            </Touch>
          </View>
        })}
      </ScrollView>
      {ids.length>1 && <View style={s.dots} accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
        {ids.map((id,i)=><View key={id} style={[s.dot,index===i && s.active,
          blocked(checks.known[id]?.result) && {backgroundColor:color.amber}]}/>)}
      </View>}
      <View style={s.status} testID="review-photo-status">
        {accepted ? <>
          <CheckCircleIcon weight="fill" size={18} color={color.green}/>
          <T tone="small" ink={color.green} accessibilityLiveRegion="polite">{t('Uz objavu')}</T>
        </> : checks.busy && !denied ? <>
          <ActivityIndicator color={color.green} size="small"/>
          <T tone="small" muted accessibilityLiveRegion="polite">{t('Provera fotografije je u toku.')}</T>
        </> : <View style={s.note}>
          <PhotoNotice value={value} brief={!denied}/>
          {!denied && !busy && <>
            {delay>0 ? <T tone="small" muted>{t('Pokušajte ponovo za {n} s.',{n:delay})}</T> :
              <LinkButton label={retry} onPress={()=>photos.retry(current)}
                testID="review-photo-retry" style={s.start} disabled={disabled}/>}
          </>}
        </View>}
        {ids.length>1 && <T muted tone="small">{(index+1)+' / '+ids.length}</T>}
      </View>
    </>}
    {checks.failure && photos.unresolved.length>0 &&
      <Notice text={t('Provera fotografije nije završena. Pokušajte ponovo.')} kind="warning"/>}
    {(ids.length<6 || photos.unresolved.length>0) &&
      <T muted tone="small">{t('Izabrane slike šaljemo servisu Google Gemini da proveri da li su prikladne za objavu.')}</T>}
    <AddPhotos photos={photos} disabled={disabled}/>
  </View>
}

const s = StyleSheet.create({
  start:{alignSelf:'flex-start'},
  gallery:{gap:8,marginVertical:6,alignSelf:'stretch'},
  note:{gap:5,flexShrink:1},
  strip:{gap:10,alignItems:'center',paddingVertical:3},
  large:{width:'100%',aspectRatio:1,borderRadius:17,backgroundColor:color.wash},
  pager:{flexGrow:0,borderRadius:18,overflow:'hidden',backgroundColor:color.wash},
  frame:{width:'100%',borderRadius:18},
  delete:{position:'absolute',right:3,top:3,width:48,height:48,alignItems:'center',justifyContent:'center'},
  close:{backgroundColor:color.paper,width:34,height:34,borderRadius:17,alignItems:'center',justifyContent:'center'},
  dots:{flexDirection:'row',justifyContent:'center',gap:5,paddingVertical:3},
  dot:{height:6,width:6,borderRadius:3,backgroundColor:color.secondary,opacity:0.33},
  active:{width:16,opacity:1,backgroundColor:color.green},
  pending:{flexGrow:0,maxHeight:70},
  pendingThumb:{width:64,height:64,borderRadius:12,backgroundColor:color.wash},
  remove:{position:'absolute',top:0,right:0,width:44,height:44,padding:3,alignItems:'flex-end'},
  cross:{backgroundColor:color.paper,width:23,height:23,borderRadius:12,alignItems:'center',justifyContent:'center'},
  asset:{alignSelf:'flex-end',maxWidth:'100%'},
  status:{flexDirection:'row',gap:6,alignItems:'center',justifyContent:'flex-start',minHeight:22},
  photo:{width:188,maxWidth:'100%',height:153,borderRadius:18,backgroundColor:color.wash},
})
