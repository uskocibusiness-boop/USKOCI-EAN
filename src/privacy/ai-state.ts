export const aiScopes = ['assistant','voice','photos','questions'] as const
export type AiScope = typeof aiScopes[number]

type Store = {
  getItem(key:string):Promise<string|null>
  setItem(key:string,value:string):Promise<void>
  removeItem(key:string):Promise<void>
}
type State = { ready:boolean; busy:boolean; failed:boolean; grants:readonly AiScope[] }

function parse(raw:string|null):AiScope[] {
  if (!raw) return []
  const values:unknown=JSON.parse(raw)
  if (!Array.isArray(values) || values.some(scope=>!aiScopes.includes(scope)) ||
      (values.includes('voice') && !values.includes('assistant'))) return []
  return aiScopes.filter(scope=>values.includes(scope))
}

// A voice-first prompt describes both the stream and the subsequent turn.
// Turning off assistant access also removes permission to dictate into it.
function nextGrants(grants:readonly AiScope[],scope:AiScope,allow:boolean) {
  const next=new Set(grants)
  if (allow) {
    if (scope==='voice') next.add('assistant')
    next.add(scope)
  } else {
    if (scope==='assistant') next.delete('voice')
    next.delete(scope)
  }
  return aiScopes.filter(item=>next.has(item))
}

export function aiChoices(vault:Store,owner:string) {
  if (!owner) throw Error('NO_OWNER')
  const key='uskoci.ai.v1.'+owner
  const listeners=new Set<()=>void>()
  let state:State={ready:false,busy:false,failed:false,grants:[]}
  const publish=(next:State)=>{ state=next;listeners.forEach(listener=>listener()) }
  const allowed=(scope:AiScope)=>state.grants.includes(scope)
  const write=(grants:readonly AiScope[])=>grants.length ? vault.setItem(key,JSON.stringify(grants)) : vault.removeItem(key)
  let erasePending=false

  async function load() {
    if (state.busy || (state.ready && !state.failed)) return
    publish({...state,busy:true})
    try {
      // Never restore an older grant after its removal failed on this device.
      if (erasePending) { await vault.removeItem(key);erasePending=false }
      const grants=parse(await vault.getItem(key))
      publish({ready:true,busy:false,failed:false,grants})
    } catch { publish({ready:true,busy:false,failed:true,grants:[]}) }
  }

  async function change(scope:AiScope,allow:boolean,current:()=>boolean=()=>true) {
    if (!state.ready || state.busy || !aiScopes.includes(scope) || !current()) return false
    if (allowed(scope)===allow) return true
    const before=state.grants
    const grants=nextGrants(before,scope,allow)
    // Withdrawal takes effect immediately. Grant only after durable storage.
    publish({...state,busy:true,failed:false,grants:allow ? before : grants})
    let restoring=false
    try {
      await write(grants)
      if (allow && !current()) {
        // The prompt was cancelled while native storage was busy.
        restoring=true
        await write(before)
        publish({ready:true,busy:false,failed:false,grants:before})
        return false
      }
      erasePending=false
      publish({ready:true,busy:false,failed:false,grants})
      return true
    } catch {
      if (!allow || restoring) {
        // If an update failed, prefer asking again to resurrecting any grant.
        erasePending=true
        try { await vault.removeItem(key);erasePending=false } catch { /* offer a retry */ }
      }
      publish({ready:true,busy:false,failed:true,grants:allow && !restoring ? before : []})
      return false
    }
  }
  return {
    snapshot:()=>state,allowed,load,change,
    // Observe only the first read already in progress. A later opt-in
    // must never revive an old map receipt.
    pendingAssistant() {
      if (state.ready || !state.busy) return
      return new Promise<boolean>(resolve=>{
        const settle=()=>{
          if (!state.ready) return
          listeners.delete(settle)
          resolve(allowed('assistant'))
        }
        listeners.add(settle)
      })
    },
    subscribe(listener:()=>void) {
      listeners.add(listener)
      return ()=>{ listeners.delete(listener) }
    },
  }
}
