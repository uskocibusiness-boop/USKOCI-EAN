
export type Mode = 'ON_SITE' | 'REMOTE'
export type NodeKind = 'ROOT' | 'GROUP' | 'SERVICE'
export type Role = 'NEED' | 'WORKER'
export type Capacity = 'PRIVATE' | 'BUSINESS'

export interface CatalogNode {
  id: string
  parentId: string | null
  kind: NodeKind
  label: string
  modes: Mode[]
  aliases?: string[]
  /** Physical items can travel to a workshop after handoff is agreed. */
  exchange?: boolean
  discovered?: boolean
}

export interface Catalog {
  version: number
  nodes: CatalogNode[]
}

export interface ServicePlan {
  id: string | null
  label: string
  modes: Mode[]
  capacity?: Capacity
  /** Named on-site coverage only when it differs between offers. */
  areas?: string[]
  territoryIds?: string[]
  handoff?: {
    required: boolean
    shippingCountries?: string[]
    localExchange?: { countryCode: string; city: string }
  }
  /** For a new service only. The final step is always the service itself. */
  parentId?: string
  /** Catalogue the model saw when proposing this unresolved path. */
  proposedAt?: number
  path?: { kind: 'GROUP' | 'SERVICE'; label: string }[]
}

export type MapPreview = {label:string;latitude:number;longitude:number}
export type MapSuggestion = {
  latitude:number; longitude:number; placeId:string; resolutionId:string
  city:string; area:string | null; privateLabel?:string
} | 'several' | 'missing' | 'unavailable'

export type Intent = 'REQUEST' | 'OFFER' | 'FIND' | 'TALK' | 'UNCLEAR'

export interface InterviewFacts {
  /** The last explicit model decision. A routing choice never changes the draft's role. */
  intent?: Intent
  /** An optional Gemini follow-up, shown only once all stops in this draft are confirmed. */
  mapNext?: { turnId: string; topic: string }
  afterMap?: { turnId: string; reply: string; topic?: string; answered?: true }
  services: ServicePlan[]
  title?: string
  /** Private work details carried until Gemini composes the task for review. */
  scope?: string
  description?: string
  people?: number
  priceMode?: 'OFFERS' | 'MY_PRICE'
  price?: { minor: number; currency: string }
  priceBasis?: 'TOTAL' | 'PER_PERSON' | 'HOURLY'
  schedule?: { kind: 'FLEXIBLE' | 'FIXED_WINDOW'; startsAt?: string; endsAt?: string }
  durationMinutes?: number
  locations?: string[]
  /** Provisional localities in travel order. Nulls keep the unresolved positions.
   * Never a source of pin proofs, private lookup phrases or publication data. */
  partialRoute?: (string | null)[]
  /** Anchor for the owner-only confirmed point card. Never carries a label. */
  showPointsAt?: string
  /** Gemini asked for a more precise place. A city is not a search result. */
  awaitingAddress?: true
  /** Short-lived reference only. The street is never part of this marker. */
  pendingStreet?: { stop:number; start:number; size:number; length:number; expiresAt:number }
  /** Ordinal stops explicitly changed in this turn, including a move within a city. */
  locationChange?: { turnId: string; stops: number[] }
  /** Owner's unconfirmed search phrases. Never projected onto jobs. */
  mapRequest?: {turnId:string; queries:(string | null)[]; expiresAt?:number; suggestions?:(MapSuggestion | null)[]; previews?:(MapPreview[] | null)[]}
  bio?: string
  /** Private, unaccepted proposal. Only bio is included in a published work profile. */
  bioSuggestion?: string
  /** Private decision for this interview, independent of any previously approved bio. */
  bioSkipped?: true
  areas?: string[]
  /** Named, same-market coverage, with no radius pins. Ordered like areas. */
  territoryIds?: string[]
  radiusKm?: number
  excludedServiceIds?: string[]
  excludedServices?: {id:string;label:string}[]
}

export type InterviewField = 'title' | 'description' | 'service' | 'mode' | 'capacity' | 'handoff' |
  'places' | 'radius' | 'people' | 'time' | 'duration' | 'price' | 'bio'

export interface InterviewFocus {
  field: InterviewField
  serviceIndex?: number
  placeIndex?: number
}

export interface InterviewInput {
  role: Role
  text: string
  market: string
  language: string
  timeZone: string
  currency: string
  now: string
  facts?: InterviewFacts
  /** A review action still uses one versioned, conversational turn. */
  focus?: InterviewFocus
  history?: { role: 'user' | 'assistant'; text: string; privateMap?: true; sharedLocation?: true }[]
  /** Service-only reminder. Never copied into a history entry or a fact. */
  unappliedText?: string
  unappliedAt?: string
  onUnapplied?: (error:Error)=>void
  catalog?: Catalog
  businessEnabled?: boolean
  /** Verified images attached to the current private message only. */
  chatImageCount?: number
  confirmedPlaces?: number
  /** Ordered public registry names from the pinned draft revision, never supplied by the phone. */
  confirmedLocalities?: (string|null)[]
  /** Only the database can authorize quoting a follow-up from its source exchange. */
  canRepeatMapQuestion?: boolean
  /** Only Gemini's conversational question may stream, never a tool request. */
  previewQuestion?: boolean
  /** Can render a verified search card without a separate assistant bubble. */
  mapAck?: boolean
  locationAllowed?: boolean
  offerAddress?: boolean
  requestId?: string
}

/** A closed classification from our decoder. No previous output, logs or
 * arbitrary exception strings are ever included in the follow-up request. */
export type Correction = {
  issue: 'INCOMPLETE_FIELDS'|'INVALID_MODEL_RESPONSE'|'CONFLICTING_STATUS'|'INVALID_COVERAGE'|'INVALID_REPLY'
  section?: string
  reason?: string
  /** Names only, taken from the server's finite public task schema. */
  absent?: string[]
  /** Only registry names for an unresolved selection, never free text. */
  areaChoices?: string[][]
  /** Registry labels already resolved in an otherwise ambiguous selection. */
  areaOptions?: string[]
  /** A row-specific correction must never inherit the profile's union. */
  offerArea?: {replaceIndex:number|null;places:string[];ref?:string}
}

export interface Usage {
  promptTokenCount: number
  candidatesTokenCount: number
  thoughtsTokenCount: number
  totalTokenCount: number
  cachedContentTokenCount?: number
}

export interface GeminiRequest {
  systemInstruction: { parts: { text: string }[] }
  contents: { role: 'user' | 'model'; parts: { text: string }[] }[]
  generationConfig: {
    responseMimeType: 'application/json'
    responseJsonSchema: Record<string, unknown>
    thinkingConfig: { thinkingLevel: 'minimal' | 'low' | 'medium' }
    maxOutputTokens: number
    candidateCount: 1
  }
}

export type GeminiTransport = (body: GeminiRequest, withoutChanges?: () => GeminiRequest,
  questionOnTrim?:string) => Promise<unknown>

export interface InterviewResult {
  mapAck?: true
  reply: string
  facts: InterviewFacts
  missing: string[]
  status: 'ASK' | 'READY' | 'REVIEW' | 'BLOCK'
  source: 'GEMINI'
  usage: Usage
}
