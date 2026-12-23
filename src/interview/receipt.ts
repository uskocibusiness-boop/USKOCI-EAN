// These helpers can only read an existing receipt. An expired, rejected or
// genuinely unknown turn always requires an explicit decision to send again.
export type Connectivity = {
  isOnline():boolean
  subscribe(listener:(online:boolean)=>void):()=>void
}

export function waitForReceipt(network:Connectivity,delay:number|undefined,read:()=>void) {
  let timer:ReturnType<typeof setTimeout>|undefined
  let stopped=false
  const run=()=>{
    if (stopped || !network.isOnline()) return
    stopped=true
    clearTimeout(timer)
    read()
  }
  const off=network.subscribe(online=>{
    clearTimeout(timer)
    if (online) run()
  })
  if (delay!==undefined && network.isOnline()) timer=setTimeout(run,delay)
  return ()=>{stopped=true;clearTimeout(timer);off()}
}

// Some fetch implementations stop their timeout at the response headers.
// Bound the body read too. A late result never reaches the controller.
export async function receiptRead<T>(read:(signal:AbortSignal)=>Promise<T>,expired:()=>Error) {
  const request=new AbortController()
  let timer:ReturnType<typeof setTimeout>|undefined
  try {
    return await Promise.race([read(request.signal),new Promise<never>((_,reject)=>{
      timer=setTimeout(()=>{reject(expired());request.abort()},12_000)
    })])
  } finally {clearTimeout(timer)}
}
