import type { MarketPolicy } from '../data/models.ts'
import { isLanguage, isMarketCode, type Language, type MarketCode } from '../region/index.ts'

export type DocumentRef = {
  market: MarketCode; language: Language; termsVersion: string; privacyVersion: string
}
export type NoticeProof = DocumentRef & { termsHash: string; privacyHash: string; privacySeen: true }
export type DocumentPair = Omit<NoticeProof,'privacySeen'> & { terms: string; privacy: string; notice: string }
export type ConsentValue = {
  market: MarketCode; name: string; adult: boolean; agreed: boolean; proof?: NoticeProof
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

export function canAccept(policy: MarketPolicy | undefined, language: Language, proof?: NoticeProof) {
  if (localTrial(policy)) return !proof
  const ref = currentRef(policy,language)
  return !!ref && !!proof && matchesEdition(ref,proof) && proof.privacySeen === true
    && hash(proof.termsHash) && hash(proof.privacyHash)
}

export function acceptance(value: ConsentValue, language: Language, policy?: MarketPolicy) {
  if (!policy || policy.id !== value.market || !isLanguage(language) || value.adult !== true || value.agreed !== true
    || !canAccept(policy,language,value.proof)) return
  const fields = {
    name:value.name.trim(), market:policy.id, language, adult:true as const, agreed:true as const,
    termsVersion:policy.termsVersion, privacyVersion:policy.privacyVersion,
  }
  return value.proof ? {
    ...fields,privacySeen:true,termsHash:value.proof.termsHash,privacyHash:value.proof.privacyHash,
  } : fields
}
