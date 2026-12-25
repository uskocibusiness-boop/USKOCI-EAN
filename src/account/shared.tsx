import { type ReactNode, useCallback, useRef, useState } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useFocusEffect } from 'expo-router'
import { useQueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import type { ActiveAccount, Preferences } from '@/data/models'
import type { Language } from '@/region'
import { Failure } from '@/data/rpc'
import { reconcilePortrait, useCommand } from '@/data/requests'
import { explain } from '@/data/errors'
import { useT } from '@/i18n'
import { MediaPhoto } from '@/media'
import { resetPrivatePhotos } from '@/media/visible-photos'
import { Avatar } from '@/ui/avatar'
import { Empty } from '@/ui/page'
import { T } from '@/ui/controls'
import { color } from '@/ui/theme'

export function back() {
  if (router.canGoBack()) router.back()
  else router.replace('/')
}

// An async action may finish after the owner has left the screen or changed accounts.
export function useVisit() {
  const epoch = useRef(0)
  useFocusEffect(useCallback(() => {
    epoch.current++
    return () => { epoch.current++ }
  }, []))
  return useCallback(() => {
    const started = epoch.current
    return () => epoch.current === started && started % 2 === 1
  }, [])
}

export function Group({ children }: { children: ReactNode }) {
  const { width, fontScale } = useWindowDimensions()
  return <View style={[s.group, width / fontScale < 200 && { paddingHorizontal: 10 }]}>{children}</View>
}

export function Section({ title, children }: { title: string; children: ReactNode }) {
  return <View style={s.section}>
    <T tone="card" accessibilityRole="header">{title}</T>
    <View>{children}</View>
  </View>
}

export function Portrait({ name, avatarId, size = 82, flat = false, deferred }: {
  name: string; avatarId: string | null; size?: number; flat?:boolean; deferred?:boolean
}) {
  const t = useT()
  const { account, session } = useAccount()
  const viewer = account.userId === session.user.id ? account.userId : undefined
  const fallback = <Avatar name={name} size={size} />
  return <View style={[flat ? {alignSelf:'center'} : s.portrait, { borderRadius: size / 2 + 2 }]}>
    {avatarId && viewer ? <MediaPhoto mediaId={avatarId} portraitViewer={viewer} deferred={deferred}
      ownPortrait={avatarId === account.profile.avatarId} label={t('Fotografija profila')} fallback={fallback}
      style={{ width: size, height: size, borderRadius: size / 2 }} /> : fallback}
  </View>
}

export function Retry({ error, reload }: { error: unknown; reload: () => void }) {
  const t = useT()
  return <Empty title={t('Podaci nisu učitani')} detail={explain(t, error)}
    action={t('Pokušajte ponovo')} onPress={reload} />
}

// Remove cached pages immediately when visibility changes, including inactive
// screens. Active observers refetch through their normal permission checks.
export function useContactChange() {
  const cache = useQueryClient()
  const action = useCommand()
  const save = async (op: 'account.block' | 'account.unblock', id: string) => {
    const receipt = await action.run(op, { userId: id })
    if (receipt?.id !== id) return false
    resetPrivatePhotos()
    void cache.resetQueries({
      predicate: query => {
        const key = String(query.queryKey[0])
        return key === 'account.blocked' || key === 'work.person' ||
          ['tasks', 'applications', 'agreements', 'messages', 'questions', 'alerts', 'schedule', 'home'].includes(key.split('.')[0])
      },
    })
    return true
  }
  return { save, pending: action.pending, error: action.error, clear: action.clear }
}

export function useProfileChange() {
  const { account } = useAccount()
  const cache = useQueryClient()
  const command = useCommand()
  const lock = useRef(false)
  const [refreshing, setRefreshing] = useState(false)
  const save = async (...args:
    | ['account.rename', { name: string }]
    | ['account.language', { language: Language }]
    | ['account.preferences', Preferences]
    | ['media.avatar', { mediaId: string | null }]
  ) => {
    const [op, body] = args
    const version = account.profile.version
    if (lock.current) return false
    lock.current = true
    try {
      const receipt = await command.run(op, { ...body, version }, ['work.person', 'home.feed', 'tasks.search', 'tasks.mine', 'tasks.get'])
      if (!receipt || receipt.id !== account.userId) return false
      const next = receipt.version
      // Render only a confirmed update, and never replace a newer realtime revision.
      const confirmed = cache.setQueryData<ActiveAccount>(['account.self', {}], previous => {
        if (!previous || previous.userId !== account.userId || !next || previous.profile.version !== version) return previous
        const profile = { ...previous.profile, version: next }
        let preferences = previous.preferences
        if (op === 'account.rename') profile.name = body.name
        if (op === 'account.language') profile.language = body.language
        if (op === 'media.avatar') profile.avatarId = body.mediaId
        if (op === 'account.preferences') preferences = body
        return { ...previous, profile, preferences }
      })
      // The write is confirmed even if the next account read is interrupted.
      if (op === 'media.avatar' && next && confirmed?.userId === account.userId &&
          confirmed.profile.version === next && confirmed.profile.avatarId === body.mediaId)
        reconcilePortrait(cache,account.userId,body.mediaId)
      setRefreshing(true)
      await cache.invalidateQueries({ queryKey: ['account.self'] })
      return true
    } finally {
      lock.current = false
      setRefreshing(false)
    }
  }
  const reload = async () => {
    if (lock.current) return
    lock.current = true
    setRefreshing(true)
    try {
      await cache.refetchQueries({ queryKey: ['account.self'] }, { throwOnError: true })
      command.clear()
      return cache.getQueryData<ActiveAccount>(['account.self', {}])
    } catch { return undefined }
    finally { lock.current = false; setRefreshing(false) }
  }
  const stale = command.error instanceof Failure && command.error.code === 'STALE'
  return { save, error: command.error, pending: command.pending || refreshing, stale, reload, clear: command.clear }
}

const s = StyleSheet.create({
  group: { backgroundColor: color.paper, borderRadius: 22, paddingHorizontal: 17, paddingVertical: 5 },
  section: { gap: 11, marginTop: 6 },
  portrait: {
    alignSelf: 'center', flexShrink: 0, backgroundColor: color.paper, padding: 2,
    boxShadow: '0px 1px 4px rgba(22,42,33,0.13)',
  },
})
