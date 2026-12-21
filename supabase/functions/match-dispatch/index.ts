import { failure, inputObject, json, privilegedRpc, PublicFault, uuidPattern, verifiedSession } from '../_shared/edge.ts'
import { dispatch } from './worker.ts'

const edge = (globalThis as { EdgeRuntime?: { waitUntil(work: Promise<void>): void } }).EdgeRuntime

Deno.serve(async (request: Request) => {
  try {
    const body = await inputObject(request,128)
    if (new URL(request.url).search || Object.keys(body).length !== 1 ||
        typeof body.taskId !== 'string' || !uuidPattern.test(body.taskId)) throw new PublicFault('INVALID_INPUT')
    await dispatch(body.taskId,request.signal,{
      verify: () => verifiedSession(request),
      batch: (args,signal) => privilegedRpc('uskoci_dispatch_job',args,signal),
      waitUntil: edge?.waitUntil ? work => edge.waitUntil(work) : undefined,
    })
    // Same acknowledgement for an empty queue, an unrelated job and a match.
    return json({ accepted:true },202)
  } catch (error) {
    return failure(error)
  }
})
