import { useEffect } from 'react'
import { Platform } from 'react-native'
import AsyncStorage from '@react-native-async-storage/async-storage'
import { CryptoDigestAlgorithm, digestStringAsync } from 'expo-crypto'
import * as Linking from 'expo-linking'
import * as Notifications from 'expo-notifications'
import { createGuidePolicy } from './guide-policy'
import { introOrdinaryLaunch } from './launch-policy'

export const guide = createGuidePolicy(AsyncStorage)

// Only an opaque local key and the value "1" are persisted, never a name,
// email address, link, notification, session or the account UUID itself.
export async function guideKey(owner: string) {
  const digest = await digestStringAsync(CryptoDigestAlgorithm.SHA256,'uskoci.guide.' + owner)
  return 'uskoci.guide.' + digest
}

/** Observe from launch through consent, including when the intro is skipped.
 * Auth and the router retain exclusive control of the actual destination. */
export function useGuideOrigin() {
  useEffect(() => {
    if (Platform.OS === 'web') return
    let active = true
    const external = () => { if (active) guide.origin(false) }
    const handles: {remove: () => void}[] = []
    async function inspect() {
      handles.push(Linking.addEventListener('url',external))
      handles.push(Notifications.addNotificationResponseReceivedListener(external))
      if (Notifications.getLastNotificationResponse()) return external()
      const url = await Linking.getInitialURL()
      if (active) guide.origin(introOrdinaryLaunch(url,false))
    }
    // An unavailable native observer must never interrupt authentication.
    void inspect().catch(external)
    return () => {
      active = false
      for (const handle of handles) handle.remove()
    }
  },[])
}
