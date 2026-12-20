import { useLocalSearchParams } from 'expo-router'
import { Room } from '@/messages/room'

export default function ConversationRoute() {
  const { id } = useLocalSearchParams<{id:string}>()
  return <Room key={id} id={id} />
}
