import { useLayoutEffect, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { useIsFocused, useLocalSearchParams } from 'expo-router'
import { isUuid } from '@/alerts/routes'
import { JobDetail } from '@/jobs/details'

// A read started before the alert can still resolve after mount. Fence only
// the two exact keys before the new observers attach, including a deep link.
function LinkedQuestion({id, questionId}: {id:string;questionId:string}) {
  const cache=useQueryClient()
  const focused=useIsFocused()
  const [ready,show]=useState(false)
  useLayoutEffect(()=>{
    if (!focused || ready) return
    let current=true
    void Promise.all([
      cache.cancelQueries({queryKey:['tasks.get',{id}],exact:true}),
      cache.cancelQueries({queryKey:['questions.list',{taskId:id,questionId}],exact:true}),
    ]).then(()=>{if (current) show(true)})
    return ()=>{current=false}
  },[cache,focused,id,questionId,ready])
  return ready ? <JobDetail id={id} tab="overview" questionId={questionId}/> : null
}

export default function TaskRoute() {
  const {id,tab,applicationId,questionId}=useLocalSearchParams<{
    id:string;tab?:string;applicationId?:string;questionId?:string
  }>()
  const question=questionId && tab==='overview' && isUuid(questionId) ? questionId : undefined
  if (question) return <LinkedQuestion key={id+'-'+question} id={id} questionId={question}/>
  return <JobDetail key={id} id={id} tab={tab} applicationId={applicationId}/>
}
