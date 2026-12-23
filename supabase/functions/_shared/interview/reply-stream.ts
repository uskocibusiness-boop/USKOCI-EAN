import { privacyReason } from '../moderation/privacy.ts'
import { rememberQueries, repeatsStop } from './map-search.ts'
import { clean } from './text.ts'
import type { InterviewFacts, Role } from './types.ts'

// The provider may put the changes before its question. Close just this
// string and the root object. A nested field, quoted example or unfinished
// value cannot form a complete envelope and must never become a preview.
function questionStart(raw:string,role:Role) {
  const match=/"reply"\s*:\s*"/.exec(raw)
  if (!match) return
  const start=match.index+match[0].length
  let head:Record<string,unknown>
  try { head=JSON.parse(raw.slice(0,start)+'"}') } catch { return }
  if (head?.reply!=='' || head.status!=='ASK' || typeof head.intent!=='string' ||
      !['TALK','FIND','REQUEST','OFFER','UNCLEAR'].includes(head.intent)) return
  // SEARCH/RESUME are objects in the reply slot and cannot match. Never
  // stream the question nested in a tool or any legacy non-null map.
  if ('map' in head && (role!=='NEED'||head.map!==null)) return
  return start
}
type Context={role:Role;facts?:InterviewFacts}

export function questionPreview({role,facts}:Context, show:(text:string)=>void) {
  const names=new Set<string>()
  rememberQueries(facts,names,true)
  let closed=false, shown='', delivered='', count=0, start:number|undefined
  const accept=(raw:string)=>{
    if (closed || facts?.pendingStreet || raw.length>32768) return
    start??=questionStart(raw,role)
    if (!start) return
    let end=start
    while (end<raw.length && raw[end]!=='"') {
      if (raw[end]==='\\') end++
      end++
    }
    const complete=end<raw.length
    if (complete) {
      if (!/^\s*[,}]/.test(raw.slice(end+1))) return
      closed=true
    } else if (names.size || count>=64 || end>raw.length) return
    // JSON.parse rejects incomplete escapes. A later chunk can finish them.
    let text:string
    try { text=JSON.parse('"'+raw.slice(start,end)+'"') } catch { return }
    if (!complete) {
      // Hold the current word and potential contact/address fragments.
      // For a complete question the regular privacy check has all context.
      let cut=text.length
      while (cut>shown.length && !/\s/u.test(text[cut-1]!)) cut--
      if (cut<=shown.length) return
      text=text.slice(0,cut).trimEnd()
      if (/[\d@:/\\#{}[\]\uD800-\uDFFF]/u.test(text)) return
    }
    if (!text.startsWith(shown) || text.length===shown.length || !clean(text.replace(/\r?\n/g,' '),4000) ||
        privacyReason(text,'assistant') || repeatsStop(text,names)) return
    show(text)
    shown=text
    // A closing quote also ends a rejected reply. Only a complete preview
    // that passed the guards can be reused in a correction.
    if (complete) delivered=text
    count++
  }
  return Object.assign(accept,{delivered:()=>delivered,started:()=>!!shown})
}

export type QuestionPreview=ReturnType<typeof questionPreview>

// One authenticated POST, one reservation, one durable outcome. A disconnected
// reader stops output only. Finishing the same turn is important for recovery.
export function streamTurn(context:Context, process:(preview:QuestionPreview)=>Promise<Response>,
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
