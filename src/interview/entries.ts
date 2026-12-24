import type { InterviewFocus, PendingTurn, Role } from './models.ts'
import type { PendingRoute } from './route-memory.ts'

export type Mutation = 'drafts.points' | 'drafts.photos' | 'work.accept' | 'tasks.publish' | 'drafts.remove'
// Only the existing receipt can resume a question. Never keep accepted pins,
// the editor, or a bearer token here. The account and draft are the vault key.
export type MapTicket = { requestId:string; version:number; turnId:string; sessionId:string; until:number }
export type Journal =
  | { kind:'interview'; packet:PendingTurn; watchOnly?:boolean; restoredRequestId?:string }
  | { kind:'change'; draftId:string; requestId:string; op:Mutation; body:Record<string,unknown>; question?:MapTicket }

// With no acknowledged revision there may be no link to this conversation
// in server history. The device's pointer may be the only way back.
export function unconfirmedFirstTurn(op:Journal) {
  return op.kind==='interview' && !op.watchOnly && op.packet.version===0 ? op.packet : undefined
}

// Local provenance only. A restored editor is neither a new send nor a
// permission to repeat the failed request.
export type Fields = { text:string; focus?:InterviewFocus; chatMediaIds?:string[]; restoredRequestId?:string }
export type Input = Fields & { version:number; fromServer:boolean }
export type LocalConversation = {id:string;role:Role;at:number;title:string;waiting:boolean}
type Entry = { operation?:Journal; question?:MapTicket; input?:Input; route?:PendingRoute; at:number }
type Store = {
  getItem(key:string):Promise<string|null>
  setItem(key:string,value:string):Promise<void>
  removeItem(key:string):Promise<void>
  withDraftHeaders?<T>(work:()=>Promise<T>):Promise<T>
}
type Account = { deleted:Set<string>; sending:Set<string> }
type Index = { id:string; at:number; localFirst?:boolean }[]
function localFirst(entry:Omit<Entry,'at'>) {
  return entry.operation ? !!unconfirmedFirstTurn(entry.operation)
    : !!entry.input && !entry.input.fromServer && entry.input.version === 0
}
const validId = (id:string) => typeof id === 'string' && /^[a-zA-Z0-9_-]{1,80}$/.test(id) && id !== 'last' && id !== 'index'
const idOf = (op:Journal) => op.kind === 'interview' ? op.packet.draftId : op.draftId
const requestOf = (op:Journal) => op.kind === 'interview' ? op.packet.requestId : op.requestId

