import { useLocalSearchParams } from 'expo-router'
import { AgreementPage } from '@/agreements/details'

export default function AgreementRoute() {
  const {id,tab}=useLocalSearchParams<{id:string;tab?:string}>()
  return <AgreementPage key={id} id={id} tab={tab}/>
}
