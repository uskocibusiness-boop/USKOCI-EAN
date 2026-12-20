import { failure, inputObject, json, privilegedRpc, PublicFault, verifiedSession } from '../_shared/edge.ts'
import { processGeo } from '../_shared/places/geo.ts'
import { GeoFault } from '../_shared/places/geo-provider.ts'

const status = { INVALID_INPUT:400, GEO_UNRESOLVED:409, GEO_RETRY:503, RATE_LIMITED:429 } as const

Deno.serve(async req => {
  try {
    const body = await inputObject(req,4_096)
    const enabled = Deno.env.get('USKOCI_GEO')
    let session: Awaited<ReturnType<typeof verifiedSession>> | undefined
    const result = await processGeo(body,async (step,args) => {
      session ??= await verifiedSession(req)
      return privilegedRpc('uskoci_geo_step',{...session,step,args})
    },{
      enabled,token:enabled === 'enabled' ? Deno.env.get('LOCATIONIQ_ACCESS_TOKEN') : undefined,
      signal:req.signal,transport:fetch,
    })
    return json(result)
  } catch (error) {
    if (error instanceof GeoFault) return failure(new PublicFault(error.code,status[error.code]))
    if (error instanceof PublicFault && error.code !== 'SERVICE_UNAVAILABLE') {
      return failure(error.code === 'RATE_LIMITED' ? new PublicFault('RATE_LIMITED',429) : error)
    }
    return failure(new PublicFault('GEO_RETRY',503))
  }
})
