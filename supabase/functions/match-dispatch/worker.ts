import { bounded } from '../_shared/deadline.ts'

type Actor = { actor: string; session_key: string }
type Dispatch = {
  verify: () => Promise<Actor>
  batch: (args: Actor & { task_key: string }, signal: AbortSignal) => Promise<unknown>
  waitUntil?: (work: Promise<void>) => void
  budgetMs?: number
}

// Authorize before detaching. SQL checks ownership of the publication and
// current session validity again on every bounded batch.
export async function dispatch(taskId: string, request: AbortSignal, io: Dispatch) {
  const owner = await bounded(request,7_000,io.verify)
  request.throwIfAborted()
  const args = { actor:owner.actor,session_key:owner.session_key,task_key:taskId }
  const budget = Math.min(40_000,io.budgetMs ?? 40_000)
  const deadline = performance.now() + budget
  // The HTTP signal can close as soon as a 202 is sent. Detached work has
  // its own deadline. A local runtime without waitUntil stays request-bound.
  const work = bounded(io.waitUntil ? undefined : request,budget,async signal => {
    for (let n = 0; n < 150 && !signal.aborted && performance.now() < deadline; n++) {
      const result = await io.batch(args,signal)
      if (!result || typeof result !== 'object' || !('pending' in result) || result.pending !== true ||
          !('processed' in result) || typeof result.processed !== 'number' || !Number.isInteger(result.processed) ||
          result.processed < 1 || result.processed > 100) return
    }
  }).catch(() => {
    // Never retry an uncertain batch or disclose queue state. Unprocessed
    // rows remain available for the independent maintenance pass.
  })
  if (io.waitUntil) io.waitUntil(work)
  else await work
}
