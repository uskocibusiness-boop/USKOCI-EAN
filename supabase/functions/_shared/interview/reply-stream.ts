import { privacyReason } from '../moderation/privacy.ts'
import { rememberQueries, repeatsStop } from './map-search.ts'
import { clean } from './text.ts'
import type { InterviewFacts, Role } from './types.ts'

// An ordinary question precedes the draft fields on the wire. Never forward
// JSON fragments, unfinished strings, alternative map outcomes or a decision
// to publish. Unrecognized orders simply take the normal receipt-only path.
const question=/^\s*\{\s*"intent"\s*:\s*"(TALK|FIND|REQUEST|OFFER|UNCLEAR)"\s*,\s*"status"\s*:\s*"ASK"\s*,\s*("map"\s*:\s*null\s*,\s*)?"reply"\s*:\s*("(?:[^"\\]|\\.)*")\s*[,}]/
type Context={role:Role;facts?:InterviewFacts}
export function questionPreview({role,facts}:Context, show:(text:string)=>void) {
  let closed=false
  return (raw:string)=>{
    if (closed || raw.length>32768) return
    const match=question.exec(raw)
    if (!match) return
    closed=true
    // A greeting or detour cannot launch a job search. For a task request,
    // wait for an explicit no-map decision or the validated final receipt.
    const [,intent,noMap,quoted]=match
    if (facts?.pendingStreet || (role==='NEED' ? intent==='REQUEST' && !noMap : !!noMap)) return
    let reply:string
    try { reply=JSON.parse(quoted!) } catch { return }
    if (!clean(reply.replace(/\r?\n/g,' '),4000) || privacyReason(reply,'assistant')) return
    const names=new Set<string>()
    rememberQueries(facts,names,true)
    if (repeatsStop(reply,names)) return
    show(reply)
  }
}

// One authenticated POST, one reservation, one durable outcome. A disconnected
// reader stops output only. Finishing the same turn is important for recovery.
export function streamTurn(context:Context, process:(preview:(text:string)=>void)=>Promise<Response>,
  failure:(error:unknown)=>Response) {
  let connected=true
  const body=new ReadableStream<Uint8Array>({
    start(controller) {
      const encode=new TextEncoder()
      const emit=(record:unknown)=>{
        if (connected) controller.enqueue(encode.encode(JSON.stringify(record)+'\n'))
      }
      const preview=questionPreview(context,text=>emit({type:'preview',text}))
      async function run() {
        try {
          const response=await process(preview).catch(failure)
          if (!connected) return
          const value=await response.json()
          emit(response.ok?{type:'result',value}:{type:'error',status:response.status,value})
        } catch {
          emit({type:'error',status:503,value:{error:'SERVICE_UNAVAILABLE'}})
        } finally {
          if (connected) controller.close()
        }
      }
      const done=run()
      const runtime=(globalThis as {EdgeRuntime?:{waitUntil?:(pending:Promise<void>)=>void}}).EdgeRuntime
      runtime?.waitUntil?.(done)
    },
    cancel() { connected=false },
  })
  return new Response(body,{headers:{
    'Content-Type':'application/x-ndjson; charset=utf-8',
    'Cache-Control':'private, no-store, no-transform',
    'X-Content-Type-Options':'nosniff',
    'X-Accel-Buffering':'no',
  }})
}
