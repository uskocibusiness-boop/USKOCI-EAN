import type { MarketPolicy } from '../data/models.ts'
import { isLanguage, isMarketCode, type Language, type MarketCode } from '../region/index.ts'

export type DocumentRef = {
  market: MarketCode; language: Language; termsVersion: string; privacyVersion: string
}
export type NoticeProof = DocumentRef & { termsHash: string; privacyHash: string; privacySeen: true }
export type DocumentPair = Omit<NoticeProof,'privacySeen'> & { terms: string; privacy: string; notice: string }
export type ConsentValue = {
  market: MarketCode; name: string; adult: boolean; agreed: boolean; proof?: NoticeProof
  // Local comparison only. A trial draft is never a LIVE notification proof.
  previewKey?: string
}

const hash = (value: unknown): value is string => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value)
const edition = (value: unknown): value is string =>
  typeof value === 'string' && /^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$/.test(value) && value !== 'trial.1'
const content = (value: unknown,max: number) => typeof value === 'string' && value.length <= max && !!value.trim()

export function localTrial(policy?: MarketPolicy) {
  return policy?.state === 'TRIAL' && policy.termsVersion === 'trial.1' && policy.privacyVersion === 'trial.1'
}

export function availableLanguages(policy?: MarketPolicy) {
  return policy?.state === 'LIVE' && Array.isArray(policy.documentLanguages)
    ? [...new Set(policy.documentLanguages.filter(isLanguage))] : []
}

export function currentRef(policy: MarketPolicy | undefined, language: Language): DocumentRef | undefined {
  if (policy?.state !== 'LIVE' || !isMarketCode(policy.id) || !availableLanguages(policy).includes(language)
    || !edition(policy.termsVersion) || !edition(policy.privacyVersion)) return
  return { market:policy.id,language,termsVersion:policy.termsVersion,privacyVersion:policy.privacyVersion }
}

export function matchesEdition(ref: DocumentRef, other?: DocumentRef | null) {
  return other?.market === ref.market && other.language === ref.language &&
    other.termsVersion === ref.termsVersion && other.privacyVersion === ref.privacyVersion
}

export function noticeProof(ref?: DocumentRef, docs?: DocumentPair | null): NoticeProof | undefined {
  if (!ref || !docs || !isMarketCode(ref.market) || !isLanguage(ref.language)
    || !edition(ref.termsVersion) || !edition(ref.privacyVersion) || !matchesEdition(ref,docs)
    || !hash(docs.termsHash) || !hash(docs.privacyHash) || !content(docs.terms,200000)
    || !content(docs.privacy,200000) || !content(docs.notice,1280)) return
  // Do not copy document bodies or additional server fields into SecureStore.
  return {
    market:ref.market,language:ref.language,termsVersion:ref.termsVersion,privacyVersion:ref.privacyVersion,
    termsHash:docs.termsHash,privacyHash:docs.privacyHash,privacySeen:true,
  }
}

export function sameProof(first?: NoticeProof, second?: NoticeProof) {
  return !!first && !!second && first.privacySeen === true && second.privacySeen === true
    && matchesEdition(first,second) && first.termsHash === second.termsHash && first.privacyHash === second.privacyHash
}

export function canAccept(policy: MarketPolicy | undefined, language: Language, proof?: NoticeProof, previewKey?:string) {
  if (localTrial(policy)) return !proof && (policy?.id==='RS'
    ? typeof previewKey==='string' && previewKey.startsWith(language+':') && hash(previewKey.slice(language.length+1))
    : !previewKey)
  const ref = currentRef(policy,language)
  return !previewKey && !!ref && !!proof && matchesEdition(ref,proof) && proof.privacySeen === true
    && hash(proof.termsHash) && hash(proof.privacyHash)
}

export const clearChoice = (value:ConsentValue):ConsentValue =>
  ({...value,agreed:false,proof:undefined,previewKey:undefined})

// Both the checkbox and the continuation action use the current successful
// read. A previous answer alone must not unlock a replaced or absent pair.
export function consentState(value:ConsentValue, policy:MarketPolicy|undefined, language:Language,
  pair?:DocumentPair, previewHash?:string) {
  const proof=noticeProof(currentRef(policy,language),pair)
  const previewKey=hash(previewHash)?language+':'+previewHash:undefined
  const ready=value.market===policy?.id && (localTrial(policy)
    ? canAccept(policy,language,undefined,previewKey) : sameProof(value.proof,proof))
  const agreed=ready && value.agreed && value.previewKey===previewKey &&
    canAccept(policy,language,value.proof,value.previewKey)
  const reset=!!value.proof && !sameProof(value.proof,proof) || value.agreed && !agreed
  return {proof,previewKey,ready,agreed,reset}
}

export function acceptance(value: ConsentValue, language: Language, policy?: MarketPolicy) {
  if (!policy || policy.id !== value.market || !isLanguage(language) || value.adult !== true || value.agreed !== true
    || !canAccept(policy,language,value.proof,value.previewKey)) return
  const fields = {
    name:value.name.trim(), market:policy.id, language, adult:true as const, agreed:true as const,
    termsVersion:policy.termsVersion, privacyVersion:policy.privacyVersion,
  }
  return value.proof ? {
    ...fields,privacySeen:true,termsHash:value.proof.termsHash,privacyHash:value.proof.privacyHash,
  } : fields
}
