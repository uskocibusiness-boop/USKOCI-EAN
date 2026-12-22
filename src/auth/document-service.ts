import { useQuery, type QueryClient } from '@tanstack/react-query'
import { backend } from '@/data/client'
import { Failure, read } from '@/data/rpc'
import type { MarketPolicy } from '@/data/models'
import type { Language } from '@/region'
import { useLocale } from '@/i18n'
import { previewPair, previewDigest, previewMarket, previewLanguage, type PreviewLanguage } from './document-preview.ts'
import { consentState, currentRef, noticeProof, type ConsentValue, type DocumentPair, type DocumentRef } from './document-policy.ts'

// Only the active account or signup owns the current market selection.
// Re-read it once on an edition mismatch, never for historical copies.
const stalePair=(e:unknown)=>e instanceof Failure &&
  (e.code==='CONSENT_REQUIRED' || e.code==='UNAVAILABLE')
const retryCurrent=(attempt:number,e:Error)=>attempt<1 && !stalePair(e)

function currentPair<T>(readPair:(signal:AbortSignal)=>Promise<T>) {
  return async ({signal,client}:{signal:AbortSignal;client:QueryClient})=>{
    try { return await readPair(signal) }
    catch (e) {
      if (!signal.aborted && stalePair(e)) await client.refetchQueries({
        type:'active',predicate:q=>q.queryKey[0]==='markets' || q.queryKey[0]==='account.self',
      },{cancelRefetch:false})
      throw e
    }
  }
}

const previewRequest=(language:PreviewLanguage)=>({
  queryKey:['legal.preview','RS',language],
  queryFn:currentPair(async signal=>{
    const {data,error}=await backend().rpc('uskoci_preview_pair',{language}).abortSignal(signal)
    if (error) throw new Failure('NETWORK')
    const response=previewPair(data,language)
    if (!response) throw new Failure('UNAVAILABLE')
    return {...response,digest:await previewDigest(response)}
  }),
})

export function useDocumentPreview(policy?:MarketPolicy) {
  const enabled=previewMarket(policy)
  const language=previewLanguage(useLocale().language)
  const request=previewRequest(language)
  return useQuery({...request,queryKey:enabled?request.queryKey:['legal.preview',null,language],
    enabled,retry:retryCurrent,staleTime:30_000,gcTime:0})
}

export async function fetchDocuments(ref: DocumentRef, signal?: AbortSignal) {
  const request = backend().rpc('uskoci_documents',{ market:ref.market, language:ref.language })
  if (signal) request.abortSignal(signal)
  const {data,error} = await request
  if (error) throw new Failure('NETWORK')
  if (!noticeProof(ref,data)) throw new Failure('CONSENT_REQUIRED')
  return data as DocumentPair
}

const liveRequest=(ref:DocumentRef)=>currentPair(signal=>fetchDocuments(ref,signal))

export function useDocuments(ref: DocumentRef | undefined, historical = false) {
  return useQuery({
    queryKey: [historical ? 'account.documents' : 'legal.documents', ref],
    enabled: !!ref, retry: historical ? 1 : retryCurrent, staleTime: 30_000, gcTime: 0,
    queryFn: ref && !historical ? liveRequest(ref) : async ({signal}) => {
      if (!ref) throw new Failure('UNAVAILABLE')
      const result = await read<DocumentPair>('account.documents',{
        market:ref.market, language:ref.language, termsVersion:ref.termsVersion, privacyVersion:ref.privacyVersion,
      },signal)
      if (!noticeProof(ref,result)) throw new Failure('UNAVAILABLE')
      return result
    },
  })
}

export function useConsentDocuments(value:ConsentValue,policy?:MarketPolicy) {
  const {language}=useLocale()
  const ref=currentRef(policy,language)
  const docs=useDocuments(ref)
  const preview=useDocumentPreview(policy)
  const pair=docs.isError || docs.isPaused ? undefined : docs.data
  const draft=previewMarket(policy) && !preview.isError && !preview.isPaused &&
    preview.data?.language===previewLanguage(language) ? preview.data : undefined
  return {ref,docs,preview,draft,...consentState(value,policy,language,pair,draft?.digest)}
}

// Revalidate at signup and after returning from mail. Use the same query keys
// so a changed notice or a failure also reaches the visible form.
export async function verifyChoice(cache:QueryClient,value:ConsentValue,policy:MarketPolicy,language:Language) {
  const options={staleTime:0,gcTime:0,retry:false,networkMode:'always' as const}
  const ref=currentRef(policy,language)
  const pair=ref ? await cache.fetchQuery({...options,queryKey:['legal.documents',ref],
    queryFn:liveRequest(ref)}) : undefined
  const draft=previewMarket(policy) ?
    await cache.fetchQuery({...options,...previewRequest(previewLanguage(language))}) : undefined
  return consentState(value,policy,language,pair,draft?.digest).agreed
}
