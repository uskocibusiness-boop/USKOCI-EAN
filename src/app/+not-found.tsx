import { router } from 'expo-router'
import { useT } from '@/i18n'
import { Empty, Screen } from '@/ui/page'

export default function Missing() {
  const t = useT()
  return <Screen style={{ justifyContent: 'center' }}>
    <Empty art="symbol" title={t('Ovaj link više nije dostupan.')}
      action={t('Početna')} onPress={() => router.replace('/')} />
  </Screen>
}
