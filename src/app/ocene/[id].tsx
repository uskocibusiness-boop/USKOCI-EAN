import { useLocalSearchParams } from 'expo-router'
import { Reviews } from '@/agreements/reviews'

export default function ReviewsRoute() {
  const { id }=useLocalSearchParams<{id:string}>()
  return <Reviews key={id} id={id}/>
}
