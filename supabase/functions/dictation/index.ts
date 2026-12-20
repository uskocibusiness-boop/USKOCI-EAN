import { failure, json, privilegedRpc, PublicFault, uuidPattern, verifiedSession } from '../_shared/edge.ts'
import { sendToModel } from '../_shared/interview/transport.ts'
import { handleDictation } from './handler.ts'

Deno.serve(async req => {
  try {
    const config = {
      origin: Deno.env.get('SUPABASE_URL'), flag: Deno.env.get('USKOCI_DICTATION_AI'),
      key: Deno.env.get('GEMINI_API_KEY'), model: Deno.env.get('USKOCI_DICTATION_MODEL'),
    }
    const result = await handleDictation(req, config, uuidPattern, async request => {
      const session = await verifiedSession(request)
      return (step, args) => privilegedRpc('uskoci_dictation_step', { ...session, step, args })
    }, (body, signal) => sendToModel(config.key!,config.model!,body,fetch,signal))
    if ('error' in result) throw new PublicFault(result.error, result.error === 'METHOD' ? 405 :
      result.error === 'INVALID_AUDIO' ? 400 : 409)
    return json(result)
  } catch (error) { return failure(error) }
})
