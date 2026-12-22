import type { QueryClient } from '@tanstack/react-query'
import type { Role } from './models.ts'

/** A home read started before a saved turn can otherwise clear the
 * invalidation when it finishes. Keep the visible screen's request alive. */
export function invalidateInterview(cache:QueryClient,role:Role,all=false) {
  // A background profile read started before the change must not restore
  // the superseded draft when the worker returns to that screen.
  if (role==='WORKER' && all) void cache.cancelQueries({
    type:'inactive',fetchStatus:'fetching',
    predicate:q=>['work.profile','work.person','drafts.list'].includes(String(q.queryKey[0])),
  },{revert:true})
  const home=cache.getQueryCache().find({queryKey:['home.feed',{}]})
  if (home?.state.fetchStatus==='fetching' && !home.isActive()) void home.cancel({revert:true})
  const pending=home?.state.fetchStatus==='fetching' && home.isActive() ? home.promise : undefined
  if (home && pending) {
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
    if (q===home) return !pending
    if (!all) return q.queryKey[0]==='drafts.list'
    return (role==='WORKER' && q.queryKey[0]==='applications.get') ||
      ['tasks','drafts','work','home'].includes(String(q.queryKey[0]).split('.')[0])
  }})
}
