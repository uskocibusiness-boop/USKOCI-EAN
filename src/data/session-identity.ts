type Session = {user:{id:string};access_token:string}

// A local comparison can only narrow a retry. The server authenticates
// both requests. Rotating the token keeps the session ID, signing in anew does not.
export function sessionIdentity(session:Session|null, now=Date.now()) {
  if (!session) return
  try {
    const payload = session.access_token.split('.')[1].replace(/-/g,'+').replace(/_/g,'/')
    const {sub,session_id,exp} = JSON.parse(atob(payload.padEnd(Math.ceil(payload.length/4)*4,'=')))
    if (sub !== session.user.id || typeof session_id !== 'string' ||
        !/^[a-f\d]{8}(?:-[a-f\d]{4}){3}-[a-f\d]{12}$/i.test(session_id) ||
        !Number.isSafeInteger(exp) || exp*1000<=now) return
    return {owner:session.user.id,sessionId:session_id,expiresAt:exp*1000}
  } catch { return }
}
