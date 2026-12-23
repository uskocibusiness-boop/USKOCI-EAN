// Retry only an explicit refusal before a successful body. No new database
// reservation, model decision or request ID. Never replay an ambiguous timeout
// or a response that already started streaming. Share the allowance per turn.
export function interviewFetch(send:typeof fetch, caller:AbortSignal, timeLeft:()=>number):typeof fetch {
  let retried=false
  return async (url,init)=>{
    const response=await send(url,init)
    if (retried || response.status!==503 || typeof init?.body!=='string' ||
        caller.aborted || init.signal?.aborted) return response
    const after=response.headers.get('retry-after')
    const wait=after===null ? 400+Math.floor(Math.random()*350) : Number(after)*1000
    if (!Number.isFinite(wait) || wait<0 || wait>2000 || timeLeft()<wait+5_000) return response
    retried=true
    void response.body?.cancel().catch(()=>{})
    await new Promise<void>(done=>setTimeout(done,wait))
    caller.throwIfAborted()
    init.signal?.throwIfAborted()
    console.info(JSON.stringify({event:'model_http_retry',status:503,wait}))
    return send(url,init)
  }
}
