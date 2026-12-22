type Session = {user:{id:string};access_token:string}

// A local comparison can only narrow a retry. The server authenticates
// both requests. Rotating the token keeps the session ID, signing in anew does not.
function claims(session:Session|null, now:number) {
  if (!session) return
  try {
    const payload = session.access_token.split('.')[1].replace(/-/g,'+').replace(/_/g,'/')
    const {sub,session_id,exp,amr} = JSON.parse(atob(payload.padEnd(Math.ceil(payload.length/4)*4,'=')))
    if (sub !== session.user.id || typeof session_id !== 'string' ||
        !/^[a-f\d]{8}(?:-[a-f\d]{4}){3}-[a-f\d]{12}$/i.test(session_id) ||
        !Number.isSafeInteger(exp) || exp*1000<=now) return
    return {identity:{owner:session.user.id,sessionId:session_id,expiresAt:exp*1000}, amr:amr as unknown}
  } catch { return }
}

export function sessionIdentity(session:Session|null, now=Date.now()) {
  return claims(session,now)?.identity
}

// Narrow local autocomplete only. Linked identities and the primary provider
// do not identify this sign-in. Never turn a claim into consent or permission.
export function emailRegistrationSession(session:Session & {user:{email_confirmed_at?:string; phone?:string}}) {
  if (!session.user.email_confirmed_at || session.user.phone) return false
  const amr = claims(session,Date.now())?.amr
  return Array.isArray(amr) && amr.length>0 && amr.every(entry => {
    const method = typeof entry === 'string' ? entry : entry?.method
    return method === 'otp' || method === 'password' || method === 'magiclink'
  })
}
