import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { ActivityIndicator, ScrollView, StyleSheet, View } from 'react-native'
import { CheckCircleIcon, XIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { discardMedia, MediaPhoto, PhotoButton } from '@/media'
import { blocked, chosenPhotos, messagePhotoBudget, photoPayload, publicationBatch, selectionPlan, type Checks } from '@/media/photo-decisions'
import { PhotoNotice, useRetryTime } from '@/media/photo-notice'
import { usePhotoCheck } from '@/media/use-photo-check'
import { usePhotoPages } from '@/media/use-photo-pages'
import { useAiChoice } from '@/privacy/ai'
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
  const scope = useMemo(()=>({}),[session.mutate,d?.id,d?.version])
  const visit = useMemo(()=>({}),[scope,reviewing])
  const checks = usePhotoCheck(ids,d?.photoStates,false,reviewing,scope)
  const ai = useAiChoice(reviewing && d?.role==='NEED' && d.stage==='READY')
  const pendingChatIds=session.chatMediaIds ?? []
  const [sizes,setSizes] = useState<Record<string,number>>({})
  const [chatError,reportChatError] = useState<string>()
  const [upload,setUpload] = useState<object>()
  const attached = chosenPhotos(ids,saved,checks.known)
  const [recent,setRecent] = useState<{
    draftId:string;ids:string[];version:number;expected:string[];selected:string[];owner:SessionState['mutate']
  }>()
  const [jump,highlight] = useState<{id:string}>()
  const active = useRef<object | undefined>(undefined)
  const opened = useRef<{id:string;activation:object} | undefined>(undefined)
  useLayoutEffect(()=>{
    active.current=visit
    return ()=>{ active.current=undefined }
  },[visit])
  const checking = session.busy || upload===visit || (reviewing && checks.busy)
  const batch = recent && recent.owner===session.mutate && d?.version===recent.version &&
    sameIds(ids,recent.expected) && sameIds(saved,recent.selected)
    ? publicationBatch(ids,recent,d.id) : []
  const busy = checking || (reviewing && !!batch.length)
  const unresolved = ids.filter(id=>!attached.includes(id))
  const inChat=(id:string)=>pendingChatIds.includes(id) || session.heldPhotos?.ids.includes(id) ||
    d?.turns.some(turn=>turn.chatMediaIds?.includes(id))
  function save(next:string[],chosen:string[],known:Checks) {
    if (active.current!==visit || !reviewing || session.busy || d?.role!=='NEED' || d.stage!=='READY') return
    const body=photoPayload(next,chosen,known)
    if (body.publicMediaIds.some(inChat)) return
    if (!sameIds(ids,next) || !sameIds(saved,body.publicMediaIds)) void session.mutate('drafts.photos',body)
  }
  function remove(id:string) {
    if (active.current!==visit || busy || !ids.includes(id)) return
    checks.reset()
    save(ids.filter(value=>value!==id),attached,checks.known)
  }
  const mayReview=()=>active.current===visit && reviewing && ai.isAllowed('photos')
  function requestReview(proceed:()=>void) {
    if (active.current!==visit || !reviewing || busy || !ai.ready || d?.role!=='NEED' || d.stage!=='READY') return
    ai.request('photos',()=>{ if (mayReview()) proceed() })
  }
  async function inspect(targets:string[],consent:boolean) {
    if (active.current!==visit || !reviewing || checking || !targets.length || !d || d.stage!=='READY' || d.role!=='NEED'
        || targets.some(inChat) || (consent && !mayReview())) return
    // Never send a different set after reopening, changing a draft or a lost response.
    const known = await checks.check(targets,consent,mayReview)
    if (!known || active.current!==visit || (consent && !mayReview())) return
    const allowed = chosenPhotos(ids,[...attached,...targets],known)
    const incomplete = targets.find(id=>blocked(known[id]?.result)) ?? targets.find(id=>!allowed.includes(id))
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
  useEffect(()=>{
    // A return can read an outstanding result once. It cannot authorize a
    // new review, select a restored file or replay the previous picker event.
    if (!checks.activation || d?.role!=='NEED' || d.stage!=='READY') {
      opened.current=undefined
      return
    }
    if (checking || (opened.current?.id===d.id && opened.current.activation===checks.activation)) return
    opened.current={id:d.id,activation:checks.activation}
    if (recent) return
    const pending=ids.filter(id=>checks.known[id]?.result.state==='PENDING')
    if (pending.length) void checks.check(pending,false)
  },[checks,checking,recent,d,ids])
  return {
    ids, attached, unresolved, checks, busy, jump, remove,
    choiceReady:ai.ready, choiceDialog:ai.dialog, requestReview,
    uploading:(next:boolean)=>setUpload(prior=>next ? visit : prior===visit ? undefined : prior),
    retry:(id:string)=>{
      if (active.current!==visit || busy || !unresolved.includes(id) || blocked(checks.known[id]?.result)) return
      const plan=selectionPlan([id],checks.known,Date.now())
      if (plan.action==='save') save(ids,[...attached,id],checks.known)
      else if (plan.action==='status') void inspect([id],false)
      else if (plan.action==='review') requestReview(()=>void inspect([id],true))
    },
    pendingChatIds, chatError, reportChatError,
    held:session.heldPhotos?.ids,
    resolve(keep:boolean) {
      if (active.current!==visit || reviewing || busy || session.busy || !session.heldPhotos) return
      void session.resolvePhotos(keep)
    },
    remainingBytes: messagePhotoBudget(pendingChatIds,sizes),
    addPending(batch:string[], bytes:Record<string,number>) {
      if (active.current!==visit || reviewing || !session.addChatPhotos(batch)) return
      reportChatError(undefined)
      // Preserve sizes across an uncertain send, then forget the previous turn.
      const nextSizes = { ...bytes }
      for (const id of pendingChatIds) if (sizes[id]) nextSizes[id] = sizes[id]
      setSizes(nextSizes)
    },
    removePending(id:string) {
      if (active.current!==visit || reviewing || busy || !session.removeChatPhoto(id)) return
      reportChatError(undefined)
      void discardMedia(id).catch(() => {})
    },
    add: (batch: string[]) => {
      if (active.current!==visit || !reviewing || !d || !batch.length || d.role!=='NEED' || d.stage!=='READY') return
      if (batch.some(inChat)) return
      const expected=[...ids,...batch]
      checks.reset()
      highlight({id:batch[0]})
      setRecent({draftId:d.id,ids:batch,version:d.version+1,expected,selected:attached,owner:session.mutate})
      save(expected,attached,checks.known)
    },
  }
}

export type DraftPhotos = ReturnType<typeof useDraftPhotos>
type Props = { photos: DraftPhotos; disabled?: boolean }

export function AddPhotos({ photos, disabled, compact, chat }: Props & { compact?: boolean; chat?:boolean }) {
  const count = chat ? photos.pendingChatIds.length : photos.ids.length
  if (count >= 6) return null
  return <PhotoButton kind="TASK_PHOTO" compact={compact} limit={6-count}
    beforePick={chat ? undefined : photos.requestReview}
    maxBytes={chat ? photos.remainingBytes : undefined}
    onPhotoError={chat ? photos.reportChatError : undefined}
    onReady={chat ? photos.addPending : photos.add} onBusyChange={photos.uploading}
    disabled={disabled || photos.busy || (!chat && !photos.choiceReady)} />
}

export function ChatPhotosComposer({ photos, disabled, addMore }: Props & {addMore?:boolean}) {
  const t = useT()
  const ids=photos.held ?? photos.pendingChatIds
  if (!ids.length) return photos.chatError ? <Notice text={photos.chatError}/> : null
  return <View style={s.note}>
    <Notice text={photos.chatError}/>
    <ScrollView horizontal keyboardShouldPersistTaps="handled" showsHorizontalScrollIndicator={false}
      style={s.pending} contentContainerStyle={s.strip}>
      {addMore && !photos.held && <AddPhotos photos={photos} chat compact disabled={disabled}/>}
      {ids.map((id,index) => {
        const label = t('Fotografija {n}',{n:index+1})
        return <View key={id} style={s.pendingThumb}>
          <MediaPhoto mediaId={id} label={label} style={s.pendingThumb} />
          {!photos.held && <Touch quiet accessibilityLabel={t('Uklonite fotografiju')+', '+label}
            disabled={disabled || photos.busy} style={s.remove} testID={'chat-remove-pending-'+index}
            onPress={() => photos.removePending(id)}>
            <View style={s.cross}><XIcon size={15} weight="bold" color={color.ink}/></View>
          </Touch>}
        </View>
      })}
    </ScrollView>
    {photos.held ? <>
      <T tone="detail" accessibilityLiveRegion="polite">{t('Nacrt je izmenjen. Zadržati fotografije u poruci?')}</T>
      <View style={s.options}>
        <LinkButton testID="chat-photos-keep" disabled={disabled || photos.busy}
          label={t('Zadržite')} onPress={()=>photos.resolve(true)}/>
        <LinkButton testID="chat-photos-drop" disabled={disabled || photos.busy}
          label={t('Uklonite')} onPress={()=>photos.resolve(false)}/>
      </View>
    </> : <T muted tone="small">{t('Fotografije šaljete Geminiju. Ne ulaze u objavu.')}</T>}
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

// Keep the decision and its action on the same page as the image. Native
// scrolling can move it into view before the momentum callback changes dots.
function ReviewStatus({photos,disabled,id,index,visible}:Props & {id:string;index:number;visible:boolean}) {
  const t=useT()
  const {ids,checks,busy,attached}=photos
  const value=checks.known[id]
  const accepted=attached.includes(id)
  const denied=blocked(value?.result)
  const plan=selectionPlan([id],checks.known,Date.now())
  const delay=useRetryTime(plan.retryAt)
  const retry=plan.action==='status' ? t('Proverite ishod') : plan.action==='save' ?
    t('Dodajte uz objavu') : t('Proverite i dodajte')
  return <View style={s.status} testID={visible?'review-photo-status':undefined}
    accessibilityElementsHidden={!visible} importantForAccessibility={visible?'auto':'no-hide-descendants'}>
    {accepted ? <>
      <CheckCircleIcon weight="fill" size={18} color={color.green}/>
      <T tone="small" style={s.statusText} ink={color.green} accessibilityLiveRegion="polite">{t('Uz objavu')}</T>
    </> : checks.checking.includes(id) && !denied ? <>
      <ActivityIndicator color={color.green} size="small"/>
      <T tone="small" style={s.statusText} muted accessibilityLiveRegion="polite">{t('Provera fotografije je u toku.')}</T>
    </> : <View style={s.note}>
      <PhotoNotice value={value} brief={!denied}/>
      {!denied && !busy && <>
        {delay>0 ? <T tone="small" muted>{t('Pokušajte ponovo za {n} s.',{n:delay})}</T> :
          <LinkButton label={retry} onPress={()=>photos.retry(id)}
            testID={visible?'review-photo-retry':undefined} style={s.start}
            disabled={disabled || (plan.action==='review' && !photos.choiceReady)}/>}
      </>}
    </View>}
    {ids.length>1 && <T muted tone="small">{(index+1)+' / '+ids.length}</T>}
  </View>
}

/** Page in place, with a remove control outside the image's touch target. */
export function ReviewPhotos({ photos, disabled }: Props) {
  const t=useT()
  const {ids,checks,busy,jump}=photos
  const [selected,show]=useState(()=>({id:ids[0],page:0}))
  const current=ids.indexOf(selected.id)
  const index=current>=0 ? current : Math.max(0,Math.min(selected.page,ids.length-1))
  const select=(page:number)=>show({id:ids[page],page})
  const lastJump=useRef<typeof jump>(undefined)
  useLayoutEffect(()=>{
    const next=jump && jump!==lastJump.current ? ids.indexOf(jump.id) : -1
    if (next>=0) {
      lastJump.current=jump
      select(next)
    } else if (selected.id!==ids[index] || selected.page!==index) select(index)
  },[ids,index,jump,selected])
  const {width,onLayout,pages}=usePhotoPages(ids.length,index,select)
  return <View style={s.gallery} testID="review-photos"
    onLayout={onLayout}>
    {ids.length>0 && width>0 && <>
      <ScrollView horizontal pagingEnabled {...pages} directionalLockEnabled style={s.pager}
        showsHorizontalScrollIndicator={false} testID="review-photo-strip">
        {ids.map((id,i)=>{
          const name=t('Fotografija {n}',{n:i+1})
          return <View key={id} style={{width}} testID={'review-photo-'+i}
            accessibilityElementsHidden={index!==i} importantForAccessibility={index===i?'auto':'no-hide-descendants'}>
            <MediaPhoto mediaId={id} fit="contain" label={name} retryDownload style={[s.frame,{height:Math.min(width*.72,300)}]}/>
            <Touch quiet onPress={()=>photos.remove(id)} disabled={disabled || busy}
              testID={'draft-photo-remove-'+i} accessibilityLabel={t('Uklonite fotografiju')+', '+name}
              style={s.delete}>
              <View style={s.close}><XIcon size={18} weight="bold" color={color.ink}/></View>
            </Touch>
            <ReviewStatus photos={photos} disabled={disabled} id={id} index={i} visible={index===i}/>
          </View>
        })}
      </ScrollView>
      {ids.length>1 && <View style={s.dots} testID="review-photo-pages" accessible accessibilityRole="adjustable"
        accessibilityLabel={t('Fotografija {n}',{n:index+1})} accessibilityValue={{min:1,max:ids.length,now:index+1}}
        accessibilityActions={[{name:'increment'},{name:'decrement'}]}
        onAccessibilityAction={({nativeEvent:{actionName}})=>{
          const next=index+(actionName==='increment'?1:actionName==='decrement'?-1:0)
          if (next===index || next<0 || next>=ids.length) return
          select(next)
        }}>
        {ids.map((id,i)=><View key={id} style={[s.dot,index===i && s.active,
          blocked(checks.known[id]?.result) && {backgroundColor:color.amber}]}/>)}
      </View>}
    </>}
    {checks.failure && photos.unresolved.length>0 &&
      <Notice text={t('Provera fotografije nije završena. Pokušajte ponovo.')} kind="warning"/>}
    <AddPhotos photos={photos} disabled={disabled}/>
    {photos.choiceDialog}
  </View>
}

const s = StyleSheet.create({
  start:{alignSelf:'flex-start'},
  gallery:{gap:8,marginVertical:6,alignSelf:'stretch'},
  note:{gap:5,flexShrink:1},
  options:{flexDirection:'row',flexWrap:'wrap',columnGap:18},
  strip:{gap:10,alignItems:'center',paddingVertical:3},
  large:{width:'100%',aspectRatio:1,borderRadius:17,backgroundColor:color.wash},
  pager:{flexGrow:0,overflow:'hidden'},
  frame:{width:'100%',borderRadius:18,backgroundColor:color.wash},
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
  status:{marginTop:8,flexDirection:'row',gap:6,alignItems:'center',justifyContent:'flex-start',minHeight:22},
  statusText:{flexShrink:1},
  photo:{width:188,maxWidth:'100%',height:153,borderRadius:18,backgroundColor:color.wash},
})