// SecureStore serializes individual values. Compare + replace is one operation
// here too, even when /nova and a second screen both have this draft open.
export function createEntries(store:Store, now = Date.now) {
  const accounts = new Map<string,Account>()
  let tail = Promise.resolve()
  type Autosave = {owner:object;id:string;input:Input;result:Promise<boolean>}
  let waiting:Autosave|undefined
  function queue<T>(work:()=>Promise<T>) {
    waiting=undefined
    // Reuse only single-use draft pointers within this serialized operation,
    // including edits queued just before the outgoing receipt.
    const next = tail.then(()=>store.withDraftHeaders ? store.withDraftHeaders(work) : work())
    tail = next.then(()=>{},()=>{})
    return next
  }
  const expired = (at:number) => !Number.isFinite(at) || now()-at >= 24 * 3600_000

  function scope(userId:string, role:Role) {
    const account = accounts.get(userId) ?? { deleted:new Set<string>(), sending:new Set<string>() }
    accounts.set(userId,account)
    const prefix = 'draft.' + userId + '.' + role + '.'
    // Each open conversation owns a scope. With the same server revision,
    // another screen can still have replaced a caption or removed a photo.
    let seen:{id:string;input:Input}|undefined
    const remember=(id:string,input?:Input)=>{seen=input?{id,input}:undefined}
    const valid = (id?:string) => accounts.get(userId) === account &&
      (!id || (validId(id) && !account.deleted.has(id)))
    const index = async ():Promise<Index> => {
      const raw = await store.getItem(prefix+'index')
      const list:Index = raw ? JSON.parse(raw) : []
      if (!Array.isArray(list) || list.some(item=>!validId(item.id))) throw Error('INTERVIEW_STORAGE')
      return list
    }
    async function read(id:string) {
      const raw = await store.getItem(prefix+id)
      if (!raw) return
      const entry:Entry = JSON.parse(raw)
      const op = entry.operation
      if (op && (idOf(op) !== id || !validId(requestOf(op)) ||
        (op.kind === 'interview' ? op.packet.role !== role || typeof op.packet.text !== 'string' :
          op.kind !== 'change' || (op.body.id ?? op.body.draftId) !== id))) throw Error('INTERVIEW_STORAGE')
      if (entry.input && (typeof entry.input.text !== 'string' || !Number.isInteger(entry.input.version)))
        throw Error('INTERVIEW_STORAGE')
      if (!op && !entry.input && !entry.route && !entry.question) throw Error('INTERVIEW_STORAGE')
      return entry
    }
    async function unpin(id:string) {
      if (await store.getItem(prefix+'last') === id) await store.removeItem(prefix+'last')
    }
    async function drop(id:string) {
      await store.removeItem(prefix+id)
      if (seen?.id===id) seen=undefined
      await unpin(id)
      const list = await index()
      if (list.some(item=>item.id===id)) await store.setItem(prefix+'index',JSON.stringify(list.filter(item=>item.id!==id)))
    }
    async function put(id:string, data:Omit<Entry,'at'>, pin=true, at=now()) {
      if (data.route && !(data.route.until>now())) delete data.route
      if (data.question && !(data.question.until>now())) delete data.question
      if (!data.operation && !data.input && !data.route && !data.question) return drop(id)
      const [known,previous] = await Promise.all([index(),pin ? store.getItem(prefix+'last') : null])
      const list = known.filter(item=>item.id!==id)
      const first = localFirst(data)
      let replace = pin && previous !== id
      // History can reopen a named draft. For an unsent first turn, this
      // pointer can be the only path back after the app process disappears.
      if (replace && !first && previous && valid(previous)) {
        let prior = list.find(item=>item.id===previous)
        if (prior?.localFirst === undefined) {
          // Upgrade older entries once, without rereading a long draft on every edit.
          const entry = await read(previous)
          if (entry) {
            if (!prior) {
              prior={id:previous,at:entry.at}
              list.push(prior)
            }
            prior.localFirst=localFirst(entry)
          }
        }
        if (prior?.localFirst && !expired(prior.at)) replace=false
      }
      // Index first so even an interrupted write remains discoverable on sign-out.
      await store.setItem(prefix+'index',JSON.stringify([...list,{id,at,localFirst:first}]))
      if (!data.operation && !data.input) await unpin(id)
      else if (replace) await store.setItem(prefix+'last',id)
      await store.setItem(prefix+id,JSON.stringify({...data,at}))
      remember(id,data.input)
    }
    return {
      valid,
      // The first message may exist only on this device. Read its title on
      // demand, never copy it into the index or the server's query cache.
      localConversations: () => queue(async () => {
        const rows:LocalConversation[]=[]
        if (!valid()) return rows
        for (const {id,at,localFirst:first} of await index()) {
          if (first===false || expired(at) || !valid(id)) continue
          const entry=await read(id)
          if (!entry || expired(entry.at) || !localFirst(entry)) continue
          const packet=entry.operation && unconfirmedFirstTurn(entry.operation)
          const source=packet || entry.input
          if (!source || (!source.text.trim() && !source.chatMediaIds?.length)) continue
          rows.push({id,role,at:entry.at,title:source.text.trim().slice(0,100),waiting:!!packet})
        }
        return rows.filter(row=>valid(row.id))
      }),
      removeLocal: ({id,at}:LocalConversation) => queue(async () => {
        if (!valid(id)) return false
        const entry=await read(id)
        // The user may have sent this message since opening history.
        if (!valid(id) || !entry || entry.at!==at || entry.operation || !localFirst(entry)) return false
        await drop(id)
        account.deleted.add(id)
        return true
      }),
      claimQuestion(id:string,question:MapTicket) {
        const key='map:'+question.requestId
        if (role!=='NEED' || !valid(id) || account.sending.has(key)) return
        account.sending.add(key)
        return () => { account.sending.delete(key) }
      },
      claim(op:Journal) {
        const request = requestOf(op)
        if (!valid(idOf(op)) || account.sending.has(request)) return
        account.sending.add(request)
        return () => { account.sending.delete(request) }
      },
      load: (named?:string) => queue(async () => {
        if (!valid(named)) throw Error('INTERVIEW_DRAFT')
        const [list,last] = await Promise.all([index(),store.getItem(prefix+'last')])
        const id = named || last
        for (const item of list) if (expired(item.at) && item.id !== id) await drop(item.id)
        if (!id) return
        if (!valid(id)) throw Error('INTERVIEW_DRAFT')
        const entry = await read(id)
        remember(id,entry?.input)
        if (!entry || expired(entry.at)) {
          if (entry || last===id) await drop(id)
          return
        }
        // Older versions indexed only the most recent receipt. Track it
        // before a subsequent draft can replace or detach that pointer.
        if (!list.some(item=>item.id===id)) {
          const live = list.filter(item=>!expired(item.at))
          await store.setItem(prefix+'index',JSON.stringify([...live,{id,at:entry.at,localFirst:localFirst(entry)}]))
        }
        // An unfinished map is not a pending mutation or a new conversation.
        if (entry.operation || entry.input || (named && entry.question)) {
          const {route:_,...receipt}=entry
          return {id,...receipt}
        }
      }),
      route: (id:string) => queue(async () => {
        if (role!=='NEED' || !valid(id)) return
        const entry=await read(id)
        if (!valid(id) || !entry?.route) return
        if (entry.route.until>now() && !expired(entry.at)) return entry.route
        await put(id,{operation:entry.operation,input:entry.input,question:entry.question},false,entry.at)
      }),
      saveRoute: (id:string,version:number,route?:PendingRoute) => queue(async () => {
        if (role!=='NEED' || !valid(id) || (route && (route.id!==id || route.version!==version))) return false
        const entry=await read(id)
        if (!valid(id) || (entry?.route && entry.route.version>version) ||
            (entry?.input && entry.input.version>version)) return false
        // A local pin must never renew the lifetime of an older receipt.
        if (entry?.route || route) await put(id,{operation:entry?.operation,input:entry?.input,question:entry?.question,route},false,
          entry?.operation || entry?.input ? entry.at : now())
        return valid(id)
      }),
      compose: (id:string, input?:Input, expected?:Input) => {
        // Only adjacent text snapshots in this editor may share a pending
        // write. A read, receipt, another screen or a started write ends it.
        const typing=input && !expected
        if (typing && waiting?.owner===valid && waiting.id===id &&
            waiting.input.chatMediaIds===input.chatMediaIds && waiting.input.focus===input.focus &&
            waiting.input.restoredRequestId===input.restoredRequestId &&
            waiting.input.version===input.version && waiting.input.fromServer===input.fromServer) {
          waiting.input=input
          return waiting.result
        }
        let slot:Autosave|undefined
        const result=queue(async () => {
          if (waiting===slot) waiting=undefined
          const latest=slot?.input ?? input
          if (!valid(id)) return false
          const current = await read(id)
          if (current?.operation || (latest && current?.input && latest.version < current.input.version)) return false
          // A second screen may have removed or replaced these private photos.
          if (expected && (!current || expired(current.at) || JSON.stringify(current.input)!==JSON.stringify(expected))) return false
          if (latest || current) await put(id,{input:latest,route:current?.route,question:current?.question})
          return true
        })
        if (typing) waiting=slot={owner:valid,id,input,result}
        return result
      },
      begin: (op:Journal, replay=false, editor?:{input:Input|undefined}) => queue(async () => {
        const id = idOf(op)
        if (!valid(id) || (op.kind==='interview' && (op.watchOnly || op.packet.role!==role))) return false
        const existing = await read(id)
        if (replay) return !!existing?.operation && !expired(existing.at) &&
          JSON.stringify(existing.operation) === JSON.stringify(op)
        if (existing?.operation) return false
        if (editor) {
          if (role!=='NEED' || op.kind!=='change' || op.op!=='drafts.points' ||
              (existing?.input && existing.input.version>Number(op.body.version)) ||
              (editor.input && editor.input.version!==op.body.version) ||
              JSON.stringify(existing?.input)!==JSON.stringify(seen?.id===id ? seen.input : undefined)) return false
        }
        const route=existing?.route
        if (route && op.kind==='interview' && op.packet.version===route.version)
          route.continuation=op.packet.requestId
        const input=editor ? editor.input : existing?.input
        await put(id,{operation:op,input:op.kind==='change' ? input : undefined,route})
        return valid(id)
      }),
      settle: (op:Journal, input?:Input, question?:MapTicket) => queue(async () => {
        const id = idOf(op)
        if (!valid(id)) return false
        const entry=await read(id)
        const current = entry?.operation
        if (!current || requestOf(current) !== requestOf(op) || current.kind !== op.kind) return false
        await put(id,{input,route:entry?.route,question},false)
        return true
      }),
      finishQuestion: (id:string,question:MapTicket) => queue(async () => {
        if (role!=='NEED' || !valid(id)) return false
        const entry=await read(id)
        if (!valid(id) || !entry?.question || entry.operation ||
            entry.question.requestId!==question.requestId) return false
        // Consume before the sole recovery attempt. Preserve newer edits.
        await put(id,{input:entry.input,route:entry.route},false,entry.at)
        return valid(id)
      }),
      // Save even if the debounce timer or a previous write is still in
      // flight. A newer editor or a receipt on another screen always wins.
      archive: (id:string,editor?:{input:Input|undefined}) => queue(async ()=>{
        if (!valid(id)) return false
        const current=await read(id)
        const stored=JSON.stringify(current?.input)
        if (!valid(id) || current?.operation || stored!==JSON.stringify(seen?.id===id ? seen.input : undefined)) return false
        if (editor && stored!==JSON.stringify(editor.input))
          await put(id,{input:editor.input,route:current?.route,question:current?.question},false)
        await unpin(id)
        return valid(id)
      }),
      detach: (id:string, expected?:Journal) => queue(async ()=>{
        if (!valid(id)) return false
        if (expected) {
          // A second screen may already have settled this request and
          // restored its text or saved another one under the same draft.
          const current=(await read(id))?.operation
          if (!valid(id) || !current || JSON.stringify(current)!==JSON.stringify(expected)) return false
        }
        await unpin(id)
        return true
      }),
      forget: (id:string) => {
        if (!valid(id)) return Promise.resolve()
        account.deleted.add(id)
        return queue(()=>drop(id))
      },
      erase: async () => {
        const last = await store.getItem(prefix+'last')
        const ids = new Set((await index()).map(item=>item.id))
        // Includes the previous application's single unindexed pending receipt.
        if (last && validId(last)) ids.add(last)
        await Promise.all([...ids].map(id=>store.removeItem(prefix+id)))
        await store.removeItem(prefix+'index')
        await store.removeItem(prefix+'last')
      },
    }
  }
  function forgetAccount(userId:string) {
    const roles = (['NEED','WORKER'] as const).map(role=>scope(userId,role))
    // Revoke first. A delayed unmount, timer or acknowledgement must not recreate the entry.
    accounts.delete(userId)
    return queue(async () => { await Promise.all(roles.map(role=>role.erase())) })
  }
  return {scope,forgetAccount}
}
