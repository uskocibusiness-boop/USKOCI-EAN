import type { Draft, Outcome, PendingTurn } from './models.ts'
import { verifiedTurn } from './recovery.ts'

type Identity = {user:{id:string};access_token:string}
type Fault = {code:string;uncertain?:boolean}
export type Transport = {
  session:()=>Promise<Identity|null>
  send:(packet:PendingTurn, token:string, preview:(text:string)=>void)=>Promise<Outcome>
  status:(requestId:string)=>Promise<Outcome>
  get:(id:string)=>Promise<Draft>
  failure:(code:string,uncertain?:boolean)=>Fault
}
type Receipt =
  | {state:'UNKNOWN'|'SENT'|'STARTED'}
  | {state:'DONE';draft:Draft}
  | {state:'FAILED';draft?:Draft;code?:string}
  | {state:'REJECTED';error:Fault}

// Revoking automatic search must not lose the message or give an old
// manual turn new authority. Keep its original request ID and local journal.
export function withoutSearch(turn:PendingTurn):PendingTurn {
  const {locationAllowed:_,inlineLookup:__,mapAck:___,...manual}=turn
  return manual
}

export function fault(error:unknown):error is Fault {
  return !!error && typeof error === 'object' && 'code' in error && typeof error.code === 'string'
}

// The HTTP deadline starts after the device journal and session are ready.
// Native callbacks can run before overdue timers when JS resumes.
export function prepareUntil() { return Date.now()+50_000 }
export async function beforePost<T>(step:Promise<T>,until:number):Promise<T|undefined> {
  let timer:ReturnType<typeof setTimeout>|undefined
  try {
    const value=await Promise.race([step,new Promise<undefined>(resolve=>{
      timer=setTimeout(()=>resolve(undefined),Math.max(0,until-Date.now()))
    })])
    return Date.now()<until ? value : undefined
  } finally { clearTimeout(timer) }
}

// Only an explicit send reaches the model. A lost acknowledgement can
// trigger one read for that request ID, never an implicit second send.
export async function turnReceipt(
  io:Transport, userId:string, packet:PendingTurn, active:()=>boolean,
  mode:'send'|'manual'|'check'|Outcome, watchOnly=false, checking?:()=>void, preview?:(text:string)=>void,
  until=prepareUntil(),
):Promise<Receipt> {
  const unknown = () => io.failure('INTERVIEW_UNKNOWN',true)
  function requireLive() { if (!active()) throw unknown() }
  const status = async () => {
    requireLive()
    checking?.()
    return io.status(packet.requestId)
  }
  let result:Outcome
  if (mode==='send' || mode==='manual') {
    if (watchOnly) throw unknown()
    requireLive()
    const current = await beforePost(io.session().catch(()=>null),until)
    requireLive()
    if (current===undefined) return {state:'UNKNOWN'}
    if (!current?.access_token || current.user.id !== userId)
      return {state:'REJECTED',error:io.failure('SESSION_EXPIRED')}
    try {
      // A delayed receipt may already exist for the original grant. Narrow
      // the outgoing request only, never the journal used to verify it.
      const wire=mode==='manual' ? withoutSearch(packet) : packet
      result = await io.send(wire,current.access_token,preview ?? (()=>{}))
      if (!result || result.id !== packet.draftId || !['STARTED','SENT','DONE','FAILED'].includes(result.state) ||
          (result.draft && (result.state==='DONE' || result.state==='FAILED') &&
           !verifiedTurn(result.draft,packet,result.state))) throw unknown()
    } catch (error) {
      if (fault(error) && error.uncertain===false &&
          !['INVALID_DRAFT','INTERVIEW_INTERRUPTED','REQUEST_REUSED'].includes(error.code)) {
        return {state:'REJECTED',error}
      }
      result = await status()
    }
  } else result = mode==='check' ? await status() : mode

  if (result?.state==='UNKNOWN' && result.id == null) return {state:'UNKNOWN'}
  if (!result || result.id !== packet.draftId) throw unknown()
  if (result.state==='STARTED' || result.state==='SENT') return {state:result.state}
  if (result.state!=='DONE' && result.state!=='FAILED') throw unknown()
  // FAILED is already a final receipt. A second outage while reading the
  // history must not turn it back into a possibly successful paid request.
  let draft = result.draft
  if (!draft) checking?.()
  if (!draft && result.state==='FAILED') {
    if (active()) draft = await io.get(packet.draftId).catch(()=>undefined)
    if (!draft) return {state:'FAILED',code:result.code}
  }
  if (!draft) {
    requireLive()
    draft = await io.get(packet.draftId)
  }
  if (!draft || !verifiedTurn(draft,packet,result.state,watchOnly)) throw unknown()
  return result.state==='DONE' ? {state:'DONE',draft} : {state:'FAILED',draft,code:result.code}
}
