import { rawBody } from './body.ts'
import { authorized } from './job.ts'
import { bounded } from './deadline.ts'

type Lane = 'push' | 'maintenance'
export type WorkerSwitch = {
  enabled: boolean | 'route'
  signals?: boolean
  secret: string
}

// Direct invocations always require explicit Edge configuration. When no
// settings exist, only an operator-configured, single-use database grant
// can start work. Even an empty override closes that route.
export function workerSwitch(lane: Lane, read: (key:string)=>string | undefined): WorkerSwitch {
  const prefix = lane==='push' ? 'USKOCI_PUSH_' : 'USKOCI_MAINTENANCE_'
  const enabled = read(prefix+'ENABLED')
  const signals = read(prefix+'SIGNALS')
  const secret = read(prefix+'JOB_TOKEN')
  const settings = lane==='push' ? [read('USKOCI_PUSH_AUTH'),read('EXPO_ACCESS_TOKEN')] : [read('USKOCI_CLEANUP_ENABLED')]
  if ([enabled,signals,secret,...settings].every(x=>x===undefined)) {
    return { enabled:'route', signals:true, secret:'' }
  }
  return { enabled:enabled==='true', signals:signals==='true', secret:secret??'' }
}

type Config = WorkerSwitch & {
  base: string
  service: string
  network: typeof fetch
}
const ticketId = /^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/
const empty = (status: number) => new Response(null,{ status,headers:{ 'Cache-Control':'no-store' } })

async function signalRpc(config: Config, lane: Lane, ticket: string, parent?: AbortSignal, ok?: boolean) {
  return bounded(parent,3000,async signal => {
    const response = await config.network(config.base+'/rest/v1/rpc/uskoci_maintenance',{
      method:'POST',signal,redirect:'error',
      headers:{ apikey:config.service,Authorization:'Bearer '+config.service,'Content-Type':'application/json' },
      body:JSON.stringify({ action:ok===undefined?'take_signal':'settle_signal',body:{ lane,ticket,ok } }),
    })
    if (!response.ok) throw new Error('WORKER_GATE')
    return await response.json() as unknown
  })
}

// A trusted operator can use a direct credential, OR the deployment can
// opt in to transactional signals. The latter carry a single-use reference
// to an existing database decision, never persistent server credentials.
export async function runWorker(
  request: Request, config: Config, lane: Lane, execute: (fromDatabase:boolean)=>Promise<Response>,
) {
  if (request.method!=='POST') return empty(405)
  const routed = config.enabled==='route'
  if (config.enabled!==true && !routed) return empty(404)
  if (routed && (config.signals!==true || config.secret!=='')) return empty(403)
  const ticket=request.headers.get('x-uskoci-wake')
  if (config.signals===true) {
    if (!ticket || !ticketId.test(ticket) || request.headers.has('x-uskoci-job')) return empty(403)
  } else if (ticket!==null || !await authorized(request.headers.get('x-uskoci-job') ?? '',config.secret)) {
    return empty(403)
  }
  if (new URL(request.url).search) return empty(400)
  try {
    const data=await rawBody(request,2,1000)
    if (data!=='' && data!=='{}') return empty(400)
  } catch { return empty(400) }
  if (!ticket) return execute(false)
  if (!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(config.base)
    || !config.service || /\s/.test(config.service)) return empty(503)
  try {
    const grant=await signalRpc(config,lane,ticket,request.signal)
    if (grant===false) return empty(403)
    if (!grant || typeof grant!=='object' || !('receipt' in grant) || !('delayMs' in grant)) return empty(503)
    const { receipt,delayMs }=grant
    if (typeof receipt!=='string' || !ticketId.test(receipt) || receipt===ticket
      || typeof delayMs!=='number' || !Number.isInteger(delayMs) || delayMs<0 || delayMs>2100) return empty(503)
    let ok=false
    try {
      // Activation is returned only by the private service RPC. Never read it
      // from the incoming request. Do not cross dispatch modes or lanes.
      const activation='activation' in grant ? grant.activation : undefined
      const expected=routed ? (lane==='push'?'standard':'cleanup') : undefined
      if (activation!==expected) return empty(403)
      // A message may still be grouped or read. Let the existing SQL
      // reservation re-check it after the short grouping window.
      if (delayMs>0) await new Promise(resolve=>setTimeout(resolve,delayMs))
      if (request.signal.aborted) throw new Error('INTERRUPTED')
      const response=await execute(true)
      if (response.status===200) {
        const summary=await response.json()
        ok=!!summary && !summary.uncertainBatch && !summary.credentialErrors && !summary.stopped && !summary.cleanup?.errors
      }
    } finally {
      // A lost response is never a reason to deliver a second time.
      const settled=await signalRpc(config,lane,receipt,undefined,ok)
      if (settled!==true) ok=false
    }
    return empty(ok?204:503)
  } catch {
    return empty(503)
  }
}
