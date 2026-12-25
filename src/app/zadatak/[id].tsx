import { useLocalSearchParams } from 'expo-router'
import { isUuid } from '@/alerts/routes'
import { JobDetail } from '@/jobs/details'

export default function TaskRoute() {
  const {id,tab,applicationId,questionId}=useLocalSearchParams<{
    id:string;tab?:string;applicationId?:string;questionId?:string
  }>()
  const question=questionId && tab==='overview' && isUuid(questionId) ? questionId : undefined
  return <JobDetail key={question ? id+'-'+question : id} id={id} tab={tab}
    applicationId={applicationId} questionId={question}/>
}
