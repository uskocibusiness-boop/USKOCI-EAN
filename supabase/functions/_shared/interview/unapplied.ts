import { AreaGap } from './coverage.ts'
import { IncompleteDraft } from './response.ts'
import { InvalidModelResponse } from './services.ts'
import type { InterviewInput } from './types.ts'

// Only an unprocessed, ordinary text edit can be considered for one
// clarification. Never weaken the user's CURRENT message or an accepted turn.
function plain(input:InterviewInput,text:string) {
  if (!text || input.focus || input.chatImageCount ||
      (input.role==='NEED' && (!input.locationAllowed || !input.requestId || input.facts?.pendingStreet ||
        input.facts?.mapNext || input.facts?.locationChange || input.facts?.partialRoute))) return false
  return true
}

// The original error object identifies this rejection only. A failed
// correction cannot inherit the first attempt's authorization.
export function noteUnapplied(input:InterviewInput,proposal:Record<string,unknown>|undefined,error:unknown) {
  if (!input.onUnapplied || !proposal || typeof proposal.reply!=='string' ||
      (proposal.status!=='ASK' && proposal.status!=='READY') || proposal.intent!==(input.role==='NEED'?'REQUEST':'OFFER') ||
      'map' in proposal || 'lookup' in proposal || 'afterMap' in proposal || 'changedStops' in proposal ||
      (input.role==='NEED' && ('places' in proposal || 'showPoints' in proposal))) return false
  // A worker's place is an area of service, never a private task pin.
  const coverageOnly=input.role==='WORKER' &&
    (error instanceof IncompleteDraft || error instanceof InvalidModelResponse) && error.section==='places'
  if (!(coverageOnly || (error instanceof IncompleteDraft && error.section!=='places') ||
      (error instanceof AreaGap && input.role==='WORKER') ||
      (error instanceof InvalidModelResponse &&
       (!error.reason || error.section==='serviceRef' || error.section==='serviceMode' ||
        (error.section==='servicePath' && error.reason==='INVALID_BRANCH')) &&
       ['service','serviceRef','serviceKind','serviceMode','servicePath','handoff','offerIndex','offerConflict',
        'capacity','exclusions','price','details','schedule','duration'].includes(error.section)))) return false
  if (!plain(input,input.text)) return false
  input.onUnapplied(error)
  return true
}

// This advisory input is neither conversation history nor an authorized
// fact/source for a location. Never truncate a condition to fit a prompt.
export function unappliedText(input:InterviewInput) {
  const prior=input.unappliedText
  if (typeof prior!=='string' || prior===input.text || prior.length>8192 ||
      !plain(input,prior)) return
  return prior
}
