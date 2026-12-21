import type { SupabaseClient } from '@supabase/supabase-js'

type Auth = Pick<SupabaseClient['auth'],'resetPasswordForEmail'|'verifyOtp'|'updateUser'|'signOut'>
type Attempt = { auth:Auth; email:string; verified?:string }
type Outcome = 'SAVED'|'CHECK_SESSIONS'|'UNKNOWN'|'RESTART'

function uncertain(error:unknown) {
  const status=error && typeof error==='object' && 'status' in error ? error.status : null
  return typeof status!=='number' || status<=0 || status===408 || status>=500
}

function correctable(error:unknown) {
  if (!error || typeof error!=='object') return false
  if ('code' in error && (error.code==='weak_password' || error.code==='same_password')) return true
  return 'status' in error && error.status===429
}

// Keep even the PKCE verifier for /recover off the regular login client's
// storage. A six-digit code can start a fresh in-memory attempt after restart.
export function createRecovery(create:()=>Auth) {
  let pending:Attempt|undefined
  let epoch=0
  function cancel() {
    const old=pending
    epoch++
    pending=undefined
    if (old?.verified) void old.auth.signOut({scope:'local'}).catch(()=>{})
  }
  function attempt(email:string) {
    if (!pending || pending.email!==email || pending.verified) {
      cancel()
      pending={auth:create(),email}
    }
    return pending
  }
  async function request(email:string) {
    const current=attempt(email)
    try {
      const result=await current.auth.resetPasswordForEmail(email)
      if (result.error) throw result.error
      return true
    } catch (error) {
      if (uncertain(error)) return false
      throw error
    }
  }
  async function verify(email:string,token:string) {
    const current=attempt(email)
    const result=await current.auth.verifyOtp({email,token,type:'recovery'})
    if (result.error) throw result.error
    const session=result.data.session
    if (!session) return false
    if (current!==pending || !session.user?.id || session.user.email?.trim().toLowerCase()!==email) {
      void current.auth.signOut({scope:'local'}).catch(()=>{})
      if (current===pending) pending=undefined
      return false
    }
    current.verified=session.user.id
    return true
  }
  async function save(password:string):Promise<Outcome> {
    const current=pending
    if (!current?.verified) return 'RESTART'
    // Consume the authority before waiting. A lost response cannot repeat a
    // password change. Only a definite validation refusal permits editing.
    const version=epoch
    pending=undefined
    try {
      const saved=await current.auth.updateUser({password})
      if (saved.error) throw saved.error
      if (saved.data.user?.id!==current.verified) throw new Error('RECOVERY_UNCONFIRMED')
    } catch (error) {
      if (epoch===version && correctable(error)) {
        pending=current
        throw error
      }
      void current.auth.signOut({scope:'local'}).catch(()=>{})
      return uncertain(error) ? 'UNKNOWN' : 'RESTART'
    }
    try {
      const logout=await current.auth.signOut({scope:'global'})
      return logout.error ? 'CHECK_SESSIONS' : 'SAVED'
    } catch { return 'CHECK_SESSIONS' }
  }
  return {request,verify,save,cancel}
}
