import { useEffect } from 'react'
import { focusManager, onlineManager } from '@tanstack/react-query'
import { backend } from '@/data/client'
import { useAccount } from './account'
import { syncMailLanguage } from './mail-language'

export function useMailLanguage() {
  const { account, session } = useAccount()
  const { userId, profile: { language } } = account
  const saved = session.user.user_metadata?.language
  useEffect(() => {
    if (saved === language || session.user.id !== userId) return
    let active = true
    let busy = false
    let done = false
    const current = () => active && focusManager.isFocused() && onlineManager.isOnline()
    async function reconcile() {
      if (!current() || busy || done) return
      busy = true
      done = await syncMailLanguage(backend().auth, userId, language, current)
      busy = false
    }
    const resume = focusManager.subscribe(() => void reconcile())
    const reconnect = onlineManager.subscribe(() => void reconcile())
    void reconcile()
    return () => { active = false; resume(); reconnect() }
  }, [userId, session.user.id, language, saved])
}
