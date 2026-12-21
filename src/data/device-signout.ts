type Scope = 'local' | 'global' | 'others'
type Binding = {
  detach: (signal:AbortSignal)=>Promise<void>
  resume: ()=>void
  pending?: Promise<void>
  cancel?: ()=>void
}

// Only the active account with push support attaches a device. Never wait for
// an interrupted platform request or allow a late logout to close a new session.
export function deviceSignOut(send:(scope:Scope)=>Promise<void>) {
  let active:Binding|undefined

  function bind(detach:Binding['detach'],resume:Binding['resume']) {
    active?.cancel?.()
    const binding:Binding={detach,resume}
    active=binding
    return () => {
      if (active===binding) active=undefined
      binding.cancel?.()
    }
  }

  async function leave(binding:Binding,scope:Scope) {
    const controller=new AbortController()
    const stopped=new Promise<void>(resolve=>{
      binding.cancel=()=>{ controller.abort();resolve() }
    })
    const timer=setTimeout(()=>binding.cancel?.(),1200)
    try {
      await Promise.race([binding.detach(controller.signal),stopped])
    } catch {
      // Sign-out is still required when the device or network is unavailable.
    } finally {
      clearTimeout(timer)
      binding.cancel=undefined
    }
    try {
      if (active===binding) await send(scope)
    } finally {
      binding.pending=undefined
      if (active===binding) binding.resume()
    }
  }

  function signOut(scope:Scope='local') {
    if (!active || scope==='others') return send(scope)
    return active.pending ??= leave(active,scope)
  }
  return {bind,signOut}
}
