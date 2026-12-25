import type { QueryClient } from '@tanstack/react-query'
import type { Role } from './models.ts'

/** A home read started before a saved turn can otherwise clear the
 * invalidation when it finishes. Keep the visible screen's request alive. */
export function invalidateInterview(cache:QueryClient,role:Role,all=false) {
  // Invalidation alone can join a first read or leave a hidden one
  // running. Neither may make an earlier profile or task list fresh again.
  if (all) void cache.cancelQueries({
    predicate:q=>q.state.fetchStatus!=='idle' && (
      (q.queryKey[0]==='tasks.search' && q.getObserversCount()>0) ||
      (role==='WORKER' && !q.isActive() && ['work.profile','work.person','drafts.list'].includes(String(q.queryKey[0])))
    ),
  },{revert:true})
  // Protect both the legacy home key and the grouped feed during a transition.
  const waiting=new Set<string>()
  for (const home of cache.getQueryCache().findAll({queryKey:['home.feed']})) {
    if (home.state.fetchStatus!=='fetching') continue
    if (!home.isActive()) {
      void home.cancel({revert:true})
      continue
    }
    const pending=home.promise
    if (!pending) continue
    waiting.add(home.queryHash)
    const follow=()=>{
      // A replacement read already includes this change. Do not retry
      // failures or refresh an observer that has since lost focus.
      if (home.promise && home.promise!==pending) return
      void cache.invalidateQueries({
        predicate:q=>q===home,refetchType:home.state.status==='error'?'none':'active',
      },{cancelRefetch:false})
    }
    void pending.then(follow,follow)
  }
  void cache.invalidateQueries({predicate:q=>{
    if (q.queryKey[0]==='home.feed') return !waiting.has(q.queryHash)
    if (!all) return q.queryKey[0]==='drafts.list'
    return (role==='WORKER' && q.queryKey[0]==='applications.get') ||
      ['tasks','drafts','work','home'].includes(String(q.queryKey[0]).split('.')[0])
  }})
}
