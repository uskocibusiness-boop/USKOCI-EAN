import { rawBody } from '../_shared/body.ts'
import { authorized } from '../_shared/job.ts'
import { cleanup, tick, type CleanupConfig } from './cleanup.ts'

type Worker = Omit<CleanupConfig, 'signal'> & { secret: string; purge: boolean }

async function emptyJob(request: Request) {
  if (new URL(request.url).search) return false
  try {
    const data = await rawBody(request, 2, 1000)
    return data === '' || data === '{}'
  } catch {
    return false
  }
}

// The scheduler authenticates with a job-specific secret and a valid gateway
// credential. There is no input contract for a caller to name a record.
export async function worker(request: Request, config: Worker) {
  if (request.method !== 'POST') return new Response(null, { status: 405 })
  if (config.enabled !== true) return new Response(null, { status: 404 })
  if (!await authorized(request.headers.get('x-uskoci-job') ?? '', config.secret))
    return new Response(null, { status: 403 })
  if (!await emptyJob(request))
    return new Response(null, { status: 400 })
  try {
    const params = { ...config, signal: request.signal }
    const summary = await tick(params)
    if (summary.busy) return Response.json({ busy: true }, { status: 202 })
    const cleaned = config.purge === true ? await cleanup(params) : undefined
    return Response.json({ ...summary, cleanup: cleaned }, {
      status: cleaned?.errors ? 503 : 200, headers: { 'Cache-Control': 'no-store' },
    })
  } catch {
    return new Response(null, { status: 503 })
  }
}
