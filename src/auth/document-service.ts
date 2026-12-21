import { useQuery, type QueryClient } from '@tanstack/react-query'
import { backend } from '@/data/client'
import { Failure, read } from '@/data/rpc'
import type { MarketPolicy } from '@/data/models'
import type { Language } from '@/region'
import { useLocale } from '@/i18n'
import { previewPair, previewDigest, previewMarket, previewLanguage, type PreviewLanguage } from './document-preview.ts'
import { consentState, currentRef, noticeProof, type ConsentValue, type DocumentPair, type DocumentRef } from './document-policy.ts'

const previewRequest=(language:PreviewLanguage)=>({
  queryKey:['legal.preview','RS',language],
  queryFn:async ({signal}:{signal:AbortSignal})=>{
    const {data,error}=await backend().rpc('uskoci_preview_pair',{language}).abortSignal(signal)
    if (error) throw new Failure('NETWORK')
    const response=previewPair(data,language)
    if (!response) throw new Failure('UNAVAILABLE')
    return {...response,digest:await previewDigest(response)}
  },
})

export function useDocumentPreview(policy?:MarketPolicy) {
  const enabled=previewMarket(policy)
  const language=previewLanguage(useLocale().language)
  const request=previewRequest(language)
  return useQuery({...request,queryKey:enabled?request.queryKey:['legal.preview',null,language],
    enabled,retry:1,staleTime:30_000,gcTime:0})
}

export async function fetchDocuments(ref: DocumentRef, signal?: AbortSignal) {
  const request = backend().rpc('uskoci_documents',{ market:ref.market, language:ref.language })
  if (signal) request.abortSignal(signal)
  const {data,error} = await request
  if (error) throw new Failure('NETWORK')
  if (!noticeProof(ref,data)) throw new Failure('CONSENT_REQUIRED')
  return data as DocumentPair
}

export function useDocuments(ref: DocumentRef | undefined, historical = false) {
  return useQuery({
    queryKey: [historical ? 'account.documents' : 'legal.documents', ref],
    enabled: !!ref, retry: 1, staleTime: 30_000, gcTime: 0,
    queryFn: async ({signal}) => {
      if (!ref) throw new Failure('UNAVAILABLE')
      if (!historical) return fetchDocuments(ref,signal)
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
    queryFn:({signal})=>fetchDocuments(ref,signal)}) : undefined
  const draft=previewMarket(policy) ?
    await cache.fetchQuery({...options,...previewRequest(previewLanguage(language))}) : undefined
  return consentState(value,policy,language,pair,draft?.digest).agreed
}
