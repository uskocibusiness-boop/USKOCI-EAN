import { useLocalSearchParams } from 'expo-router'
import { Interview } from '@/interview/chat'

export default function Compose() {
  const params = useLocalSearchParams<{role?:string;draftId?:string}>()
  const role = params.role === 'WORKER' ? 'WORKER' : 'NEED'
  return <Interview key={role+params.draftId} role={role} draftId={params.draftId} />
}
