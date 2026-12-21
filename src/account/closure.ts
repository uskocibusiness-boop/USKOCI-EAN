import type { QueryClient } from '@tanstack/react-query'
import type { Account } from '../data/models.ts'

// Call only after account.close or an owner-matched account.self confirmed CLOSING.
// Invalidation alone retains the old ACTIVE snapshot if sign-out goes offline.
export function markClosing(cache:QueryClient,owner:string) {
  const key = ['account.self',{}]
  const current = cache.getQueryData<Account>(key)
  if (!current || current.userId!==owner || current.profile?.id!==owner || current.profile.status==='REMOVED') return
  // Cancel an earlier read before publishing this irreversible result to AccountGate.
  void cache.cancelQueries({queryKey:key,exact:true})
  cache.setQueryData<Account>(key,{
    ...current, ready:false, preferences:null, profile:{...current.profile,status:'CLOSING'},
  })
}
