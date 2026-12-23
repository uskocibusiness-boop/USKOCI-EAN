import { responsePayload } from '../moderation/provider.ts'
import { InvalidModelResponse } from './services.ts'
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

type ReviewIssue = 'format'|'position'|'path'|'reference'|'kind'|'model'|'commit'|'catalog'

// Called only after a definitive SERVICE_REFRESH. A rejected, incomplete,
// or superseded decision can never be substituted with a server guess.
export async function refreshServices(cache:InterviewCatalog, step:Ledger, generate:Generate,
  report?:(issue:ReviewIssue)=>void) {
  // Only a definitive catalogue change before reservation may be retried.
  // The same ledger rereads the session, draft, permissions and budget.
  const reload=()=>reviewOnce(cache,step,generate,report)
  return reviewOnce(cache,step,generate,report,reload)
}

async function reviewOnce(cache:InterviewCatalog, step:Ledger, generate:Generate,
  report?:(issue:ReviewIssue)=>void, reload?:()=>Promise<string>):Promise<string> {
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
  let reservationStarted=false
  const send=generate(async (model,reserve)=>{
    reservationStarted=true
    const receipt=await step('service.reserve',{...stamp,model,reserve})
    status=receipt.state
    if (status!=='RESERVED' || !receipt.claim) return false
    claim=receipt.claim
    return true
  })
  if (!send) {
    report?.('model')
    return 'FAILED'
  }
  let decision:Record<string,unknown>={state:'FAILED'}
  let issue:ReviewIssue|undefined
  let received=false
  try {
    const raw=await send(reviewRequest(index,draft))
    usage=metering(raw)
    const payload=responsePayload(raw)
    received=true
    const services=reviewServices(index,draft,payload)
    decision=services ? {state:'CURRENT',services} : {state:'CLARIFY'}
  } catch (error) {
    if (!claim) {
      if (status==='RETRY' && reload) return reload()
      if (status==='CURRENT' || status==='RETRY' || status==='CLARIFY') return status
      // There is nothing to reconcile after a failed token count or an explicit denial.
      // A missing reservation receipt is different: the database may have accepted it.
      if (!reservationStarted || status==='DENIED') {
        report?.('model')
        return 'FAILED'
      }
      throw error
    }
    issue = !usage ? 'model' : !received ? 'format' : error instanceof InvalidModelResponse
      ? error.section==='servicePath' ? 'path' : error.section==='serviceRef' ? 'reference'
        : error.section==='serviceKind' ? 'kind' : error.section==='service' ? 'position' : 'format'
      : 'catalog'
  }
  if (!claim) return 'FAILED'
  const state=(await step('service.finish',{...stamp,claim,usage,...decision})).state
  if (state==='FAILED') report?.(issue ?? 'commit')
  return state
}
