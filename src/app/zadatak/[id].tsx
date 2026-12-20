import { useLocalSearchParams } from 'expo-router'
import { JobDetail } from '@/jobs/details'

export default function TaskRoute() {
  const {id,tab,applicationId}=useLocalSearchParams<{id:string;tab?:string;applicationId?:string}>()
  return <JobDetail key={id} id={id} tab={tab} applicationId={applicationId}/>
}
