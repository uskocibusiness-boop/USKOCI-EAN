import { scrubInterviewText } from '../../supabase/functions/_shared/moderation/privacy.ts'
import type { Draft, InterviewFocus } from './models.ts'

// Only for an undecided task search. The draft says when Gemini is asking
// about a place. On a first address, use the existing privacy check before
// it would strip that address. Do not guess intent from local keywords.
export function offerSearch(text:string, draft?:Pick<Draft,'missing'|'points'>, focus?:InterviewFocus) {
  if (!text.trim()) return false
  if (focus?.field==='places') return true
  if (!draft?.points.length && draft?.missing.some(value=>
    value==='places' || value==='address' || value==='locations' || value==='pin')) return true
  return scrubInterviewText(text,{role:'NEED',locationAllowed:false}).removed.includes('PRIVATE_ADDRESS')
}
