import { runWorker } from '../_shared/signal.ts'
import { cleanup, tick, type CleanupConfig } from './cleanup.ts'

type Worker = Omit<CleanupConfig, 'signal'> & { secret: string; purge: boolean; signals?: boolean }

export async function worker(request: Request, config: Worker) {
  return runWorker(request,config,'maintenance',async fromDatabase => {
    try {
      const params = { ...config, signal: request.signal }
      // A database signal comes from a completed tick. Re-entering tick
      // here would double the work and could schedule the same work again.
      if (fromDatabase && config.purge!==true) return new Response(null,{status:503})
      const summary = fromDatabase ? { busy:false } : await tick(params)
      if (summary.busy) return Response.json({ busy: true }, { status: 202 })
      const cleaned = config.purge === true ? await cleanup(params) : undefined
      return Response.json({ ...summary, cleanup: cleaned }, {
        status: cleaned?.errors ? 503 : 200, headers: { 'Cache-Control': 'no-store' },
      })
    } catch {
      return new Response(null, { status: 503 })
    }
  })
}
