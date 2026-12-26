import type { createEntries, Fields, Input, Journal, MapTicket, Mutation } from './entries.ts'
import { sessionIdentity } from '../data/session-identity.ts'
import { pendingPhotos } from '../media/photo-decisions.ts'
import { activeTurn, outdatedProfile, readyPoints, unansweredReview, type Draft, type InterviewFocus, type Outcome, type PendingTurn, type Role } from './models.ts'
import { acknowledgedRoute, samePin } from './point-flow.ts'
import { answeredRetry, editableFields, interruptedEdit, restoredOutcome, retryFields, reviewChanges, type ReviewField } from './recovery.ts'
import { beforePost, fault, prepareUntil, turnReceipt, type Transport } from './submit.ts'
import { signalMatches, type MatchSignal } from './dispatch.ts'
import { waitForReceipt, type Connectivity } from './receipt.ts'

type Change = Extract<Journal,{kind:'change'}>
type SendMode = 'new'|'replay'|'check'|Outcome
// Bound to one visible review. Never persist or replay a device grant.
export type ServiceApproval = () => Promise<(() => boolean)|undefined>
type Receipt = {id:string;dispatchPending?:boolean}
export type MapReceipt = {state:'CURRENT'|'SKIP';reason?:'FAILED'}
type Scope = ReturnType<ReturnType<typeof createEntries>['scope']>
type IO = Omit<Transport,'session'> & {
  session:(expired?:(until:number)=>void)=>ReturnType<Transport['session']>
  uuid:()=>string
  commit:(op:Change,token?:string)=>Promise<Receipt>
  confirmedMap?:{
    sessionId:string
    canSend:()=>boolean
    pendingAssistant?:()=>Promise<boolean>|undefined
    ask:(body:{operation:'confirmedMap';requestId:string;draftId:string;version:number},token:string,
      signal:AbortSignal)=>Promise<MapReceipt>
  }
  service?:{
    sessionId:string
    refresh:(request:{operation:'refreshService';draftId:string;version:number;requestId:string},token:string)=>Promise<{state:'CURRENT'}>
  }
  dispatch?:MatchSignal
  invalidate:(all:boolean)=>void
}
type State = Fields & {
  draft?:Draft; pending?:Journal; sentId?:string; issue?:unknown
  progress:'loading'|'sending'|'saving'|'checking'|'idle'
  preview:string|null
  unreceived:boolean; published?:string; removed:boolean; loadFailed:boolean
  delayMs:number
  recovery?:'network'|'reconnect'
  askingMap?:string
  resumeMap?:MapTicket
  expiredSessionAt?:number
  mapNoReply?:string
  mapRead?:{turnId:string;at:number;last:number}
  unchangedDraft?:boolean
  changedFields?:ReviewField[]
  heldPhotos?:{source:Input;ids:string[]}
}
const initial:State = {text:'',progress:'loading',preview:null,unreceived:false,removed:false,loadFailed:false,delayMs:1400}
// The server gives this question up to 12 s of generation, plus acquiring
// the grant and persisting its result. Never cancel it halfway through.
const mapWindow=15_000
const publishes = (op:Mutation) => op==='work.accept' || op==='tasks.publish'

function sameConfirmedMap(draft:Draft,value:Draft,turnId:string) {
  const last=Array.isArray(value.turns) && value.turns.at(-1)
  return value.id===draft.id && value.role==='NEED' && value.market===draft.market &&
    value.version===draft.version && Array.isArray(value.points) && value.points.length===draft.points.length &&
    draft.points.every((p,i)=>samePin(p,value.points[i])) && last && last.requestId===turnId && last.state==='DONE'
}

// Only the saved selection is acknowledged here. Approval for publication
// still comes from the independent, current review of each file.
function acknowledgedPhotos(draft:Draft|undefined,op:Change) {
  if (op.op!=='drafts.photos' || draft?.role!=='NEED' || draft.market!=='RS' || draft.stage!=='READY' ||
      op.draftId!==draft.id || op.body.id!==draft.id || !Number.isSafeInteger(draft.version) ||
      draft.version<1 || op.body.version!==draft.version-1) return false
  const same=(sent:unknown,saved?:string[]):saved is string[]=>Array.isArray(sent) && Array.isArray(saved) &&
    sent.length===saved.length && sent.length<=6 && new Set(sent).size===sent.length &&
    sent.every((id,index)=>typeof id==='string' && id.length>0 && id===saved[index])
  return same(op.body.mediaIds,draft.mediaIds) && same(op.body.publicMediaIds,draft.publicMediaIds) &&
    draft.publicMediaIds.every(id=>draft.mediaIds.includes(id))
}

const failedCode = (code?:string,photos?:readonly string[]) =>
  code==='INVALID_MEDIA' && photos?.length ? code :
  code && ['MESSAGE_SIZE','MODEL_BUDGET','CONTENT_REVIEW','INVALID_MODEL_RESPONSE','INVALID_COVERAGE',
    'INVALID_REPLY','PRIVATE_REPLY','INCOMPLETE_FIELDS','CONFLICTING_STATUS','INCOMPLETE_RESPONSE',
    'MODEL_UNAVAILABLE','MODEL_TIMEOUT'].includes(code) ? code : 'INTERVIEW_INTERRUPTED'

