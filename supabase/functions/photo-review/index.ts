import { failure, inputObject, json, privilegedRpc, PublicFault, verifiedSession } from '../_shared/edge.ts'
import { bounded } from '../_shared/deadline.ts'
import { photoAction, runPhotoReview } from './handler.ts'

Deno.serve(async (req: Request) => {
  try {
    return await bounded(req.signal,45_000,async signal => {
      const action = photoAction(await inputObject(req,1024))
      if (!action) throw new PublicFault('INVALID_INPUT')
      const session = await verifiedSession(req)
      const result = await runPhotoReview(action,{
        base: (Deno.env.get('SUPABASE_URL') ?? '').replace(/\/$/,''),
        service: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY'),
        flag: Deno.env.get('USKOCI_PHOTO_REVIEW'),
        model: Deno.env.get('USKOCI_PHOTO_MODEL'),
        key: Deno.env.get('GEMINI_API_KEY'),
        send: fetch,
        step: (step,args) => privilegedRpc('uskoci_photo_step',{ ...session,step,args }),
      },signal)
      return json(result)
    })
  } catch (error) {
    return failure(error)
  }
})
