import { useLayoutEffect, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { useIsFocused, useLocalSearchParams } from 'expo-router'
import { isUuid } from '@/alerts/routes'
import { JobDetail } from '@/jobs/details'

// A read started before the alert or withdrawal can resolve after mount.
// Cancel only the exact reads this screen will repeat.
function FreshTask({id, questionId}: {id:string;questionId?:string}) {
  const cache=useQueryClient()
  const focused=useIsFocused()
  const [ready,show]=useState(false)
  useLayoutEffect(()=>{
    if (!focused || ready) return
    let current=true
    const reads=[cache.cancelQueries({queryKey:['tasks.get',{id}],exact:true})]
    if (questionId) reads.push(cache.cancelQueries({queryKey:['questions.list',{taskId:id,questionId}],exact:true}))
    void Promise.all(reads).then(()=>{if (current) show(true)})
    return ()=>{current=false}
  },[cache,focused,id,questionId,ready])
  return ready ? <JobDetail id={id} tab="overview" questionId={questionId} verify/> : null
}

export default function TaskRoute() {
  const {id,tab,applicationId,questionId,from}=useLocalSearchParams<{
    id:string;tab?:string;applicationId?:string;questionId?:string;from?:string
  }>()
  const question=questionId && tab==='overview' && isUuid(questionId) ? questionId : undefined
  if (question || from==='withdrawal' || from==='application') return <FreshTask key={id+'-'+(question??from)} id={id} questionId={question}/>
  return <JobDetail key={id} id={id} tab={tab} applicationId={applicationId}/>
}