// The controller owns the input and its receipt together. A button, a focus
// event and a timer cannot each start work from the same stale render.
export function createDraftController(userId:string, role:Role, existing:string|undefined, book:Scope, io:IO) {
  const publication = role==='NEED'?'tasks.publish':'work.accept'
  let id = existing || ''
  let serverId = existing
  let state = initial
  let alive = false
  let running = false
  let attempts=0
  let lostReads=0
  let dirty = false
  let writing = 0
  let timer:ReturnType<typeof setTimeout>|undefined
  const listeners = new Set<()=>void>()
  const active = () => alive && book.valid(id)
  function set(next:Partial<State>) {
    state = {...state,...next}
    for (const listener of listeners) listener()
  }
  // A manual replay may have the same request ID. Bind previews to this
  // single send and visit, never to a receipt watcher or the journal.
  let stream=0
  function hidePreview() {
    stream++
    if (state.preview!==null) set({preview:null})
  }
  function clearTimer() {
    clearTimeout(timer)
    dirty = false
  }
  function input():Input|undefined {
    if (state.heldPhotos) return state.heldPhotos.source
    if (!state.text && !state.chatMediaIds?.length) return
    return {text:state.text,focus:state.focus,chatMediaIds:state.chatMediaIds,version:state.draft?.version ?? 0,
      fromServer:!!state.draft,restoredRequestId:state.restoredRequestId}
  }
  async function flush(revalidated=false) {
    if (!dirty || !id || state.pending || state.published || state.removed || state.loadFailed ||
        (state.progress==='loading' && !revalidated)) return
    clearTimer()
    writing++
    try {
      if (!await book.compose(id,input()) && active() && (!running || revalidated)) {
        set({issue:io.failure('INTERVIEW_DRAFT'),loadFailed:true})
      }
    } catch {
      if (active() && (!running || state.progress==='loading') && !state.pending) {
        dirty = true
        set({issue:io.failure('INTERVIEW_STORAGE')})
      }
    } finally {
      writing--
    }
  }
  function edit(fields:Partial<Fields>) {
    if (!active() || running || state.progress!=='idle' || state.pending || state.published || state.loadFailed || state.heldPhotos || outdatedProfile(state.draft)) return false
    // Even an identical caption can now refer to a different set of photos.
    set({restoredRequestId:undefined,...fields})
    dirty = true
    clearTimeout(timer)
    timer = setTimeout(()=>void flush(),320)
    return true
  }
  function restore(fields?:Fields) {
    // Replace the entire input on return. Merging with another open screen's
    // old thumbnails could bring a removed photo back into the next message.
    const ids=role==='NEED' && fields?.chatMediaIds ? pendingPhotos([],fields.chatMediaIds) : []
    set({text:fields?.text ?? '',focus:fields?.focus,chatMediaIds:ids.length ? ids : undefined,
      restoredRequestId:fields?.restoredRequestId,heldPhotos:undefined})
  }
  function restoreRevision(source?:Input) {
    const d=state.draft
    if (!source || source.version===(d?.version ?? 0)) return restore(source)
    // Keep the original vault entry. A different revision cannot inherit a
    // correction target or send even one private photo without a fresh choice.
    restore({text:source.text})
    if (!source.fromServer || !source.chatMediaIds?.length || role!=='NEED' || !d || d.id!==id ||
        !(source.version<d.version) || !['EMPTY','ASK','READY'].includes(d.stage)) return
    const used=new Set([...d.mediaIds,...(d.publicMediaIds ?? []),...d.turns.flatMap(t=>t.chatMediaIds ?? [])])
    const ids=pendingPhotos([],source.chatMediaIds).filter(photo=>!used.has(photo))
    if (ids.length) set({heldPhotos:{source,ids}})
  }
  async function restoreJournal(source?:Input):Promise<void> {
    if (!source?.fromServer || !answeredRetry(state.draft,source.restoredRequestId,source)) return restoreRevision(source)
    // Compare and clear only the unchanged local copy. A newer edit wins.
    if (!await book.compose(id,undefined,source)) return reconcile()
    restore()
  }
  function discardEditor() {
    clearTimer()
    restore()
  }
  function saved(value:Draft,packet?:PendingTurn) {
    if (!book.valid(id) || value?.id !== id || value.role !== role || !Array.isArray(value.turns)) throw io.failure('INTERVIEW_DRAFT')
    if (state.draft && value.version < state.draft.version) throw io.failure('INTERVIEW_DRAFT')
    // A missed realtime event must not offer this draft again on the profile or home page.
    if (outdatedProfile(value) && !outdatedProfile(state.draft)) io.invalidate(true)
    stream++
    // mapNext alone is not evidence that a follow-up was requested or failed.
    const last=value.turns.at(-1)
    const awaitingMap=value.role==='NEED' && value.stage==='ASK' && last?.state==='DONE' &&
      last.requestId===value.facts.mapNext?.turnId && !value.facts.afterMap && !last.afterMapReply &&
      value.points.length===value.facts.locations?.length && readyPoints(value.points)
    const continuing=awaitingMap && state.draft && sameConfirmedMap(state.draft,value,last.requestId)
    const mapNoReply=awaitingMap && (last.mapFollowupFailed===true || (continuing && state.mapNoReply===last.requestId))
      ? last.requestId : undefined
    const mapRead=continuing && !last.mapFollowupFailed && state.mapRead?.turnId===last.requestId
      ? state.mapRead : undefined
    const changes=packet && reviewChanges(state.draft,value,packet)
    set({draft:value,preview:null,published:value.stage==='PUBLISHED' ? value.resultId ?? undefined : undefined,
      mapNoReply,mapRead,resumeMap:undefined,expiredSessionAt:undefined,unchangedDraft:changes?.length===0,changedFields:changes?.length ? changes : undefined,
      restoredRequestId:state.draft?.version===value.version ? state.restoredRequestId : undefined})
    return value
  }
  async function refresh() {
    if (!active()) throw io.failure('INTERVIEW_DRAFT')
    return saved(await io.get(id))
  }
  // A screen that just closed can still commit the same receipt. Re-read
  // its journal instead of treating the missing entry as a new conversation.
  async function reconcile(verified?:Draft) {
    if (!active()) return
    serverId = id
    set({pending:undefined,unreceived:false,delayMs:1400})
    await load({verified})
  }
  async function settle(op:Journal, next?:Input, verified?:Draft, question?:MapTicket) {
    // Another screen may already have accepted the same receipt and sent
    // the next turn. Never erase its newer entry or restore over it.
    if (op.kind!=='interview' || !op.watchOnly) {
      const owned = await book.settle(op,next,question).catch(()=>{throw io.failure('INTERVIEW_STORAGE')})
      if (!owned) {
        if (verified && op.kind==='interview') await reconcile(verified)
        else if (active()) set({pending:undefined,loadFailed:true,issue:io.failure('INTERVIEW_DRAFT')})
        return false
      }
    }
    set({pending:undefined,unreceived:false,delayMs:1400})
    return true
  }
  async function turn(op:Extract<Journal,{kind:'interview'}>, mode:SendMode,
    attempt:number, until:number, allowMap:boolean) {
    const packet = op.packet
    const checking=()=>set({progress:'checking',preview:null})
    // A replay can narrow a previous grant but never give a manual turn a new one.
    const request=mode==='replay' && !allowMap && packet.locationAllowed ? 'manual' :
      mode==='new' || mode==='replay' ? 'send' : mode
    let result = await turnReceipt(io,userId,packet,active,request,op.watchOnly,checking,text=>{
      if (stream===attempt && active() && state.progress==='sending' && state.sentId===packet.requestId &&
          state.pending?.kind==='interview' && state.pending.packet.requestId===packet.requestId &&
          state.pending.packet.draftId===packet.draftId) set({preview:text})
    },until)
    // A refusal applies to this POST only. The interrupted original may have
    // committed after the last UNKNOWN. Don't replace its ID with fresh input.
    if (mode==='replay' && result.state==='REJECTED') {
      const error=result.error
      if (error.code==='SESSION_EXPIRED') {
        set({issue:error})
        return
      }
      const prior=await turnReceipt(io,userId,packet,active,'check',op.watchOnly,checking)
      if (prior.state!=='UNKNOWN') result=prior
      else if (error.code==='TOO_FAST') {
        set({unreceived:!outdatedProfile(state.draft),issue:error})
        return
      }
    }
    if (result.state!=='DONE') hidePreview()
    lostReads=0
    if (state.recovery) set({recovery:undefined})
    if (result.state==='UNKNOWN') {
      // A prior profile may still receive a late receipt. Keep the journal
      // readable without offering another generation for that revision.
      set({unreceived:!op.watchOnly && !outdatedProfile(state.draft),issue:io.failure('INTERVIEW_UNKNOWN',true)})
      return
    }
    if (result.state==='STARTED' || result.state==='SENT') {
      // The server retires an unfinished turn after 90 s. Allow time for
      // that receipt, then leave the local message available for checking.
      if (++attempts>=15) set({issue:io.failure('INTERVIEW_UNKNOWN',true)})
      else set({delayMs:Math.min(9000,state.delayMs*1.6)})
      return
    }
    let fields:Fields|undefined
    let issue:unknown
    if (result.state==='REJECTED') {
      issue = result.error
      const stale = ['STALE','ALREADY_PUBLISHED','TURN_IN_PROGRESS'].includes(result.error.code)
      if (stale && packet.version>0) {
        // This message was rejected. Persist it as unsent before fetching
        // the revision, so losing the read cannot leave an unknown receipt.
        const draftInput={...editableFields(packet),version:packet.version,fromServer:true}
        if (!await settle(op,draftInput) || !active()) return
        await reconcile()
        if (active() && !state.pending && !state.published && !state.loadFailed) {
          set({issue:outdatedProfile(state.draft) ? io.failure('PROFILE_CHANGED') : result.error})
        }
        return
      }
      const current = stale ? await refresh().catch(()=>undefined) : state.draft
      fields = stale ? retryFields(packet,current) :
        {text:packet.text,focus:packet.focus,chatMediaIds:packet.chatMediaIds}
    } else if (result.state==='FAILED' || result.state==='DONE') {
      const current = result.draft ? saved(result.draft,result.state==='DONE' && !op.watchOnly ? packet : undefined) : state.draft
      io.invalidate(false)
      if (result.state==='FAILED' && !answeredRetry(current,packet.requestId,packet)) {
        // A terminal receipt can arrive without its transcript when the
        // subsequent read goes offline. Never infer approval from that
        // stale view if the user clears the returned text.
        if (!result.draft && current?.stage==='READY' && packet.version===current.version)
          set({draft:{...current,failedReceipt:true}})
        if (!current && packet.version>0 && !op.watchOnly) {
          // The receipt is final, but this screen has no revision to edit.
          // Retry only the history read. load() checks the revision before
          // exposing private photos or the target of a correction.
          if (await settle(op,{...editableFields(packet),version:packet.version,fromServer:true,
            restoredRequestId:packet.requestId})) {
            restore()
            set({loadFailed:true,issue:io.failure('INTERVIEW_DRAFT')})
          }
          return
        }
        issue = io.failure(outdatedProfile(current) ? 'PROFILE_CHANGED' : failedCode(result.code,packet.chatMediaIds))
        fields = !current && packet.version===0 && !op.watchOnly ?
          {text:packet.text,chatMediaIds:packet.chatMediaIds} : retryFields(packet,current)
        if (packet.version===(current?.version ?? 0)) fields.restoredRequestId=packet.requestId
      }
    }
    let next = fields && !state.published && (fields.text || fields.chatMediaIds?.length) ?
      {...fields,version:state.draft?.version ?? packet.version,fromServer:!!state.draft || result.state==='FAILED'} : undefined
    if (op.watchOnly && !state.published && active()) {
      // A turn posted on a different device must not consume our local input.
      const local = await book.load(id)
      if (local?.input) next = local.input
      else if (next && !local?.operation) await book.compose(id,next)
    }
    if (await settle(op,next,result.state==='DONE' || result.state==='FAILED' ? result.draft : undefined)) {
      // A status-only FAILED can leave the older transcript on screen.
      // Link its unchanged editor to that visible failure only for this
      // render. The journal above keeps the latest receipt for reopening.
      const previous=result.state==='FAILED' && !result.draft && op.restoredRequestId &&
        state.draft?.turns.at(-1)?.requestId===op.restoredRequestId
      await restoreJournal(previous && next?.restoredRequestId ? {...next,restoredRequestId:op.restoredRequestId} : next)
      set({issue})
    }
  }
  async function commitChange(op:Change,approval?:ServiceApproval) {
    try { return await io.commit(op) }
    catch (error) {
      // SQL rejected this exact publication before it took effect. Never
      // infer that from a timeout, or send a conversational turn to repair it.
      const {service}=io
      const draft=state.draft
      if (!fault(error) || error.uncertain!==false || error.code!=='SERVICE_REFRESH' || !service ||
          op.op!==publication || op.draftId!==id || op.body.draftId!==id ||
          draft?.stage!=='READY' || draft.id!==id || draft.version!==op.body.version) throw error
      const token = async () => {
        if (!active()) throw io.failure('INTERVIEW_DRAFT',true)
        const current=await io.session()
        if (!active() || !await book.begin(op,true) || !active()) throw io.failure('INTERVIEW_DRAFT',true)
        if (!current || current.user.id!==userId || sessionIdentity(current)?.sessionId!==service.sessionId)
          throw io.failure('SESSION_EXPIRED')
        return current.access_token
      }
      // Ordinary saves need no AI permission. Only an explicit SQL rejection
      // can reach this point. Recheck the live grant after journal/auth I/O.
      const allowed=await approval?.()
      if (!allowed?.()) throw error
      const accessToken=await token()
      if (!allowed()) throw error
      const result=await service.refresh({operation:'refreshService',draftId:id,version:draft.version,
        requestId:op.requestId},accessToken)
      if (result?.state!=='CURRENT') throw io.failure('NETWORK',true)
      // No recursion. Preserve the entire approved body, including capacity
      // and the profile revision. The journal stays open across both calls.
      return io.commit(op,await token())
    }
  }
  // A compatible SKIP on recovery can mean the original grant is still
  // pending. Keep only a short-lived read schedule in the visible controller.
  function observeMap(turnId:string) {
    const now=Date.now()
    set({mapRead:{turnId,at:now+initial.delayMs*2,last:now+mapWindow}})
  }
  function applyMapRead(draft:Draft,turnId:string,value?:Draft) {
    if (!value) return 'waiting'
    if (!sameConfirmedMap(draft,value,turnId)) return 'stale'
    const last=value.turns.at(-1)!
    if (value.facts.afterMap?.turnId===turnId || last.afterMapReply || last.mapFollowupFailed===true) {
      saved(value)
      return 'settled'
    }
    return value.stage==='ASK' && value.facts.mapNext?.turnId===turnId ? 'waiting' : 'stale'
  }
  // At most one recovery, using the same server receipt, not another pin
  // write or another user turn. SQL can reserve only once per confirmation.
  async function askAfterMap(question:MapTicket,resume=false) {
    const api=io.confirmedMap
    const loading=api?.sessionId===question.sessionId && question.until>Date.now() && api.pendingAssistant?.()
    if (loading) {
      // Leave this ticket in the journal while restoring the existing grant.
      // The editor is available even if native storage has not responded yet.
      const owner=id
      const draft=state.draft
      void loading.then(async allowed=>{
        if (!allowed) { await book.finishQuestion(owner,question); return }
        if (active() && id===owner && state.draft===draft && !state.pending)
          set({resumeMap:question})
      }).catch(()=>{})
      return
    }
    const release=book.claimQuestion(id,question)
    let uncertain=false
    try {
      const claimed=release && (!resume || await book.finishQuestion(id,question))
      const draft=state.draft
      const next=draft?.facts.mapNext
      const last=draft?.turns.at(-1)
      if (!api || api.sessionId!==question.sessionId || !api.canSend() || !(question.until>Date.now()) ||
          draft?.role!=='NEED' || draft.market!=='RS' || draft.stage!=='ASK' || draft.version!==question.version ||
          !Number.isSafeInteger(draft.version) || draft.version<1 || !readyPoints(draft.points) ||
          draft.points.length!==draft.facts.locations?.length ||
          !next?.topic || next.turnId!==question.turnId || draft.facts.afterMap || activeTurn(draft) ||
          last?.requestId!==next.turnId || last.state!=='DONE' || last.afterMapReply || last.mapFollowupFailed) return
      if (!claimed) {
        if (resume && active()) observeMap(next.turnId)
        return
      }
      if (!active()) { uncertain=true; return }
      let expiredAt:number|undefined
      // A saved pin must not lock the editor while native session storage stalls.
      // Bound preparation separately so a timely session still gets the full reply window.
      const current=await beforePost(io.session(until=>{expiredAt=until}),Math.min(question.until,Date.now()+mapWindow))
      if (current===undefined) {
        if (active() && state.draft===draft && api.canSend() && question.until>Date.now())
          set({mapNoReply:next.turnId})
        return
      }
      // No request was sent. Let normal renewal of this same session wake
      // the one existing receipt. A sign-out or second attempt is terminal.
      if (!resume && !current && expiredAt && expiredAt<=Date.now() && api.canSend() && question.until>Date.now()) {
        uncertain=true
        if (active()) set({resumeMap:question,expiredSessionAt:expiredAt})
        return
      }
      if (!current || current.user.id!==userId || sessionIdentity(current)?.sessionId!==api.sessionId ||
          !api.canSend() || !(question.until>Date.now())) return
      if (!active()) { uncertain=true; return }
      const cancel=new AbortController()
      let timer:ReturnType<typeof setTimeout>|undefined
      set({askingMap:next.turnId})
      try {
        const sent=api.ask({operation:'confirmedMap',requestId:question.requestId,draftId:id,version:draft.version},
          current.access_token,cancel.signal)
        const receipt=await Promise.race([sent,new Promise<undefined>(resolve=>{
          timer=setTimeout(()=>{resolve(undefined);cancel.abort()},mapWindow)
        })])
        if (receipt?.state==='SKIP') {
          if (active() && state.draft===draft) {
            if (receipt.reason==='FAILED') set({mapNoReply:next.turnId})
            else if (resume) observeMap(next.turnId)
          }
          return
        }
        uncertain=!receipt
      } catch (error) {
        uncertain=fault(error) && error.code==='NETWORK' && error.uncertain===true
      } finally { clearTimeout(timer) }
      if (!active()) return
      // The route was committed before this question. A lost receipt or a
      // failed read must not leave the user watching an empty conversation.
      // Never resend a pin or convert an unconfirmed reply into assistant text.
      const value=await io.get(id).catch(()=>undefined)
      if (!active() || state.draft!==draft) return
      const status=applyMapRead(draft,next.turnId,value)
      if (status==='settled') uncertain=false
      else if (status==='waiting') {
        set({mapNoReply:next.turnId})
        observeMap(next.turnId)
      }
    } finally {
      set({askingMap:undefined})
      try {
        if (release && !resume && !uncertain) await book.finishQuestion(id,question)
      } finally { release?.() }
    }
  }
  function resumeConfirmedMap(shown:State,renewed?:ReturnType<typeof sessionIdentity>) {
    const question=shown.resumeMap
    if (!question || shown!==state || !active() || shown.pending || shown.loadFailed ||
        shown.progress!=='idle' || !shown.draft || shown.removed || shown.published) return
    if (shown.expiredSessionAt && (renewed?.owner!==userId || renewed.sessionId!==question.sessionId ||
        renewed.expiresAt<=Math.max(Date.now(),shown.expiredSessionAt))) return
    return run(async()=>{
      set({resumeMap:undefined,expiredSessionAt:undefined,progress:'checking'})
      await askAfterMap(question,true).catch(()=>{})
    })
  }
  async function change(op:Change, check:boolean,approval?:ServiceApproval) {
    let dispatchId:string|null|undefined
    const editor=input()
    // On recovery the journal can precede the first server read.
    const prior=editor && !editor.fromServer && typeof op.body.version==='number'
      ? {...editor,version:op.body.version,fromServer:true} : editor
    // A competing confirmation may return STALE or NOT_READY before we
    // learn that it published the draft. Keep the editor and journal locked
    // until we can distinguish that case from a newer editable revision.
    async function publicationStatus(rejected?:{code:string}) {
      const current=await refresh()
      if (current.stage==='PUBLISHED') {
        if (!current.resultId) throw io.failure('INTERVIEW_DRAFT')
        return current.resultId
      }
      const version=op.body.version
      if (typeof version!=='number' || current.version<version || rejected?.code==='ALREADY_PUBLISHED')
        throw io.failure('INTERVIEW_DRAFT')
      // A receipt check wins over any local assumption. The database cannot
      // accept this version again once it belongs to an older profile.
      if (op.op==='work.accept' && outdatedProfile(current)) rejected=io.failure('PROFILE_CHANGED')
      if (unansweredReview(current)) rejected=io.failure('STALE')
      if (!rejected && current.stage==='READY' && current.version===version) {
        set({unreceived:true})
        return
      }
      // An approval cannot be replayed against a different preview. Keep
      // any text, but do not transfer a field or private photos to it.
      if (current.version!==version) restoreRevision(prior)
      if (await settle(op,input())) {
        if (op.op==='work.accept' && rejected?.code==='STALE' && Array.isArray(op.body.previousIds))
          io.invalidate(true)
        set({issue:rejected ?? io.failure(current.stage==='READY'?'STALE':'NOT_READY')})
      }
    }
    async function reread(rejected=false) {
      const current=await refresh()
      // Keep the caption after an unrelated edit. Only the exact route can
      // carry private photos and a field index into the next revision.
      if (role==='NEED' && op.op==='drafts.points' && current.version!==op.body.version &&
          (rejected || !acknowledgedRoute(current,op))) restoreRevision(prior)
      return current
    }
    if (check) {
      if (publishes(op.op)) {
        dispatchId=await publicationStatus()
        if (!dispatchId) return
      } else {
        const current=await reread().catch(()=>undefined)
        if (!acknowledgedRoute(current,op) && !acknowledgedPhotos(current,op)) {
          set({unreceived:true})
          return
        }
      }
    } else {
      if (!active()) throw io.failure('INTERVIEW_DRAFT')
      let result:Receipt
      try { result = await commitChange(op,approval) }
      catch (error) {
        if (!fault(error) || error.uncertain!==false) throw error
        if (op.op===publication && ['STALE','NOT_READY','ALREADY_PUBLISHED'].includes(error.code)) {
          const published=await publicationStatus(error)
          if (!published) return
          result={id:published}
        } else {
          if (op.op==='work.accept' && error.code==='PROFILE_CHANGED' && state.draft)
            saved({...state.draft,profileChanged:true})
          if (await settle(op,prior)) set({issue:error})
          if (['STALE','ALREADY_PUBLISHED','TURN_IN_PROGRESS'].includes(error.code)) await reread(true).catch(()=>{})
          return
        }
      }
      if (!result?.id) throw io.failure('NETWORK',true)
      if (result.dispatchPending===true) dispatchId=result.id
      if (op.op==='drafts.remove') {
        await book.forget(id)
        set({removed:true,pending:undefined})
        restore()
        io.invalidate(true)
        return
      }
      if (publishes(op.op)) set({published:result.id})
      else await reread()
    }
    if (publishes(op.op)) {
      // The receipt is authoritative. Returning to Home must not depend on
      // storage cleanup finishing successfully on this device.
      io.invalidate(true)
      restore()
    }
    // Only one screen can consume this exact journal entry. A concurrent
    // recovery must not send a second hint even if both saw the result.
    const question=op.question && op.question.requestId===op.requestId && acknowledgedRoute(state.draft,op)
      ? op.question : undefined
    const owned=await settle(op,input(),undefined,question)
    if (owned && question) await askAfterMap(question).catch(()=>{})
    if (owned && dispatchId && io.dispatch && role==='NEED' && op.op==='tasks.publish' &&
        op.draftId===id && op.body.draftId===id) {
      void signalMatches(userId,dispatchId,io.session,()=>book.valid(op.draftId),io.dispatch)
    }
    if (!publishes(op.op)) io.invalidate(false)
  }
  async function execute(op:Journal, mode:SendMode,allowMap=false,approval?:ServiceApproval) {
    const until = prepareUntil()
    const check = mode!=='new' && mode!=='replay'
    const attempt=++stream
    if (!check || op!==state.pending) {
      lostReads=attempts=0
      set({delayMs:initial.delayMs,recovery:undefined})
    }
    set({pending:op,issue:undefined,unreceived:false,
      progress:check ? 'checking' : op.kind==='change' ? 'saving' : 'sending'})
    if (!check) {
      if (op.kind==='interview') {
        clearTimer()
        restore()
        set({sentId:op.packet.requestId})
      }
      let accepted:boolean
      // Commit the route and current editor together on the device. The
      // caption and photo IDs stay outside the drafts.points request.
      const editor=mode==='new' && role==='NEED' && op.kind==='change' && op.op==='drafts.points'
        ? {input:input()} : undefined
      if (editor) clearTimer()
      try {
        const opening=book.begin(op,mode==='replay',editor)
        const result=op.kind==='interview' ? await beforePost(opening,until) : await opening
        if (result===undefined) {
          // The native write cannot be cancelled. Settle only this unsent
          // request in the same queue, before later edits or submissions.
          if (mode==='new' && op.kind==='interview') {
            void book.settle(op,{...editableFields(op.packet),version:op.packet.version,
              fromServer:!!state.draft,restoredRequestId:op.restoredRequestId}).catch(()=>{})
          } else set({unreceived:true})
          throw io.failure('INTERVIEW_STORAGE')
        }
        accepted=result
      } catch {
        if (mode==='new') {
          set({pending:undefined})
          if (editor) dirty=true
          if (op.kind==='interview') {
            restore({...op.packet,restoredRequestId:op.restoredRequestId})
            dirty = true
          }
        }
        set({issue:io.failure(editor?.input ? 'INTERVIEW_POINT_STORAGE' : 'INTERVIEW_STORAGE')})
        return
      }
      if (!accepted) {
        if (mode==='replay' && op.kind==='interview') return reconcile()
        if (editor) restore({text:state.text})
        set({pending:undefined,issue:io.failure(editor ? 'STALE' : 'INTERVIEW_DRAFT'),loadFailed:true})
        return
      }
    }
    const release = check ? undefined : book.claim(op)
    if (!check && !release) {
      set({issue:io.failure('INTERVIEW_UNKNOWN',true)})
      return
    }
    try {
      if (op.kind==='interview') await turn(op,mode,attempt,until,allowMap)
      else await change(op,check,approval)
    } finally {
      release?.()
      if (attempt===stream) hidePreview()
    }
  }
  async function run(action:()=>Promise<void>) {
    if (!alive || running) return
    running = true
    try { await action() }
    catch (error) {
      if (state.pending?.kind==='interview') {
        const transient=state.progress==='checking' && fault(error) && error.code==='NETWORK'
        const recovery=transient ? (++lostReads<=3 ? 'network' : 'reconnect') : undefined
        set({issue:fault(error) && error.code==='INTERVIEW_STORAGE' ? error : io.failure('INTERVIEW_UNKNOWN',true),
          recovery,...(transient && {delayMs:Math.min(9000,initial.delayMs*2**(lostReads-1))})})
      } else if (state.pending) set({issue:error,unreceived:state.pending.op!=='drafts.photos' && !publishes(state.pending.op)})
      else set({issue:error,loadFailed:true})
    } finally {
      running = false
      // A sign-out or deletion can revoke this scope during journal I/O,
      // after saved() verified the server response but before we unlock.
      if (!state.removed && !book.valid(id)) {
        clearTimer()
        state = initial
        set({progress:'idle',loadFailed:true,issue:io.failure('INTERVIEW_DRAFT')})
      } else set({progress:'idle'})
    }
  }
  async function load(reconciled?:{verified?:Draft}) {
    const version=state.draft?.version
    clearTimeout(timer)
    lostReads=attempts=0
    set({progress:'loading',loadFailed:false,issue:undefined,recovery:undefined,delayMs:initial.delayMs})
    let entry
    try { entry = await book.load(id || undefined) }
    catch (error) {
      if (!book.valid(id || undefined)) discardEditor()
      throw io.failure(error instanceof Error && error.message==='INTERVIEW_DRAFT' ? 'INTERVIEW_DRAFT' : 'INTERVIEW_STORAGE')
    }
    if (!alive) return
    id = id || entry?.id || io.uuid()
    if (!active()) {
      discardEditor()
      throw io.failure('INTERVIEW_DRAFT')
    }
    const op = entry?.operation
    const fields = entry?.input
    // A named conversation in history can still be an unsent first message.
    if (!state.draft && !state.pending && fields && !fields.fromServer && fields.version===0) serverId=undefined
    if (op) {
      if (dirty) discardEditor()
      set({pending:op})
      // Another turn is now in flight. Its own status timer can check it.
      // Never follow a stale retry into a send or a chain of receipt reads.
      if (reconciled && op.kind==='interview') return
      if (op.kind==='interview' && op.packet.version>0) {
        const current = await refresh().catch(()=>undefined)
        const known = current && restoredOutcome(current,op.packet)
        if (known) return execute(op,known)
      }
      if (op.kind==='change') restore(fields)
      return execute(op,'check')
    }
    const server = !!(state.draft || state.pending || serverId===id || fields?.fromServer)
    let current:Draft|undefined
    if (server) {
      try {
        const verified = reconciled?.verified
        current = verified && verified.version >= (fields?.version ?? 0) ? saved(verified) : await refresh()
      }
      catch (error) {
        // A deleted conversation on another device must not hijack every
        // subsequent visit to an empty /nova route.
        if (!book.valid(id) || (fault(error) && error.code==='UNAVAILABLE')) {
          discardEditor()
          set({draft:undefined})
          if (book.valid(id)) await book.detach(id)
        }
        throw error
      }
    }
    set({pending:undefined,unreceived:false})
    if (entry?.question && current) await askAfterMap(entry.question,true).catch(()=>{})
    if (current?.stage==='PUBLISHED') {
      discardEditor()
      if (fields) await book.compose(id)
      return
    }
    if (fields?.fromServer && current && current.version<fields.version) throw io.failure('INTERVIEW_DRAFT')
    const other = activeTurn(current)
    // A failed vault write leaves the newest input only in this controller.
    // Retry the local write after checking ownership and the same revision.
    if (dirty) {
      if (version===current?.version && active()) {
        set({issue:undefined})
        await flush(true)
        if (!other || state.loadFailed || !active()) return
        if (dirty) {
          set({loadFailed:true})
          return
        }
      } else {
        discardEditor()
        if (!other && fields?.version!==current?.version) return
      }
    }
    if (other) {
      set({pending:{kind:'interview',packet:other,watchOnly:true}})
      return
    }
    await restoreJournal(fields)
  }
  function resolvePhotos(shown:Pick<State,'draft'|'heldPhotos'>,keep:boolean) {
    const {draft,heldPhotos}=state
    if (!active() || running || state.progress!=='idle' || state.pending || state.published || state.loadFailed ||
        !draft || !heldPhotos || draft!==shown.draft || heldPhotos!==shown.heldPhotos) return
    return run(async()=>{
      set({progress:'saving'})
      const next:Input|undefined=keep || state.text ? {text:state.text,fromServer:true,version:draft.version,
        ...(keep && {chatMediaIds:heldPhotos.ids})} : undefined
      try {
        if (!await book.compose(id,next,heldPhotos.source)) return reconcile()
      } catch {
        set({issue:io.failure('INTERVIEW_STORAGE')})
        return
      }
      if (active()) {
        restore(next)
        set({issue:undefined})
      }
    })
  }
  // A native edit, a tap or a transcript can arrive in the same render.
  // Both dispatch and its editable fallback belong to the displayed input.
  type Editor = Pick<State,'text'|'focus'|'chatMediaIds'|'draft'>
  function currentEditor(shown:Editor) {
    return shown.text===state.text && shown.focus===state.focus &&
      shown.chatMediaIds===state.chatMediaIds && shown.draft?.version===state.draft?.version &&
      shown.draft?.id===state.draft?.id
  }
  function send(text:string,focus?:InterviewFocus,locationAllowed=false,offerAddress=false,shown?:Editor) {
    if (shown && !currentEditor(shown)) return
    const chatMediaIds=state.chatMediaIds ?? []
    const withPhotos = role==='NEED' && chatMediaIds.length>0
    if (!active() || running || state.pending || state.loadFailed || state.published || state.progress!=='idle' ||
        state.heldPhotos || outdatedProfile(state.draft) || (!text.trim() && !withPhotos)) return
    const op:Journal = {kind:'interview',packet:{
      draftId:id,role,requestId:io.uuid(),text:text.trim(),version:state.draft?.version ?? 0,focus,
      ...(withPhotos ? {chatMediaIds:[...chatMediaIds]} : {}),
      ...(role==='NEED' && locationAllowed ? {locationAllowed:true,inlineLookup:true,mapAck:true as const} : {}),
      ...(role==='NEED' && offerAddress && !locationAllowed ? {offerAddress:true} : {}),
    }}
    // Carry only the identity of the unchanged editor while resending.
    // It belongs to this device's journal and never to the wire packet.
    if (state.restoredRequestId && state.text===op.packet.text && state.focus===focus)
      op.restoredRequestId=state.restoredRequestId
    return run(()=>execute(op,'new'))
  }
  function mutate(op:Mutation,params:Record<string,unknown>={},approval?:ServiceApproval,shown?:Draft) {
    // A late tap belongs to the displayed revision. Never stamp it with a newer version.
    if (shown && state.draft!==shown) return
    // Local edits hide the review but do not advance the server revision.
    if (shown && publishes(op) && (state.text.trim() || state.focus || state.chatMediaIds?.length)) return
    if (publishes(op) && unansweredReview(state.draft)) return
    if (!active() || running || state.pending || state.loadFailed || state.progress!=='idle' ||
        (publishes(op) && state.published) || ((state.heldPhotos || outdatedProfile(state.draft)) && op!=='drafts.remove')) return
    const body = {...params,...(publishes(op) ? {draftId:id} : {id}),version:state.draft?.version ?? 0}
    return run(async ()=>{
      if (role!=='NEED' || op!=='drafts.points') await flush()
      if (state.loadFailed) return
      const requestId=io.uuid()
      const turnId=state.draft?.facts.mapNext?.turnId
      const api=io.confirmedMap
      const question=role==='NEED' && op==='drafts.points' && turnId && api?.canSend()
        ? {requestId,version:body.version+1,turnId,sessionId:api.sessionId,until:Date.now()+5*60_000} : undefined
      await execute({kind:'change',op,body,draftId:id,requestId,...(question && {question})},'new',false,approval)
    })
  }
  const checkAgain = (shown:Pick<State,'pending'>=state) => run(async ()=>{
    if (active() && state.pending && shown.pending===state.pending) await execute(state.pending,'check')
  })
  // Typing replaces the React subscription, not the read already in flight.
  let checkingMap:{mapRead:State['mapRead'];draft:Draft;read:Promise<Draft|undefined>}|undefined
  const watchReceipt=(shown:State,network:Connectivity,visible:()=>boolean)=>{
    const {mapRead,draft}=shown
    if (mapRead && draft && !shown.pending && shown.progress==='idle' && !shown.loadFailed) {
      const current=()=>visible() && active() && !running && !state.pending && state.draft===draft &&
        state.mapRead===mapRead && !state.loadFailed
      return waitForReceipt(network,Math.max(0,mapRead.at-Date.now()),async()=>{
        if (!current()) return
        if (checkingMap?.mapRead!==mapRead || checkingMap.draft!==draft)
          checkingMap={mapRead,draft,read:io.get(draft.id).catch(()=>undefined)}
        const pending=checkingMap
        const value=await pending.read
        if (checkingMap===pending) checkingMap=undefined
        if (!current()) return
        const status=applyMapRead(draft,mapRead.turnId,value)
        if (status==='settled') return
        if (status==='stale') set({mapRead:undefined,mapNoReply:undefined})
        else if (mapRead.at<mapRead.last && Date.now()<mapRead.last)
          set({mapRead:{...mapRead,at:mapRead.last}})
        else set({mapRead:undefined,mapNoReply:mapRead.turnId})
      },mapRead.at)
    }
    if (shown.pending?.kind!=='interview' || shown.progress!=='idle' || shown.unreceived ||
        (shown.issue && !shown.recovery)) return
    return waitForReceipt(network,shown.recovery==='reconnect'?undefined:shown.delayMs,()=>{
      if (visible() && active() && state===shown) void checkAgain(shown)
    })
  }
  // Bind the action to the button the user actually saw. A late status
  // event must never upgrade a stale "check" tap into a paid resubmission.
  const retry = (shown:Pick<State,'pending'|'unreceived'>=state,allowMap=false,approval?:ServiceApproval) => run(async ()=>{
    if (shown.pending!==state.pending) return
    if (state.pending) {
      const replay=shown.unreceived && state.unreceived &&
        (state.pending.kind!=='interview' || !outdatedProfile(state.draft))
      return execute(state.pending,replay ? 'replay' : 'check',allowMap,approval)
    }
    await load()
  })
  function fresh() {
    id=io.uuid()
    serverId=undefined
    attempts=lostReads=0
    stream++
    clearTimer()
    state=initial
  }
  const canStartConversation = () => active() && !running && state.progress==='idle' && !state.pending &&
    !state.loadFailed && !state.removed && !!(state.draft || state.text.trim() || state.chatMediaIds?.length)
  async function newConversation(shown:State=state) {
    if (shown!==state || !canStartConversation()) return false
    let started=false
    await run(async ()=>{
      // A restored editor may show only the safe subset of an older
      // revision. Switching must not rewrite that unedited vault entry.
      const editor=dirty || writing ? {input:input()} : undefined
      clearTimer()
      set({progress:'saving'})
      try {
        if (!await book.archive(id,editor)) {
          set({loadFailed:true,issue:io.failure('STALE')})
          return
        }
      } catch {
        dirty=!!editor
        set({issue:io.failure('INTERVIEW_SWITCH')})
        return
      }
      if (!active()) return
      fresh()
      started=true
    })
    return started
  }
  const startNew = (shown:Pick<State,'pending'>=state) => run(async ()=>{
    const op=state.pending
    if (!active() || !uncertain() || shown.pending!==op || op?.kind!=='interview') return
    try {
      if (!op.watchOnly && !await book.detach(id,op)) return reconcile()
    } catch {
      set({issue:io.failure('INTERVIEW_SWITCH',true)})
      return
    }
    if (!active()) return
    fresh()
  })
  const uncertain = () => state.progress==='idle' && state.pending?.kind==='interview' &&
    (!!state.issue || state.unreceived)
  return {
    subscribe(listener:()=>void) { listeners.add(listener); return ()=>{ listeners.delete(listener) } },
    snapshot:()=>state,
    mount() {
      alive = true
      void run(load)
      return ()=>{ alive = false; hidePreview(); void flush() }
    },
    flush,hidePreview,
    refocus:()=>run(load),
    uncertain,checkAgain,watchReceipt,resumeConfirmedMap,retry,startNew,canStartConversation,newConversation,send,mutate,resolvePhotos,
    write:(next:string|((previous:string)=>string),restoredRequestId?:string,shown?:Editor) => {
      if (shown && !currentEditor(shown)) return false
      const text=typeof next==='function' ? next(state.text) : next
      if (restoredRequestId) {
        const failed=interruptedEdit(state.draft)
        if (state.text || state.focus || state.chatMediaIds?.length ||
            failed?.requestId!==restoredRequestId || failed.text!==text) return false
        return edit({text,focus:failed.focus,restoredRequestId})
      }
      return edit({text})
    },
    correct:(next?:InterviewFocus|((previous:InterviewFocus|undefined)=>InterviewFocus|undefined)) =>
      edit({focus:typeof next==='function' ? next(state.focus) : next}),
    addChatPhotos:(batch:readonly string[]) => {
      if (role!=='NEED') return false
      const before=state.chatMediaIds ?? []
      const next=pendingPhotos(before,batch)
      return next.length>before.length && edit({chatMediaIds:next})
    },
    removeChatPhoto:(id:string) => {
      if (role!=='NEED' || !state.chatMediaIds?.includes(id)) return false
      const next=state.chatMediaIds.filter(item=>item!==id)
      return edit({chatMediaIds:next.length ? next : undefined})
    },
    dismiss:()=>{ if (!state.pending && !state.loadFailed) set({issue:undefined}) },
  }
}
