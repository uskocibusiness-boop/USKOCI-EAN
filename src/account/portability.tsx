import { router, useIsFocused } from 'expo-router'
import { useAccount } from '@/auth/account'
import { back } from './shared.tsx'
import { ClosureAction, ExportAction } from './rights-actions'

export function ExportScreen() {
  const { account } = useAccount()
  const focused = useIsFocused()
  return <ExportAction userId={account.userId} focused={focused} back={back} />
}

export function ClosureScreen() {
  const { account, session } = useAccount()
  const focused = useIsFocused()
  return <ClosureAction userId={account.userId} email={session.user.email} focused={focused} back={back}
    openExport={() => router.push('/podesavanja/izvoz')}
    openAgreements={() => router.push('/(tabs)/dogovori')}
    openSupport={() => router.push('/podrska?topic=PRIVACY')} />
}
