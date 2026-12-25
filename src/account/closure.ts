import type { QueryClient } from '@tanstack/react-query'
import type { Account } from '../data/models.ts'

// A confirmed receipt before setup must not manufacture a profile or consent.
export type AccountView = Account & { closureAccepted?: true }

// Call only after account.close or an owner-matched account.self confirmed CLOSING.
// Invalidation alone retains the old ACTIVE snapshot if sign-out goes offline.
export function markClosing(cache:QueryClient,owner:string,unfinished=false) {
  const key = ['account.self',{}]
  const current = cache.getQueryData<Account>(key)
  if (!current || current.userId!==owner) return
  if (unfinished) {
    if (current.profile!==null || current.ready!==false || current.preferences!==null) return
    void cache.cancelQueries({queryKey:key,exact:true})
    cache.setQueryData<AccountView>(key,{...current,closureAccepted:true})
    // Do not restart the read we just cancelled. The next foreground check
    // re-reads account.self if logout did not complete.
    void cache.invalidateQueries({queryKey:key,exact:true,refetchType:'none'})
    return
  }
  if (current.profile?.id!==owner || current.profile.status==='REMOVED') return
  // Cancel an earlier read before publishing this irreversible result to AccountGate.
  void cache.cancelQueries({queryKey:key,exact:true})
  cache.setQueryData<Account>(key,{
    ...current, ready:false, preferences:null, profile:{...current.profile,status:'CLOSING'},
  })
}
