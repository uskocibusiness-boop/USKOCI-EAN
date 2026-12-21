import { useQuery } from '@tanstack/react-query'
import { backend } from '@/data/client'
import { Failure, read } from '@/data/rpc'
import type { MarketPolicy } from '@/data/models'
import { useLocale } from '@/i18n'
import { previewPair, previewMarket, previewLanguage } from './document-preview.ts'
import { noticeProof, type DocumentPair, type DocumentRef } from './document-policy.ts'

export function useDocumentPreview(policy?:MarketPolicy) {
  const enabled=previewMarket(policy)
  const language=previewLanguage(useLocale().language)
  return useQuery({
    queryKey:['legal.preview',enabled?'RS':null,language],
    enabled, retry:1, staleTime:30_000, gcTime:0,
    queryFn: async ({signal})=>{
      if (!enabled) throw new Failure('UNAVAILABLE')
      const {data,error}=await backend().rpc('uskoci_preview_pair',{language}).abortSignal(signal)
      if (error) throw new Failure('NETWORK')
      const response=previewPair(data,language)
      if (!response) throw new Failure('UNAVAILABLE')
      return response
    },
  })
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
