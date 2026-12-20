import { failure, inputObject, json, privilegedRpc, PublicFault, uuidPattern, verifiedSession } from '../_shared/edge.ts'
import { modelTransport } from '../_shared/interview/transport.ts'
import { parseQuestion, processQuestion, questionAIEnabled } from './handler.ts'

Deno.serve(async req => {
  try {
    const body = parseQuestion(await inputObject(req, 12_288), uuidPattern)
    if (!body) throw new PublicFault('INVALID_INPUT')
    const session = await verifiedSession(req)
    const enabled = questionAIEnabled(Deno.env.get('USKOCI_QUESTIONS_AI'), Deno.env.get('SUPABASE_URL'))
    const result = await processQuestion(body, (phase, extra) => privilegedRpc('uskoci_question_step', {
      ...session, step: phase, args: { ...body, ...extra },
    }), enabled ? reserve => modelTransport(
      Deno.env.get('GEMINI_API_KEY'), Deno.env.get('USKOCI_QUESTIONS_MODEL'), reserve,
    ) : undefined)
    if ('error' in result) throw new PublicFault(result.error, 409)
    return json(result)
  } catch (error) { return failure(error) }
})
