import { responsePayload } from '../moderation/provider.ts'
import { metering } from './index.ts'
import { indexCatalog, type InterviewCatalog } from './catalog.ts'
import { reviewRequest, reviewServices, type Review } from './service-review.ts'
import type { Catalog, GeminiTransport, Usage } from './types.ts'

type Phase = 'service.read'|'service.reserve'|'service.finish'
type Ledger = (phase:Phase, data:Record<string,unknown>)=>Promise<{
  state:string
  claim?:string
  catalog?:Catalog
  catalogVersion?:number
} & Partial<Review>>
type Generate = (reserve:(model:string,amount:number)=>Promise<boolean>)=>GeminiTransport|undefined

// Called only after a definitive SERVICE_REFRESH. A rejected, incomplete,
// or superseded decision can never be substituted with a server guess.
export async function refreshServices(cache:InterviewCatalog, step:Ledger, generate:Generate) {
  const base=cache.latest
  const read=await step('service.read',{catalogVersion:base?.version})
  if (read.state==='CURRENT' || read.state==='CLARIFY') return read.state
  if (read.state!=='REVIEW' || !Array.isArray(read.pending) || !Array.isArray(read.services)
    || (read.role!=='WORKER' && read.role!=='NEED')) return 'FAILED'
  const catalog=cache.bind(base,read.catalog)
  if (catalog.version!==read.catalogVersion) return 'RETRY'
  const index=indexCatalog(catalog)
  const draft:Review={role:read.role,services:read.services,pending:read.pending,excludedServiceIds:read.excludedServiceIds}
  const stamp={catalogVersion:catalog.version}
  let claim:string|undefined, status:string|undefined, usage:Usage|undefined
  const send=generate(async (model,reserve)=>{
    const receipt=await step('service.reserve',{...stamp,model,reserve})
    status=receipt.state
    if (status!=='RESERVED' || !receipt.claim) return false
    claim=receipt.claim
    return true
  })
  if (!send) return 'FAILED'
  let decision:Record<string,unknown>={state:'FAILED'}
  try {
    const raw=await send(reviewRequest(index,draft))
    usage=metering(raw)
    const services=reviewServices(index,draft,responsePayload(raw))
    decision=services ? {state:'CURRENT',services} : {state:'CLARIFY'}
  } catch (error) {
    if (!claim) {
      if (status==='CURRENT' || status==='RETRY' || status==='CLARIFY') return status
      throw error
    }
  }
  if (!claim) return 'FAILED'
  return (await step('service.finish',{...stamp,claim,usage,...decision})).state
}
