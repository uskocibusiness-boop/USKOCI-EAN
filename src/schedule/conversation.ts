import { useLayoutEffect, useRef, useState } from 'react'
import { router } from 'expo-router'
import { useQueryClient } from '@tanstack/react-query'
import { useVisit } from '@/account/shared'
import type { AgreementDetail } from '@/agreements/models'
import { Failure, read } from '@/data/rpc'
import { privateThread, type Scheduled } from './models.ts'

export function useConversation(items: readonly Scheduled[], onLeave?: () => void) {
  const client = useQueryClient()
  const visit = useVisit()
  const busy = useRef(false)
  const visible = useRef(items)
  useLayoutEffect(() => { visible.current = items }, [items])
  const [pending, wait] = useState<string>()
  const [failure, report] = useState<{ id: string; error: unknown }>()

  async function open(item: Scheduled) {
    if (busy.current || item.restricted || !item.person) return
    const current = visit()
    const id = item.id
    busy.current = true
    wait(id)
    report(undefined)
    try {
      // Use the details screen's key and freshness. Never prefetch contacts
      // for an entire calendar. The room also enforces current thread access.
      const result = await client.fetchQuery<AgreementDetail>({
        queryKey: ['agreements.get', { id }], staleTime: 15_000, retry: false,
        queryFn: ({ signal }) => read<AgreementDetail>('agreements.get', { id }, signal),
      })
      if (!current() || !visible.current.length) return
      const route = privateThread(item, result, visible.current)
      if (!route) throw new Failure('UNAVAILABLE')
      onLeave?.()
      router.push(route)
    } catch (error) {
      if (current() && visible.current.some(row => row.id === id)) report({ id, error })
    } finally {
      busy.current = false
      wait(undefined)
    }
  }
  return { open, pending, failure }
}
