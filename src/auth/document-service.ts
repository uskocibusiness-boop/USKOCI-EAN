import { useQuery } from '@tanstack/react-query'
import { backend } from '@/data/client'
import { Failure, read } from '@/data/rpc'
import { noticeProof, type DocumentPair, type DocumentRef } from './document-policy.ts'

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
