import { useLocalSearchParams } from 'expo-router'
import { ApplicationDetail } from '@/jobs/applications'

export default function ApplicationRoute() {
  const {id}=useLocalSearchParams<{id:string}>()
  return <ApplicationDetail key={id} id={id}/>
}
