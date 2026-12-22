// The final event has the same body and status as the non-streaming Edge
// response. A preview is display-only, never a receipt or a retry signal.
type Delivery = {type:'result';value:unknown} | {type:'error';status:number;value:unknown}
type Post = (url:string,init:{
  method:'POST';headers:Record<string,string>;body:string;signal:AbortSignal;redirect:'error';credentials:'omit'
})=>Promise<Response>

const disconnected=()=>new Error('INTERVIEW_INTERRUPTED')

async function readEvents(response:Response,signal:AbortSignal,preview:(text:string)=>void):Promise<Delivery> {
  const reader=response.body?.getReader()
  if (!reader) throw disconnected()
  const decoder=new TextDecoder('utf-8',{fatal:true})
  let pending='', shown='', total=0
  try {
    while (!signal.aborted) {
      const {value,done}=await reader.read()
      if (signal.aborted) throw disconnected()
      total+=value?.byteLength ?? 0
      // Room for the bounded conversation history plus cumulative prefixes.
      if (total>8*1024*1024) throw disconnected()
      const lines=(pending+decoder.decode(value,{stream:!done})).split('\n')
      pending=done?'':lines.pop()!
      let latest=shown
      for (const line of lines) {
        if (!line.trim()) continue
        const event=JSON.parse(line)
        if (event?.type==='result' && event.value!=null) return event
        if (event?.type==='error' && Number.isInteger(event.status) && event.status>=400 && event.status<=599)
          return event
        if (event?.type!=='preview') throw disconnected()
        const text=event.text
        if (typeof text==='string' && text.length<=4000 && text.startsWith(latest)) latest=text
      }
      if (done) throw disconnected()
      // A single native read may contain several prefixes, or even the
      // terminal receipt. Never replay that backlog as a typing animation.
      if (latest!==shown && latest.trim()) {
        shown=latest
        preview(latest)
      }
    }
    throw disconnected()
  } finally {
    void reader.cancel().catch(()=>{})
    reader.releaseLock()
  }
}

export async function requestInterview(
  post:Post, build:{url:string;publishableKey:string}, packet:Record<string,unknown>,
  token:string, preview:(text:string)=>void,
):Promise<Delivery> {
  const control=new AbortController()
  let timer:ReturnType<typeof setTimeout>|undefined
  const deadline=new Promise<never>((_,reject)=>{
    timer=setTimeout(()=>{control.abort();reject(disconnected())},50_000)
  })
  async function receive():Promise<Delivery> {
    const response=await post(build.url+'/functions/v1/interview',{
      method:'POST',headers:{Authorization:'Bearer '+token,apikey:build.publishableKey,
        'Content-Type':'application/json',Accept:'application/x-ndjson, application/json','Cache-Control':'no-store'},
      body:JSON.stringify({...packet,streamReply:true}),signal:control.signal,redirect:'error',credentials:'omit',
    })
    if (control.signal.aborted || response.redirected) throw disconnected()
    if (!response.ok) return {type:'error',status:response.status,value:await response.json().catch(()=>null)}
    const type=response.headers.get('content-type')?.split(';')[0].trim().toLowerCase()
    if (type==='application/json') return {type:'result',value:await response.json()}
    if (type!=='application/x-ndjson') throw disconnected()
    return readEvents(response,control.signal,preview)
  }
  try {
    // One deadline through the final line, including a stalled body after
    // successful headers. Only the caller may look up the original receipt.
    return await Promise.race([receive(),deadline])
  } finally {
    clearTimeout(timer)
    control.abort()
  }
}
