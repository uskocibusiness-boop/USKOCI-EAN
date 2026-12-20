import type { InterviewFacts, Mode, Usage } from '../interview/types.ts'

export type PublicKind = 'QUESTION' | 'ANSWER' | 'RATING' | 'TASK' | 'BIO'
export type PublicDecision = 'ALLOW' | 'REVIEW' | 'BLOCK'
export type PublicReason = 'OK' | 'INVALID_TEXT' | 'CONTACT' | 'PRIVATE_ADDRESS' | 'PRIVATE_DATA'
  | 'THREAT' | 'ABUSE' | 'UNSAFE' | 'REGULATED' | 'TERMS_CHANGE' | 'TERMS_UNCLEAR' | 'CONTEXT' | 'UNCONFIRMED'

export interface PublicCheck {
  decision: PublicDecision
  reason: PublicReason
}

export interface PublicTerms extends Pick<InterviewFacts,
  'title' | 'description' | 'people' | 'priceMode' | 'price' | 'priceBasis' | 'schedule' | 'durationMinutes'> {
  mode?: Mode
}

export interface PublicInput {
  kind: PublicKind
  text: string
  language: string
  market: string
  currency: string
  terms?: PublicTerms
  question?: string
  now?: string
}

export interface PublicResult extends PublicCheck {
  reply: string
  source: 'LOCAL' | 'GEMINI'
  usage?: Usage
}
